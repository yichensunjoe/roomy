import AppKit
import UserNotifications
import RoomyCore

@MainActor
public final class MenuBarController: NSObject, NSWindowDelegate {
    private let vm: MainViewModel
    private weak var mainWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var monitorTimer: Timer?
    private var nextSpaceCheck = Date().addingTimeInterval(120)
    private var weeklyRetryAfter = Date.distantPast
    private var checking = false
    private var allowTerminate = false

    public init(vm: MainViewModel, window: NSWindow) {
        self.vm = vm
        self.mainWindow = window
        super.init()
        window.delegate = self
        vm.onPreferencesApplied = { [weak self] prefs in
            self?.apply(preferences: prefs)
        }
        apply(preferences: vm.preferences)
    }

    public func apply(preferences: Preferences) {
        if preferences.runInMenuBar {
            ensureStatusItem()
            startMonitorIfNeeded()
            if !vm.isDemo && (preferences.lowSpaceAlerts || preferences.weeklyChecks) {
                requestNotificationPermissionIfBundled()
            }
        } else {
            removeStatusItem()
            stopMonitor()
        }
    }

    // MARK: - NSStatusItem

    private func ensureStatusItem() {
        if statusItem != nil {
            rebuildMenu()
            return
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let img = NSImage(systemSymbolName: "internaldrive", accessibilityDescription: "Roomy")
            img?.isTemplate = true
            button.image = img
            button.toolTip = "Roomy"
        }
        statusItem = item
        rebuildMenu()
    }

