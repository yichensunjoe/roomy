import Foundation

public enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case en = "en"

    public var displayName: String {
        switch self {
        case .system: return Loc.isChineseSystem ? "跟随系统（简体中文）" : "System Default"
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }
}

public enum Loc {
    private static let lock = NSLock()
    private static var _override: AppLanguage = .system

    public static var overrideLanguage: AppLanguage {
        get { lock.lock(); defer { lock.unlock() }; return _override }
        set { lock.lock(); _override = newValue; lock.unlock() }
    }

    public static var isChineseSystem: Bool {
        let langs = Locale.preferredLanguages
        guard let first = langs.first?.lowercased() else { return false }
        return first.hasPrefix("zh")
    }

    public static var isChinese: Bool {
        switch overrideLanguage {
        case .zhHans: return true
        case .en: return false
        case .system: return isChineseSystem
        }
    }

    public static func t(_ zh: String, _ en: String) -> String {
        isChinese ? zh : en
    }

    public static func files(_ count: Int) -> String {
        if isChinese { return "个文件" }
        return count == 1 ? "file" : "files"
    }

    public static func items(_ count: Int) -> String {
        if isChinese { return "项" }
        return count == 1 ? "item" : "items"
    }
}

public enum S {
    public static var appName: String { "Roomy" }
    public static var settingsTitle: String { Loc.t("Roomy 设置", "Roomy Settings") }
    public static var badgeSafe: String { Loc.t("安全", "SAFE") }
    public static var badgeYourCall: String { Loc.t("自行决定", "YOUR CALL") }
    public static var badgePermission: String { Loc.t("需磁盘权限", "NEEDS ACCESS") }
    public static var nothing: String { Loc.t("无", "Nothing") }

    public static var heroTitle: String { Loc.t("来给 Mac 腾点空间吧。", "Your Mac disk is full. Let's fix that.") }
    public static var heroSubtitle: String {
        Loc.t(
            "Roomy 帮你找出悄悄占满磁盘的内容，并用大白话讲清楚每一项是什么、能不能放心删。",
            "See what's eating your Mac's storage in plain language, and clean the safe stuff in one click."
        )
    }
    public static var scanMyMac: String { Loc.t("扫描我的 Mac", "Scan my Mac") }
    public static var scanHint: String { Loc.t("只读扫描，只需几秒。未经你点击确认，绝不删除任何文件。", "Read-only scan in seconds. Nothing is deleted until you click Clean up.") }
    public static var scanning: String { Loc.t("正在检查你的 Mac…", "Checking your Mac…") }
    public static var foundPrefix: String { Loc.t("已发现 ", "Found ") }
    public static var foundSuffix: String { Loc.t(" 可安全清理", " safe to clean") }

    public static var weFound: String { Loc.t("共发现", "We found") }
    public static var safeToClean: String { Loc.t("可安全清理", "safe to clean") }
    public static var everythingFound: String { Loc.t("能找到的都在这里了。", "That's everything we found.") }
    public static var tabCleanup: String { Loc.t("清理", "Cleanup") }
    public static var tabSpaceMap: String { Loc.t("空间地图", "Space map") }

    public static var fdaBannerTitle: String { Loc.t("废纸篓与 Safari 缓存受 macOS 隐私保护。", "Trash and Safari cache are protected by macOS privacy.") }
    public static var fdaBannerHint: String {
        Loc.t(
            "不授权也能正常清理绝大多数缓存；如需一并扫描废纸篓与 Safari 缓存，可在系统设置中开启「完全磁盘访问权限」。",
            "Roomy works fine without it. Grant Full Disk Access in System Settings if you also want to scan Trash and Safari caches."
        )
    }
    public static var grantFullDiskAccess: String { Loc.t("打开完全磁盘访问权限", "Open Full Disk Access") }

    public static var cleanAlreadyTitle: String { Loc.t("你的 Mac 已经很干净了", "Your Mac is looking clean") }
    public static var cleanAlreadyHint: String { Loc.t("可以切换到「空间地图」，按文件夹查看空间具体花在哪里。", "Switch to Space map to explore which folders and files use the most space.") }

