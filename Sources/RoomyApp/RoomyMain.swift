import SwiftUI
import AppKit
import RoomyCore

@main
@MainActor
struct RoomyMain {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())

        func argValue(_ flag: String) -> String? {
            guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else { return nil }
            return args[idx + 1]
        }

        // 1. Headless icon export (`--export-icon <path.icns | path.png>`)
        if let iconOut = argValue("--export-icon") {
            do {
                try IconExporter.export(to: iconOut)
                exit(0)
            } catch {
                fputs("Failed to export icon: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }

        // 2. Headless read-only scan report (`--scan-report <file.txt>`)
        if let reportOut = argValue("--scan-report") {
            runHeadlessScanReport(to: reportOut)
            exit(0)
        }

        // 3. Headless demo screenshot generator (`--shots <dir>`)
        if let shotsDir = argValue("--shots") {
            do {
                try renderDemoScreenshots(to: shotsDir)
                exit(0)
            } catch {
                fputs("Failed to export screenshots: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }

        // 4. Interactive macOS App Launch
        let isDemo = args.contains("--demo")
        let startInBackground = args.contains("--background")
        let autoScan = args.contains("--scan")

        let store = PreferencesStore()
        let savedPrefs = isDemo ? Preferences() : store.load()
        if startInBackground && !savedPrefs.runInMenuBar {
            exit(0)
        }

        let app = NSApplication.shared
        app.setActivationPolicy(startInBackground ? .accessory : .regular)
        app.appearance = NSAppearance(named: .darkAqua)

        let delegate = RoomyAppDelegate(
            demo: isDemo,
            startHiddenInMenuBar: startInBackground,
            autoScan: autoScan
        )
        app.delegate = delegate
        app.run()
    }

    private static func runHeadlessScanReport(to outputPath: String) {
        let fda = SystemAccess.hasFullDiskAccess()
        let ctx = ScanContext(hasFullDiskAccess: fda)
        let iso = ISO8601DateFormatter().string(from: Date())
        var lines: [String] = [
            "Roomy macOS read-only scan report · FullDiskAccess=\(fda) · \(iso)"
        ]
        if let sys = Env.mountedVolumes().first(where: \.isSystem) {
            lines.append("Volume: \(sys.name) · Total \(Format.bytes(sys.totalBytes)) · Free \(Format.bytes(sys.freeBytes))")
        }
        lines.append(String(repeating: "-", count: 72))

        var totalSafe: Int64 = 0
        var totalReview: Int64 = 0

        for step in Scanner.steps {
            let t0 = ContinuousClock.now
            let cat = step.run(ctx)
            let dt = t0.duration(to: .now)
            let ms = dt.components.seconds * 1000 + dt.components.attoseconds / 1_000_000_000_000_000
            let summary: String
            if let cat = cat {
                if cat.blockedByPermission {
                    summary = "needs FDA"
                } else {
                    summary = Format.bytes(cat.size)
                    if cat.safety == .safe { totalSafe += cat.size } else { totalReview += cat.size }
                }
            } else {
                summary = "-"
            }
            let titleCol = step.title.padding(toLength: 24, withPad: " ", startingAt: 0)
            let sizeCol = String(repeating: " ", count: max(0, 12 - summary.count)) + summary
            lines.append("\(titleCol) \(sizeCol)  (\(ms) ms)")

            if let cat = cat {
                for item in cat.items.prefix(8) {
                    let iName = item.name.padding(toLength: 38, withPad: " ", startingAt: 0)
                    let iSize = String(repeating: " ", count: max(0, 10 - Format.bytes(item.size).count)) + Format.bytes(item.size)
                    lines.append("    \(iName) \(iSize)  \(item.detail ?? "")")
                }
            }
        }
        lines.append(String(repeating: "-", count: 72))
        lines.append("Safe total: \(Format.bytes(totalSafe)) · Your call total: \(Format.bytes(totalReview))")

        let text = lines.joined(separator: "\n") + "\n"
        do {
            let url = URL(fileURLWithPath: outputPath)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            fputs("Could not write scan report: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    private static func renderDemoScreenshots(to directoryPath: String) throws {
        let fm = FileManager.default
        let dirURL = URL(fileURLWithPath: directoryPath)
        try fm.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance = NSAppearance(named: .darkAqua)

        func save<V: View>(_ view: V, width: CGFloat = 1160, height: CGFloat = 780, name: String) throws {
            let framed = view
                .frame(width: width, height: height)
                .environment(\.colorScheme, .dark)
                .preferredColorScheme(.dark)

            let rect = NSRect(x: 0, y: 0, width: width, height: height)
            let hosting = NSHostingView(rootView: framed)
            hosting.frame = rect
            hosting.appearance = NSAppearance(named: .darkAqua)

            let offscreen = NSWindow(
                contentRect: rect,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            offscreen.appearance = NSAppearance(named: .darkAqua)
            offscreen.backgroundColor = NSColor(red: 0x11 / 255.0, green: 0x11 / 255.0, blue: 0x13 / 255.0, alpha: 1.0)
            offscreen.isReleasedWhenClosed = false
            offscreen.contentView = hosting

            hosting.needsLayout = true
            hosting.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
            hosting.layoutSubtreeIfNeeded()

            var pngData: Data?
            if let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(width * 2),
                pixelsHigh: Int(height * 2),
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ) {
                rep.size = NSSize(width: width, height: height)
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
                pngData = rep.representation(using: .png, properties: [:])
            }

            offscreen.close()

            if pngData == nil {
                let renderer = ImageRenderer(content: framed)
                renderer.scale = 2.0
                if let nsImage = renderer.nsImage,
                   let tiff = nsImage.tiffRepresentation,
                   let rep = NSBitmapImageRep(data: tiff) {
                    pngData = rep.representation(using: .png, properties: [:])
                }
            }

            guard let png = pngData else {
                throw NSError(domain: "Roomy.Shots", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to render \(name)"])
            }
            try png.write(to: dirURL.appendingPathComponent(name))
        }

        let vmHome = MainViewModel(demo: true)
        try save(MainWindowView(vm: vmHome), name: "01-home.png")

        let vmScan = MainViewModel(demo: true)
        vmScan.populateDemoStateForScreenshot(screen: .scanning)
        try save(MainWindowView(vm: vmScan), name: "02-scanning.png")

        let vmRes = MainViewModel(demo: true)
        vmRes.populateDemoStateForScreenshot(screen: .results, tab: .cleanup)
        try save(MainWindowView(vm: vmRes), name: "03-results.png")

        let vmSpace = MainViewModel(demo: true)
        vmSpace.populateDemoStateForScreenshot(screen: .results, tab: .spaceMap)
        try save(MainWindowView(vm: vmSpace), name: "04-space-map.png")

        let vmDone = MainViewModel(demo: true)
        vmDone.populateDemoStateForScreenshot(screen: .done)
        try save(MainWindowView(vm: vmDone), name: "05-done.png")
        try save(ShareCardView(data: vmDone.makeShareCardData()), width: 1200, height: 630, name: "06-share-card.png")
    }
}

@MainActor
final class RoomyAppDelegate: NSObject, NSApplicationDelegate {
    private let demo: Bool
    private let startHiddenInMenuBar: Bool
    private let autoScan: Bool
    private var vm: MainViewModel!
    private var window: NSWindow!
    private var menuBarController: MenuBarController!

    init(demo: Bool, startHiddenInMenuBar: Bool, autoScan: Bool) {
        self.demo = demo
        self.startHiddenInMenuBar = startHiddenInMenuBar
        self.autoScan = autoScan
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        vm = MainViewModel(demo: demo)

        let rootView = MainWindowView(vm: vm)
        let hosting = NSHostingController(rootView: rootView)

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1160, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Roomy"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = NSColor(red: 0x11/255.0, green: 0x11/255.0, blue: 0x13/255.0, alpha: 1.0)
        window.minSize = NSSize(width: 940, height: 660)
        window.contentViewController = hosting
        window.center()

        menuBarController = MenuBarController(vm: vm, window: window)
        installMainMenu()

        if !startHiddenInMenuBar {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            Task { await vm.checkUpdatesOnLaunch() }
        }

        if autoScan {
            Task { await vm.startScan() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            menuBarController.openMainWindow()
        }
        return true
    }

    private func installMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu

        let settingsItem = NSMenuItem(title: S.menuSettings, action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: Loc.t("隐藏 Roomy", "Hide Roomy"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        let quitItem = NSMenuItem(title: S.menuQuit, action: #selector(quitFromMenu), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)

        // Edit menu (so Cmd+C / Cmd+V / Cmd+A work in Settings text fields)
        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: Loc.t("编辑", "Edit"))
        editMenuItem.submenu = editMenu
        editMenu.addItem(withTitle: Loc.t("复制", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: Loc.t("粘贴", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: Loc.t("全选", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        // Window menu
        let winMenuItem = NSMenuItem()
        mainMenu.addItem(winMenuItem)
        let winMenu = NSMenu(title: Loc.t("窗口", "Window"))
        winMenuItem.submenu = winMenu
        winMenu.addItem(withTitle: Loc.t("最小化", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winMenu.addItem(withTitle: Loc.t("关闭窗口", "Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        NSApp.mainMenu = mainMenu
    }

    @objc private func openSettingsFromMenu() {
        menuBarController.openMainWindow()
        vm.showSettings = true
    }

    @objc private func quitFromMenu() {
        menuBarController.quitRoomy()
    }
}
