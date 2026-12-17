import Testing
import Foundation
import Darwin
@testable import RoomyCore

@Suite("SafeFs & FileOps Safety Invariants")
struct SafeFsAndFileOpsTests {
    private func withSandbox(_ body: (_ root: String, _ targetDir: String, _ sentinelFile: String) throws -> Void) throws {
        let base = SafeFs.canonicalizeSystemRootSymlink(NSTemporaryDirectory())
        let root = Env.join(base, "RoomyTests-\(UUID().uuidString)")
        let targetDir = Env.join(root, "outside-target")
        let targetCache = Env.join(targetDir, "cache")
        try FileManager.default.createDirectory(atPath: targetCache, withIntermediateDirectories: true)
        let sentinelFile = Env.join(targetCache, "sentinel.txt")
        try "keep me safe".write(toFile: sentinelFile, atomically: true, encoding: .utf8)

        defer {
            if let enumerator = FileManager.default.enumerator(atPath: root) {
                for case let rel as String in enumerator {
                    let p = Env.join(root, rel)
                    _ = chflags(p, 0)
                    _ = chmod(p, 0o755)
                }
            }
            try? FileManager.default.removeItem(atPath: root)
        }
        try body(root, targetDir, sentinelFile)
    }

    @Test("Symlink in ancestor directory is never measured or deleted")
    func symlinkInAncestorIsNeverMeasuredOrDeleted() throws {
        try withSandbox { root, targetDir, sentinelFile in
            let link = Env.join(root, "ancestor-link")
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: targetDir)

            let viaLink = Env.join(link, "cache")
            #expect(SafeFs.trustedPath(viaLink) == nil)

            let measured = FileOps.measure(viaLink)
            #expect(measured.bytes == 0)
            #expect(measured.files == 0)

            let deleted = try FileOps.delete(viaLink)
            #expect(deleted.files == 0)
            #expect(FileManager.default.fileExists(atPath: sentinelFile))
        }
    }

    @Test("Symlink as root target is never followed")
    func symlinkAsRootIsNeverFollowed() throws {
        try withSandbox { root, targetDir, sentinelFile in
            let link = Env.join(root, "root-link")
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: Env.join(targetDir, "cache"))

            #expect(SafeFs.trustedPath(link) == nil)
            let deleted = try FileOps.delete(link)
            #expect(deleted.files == 0)
            #expect(FileManager.default.fileExists(atPath: sentinelFile))
        }
    }

    @Test("Symlink inside a real cache folder is skipped and its target survives")
    func symlinkInsideCacheTreeIsSkippedAndTargetSurvives() throws {
        try withSandbox { root, targetDir, sentinelFile in
            let realCache = Env.join(root, "real-cache")
            try FileManager.default.createDirectory(atPath: realCache, withIntermediateDirectories: true)
            let junk = Env.join(realCache, "junk.tmp")
            try Data(repeating: 0x41, count: 128).write(to: URL(fileURLWithPath: junk))

            let innerLink = Env.join(realCache, "nested-link")
            try FileManager.default.createSymbolicLink(atPath: innerLink, withDestinationPath: Env.join(targetDir, "cache"))

            let measured = FileOps.measure(realCache)
            #expect(measured.files == 1)
            #expect(measured.bytes == 128)

            let deleted = try FileOps.delete(realCache)
            #expect(deleted.files == 1)
            #expect(!FileManager.default.fileExists(atPath: junk))
            #expect(FileManager.default.fileExists(atPath: sentinelFile))
        }
    }

    @Test("Single file reached through symlink is neither deleted nor trashed")
    func singleFileThroughSymlinkIsNotDeletedOrTrashed() throws {
        try withSandbox { root, targetDir, sentinelFile in
            let link = Env.join(root, "dir-link")
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: targetDir)
            let viaLink = Env.join(link, "cache/sentinel.txt")

            #expect(try FileOps.delete(viaLink).files == 0)
            #expect(try FileOps.trash(viaLink).files == 0)
            #expect(FileManager.default.fileExists(atPath: sentinelFile))
        }
    }

    @Test("FileOps.guardPath hard-blocks macOS system folders, personal folders, and private vaults")
    func guardHardBlocksSystemAndPersonalFolders() {
        let forbidden: [String] = [
            "/",
            "/System",
            "/System/Library",
            "/Applications",
            "/Library",
            "/Users",
            Env.home,
            Env.join(Env.home, "Documents"),
            Env.join(Env.home, "Documents/Thesis.pdf"),
            Env.join(Env.home, "Desktop"),
            Env.join(Env.home, "Desktop/photo.png"),
            Env.join(Env.home, "Pictures"),
            Env.join(Env.home, "Movies"),
            Env.join(Env.home, "Music"),
            Env.downloads,
            Env.library,
            Env.caches,
            Env.appSupport,
            Env.containers,
            Env.join(Env.library, "Messages/chat.db"),
            Env.join(Env.library, "Mail/V10"),
            Env.join(Env.library, "Keychains/login.keychain-db"),
            Env.join(Env.library, "Application Support/MobileSync/Backup/iphone"),
            Env.join(Env.library, "Mobile Documents/com~apple~CloudDocs/notes.txt"),
            Env.join(Env.library, "Safari/Bookmarks.plist"),
            Env.join(Env.home, ".ssh/id_ed25519")
        ]

        for path in forbidden {
            #expect(throws: ProtectedPathError.self) {
                try FileOps.guardPath(path)
            }
        }

        #expect(throws: Never.self) {
            try FileOps.guardPath(Env.cache("com.spotify.client"))
            try FileOps.guardPath(Env.join(Env.downloads, "OldInstaller.dmg"))
        }
    }

    @Test("Measure and delete honor minimum age cutoffs and tidy empty subdirectories")
    func measureAndDeleteHonorMinimumAge() throws {
        try withSandbox { root, _, _ in
            let dir = Env.join(root, "mixed-age")
            try FileManager.default.createDirectory(atPath: Env.join(dir, "gone-sub"), withIntermediateDirectories: true)
            try FileManager.default.createDirectory(atPath: Env.join(dir, "kept-sub"), withIntermediateDirectories: true)

            let oldFile = Env.join(dir, "gone-sub/old.bin")
            let freshFile = Env.join(dir, "fresh.bin")
            let keptSubFile = Env.join(dir, "kept-sub/fresh2.bin")

            try Data(repeating: 1, count: 1024).write(to: URL(fileURLWithPath: oldFile))
            try Data(repeating: 2, count: 2048).write(to: URL(fileURLWithPath: freshFile))
            try Data(repeating: 3, count: 512).write(to: URL(fileURLWithPath: keptSubFile))

            let twoDaysAgo = Date().addingTimeInterval(-2 * 86_400)
            try FileManager.default.setAttributes([.modificationDate: twoDaysAgo], ofItemAtPath: oldFile)

            let m = FileOps.measure(dir, minAge: 86_400)
            #expect(m.bytes == 1024)
            #expect(m.files == 1)

            let r = try FileOps.delete(dir, minAge: 86_400)
            #expect(r.freed == 1024)
            #expect(r.files == 1)
            #expect(!FileManager.default.fileExists(atPath: oldFile))
            #expect(!FileManager.default.fileExists(atPath: Env.join(dir, "gone-sub")))
            #expect(FileManager.default.fileExists(atPath: freshFile))
            #expect(FileManager.default.fileExists(atPath: keptSubFile))
            #expect(FileManager.default.fileExists(atPath: dir))
        }
    }

    @Test("Read-only cache files are cleaned while flock-locked and UF_IMMUTABLE files are skipped")
    func readOnlyCleanedWhileLockedAndImmutableSkipped() throws {
        try withSandbox { root, _, _ in
            let dir = Env.join(root, "locks")
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

            let readOnlyFile = Env.join(dir, "readonly.cache")
            try Data(repeating: 0xAA, count: 256).write(to: URL(fileURLWithPath: readOnlyFile))
            #expect(chmod(readOnlyFile, 0o444) == 0)

            let lockedFile = Env.join(dir, "inuse.lock")
            try Data(repeating: 0xBB, count: 512).write(to: URL(fileURLWithPath: lockedFile))
            let lockFd = open(lockedFile, O_RDONLY | O_EXLOCK)
            #expect(lockFd >= 0)
            defer { if lockFd >= 0 { close(lockFd) } }

            let immutableFile = Env.join(dir, "immutable.dat")
            try Data(repeating: 0xCC, count: 128).write(to: URL(fileURLWithPath: immutableFile))
            _ = chflags(immutableFile, UInt32(UF_IMMUTABLE))

            let r = try FileOps.delete(dir)
            #expect(r.files == 1)
            #expect(r.freed == 256)
            #expect(r.failed == 2)
            #expect(!FileManager.default.fileExists(atPath: readOnlyFile))
            #expect(FileManager.default.fileExists(atPath: lockedFile))
            #expect(FileManager.default.fileExists(atPath: immutableFile))
        }
    }

    @Test("Protected launchd and ssh runtime subdirectories in temp are never entered")
    func protectedTempLaunchdAndSshDirectoriesAreNeverEntered() throws {
        try withSandbox { root, _, _ in
            let tempRoot = Env.join(root, "fake-temp")
            let launchdDir = Env.join(tempRoot, "com.apple.launchd.xyz123")
            try FileManager.default.createDirectory(atPath: launchdDir, withIntermediateDirectories: true)
            let sockPlaceholder = Env.join(launchdDir, "Listeners")
            try "keep".write(toFile: sockPlaceholder, atomically: true, encoding: .utf8)

            let junk = Env.join(tempRoot, "scratch.tmp")
            try "12345".write(toFile: junk, atomically: true, encoding: .utf8)

            #expect(FileOps.measure(tempRoot).files == 1)
            let r = try FileOps.delete(tempRoot)
            #expect(r.files == 1)
            #expect(FileManager.default.fileExists(atPath: sockPlaceholder))
            #expect(!FileManager.default.fileExists(atPath: junk))
        }
    }
}