    public static var selectedToClean: String { Loc.t("已勾选待清理", "Selected to clean") }
    public static var pickSomething: String { Loc.t("请选择要清理的项目", "Pick something to clean") }
    public static var scanAgain: String { Loc.t("重新扫描", "Scan again") }
    public static var cleaningUp: String { Loc.t("正在清理…", "Cleaning up…") }
    public static var inUseSkipped: String { Loc.t("正在被应用占用的文件会自动跳过，绝不强行删除。", "Files currently in use are skipped, never forced.") }
    public static var gettingStarted: String { Loc.t("准备开始…", "Getting started…") }
    public static var allDone: String { Loc.t("全部完成", "All done") }

    public static var youJustFreed: String { Loc.t("你刚刚腾出了", "You just freed") }
    public static var before: String { Loc.t("清理前", "Before") }
    public static var after: String { Loc.t("清理后", "After") }
    public static var shareResult: String { Loc.t("生成成果卡片", "Share result") }
    public static var done: String { Loc.t("完成", "Done") }
    public static var cancel: String { Loc.t("取消", "Cancel") }

    public static var showInFinder: String { Loc.t("在访达中显示", "Show in Finder") }
    public static var openInFinder: String { Loc.t("在访达中打开", "Open in Finder") }
    public static var copyPath: String { Loc.t("复制路径", "Copy path") }
    public static var pathCopied: String { Loc.t("已复制路径", "Path copied to clipboard") }
    public static var showDetails: String { Loc.t("展开明细", "Show details") }
    public static var showFewerItems: String { Loc.t("收起列表", "Show fewer") }
    public static var uninstallInSteam: String { Loc.t("在 Steam 中卸载", "Uninstall in Steam") }
    public static var cleanUnavailableSims: String { Loc.t("清理不可用的旧模拟器", "Remove unavailable simulators") }

    // Space Map
    public static var spaceMapTitle: String { Loc.t("看清磁盘空间都花在了哪", "See where your disk space went") }
    public static var spaceMapHint: String { Loc.t("选择上方磁盘并点击「扫描」，即可逐层下钻查看目录与超大文件。", "Pick a volume above and click Scan to drill down folder by folder.") }
    public static var mappingDrive: String { Loc.t("正在扫描目录体积…", "Mapping disk usage…") }
    public static var biggestFiles: String { Loc.t("最大的文件", "Biggest files") }
    public static var biggestFilesHint: String { Loc.t("磁盘上体积最大的单个文件（点击可在访达中定位）。", "The largest individual files found on this volume.") }
    public static var rescan: String { Loc.t("重新扫描", "Rescan") }
    public static var scan: String { Loc.t("扫描", "Scan") }
    public static var starting: String { Loc.t("正在启动…", "Starting…") }
    public static var exportReport: String { Loc.t("导出报告", "Export report") }
    public static var exportReportHint: String { Loc.t("将大目录与超大文件清单导出为纯文本报告", "Save largest folders and files with full paths to a text file") }
    public static var reportSaved: String { Loc.t("空间报告已保存", "Space report saved") }
    public static var reportTitle: String { Loc.t("Roomy 空间占用报告", "Roomy Space Report") }
    public static var reportFolders: String { Loc.t("占用最大的文件夹", "Largest Folders") }
    public static var reportFiles: String { Loc.t("占用最大的单个文件", "Largest Files") }
    public static var systemFilesRoot: String { Loc.t("根目录直属文件", "Files at volume root") }
    public static var lockedSystemFiles: String { Loc.t("受系统保护或未授权读取的空间（系统固件 / 快照 / 其它用户）", "macOS system & protected space (OS volume, APFS snapshots, unreadable folders)") }
    public static var upFolder: String { Loc.t("返回上一级", "Up one level") }

    // Drives
    public static var localDisk: String { Loc.t("Macintosh HD", "Macintosh HD") }
    public static var almostFull: String { Loc.t("空间告急", "Almost full") }
    public static var gettingFull: String { Loc.t("空间偏紧", "Getting full") }
    public static var lookingGood: String { Loc.t("空间充裕", "Looking good") }

