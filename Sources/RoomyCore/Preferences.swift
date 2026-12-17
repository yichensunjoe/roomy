import Foundation

public struct Preferences: Codable, Equatable, Sendable {
    public var runInMenuBar: Bool
    public var lowSpaceAlerts: Bool
    public var weeklyChecks: Bool
    public var lowSpaceGB: Int
    public var checkEveryMinutes: Int
    /// Move "Your call" items (old installers, big downloads, leftovers) to macOS Trash instead of permanent delete.
    public var trashReviewItems: Bool
    /// Query GitHub Releases once on launch for newer version tag.
    public var checkForUpdates: Bool
    public var language: AppLanguage
    public var snoozedUntil: Date?
    public var lastNotification: Date?
    public var lastWeeklyCheck: Date?

    public init(
        runInMenuBar: Bool = false,
        lowSpaceAlerts: Bool = false,
        weeklyChecks: Bool = false,
        lowSpaceGB: Int = 15,
        checkEveryMinutes: Int = 30,
        trashReviewItems: Bool = true,
        checkForUpdates: Bool = true,
        language: AppLanguage = .system,
        snoozedUntil: Date? = nil,
        lastNotification: Date? = nil,
        lastWeeklyCheck: Date? = nil
    ) {
        self.runInMenuBar = runInMenuBar
        self.lowSpaceAlerts = lowSpaceAlerts
        self.weeklyChecks = weeklyChecks
        self.lowSpaceGB = lowSpaceGB
        self.checkEveryMinutes = checkEveryMinutes
        self.trashReviewItems = trashReviewItems
        self.checkForUpdates = checkForUpdates
        self.language = language
        self.snoozedUntil = snoozedUntil
        self.lastNotification = lastNotification
        self.lastWeeklyCheck = lastWeeklyCheck
    }

    public func normalized() -> Preferences {
        var copy = self
        copy.lowSpaceGB = min(500, max(1, lowSpaceGB))
        copy.checkEveryMinutes = (checkEveryMinutes == 60) ? 60 : 30
        return copy
    }
}

public final class PreferencesStore {
    public static var defaultPath: String { Env.join(Env.roomySupport, "settings.json") }
    public let path: String
    public private(set) var loadError: String?

    public init(path: String = PreferencesStore.defaultPath) {
        self.path = path
    }

    public func load() -> Preferences {
        guard FileManager.default.fileExists(atPath: path) else {
            return Preferences().normalized()
        }
        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let prefs = try decoder.decode(Preferences.self, from: data).normalized()
            loadError = nil
            return prefs
        } catch {
            loadError = Loc.t("无法读取已保存的设置文件，已回退默认配置。", "Could not read saved settings; using defaults.")
            return Preferences().normalized()
        }
    }

    public func save(_ preferences: Preferences) throws {
        let fm = FileManager.default
        let dir = (path as NSString).deletingLastPathComponent
        try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(preferences.normalized())

        let tmp = "\(path).\(UUID().uuidString).tmp"
        defer {
            if fm.fileExists(atPath: tmp) { try? fm.removeItem(atPath: tmp) }
        }
        try data.write(to: URL(fileURLWithPath: tmp))
        if fm.fileExists(atPath: path) {
            _ = try fm.replaceItemAt(URL(fileURLWithPath: path), withItemAt: URL(fileURLWithPath: tmp))
        } else {
            try fm.moveItem(atPath: tmp, toPath: path)
        }
        sweepAbandonedTempFiles(in: dir, currentTmp: tmp)
        loadError = nil
    }

    private func sweepAbandonedTempFiles(in dir: String, currentTmp: String) {
        let base = (path as NSString).lastPathComponent + "."
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return }
        let cutoff = Date().addingTimeInterval(-3600)
        for entry in entries where entry.hasPrefix(base) && entry.hasSuffix(".tmp") {
            let full = Env.join(dir, entry)
            if full == currentTmp { continue }
            if let attrs = try? FileManager.default.attributesOfItem(atPath: full),
               let mod = attrs[.modificationDate] as? Date,
               mod < cutoff {
                try? FileManager.default.removeItem(atPath: full)
            }
        }
    }
}

public enum ReminderPolicy {
    public static func canNotify(_ p: Preferences, now: Date) -> Bool {
        guard p.runInMenuBar else { return false }
        if let snoozed = p.snoozedUntil, now < snoozed { return false }
        if let last = p.lastNotification, now.timeIntervalSince(last) < 86_400 { return false }
        return true
    }

    public static func isLowSpace(_ p: Preferences, freeBytes: Int64) -> Bool {
        p.lowSpaceAlerts && freeBytes >= 0 && freeBytes < Int64(p.lowSpaceGB) * (1 << 30)
    }

    public static func weeklyCheckDue(_ p: Preferences, now: Date) -> Bool {
        guard p.weeklyChecks && canNotify(p, now: now) else { return false }
        if let last = p.lastWeeklyCheck, now.timeIntervalSince(last) < 7 * 86_400 { return false }
        return true
    }
}
