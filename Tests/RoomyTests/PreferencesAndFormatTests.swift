import Testing
import Foundation
@testable import RoomyCore

@Suite("Preferences, Format, CrashLog & UpdateCheck")
struct PreferencesAndFormatTests {
    private func withTempRoot(_ body: (String) throws -> Void) throws {
        let base = SafeFs.canonicalizeSystemRootSymlink(NSTemporaryDirectory())
        let root = Env.join(base, "RoomyPrefTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: root) }
        try body(root)
    }

    @Test("Format.bytes applies Roomy's 1023.5 step-up rule")
    func formatBytesStepUp() {
        #expect(Format.bytes(0) == "0 B")
        #expect(Format.bytes(512) == "512 B")
        #expect(Format.bytes(1024) == "1 KB")
        #expect(Format.bytes(1536) == "1.5 KB")
        let almost1GB = Int64(1023.6 * 1024 * 1024)
        #expect(Format.bytes(almost1GB) == "1 GB")
        #expect(Format.bytes(12_884_901_888) == "12 GB")
    }

    @Test("PreferencesStore atomically persists normalized settings and sweeps stale temp files")
    func preferencesStoreLifecycle() throws {
        try withTempRoot { root in
            let settingsPath = Env.join(root, "settings.json")
            let staleTmp = "\(settingsPath).old.tmp"
            try "stale".write(toFile: staleTmp, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-7200)], ofItemAtPath: staleTmp)

            let store = PreferencesStore(path: settingsPath)
            let raw = Preferences(
                runInMenuBar: true,
                lowSpaceAlerts: true,
                weeklyChecks: true,
                lowSpaceGB: 9999,
                checkEveryMinutes: 45,
                trashReviewItems: false,
                checkForUpdates: false,
                language: .zhHans
            )
            try store.save(raw)

            let loaded = store.load()
            #expect(loaded.lowSpaceGB == 500)
            #expect(loaded.checkEveryMinutes == 30)
            #expect(loaded.trashReviewItems == false)
            #expect(loaded.language == .zhHans)
            #expect(!FileManager.default.fileExists(atPath: staleTmp))
        }
    }

    @Test("ReminderPolicy enforces 24-hour cooldown and snooze windows")
    func reminderPolicyCooldowns() {
        let now = Date()
        var p = Preferences(runInMenuBar: true, lowSpaceAlerts: true, weeklyChecks: true, lowSpaceGB: 20)
        #expect(ReminderPolicy.canNotify(p, now: now))
        #expect(ReminderPolicy.isLowSpace(p, freeBytes: 10 * (1 << 30)))
        #expect(!ReminderPolicy.isLowSpace(p, freeBytes: 25 * (1 << 30)))

        p.snoozedUntil = now.addingTimeInterval(3600)
        #expect(!ReminderPolicy.canNotify(p, now: now))

        p.snoozedUntil = nil
        p.lastNotification = now.addingTimeInterval(-3600)
        #expect(!ReminderPolicy.canNotify(p, now: now))

        p.lastNotification = now.addingTimeInterval(-90_000)
        #expect(ReminderPolicy.canNotify(p, now: now))
        #expect(ReminderPolicy.weeklyCheckDue(p, now: now))
    }

    @Test("LifetimeStats, UpdateCheck tag parser, and LaunchAgent plist toggle")
    func statsUpdateAndLaunchAgent() throws {
        try withTempRoot { root in
            let stats = LifetimeStats(path: Env.join(root, "stats.json"))
            #expect(stats.freed == 0)
            #expect(stats.add(1024) == 1024)
            #expect(stats.add(2048) == 3072)

            let v1 = UpdateCheck.parseTag("v0.2.0")
            let v2 = UpdateCheck.parseTag("0.2.1")
            #expect(v1 != nil && v2 != nil)
            #expect(UpdateCheck.isNewer(latest: v2!, than: v1!))
            #expect(!UpdateCheck.isNewer(latest: v1!, than: v2!))
            #expect(UpdateCheck.parseTag("not-a-tag") == nil)

            let plistPath = Env.join(root, "LaunchAgents/com.yichensunjoe.roomy.plist")
            #expect(!SystemAccess.isLaunchAtLoginEnabled(plistPath: plistPath))
            try SystemAccess.setLaunchAtLogin(enabled: true, executablePath: "/Applications/Roomy.app/Contents/MacOS/Roomy", plistPath: plistPath)
            #expect(SystemAccess.isLaunchAtLoginEnabled(plistPath: plistPath))
            try SystemAccess.setLaunchAtLogin(enabled: false, executablePath: "/Applications/Roomy.app/Contents/MacOS/Roomy", plistPath: plistPath)
            #expect(!SystemAccess.isLaunchAtLoginEnabled(plistPath: plistPath))
        }
    }

    @Test("CrashLog bounds log growth and cuts at clean entry headers")
    func crashLogTruncation() throws {
        try withTempRoot { root in
            let logPath = Env.join(root, "crash.log")
            CrashLog.filePath = logPath
            let chunk = String(repeating: "x", count: 40_000)
            for i in 0..<9 {
                CrashLog.write(error: "Error-\(i) \(chunk)", context: "unit-test")
            }
            let attrs = try FileManager.default.attributesOfItem(atPath: logPath)
            let size = (attrs[.size] as? Int64) ?? 0
            #expect(size < CrashLog.maxBytes + 60_000)
            let content = try String(contentsOfFile: logPath, encoding: .utf8)
            #expect(content.hasPrefix("===== "))
        }
    }
}
