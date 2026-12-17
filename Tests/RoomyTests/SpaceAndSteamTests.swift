import Testing
import Foundation
@testable import RoomyCore

@Suite("SpaceScanner, SpaceReport, Steam & DiskLabel")
struct SpaceAndSteamTests {
    private func withTempRoot(_ body: (String) throws -> Void) throws {
        let base = SafeFs.canonicalizeSystemRootSymlink(NSTemporaryDirectory())
        let root = Env.join(base, "RoomySpaceTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: root) }
        try body(root)
    }

    @Test("SpaceScanner builds accurate folder tree, skips symlinks, and exports POSIX HH:mm report")
    func spaceScannerAndReport() throws {
        try withTempRoot { root in
            let subA = Env.join(root, "Projects")
            let subB = Env.join(root, "Media")
            let outside = SafeFs.lexicalNormalize(Env.join(root, "../Outside-\(UUID().uuidString)"))
            try FileManager.default.createDirectory(atPath: subA, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(atPath: subB, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(atPath: outside, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: outside) }

            try Data(repeating: 1, count: 10_000).write(to: URL(fileURLWithPath: Env.join(subA, "code.swift")))
            try Data(repeating: 2, count: 60 * 1024 * 1024).write(to: URL(fileURLWithPath: Env.join(subB, "movie.mov")))
            try Data(repeating: 3, count: 1024 * 1024).write(to: URL(fileURLWithPath: Env.join(outside, "external.bin")))

            try FileManager.default.createSymbolicLink(
                atPath: Env.join(subA, "escape-link"),
                withDestinationPath: outside
            )

            let scanner = SpaceScanner()
            let tree = scanner.scan(root: root)

            let expectedTotal = Int64(10_000 + 60 * 1024 * 1024)
            #expect(tree.size == expectedTotal)
            #expect(scanner.scannedFiles == 2)
            #expect(tree.children.first?.name == "Media")
            #expect(scanner.bigFiles.count == 1)
            #expect(scanner.bigFiles[0].fullPath.hasSuffix("movie.mov"))

            var comps = DateComponents()
            comps.year = 2026; comps.month = 12; comps.day = 17; comps.hour = 14; comps.minute = 5
            let fixedDate = Calendar(identifier: .gregorian).date(from: comps)!
            let report = SpaceReport.build(
                root: tree,
                rootPath: root,
                bigFiles: scanner.bigFiles,
                driveTotal: 500_000_000_000,
                driveFree: 100_000_000_000,
                when: fixedDate
            )
            #expect(report.contains("2026-12-17 14:05"))
            #expect(report.contains("movie.mov"))
        }
    }

    @Test("Steam parser ignores deleted game folders and deduplicates duplicate manifests by newest LastPlayed")
    func steamManifestParsing() throws {
        try withTempRoot { root in
            let lib1 = Env.join(root, "Lib1")
            let lib2 = Env.join(root, "Lib2")
            try FileManager.default.createDirectory(atPath: Env.join(lib1, "steamapps/common/Hades II"), withIntermediateDirectories: true)
            try FileManager.default.createDirectory(atPath: Env.join(lib2, "steamapps/common/Hades II"), withIntermediateDirectories: true)
            try FileManager.default.createDirectory(atPath: Env.join(lib1, "steamapps/common"), withIntermediateDirectories: true)

            let olderManifest = """
            "AppState"
            {
                "appid"        "1145350"
                "name"         "Hades II"
                "installdir"   "Hades II"
                "SizeOnDisk"   "9800000000"
                "LastPlayed"   "1700000000"
            }
            """
            let newerManifest = """
            "AppState"
            {
                "appid"        "1145350"
                "name"         "Hades II"
                "installdir"   "Hades II"
                "SizeOnDisk"   "9800000000"
                "LastPlayed"   "1765000000"
            }
            """
            let ghostManifest = """
            "AppState"
            {
                "appid"        "999999"
                "name"         "Deleted Game"
                "installdir"   "Deleted Game"
                "SizeOnDisk"   "50000000000"
            }
            """

            try olderManifest.write(toFile: Env.join(lib1, "steamapps/appmanifest_1145350.acf"), atomically: true, encoding: .utf8)
            try ghostManifest.write(toFile: Env.join(lib1, "steamapps/appmanifest_999999.acf"), atomically: true, encoding: .utf8)
            try newerManifest.write(toFile: Env.join(lib2, "steamapps/appmanifest_1145350.acf"), atomically: true, encoding: .utf8)

            let games = Steam.games(in: [lib1, lib2])
            #expect(games.count == 1)
            #expect(games[0].name == "Hades II")
            #expect(games[0].lastPlayed == Date(timeIntervalSince1970: 1_765_000_000))
        }
    }

    @Test("DiskLabel annotates Docker, Ollama, HuggingFace, iOS Backups, and sleepimage")
    func diskLabelDescriptions() {
        #expect(DiskLabel.describe("/Users/joe/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw") != nil)
        #expect(DiskLabel.describe("/Users/joe/.ollama/models/blobs/sha256-abcdef") != nil)
        #expect(DiskLabel.describe("/Users/joe/.cache/huggingface/hub/models--qwen/model.safetensors") != nil)
        #expect(DiskLabel.describe("/Users/joe/Library/Application Support/MobileSync/Backup/00008110/data") != nil)
        #expect(DiskLabel.describe("/private/var/vm/sleepimage") != nil)
        #expect(DiskLabel.describe("/Users/joe/Downloads/archive.zip") == nil)
    }
}