    // Confirmations
    public static var deleteForGoodTitle: String { Loc.t("确定要永久删除这些项目吗？", "Delete these items permanently?") }
    public static var deleteWarning: String {
        Loc.t(
            "这些文件将直接永久删除，不会放进废纸篓。请确认其中没有你还需要保留的安装包、归档或应用数据。",
            "These items will be permanently deleted without going to Trash. Make sure you no longer need them."
        )
    }
    public static var deletePermanently: String { Loc.t("永久删除", "Delete permanently") }
    public static var moveToTrashTitle: String { Loc.t("将这些文件移入废纸篓？", "Move these items to Trash?") }
    public static var moveToTrashWarning: String {
        Loc.t(
            "移入废纸篓后如有需要可随时在访达中「放回原处」；清空废纸篓后空间才会彻底释放。",
            "You can restore them from Trash in Finder if you change your mind. Disk space comes back once Trash is emptied."
        )
    }
    public static var moveToTrash: String { Loc.t("移入废纸篓", "Move to Trash") }

    // Categories
    public static var catTrash: String { Loc.t("废纸篓", "Trash") }
    public static var catTrashDesc: String { Loc.t("你已经删进废纸篓的文件。清空前它们依然占着实打实的硬盘空间。", "Files you already deleted. They still take up disk space until Trash is emptied.") }

    public static var catTemp: String { Loc.t("系统与应用临时文件", "Temporary files") }
    public static var catTempDesc: String { Loc.t("应用解压、导出或更新时留下的临时工作文件。仅清理超过 24 小时未动过的旧文件。", "Scratch files left behind in macOS temp folders. Only files untouched for over 24 hours are cleaned.") }

    public static var catBrowser: String { Loc.t("浏览器网页缓存", "Browser caches") }
    public static var catBrowserDesc: String { Loc.t("Safari、Chrome、Arc、Edge、Brave、Firefox 存下的图片和脚本副本。清理后不会退出账号，书签和密码完好无损。", "Cached images and scripts from Safari, Chrome, Arc, Edge, Brave and Firefox. Logins, bookmarks and passwords stay untouched.") }

    public static var catApps: String { Loc.t("桌面应用缓存", "App caches") }
    public static var catAppsDesc: String { Loc.t("微信、飞书、Discord、Slack、VS Code、Cursor、Spotify、Figma 等应用的运行缓存。不碰聊天记录与个人配置。", "Caches from WeChat, Feishu/Lark, Discord, Slack, VS Code, Cursor, Spotify, Figma and more. Chat history and settings are never touched.") }

    public static var catDevTools: String { Loc.t("开发包管理器缓存", "Developer package caches") }
    public static var catDevToolsDesc: String { Loc.t("Homebrew、npm、pnpm、Yarn、Bun、pip、uv、Conda、CocoaPods、Cargo、SwiftPM 下载后留存的安装包缓存。需要时会自动重下。", "Downloaded package archives from Homebrew, npm, pnpm, Yarn, Bun, pip, uv, Conda, CocoaPods, Cargo and SwiftPM.") }

    public static var catXcode: String { Loc.t("Xcode 编译缓存与预览", "Xcode build & preview caches") }
    public static var catXcodeDesc: String { Loc.t("Xcode 的 DerivedData 编译中间产物、索引与 SwiftUI 预览缓存。下次编译项目时会自动重新生成。", "Xcode DerivedData build intermediates, indexes and SwiftUI Preview caches. Rebuilt automatically on your next build.") }

    public static var catLogs: String { Loc.t("崩溃报告与过期日志", "Crash reports & old logs") }
    public static var catLogsDesc: String { Loc.t("应用闪退留下的诊断报告（DiagnosticReports）以及超过 7 天的旧运行日志，日常使用不需要保留。", "macOS DiagnosticReports crash logs and app logs older than 7 days.") }

    public static var catShaders: String { Loc.t("Metal 与游戏着色器缓存", "Graphics & game shader caches") }
    public static var catShadersDesc: String { Loc.t("Steam 游戏、Unity、Blender 等预编译的图形着色器。可安全清理，但下次打开游戏首次加载可能稍慢几秒。", "Pre-compiled shader caches for Steam games, Unity and Blender. Safe to clean; games rebuild them on next launch.") }

