import Foundation
import AppKit
import CoreGraphics
import IOKit.ps
import Darwin

public enum SystemAccess {
    public static let launchAgentLabel = "com.yichensunjoe.roomy"

    /// Checks whether Roomy currently has Full Disk Access (TCC) by probing TCC-protected directories.
    public static func hasFullDiskAccess() -> Bool {
        let probes = [
            Env.trash,
            Env.join(Env.library, "Safari"),
            Env.join(Env.library, "Messages"),
            Env.join(Env.library, "Mail"),
            "/Library/Application Support/com.apple.TCC"
        ]
        var checkedAtLeastOne = false
        for p in probes {
            var st = stat()
            if lstat(p, &st) == 0 {
                checkedAtLeastOne = true
                if let dp = opendir(p) {
                    closedir(dp)
                } else if errno == EPERM || errno == EACCES {
                    return false
                }
            }
        }
        return checkedAtLeastOne
    }

    public static func canReadDirectory(_ path: String) -> Bool {
        guard let dp = opendir(path) else { return false }
        closedir(dp)
        return true
    }

    public static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    public static func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    public static func openLoginItemsSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    public static func revealInFinder(_ path: String) {
        guard !path.isEmpty else { return }
        let url = URL(fileURLWithPath: path)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &isDir) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            let parent = url.deletingLastPathComponent()
            if FileManager.default.fileExists(atPath: parent.path) {
                NSWorkspace.shared.open(parent)
            }
        }
    }

    public static func openInFinder(_ path: String) {
        guard !path.isEmpty else { return }
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.open(url)
    }

    public static func openURL(_ raw: String) {
        guard let url = URL(string: raw) else { return }
        NSWorkspace.shared.open(url)
    }

    /// Detects which apps from `candidates` are currently running in the user's macOS session.
    public static func runningApps(_ candidates: [(match: String, displayName: String)]) -> [String] {
        let running = NSWorkspace.shared.runningApplications
        var names: [String] = []
        for (match, display) in candidates {
            let needle = match.lowercased()
            let hit = running.contains { app in
                if let bid = app.bundleIdentifier?.lowercased(), bid.contains(needle) { return true }
                if let exec = app.executableURL?.lastPathComponent.lowercased(), exec == needle { return true }
                if let loc = app.localizedName?.lowercased(), loc == needle { return true }
                return false
            }
            if hit && !names.contains(display) {
                names.append(display)
            }
        }
        return names
    }

    /// Seconds since last keyboard/mouse/trackpad event in the active macOS GUI session.
    public static func secondsSinceLastUserInput() -> TimeInterval {
        let anyEvent = CGEventType(rawValue: ~0)!
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyEvent)
    }

    /// Returns true when the Mac is running on AC wall power (or is a desktop Mac like Mac Studio / Mac mini / iMac).
    public static func isOnACPower() -> Bool {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let typeCF = IOPSGetProvidingPowerSourceType(blob)?.takeRetainedValue() else {
            return true
        }
        let type = typeCF as String
        return type == (kIOPMACPowerKey as String)
    }

    /// Background weekly scan eligibility: >= 5 minutes of user inactivity AND connected to AC power.
    public static func canRunIdleBackgroundScan() -> Bool {
        secondsSinceLastUserInput() >= 300.0 && isOnACPower()
    }

    // MARK: - User LaunchAgent ("Start at Login")

    public static var launchAgentPlistPath: String {
        Env.join(Env.library, "LaunchAgents/\(launchAgentLabel).plist")
    }

    public static func isLaunchAtLoginEnabled(plistPath: String = launchAgentPlistPath) -> Bool {
        FileManager.default.fileExists(atPath: plistPath)
    }

    public static func setLaunchAtLogin(
        enabled: Bool,
        executablePath: String? = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments.first,
        plistPath: String = launchAgentPlistPath
    ) throws {
        let fm = FileManager.default
        if !enabled {
            if fm.fileExists(atPath: plistPath) {
                try fm.removeItem(atPath: plistPath)
            }
            return
        }
        guard let exec = executablePath, !exec.isEmpty else {
            throw NSError(domain: "Roomy.LaunchAgent", code: 1, userInfo: [
                NSLocalizedDescriptionKey: Loc.t("无法定位 Roomy 可执行文件路径。", "Could not determine Roomy executable path.")
            ])
        }
        let dir = (plistPath as NSString).deletingLastPathComponent
        try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "Label": launchAgentLabel,
            "ProgramArguments": [exec, "--background"],
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Interactive"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: URL(fileURLWithPath: plistPath), options: .atomic)
    }
}
