import Testing
import Foundation
@testable import RoomyCore

@Suite("Cleaner, CacheFinder & LeftoverFinder")
struct CleanerAndFinderTests {
    private func withTempRoot(_ body: (String) throws -> Void) throws {
        let base = SafeFs.canonicalizeSystemRootSymlink(NSTemporaryDirectory())
        let root = Env.join(base, "RoomyCleanerTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: root) }
        try body(root)
    }

    @Test("CacheFinder picks embedded Chromium cache triad only and ignores business folder named Cache")
    func cacheFinderTriadMatching() throws {
        try withTempRoot { root in
            let appA = Env.join(root, "AppA/Profile")
            try FileManager.default.createDirectory(atPath: Env.join(appA, "Cache"), withIntermediateDirectories: true)
            try FileManager.default.createDirectory(atPath: Env.join(appA, "Code Cache"), withIntermediateDirectories: true)
            try FileManager.default.createDirectory(atPath: Env.join(appA, "GPUCache"), withIntermediateDirectories: true)

            let appB = Env.join(root, "AppB")
            try FileManager.default.createDirectory(atPath: Env.join(appB, "Cache"), withIntermediateDirectories: true)
            try "important".write(toFile: Env.join(appB, "Cache/project.db"), atomically: true, encoding: .utf8)

            let found = CacheFinder.chromiumCachesUnder(root)
            #expect(found.count == 3)
            #expect(found.allSatisfy { $0.contains("/AppA/") })
            #expect(!found.contains { $0.contains("/AppB/") })
        }
    }

    @Test("LeftoverFinder skips installed apps, Apple containers, and recent folders while finding 90d+ 50MB+ orphans")
    func leftoverFinderFiltering() throws {
        try withTempRoot { root in
            let supportRoot = Env.join(root, "Application Support")
            try FileManager.default.createDirectory(atPath: supportRoot, withIntermediateDirectories: true)

            let oldDate = Date().addingTimeInterval(-120 * 86_400)
            let bigPayload = Data(repeating: 0x5A, count: 52 * 1024 * 1024)

            let orphan = Env.join(supportRoot, "UninstalledStudioPro")
            try FileManager.default.createDirectory(atPath: orphan, withIntermediateDirectories: true)
            let orphanFile = Env.join(orphan, "data.bin")
            try bigPayload.write(to: URL(fileURLWithPath: orphanFile))
            try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: orphanFile)
            try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: orphan)

            let installedDir = Env.join(supportRoot, "Raycast")
            try FileManager.default.createDirectory(atPath: installedDir, withIntermediateDirectories: true)
            let instFile = Env.join(installedDir, "index.bin")
            try bigPayload.write(to: URL(fileURLWithPath: instFile))
            try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: instFile)
            try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: installedDir)

            let appleDir = Env.join(supportRoot, "com.apple.spotlight.index")
            try FileManager.default.createDirectory(atPath: appleDir, withIntermediateDirectories: true)
            let appleFile = Env.join(appleDir, "store.bin")
            try bigPayload.write(to: URL(fileURLWithPath: appleFile))
            try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: appleFile)
            try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: appleDir)

            let recentOrphan = Env.join(supportRoot, "RecentTrialTool")
            try FileManager.default.createDirectory(atPath: recentOrphan, withIntermediateDirectories: true)
            try bigPayload.write(to: URL(fileURLWithPath: Env.join(recentOrphan, "recent.bin")))

            let installedTokens: Set<String> = ["raycast", "comraycastmacos"]
            let candidates = LeftoverFinder.find(roots: [supportRoot], installed: installedTokens, now: Date())

            #expect(candidates.count == 1)
            #expect(candidates.first?.path == orphan)
        }
    }

    @Test("Cleaner frees cache contents and removes whole-folder leftovers once empty")
    func cleanerExecution() throws {
        try withTempRoot { root in
            let cacheDir = Env.join(root, "cache-app")
            try FileManager.default.createDirectory(atPath: cacheDir, withIntermediateDirectories: true)
            try Data(repeating: 1, count: 4096).write(to: URL(fileURLWithPath: Env.join(cacheDir, "a.cache")))

            let leftoverDir = Env.join(root, "orphan-app")
            try FileManager.default.createDirectory(atPath: leftoverDir, withIntermediateDirectories: true)
            try Data(repeating: 2, count: 2048).write(to: URL(fileURLWithPath: Env.join(leftoverDir, "b.dat")))

            var safeCat = Catalog.create("apps")
            safeCat.items = [CleanupItem(name: "TestApp", paths: [cacheDir], size: 4096, fileCount: 1)]

            var reviewCat = Catalog.create("leftovers")
            reviewCat.items = [CleanupItem(name: "orphan-app", paths: [leftoverDir], size: 2048, fileCount: 1, wholeFolder: true)]

            let res = Cleaner.run(
                jobs: [
                    CleanJob(category: safeCat, items: safeCat.items),
                    CleanJob(category: reviewCat, items: reviewCat.items)
                ],
                trashReviewItems: false
            )

            #expect(res.freed == 6144)
            #expect(res.files == 2)
            #expect(FileManager.default.fileExists(atPath: cacheDir))
            #expect(!FileManager.default.fileExists(atPath: leftoverDir))
        }
    }

    @Test("Cleaner.reviewIsDownloadsOnly distinguishes Downloads categories from Library leftovers")
    func reviewClassification() {
        let inst = CleanJob(category: Catalog.create("installers"), items: [])
        let dl = CleanJob(category: Catalog.create("downloads"), items: [])
        let left = CleanJob(category: Catalog.create("leftovers"), items: [])

        #expect(Cleaner.reviewIsDownloadsOnly([inst, dl]))
        #expect(!Cleaner.reviewIsDownloadsOnly([inst, left]))
    }
}