    public static var catXcodeReview: String { Loc.t("旧版真机调试包与打包归档", "Old iOS DeviceSupport & Xcode Archives") }
    public static var catXcodeReviewDesc: String { Loc.t("连接旧系统 iPhone 时下载的调试符号（每个版本数 GB）与超过 30 天的旧 .xcarchive 归档。不再调试旧系统或无需符号化旧包时可清理。", "iOS/watchOS DeviceSupport debug symbols and Xcode Archives older than 30 days. Clean if you no longer debug those OS versions.") }

    public static var catInstallers: String { Loc.t("旧安装包镜像（DMG / PKG）", "Old disk images & installers") }
    public static var catInstallersDesc: String { Loc.t("「下载」文件夹里超过 7 天的 .dmg、.pkg 安装包。软件拖进「应用程序」后，原安装包通常不再需要。", "Loose .dmg, .pkg and .mpkg installers in Downloads older than 7 days.") }

    public static var catDownloads: String { Loc.t("久未动过的大体积下载", "Large untouched downloads") }
    public static var catDownloadsDesc: String { Loc.t("「下载」文件夹中体积超过 250 MB 且超过 30 天未访问的大文件（视频、压缩包、镜像等）。请逐项确认。", "Files in Downloads over 250 MB untouched for 30+ days: archives, videos, ISOs and model weights.") }

    public static var catGames: String { Loc.t("久未游玩的 Steam 游戏", "Unplayed Steam games") }
    public static var catGamesDesc: String { Loc.t("体积超过 1 GB 且超过 2 个月没打开过的 Steam 游戏。点击「在 Steam 中卸载」可交由 Steam 安全移除。", "Steam games over 1 GB that you haven't launched in 2+ months. Uninstalled cleanly through Steam.") }

    public static var catLeftovers: String { Loc.t("已卸载应用的疑似残留", "Leftover folders from removed apps") }
    public static var catLeftoversDesc: String { Loc.t("Application Support 与 Containers 中匹配不到任何已安装应用、超过 50 MB 且 90 天以上未改动的文件夹。勾选前请看一眼有没有旧存档。", "Folders in Library (50 MB+, untouched 90+ days) matching no installed Mac app. Review each before removing.") }

    // Settings
    public static var settingsHint: String { Loc.t("设置清理方式、语言与菜单栏提醒。所有配置均只保存在本机，绝不上传。", "Choose how Roomy cleans and monitors free space. Everything stays locally on this Mac.") }
    public static var languageLabel: String { Loc.t("界面语言", "Display language") }
    public static var trashReviewItems: String { Loc.t("将「自行决定」类文件移入废纸篓（而非直接永久删除）", "Move \"Your call\" items to Trash instead of deleting permanently") }
    public static var trashReviewHint: String { Loc.t("开启后，旧安装包、大体积下载和应用残留会移入废纸篓，方便后悔时找回；缓存类始终直接清理。", "Old installers, big downloads and app leftovers go to Trash so you can restore them. Rebuilt caches are still deleted directly.") }
    public static var checkForUpdates: String { Loc.t("启动时检查 GitHub 新版本", "Notify me when a new version is out") }
    public static var checkForUpdatesHint: String { Loc.t("每次启动只向 GitHub 查询一次最新 Release 版本号，不自动下载，也不发送任何本机信息。", "Makes one request to GitHub Releases on launch to check the latest tag. Sends no Mac data and downloads nothing.") }
    public static var keepInMenuBar: String { Loc.t("将 Roomy 保留在顶部菜单栏", "Keep Roomy in the menu bar") }
    public static var keepInMenuBarHint: String { Loc.t("关闭主窗口后继续驻留菜单栏，方便随时查看剩余空间或发起扫描。", "Closing the main window keeps Roomy running quietly in the macOS menu bar.") }
    public static var launchAtLogin: String { Loc.t("登录 Mac 时静默启动", "Start at login") }
    public static var launchAtLoginHint: String { Loc.t("通过当前用户的 LaunchAgent 在登录时自动后台启动到菜单栏，无需管理员权限。", "Starts quietly in the menu bar when you sign in, via user LaunchAgents.") }
    public static var lowSpaceAlerts: String { Loc.t("磁盘可用空间不足时提醒我", "Alert me when disk space runs low") }
    public static var lowSpaceAlertsHint: String { Loc.t("只读检查系统盘剩余空间，每天最多提醒一次，绝不自动删文件。", "Read-only free space check, at most one reminder per day.") }
    public static var weeklyCacheCheck: String { Loc.t("每周空闲时检查缓存堆积", "Weekly idle cache check") }
    public static var weeklyCacheHint: String { Loc.t("仅在键鼠空闲满 5 分钟且接通电源时后台估算缓存大小，满 1 GB 才提醒，用电池时不跑。", "Runs only after 5 minutes of idle time on AC power; alerts when 1 GB+ of safe caches pile up.") }
    public static var pauseForDay: String { Loc.t("暂停提醒一天", "Pause for 24h") }
    public static var resumeReminders: String { Loc.t("恢复提醒", "Resume") }
    public static var saveSettings: String { Loc.t("保存设置", "Save settings") }