    private func rebuildMenu() {
        guard let statusItem = statusItem else { return }
        let menu = NSMenu()

        let openItem = NSMenuItem(title: S.menuOpen, action: #selector(openMainWindow), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let scanItem = NSMenuItem(title: S.menuScanNow, action: #selector(scanNow), keyEquivalent: "")
        scanItem.target = self
        menu.addItem(scanItem)

        menu.addItem(.separator())

        let isSnoozed = (vm.preferences.snoozedUntil ?? .distantPast) > Date()
        if isSnoozed {
            let resumeItem = NSMenuItem(title: S.menuResumeReminders, action: #selector(resumeReminders), keyEquivalent: "")
            resumeItem.target = self
            menu.addItem(resumeItem)
        } else {
            let pauseItem = NSMenuItem(title: S.menuPauseReminders, action: #selector(pauseReminders), keyEquivalent: "")
            pauseItem.target = self
            pauseItem.isEnabled = vm.preferences.lowSpaceAlerts || vm.preferences.weeklyChecks
            menu.addItem(pauseItem)
        }

        let settingsItem = NSMenuItem(title: S.menuSettings, action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: S.menuQuit, action: #selector(quitRoomy), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func removeStatusItem() {
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    @objc public func openMainWindow() {
        NSApp.setActivationPolicy(.regular)
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func scanNow() {
        openMainWindow()
        if vm.state != .scanning && vm.state != .cleaning && !vm.confirmVisible {
            Task { await vm.startScan() }
        }
    }

    @objc private func pauseReminders() {
        var updated = vm.preferences
        updated.snoozedUntil = Date().addingTimeInterval(86_400)
        try? vm.applyPreferences(updated)
        rebuildMenu()
    }

    @objc private func resumeReminders() {
        var updated = vm.preferences
        updated.snoozedUntil = nil
        try? vm.applyPreferences(updated)
        rebuildMenu()
    }

    @objc private func openSettings() {
        openMainWindow()
        vm.showSettings = true
    }

    @objc public func quitRoomy() {
        if vm.state == .cleaning {
            openMainWindow()
            vm.showToast(Loc.t("正在执行清理，请等待当前清理完成后再退出。", "Please wait for cleanup to finish before quitting."))
            return
        }
        allowTerminate = true
        stopMonitor()
        removeStatusItem()
        NSApp.terminate(nil)
    }

    // MARK: - Window Close Handling

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        if allowTerminate { return true }
        if vm.state == .cleaning {
            vm.showToast(Loc.t("正在执行清理，请等待完成后再关闭窗口。", "Please wait for cleanup to finish before closing."))
            return false
        }
        if vm.preferences.runInMenuBar {
            sender.orderOut(nil)
            // Hide Dock icon while parked purely in the menu bar for a clean macOS menu-bar utility feel
            NSApp.setActivationPolicy(.accessory)
            return false
        }
        allowTerminate = true
        NSApp.terminate(nil)
        return true
    }

    // MARK: - Background Idle & Low-Space Monitor

    private func startMonitorIfNeeded() {
        guard !vm.isDemo, monitorTimer == nil else { return }
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.tickMonitor()
            }
        }
    }

    private func stopMonitor() {
        monitorTimer?.invalidate()
        monitorTimer = nil
    }

    private func foregroundBusy() -> Bool {
        vm.state == .scanning || vm.state == .cleaning || vm.spaceMap.isScanning
    }

    private func tickMonitor() async {
        guard !checking, !foregroundBusy() else { return }
        let now = Date()
        let p = vm.preferences
        guard ReminderPolicy.canNotify(p, now: now) else { return }

        checking = true
        defer { checking = false }

        // 1. Low-space check
        if p.lowSpaceAlerts && now >= nextSpaceCheck {
            nextSpaceCheck = now.addingTimeInterval(TimeInterval(p.checkEveryMinutes * 60))
            if let sys = Env.mountedVolumes().first(where: \.isSystem),
               ReminderPolicy.isLowSpace(p, freeBytes: sys.freeBytes) {
                deliverReminder(
                    title: S.lowSpaceAlertTitle(sys.name),
                    body: S.lowSpaceAlertBody(Format.bytes(sys.freeBytes)),
                    identifier: "roomy.lowspace"
                )
                return
            }
        }

        // 2. Weekly idle cache check (requires 5 min HID idle + AC wall power)
        guard now >= weeklyRetryAfter,
              ReminderPolicy.weeklyCheckDue(vm.preferences, now: now),
              SystemAccess.canRunIdleBackgroundScan() else {
            return
        }

        var cancelled = false
        let bytes = await Task.detached(priority: .utility) { () -> Int64 in
            let ctx = ScanContext(hasFullDiskAccess: SystemAccess.hasFullDiskAccess()) {
                if !SystemAccess.canRunIdleBackgroundScan() {
                    cancelled = true
                    return true
                }
                return false
            }
            let targetIds: Set<String> = ["temp", "browser", "apps", "devtools", "logs"]
            var sum: Int64 = 0
            for step in Scanner.steps where targetIds.contains(step.id) {
                if ctx.shouldCancel() { break }
                sum += step.run(ctx)?.size ?? 0
            }
            return sum
        }.value

        if cancelled || foregroundBusy() {
            weeklyRetryAfter = Date().addingTimeInterval(1800)
            return
        }

        var updated = vm.preferences
        updated.lastWeeklyCheck = Date()
        try? vm.applyPreferences(updated)

        if bytes >= (1 << 30) && ReminderPolicy.canNotify(vm.preferences, now: Date()) {
            deliverReminder(
                title: S.weeklyAlertTitle(Format.bytes(bytes)),
                body: S.weeklyAlertBody,
                identifier: "roomy.weekly"
            )
        }
    }

    // MARK: - Notifications (safe for both .app bundle and unbundled CLI)

    private var isBundledApp: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundlePath.lowercased().hasSuffix(".app")
    }

    private func requestNotificationPermissionIfBundled() {
        guard isBundledApp else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func deliverReminder(title: String, body: String, identifier: String) {
        var updated = vm.preferences
        updated.lastNotification = Date()
        try? vm.applyPreferences(updated)
        rebuildMenu()

        guard isBundledApp else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