    // Menu bar
    public static var menuOpen: String { Loc.t("打开 Roomy", "Open Roomy") }
    public static var menuScanNow: String { Loc.t("立即扫描", "Scan now") }
    public static var menuPauseReminders: String { Loc.t("暂停提醒 24 小时", "Pause reminders for 24h") }
    public static var menuResumeReminders: String { Loc.t("恢复提醒", "Resume reminders") }
    public static var menuSettings: String { Loc.t("设置…", "Settings…") }
    public static var menuQuit: String { Loc.t("退出 Roomy", "Quit Roomy") }

    // Share card
    public static var shareCardHeadline: String { Loc.t("我刚刚给 Mac 腾出了", "I just freed on my Mac") }
    public static var shareTagline: String { Loc.t("原生 macOS · 免费开源 · 离线零遥测", "Native macOS · Open Source · Offline & Zero Telemetry") }
    public static var shareCopiedToast: String { Loc.t("成果卡片已复制到剪贴板，并已保存到「图片/Roomy」！", "Copied share card to clipboard and saved to ~/Pictures/Roomy!") }

    // Format & relative time
    public static var today: String { Loc.t("今天", "today") }
    public static var yesterday: String { Loc.t("昨天", "yesterday") }
    public static var neverPlayed: String { Loc.t("从未游玩", "Never played") }

    public static func agoDays(_ n: Int) -> String { Loc.isChinese ? "\(n) 天前" : "\(n) days ago" }
    public static func agoWeeks(_ n: Int) -> String { Loc.isChinese ? "\(n) 周前" : "\(n) weeks ago" }
    public static func agoMonths(_ n: Int) -> String { Loc.isChinese ? "\(n) 个月前" : "\(n) months ago" }
    public static func agoYears(_ n: Int) -> String {
        if Loc.isChinese { return n == 1 ? "1 年前" : "\(n) 年前" }
        return n == 1 ? "a year ago" : "\(n) years ago"
    }

    public static func checkingStep(_ title: String) -> String {
        Loc.isChinese ? "正在检查 \(title)…" : "Checking \(title)…"
    }
    public static func cleaningCategory(_ title: String) -> String {
        Loc.isChinese ? "正在清理 \(title)…" : "Cleaning \(title.lowercased())…"
    }
    public static func cleanUpAmount(_ size: String) -> String {
        Loc.isChinese ? "一键清理 \(size)" : "Clean up \(size)"
    }
    public static func plusMore(_ size: String) -> String {
        Loc.isChinese ? "另有 \(size)「自行决定」项未默认勾选，可按需展开查看。" : "Plus \(size) more in \"Your call\" categories below."
    }
    public static func lifetimeFreed(_ size: String) -> String {
        Loc.isChinese ? "Roomy 已在这台 Mac 上累计帮你腾出 \(size)。" : "Roomy has freed \(size) on this Mac so far."
    }
    public static func updateAvailable(_ ver: String) -> String {
        Loc.isChinese ? "发现新版本 Roomy \(ver)，点击前往 GitHub 查看" : "Roomy \(ver) is available — view on GitHub"
    }
    public static func driveCapacity(_ total: String, purgeable: String?) -> String {
        if let p = purgeable {
            return Loc.isChinese ? "总容量 \(total)（含系统可自动释放空间 \(p)）" : "Capacity \(total) (includes \(p) APFS purgeable)"
        }
        return Loc.isChinese ? "总容量 \(total)" : "Capacity \(total)"
    }
    public static func freeOf(_ total: String) -> String {
        Loc.isChinese ? "可用 / 共 \(total)" : "free of \(total)"
    }
    public static func freeBytes(_ free: String) -> String {
        Loc.isChinese ? "可用 \(free)" : "\(free) free"
    }
    public static func usedAmount(_ used: String) -> String {
        Loc.isChinese ? "已用 \(used)" : "\(used) used"
    }
    public static func percentFull(_ pct: Int) -> String {
        Loc.isChinese ? "已用 \(pct)%" : "\(pct)% full"
    }
    public static func driveNowFree(_ name: String, _ free: String) -> String {
        Loc.isChinese ? "「\(name)」现在有 \(free) 可用空间。" : "\(name) now has \(free) free."
    }
    public static func runningNote(_ who: String) -> String {
        Loc.isChinese ? "\(who) 正在运行，被占用的缓存文件会自动跳过；退出对应应用后可清得更彻底。" : "\(who) is currently running — active cache files will be skipped safely."
    }
    public static func downloadedAgo(_ ago: String) -> String {
        Loc.isChinese ? "下载于 \(ago)" : "Downloaded \(ago)"
    }
    public static func untouchedFor(_ ago: String) -> String {
        Loc.isChinese ? "上次访问/修改：\(ago)" : "Last touched \(ago)"
    }
    public static func lastPlayed(_ ago: String) -> String {
        Loc.isChinese ? "上次游玩：\(ago)" : "Last played \(ago)"
    }
    public static func leftoverDetail(_ container: String, _ ago: String) -> String {
        Loc.isChinese ? "位于 \(container) · \(ago)起未改动" : "In \(container) · untouched since \(ago)"
    }
    public static func pickedSummary(count: Int, size: String, downloadsOnly: Bool) -> String {
        if Loc.isChinese {
            return downloadsOnly
                ? "你从「下载」文件夹勾选了 \(count) 个文件（共 \(size)）。"
                : "你勾选了 \(count) 项「自行决定」内容（共 \(size)）。"
        } else {
            return downloadsOnly
                ? "You picked \(count) \(Loc.files(count)) (\(size)) from Downloads. "
                : "You picked \(count) \(Loc.items(count)) (\(size)) to remove. "
        }
    }
    public static func trashedMessage(_ size: String) -> String {
        Loc.isChinese ? "另有 \(size) 已移入废纸篓；确认无误后清空废纸篓即可收回这部分空间。" : "\(size) was moved to Trash. Empty Trash in Finder when you're ready to reclaim that space."
    }
    public static func skippedMessage(_ size: String) -> String {
        Loc.isChinese ? "有 \(size) 因正在被打开的应用占用而安全跳过，关闭相关应用后重扫即可清理。" : "\(size) was in use by open apps and safely skipped."
    }
    public static func moreItems(_ count: Int) -> String {
        Loc.isChinese ? "+ 展开其余 \(count) 项（勾选分类时已包含在内）" : "+ Show \(count) more (included when category is ticked)"
    }
    public static func filesInFolder(_ count: String) -> String {
        Loc.isChinese ? "当前目录直属文件（\(count) 个）" : "Files in this folder (\(count))"
    }
    public static func lowSpaceAlertTitle(_ name: String) -> String {
        Loc.isChinese ? "「\(name)」剩余空间不足" : "\(name) is running low on space"
    }
    public static func lowSpaceAlertBody(_ free: String) -> String {
        Loc.isChinese ? "当前仅剩 \(free) 可用空间，打开 Roomy 看看有哪些缓存可以清理。" : "Only \(free) free. Open Roomy to see what's safe to clean."
    }
    public static func weeklyAlertTitle(_ size: String) -> String {
        Loc.isChinese ? "Roomy 发现 \(size) 可安全清理缓存" : "Roomy found \(size) of safe caches"
    }
    public static var weeklyAlertBody: String {
        Loc.isChinese ? "应用和开发工具缓存最近攒了不少，有空时点开清理一下即可。" : "App and developer caches have piled up. Review whenever it's convenient."
    }
}
