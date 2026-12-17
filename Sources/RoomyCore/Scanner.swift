import Foundation
import Darwin

public final class ScanContext: @unchecked Sendable {
    public let hasFullDiskAccess: Bool
    public let shouldCancel: () -> Bool

    private lazy var _downloadFiles: [DownloadFileEntry] = Self.loadDownloads(shouldCancel: shouldCancel)
    private let lock = NSLock()

    public init(hasFullDiskAccess: Bool = SystemAccess.hasFullDiskAccess(), shouldCancel: @escaping () -> Bool = { false }) {
        self.hasFullDiskAccess = hasFullDiskAccess
        self.shouldCancel = shouldCancel
    }

    public var downloadFiles: [DownloadFileEntry] {
        lock.lock()
        defer { lock.unlock() }
        return _downloadFiles
    }

    public struct DownloadFileEntry: Sendable {
        public let name: String
        public let fullPath: String
        public let parentDir: String
        public let ext: String
        public let size: Int64
        public let lastTouched: Date
        public let isTopLevel: Bool
    }

    private static func loadDownloads(shouldCancel: @escaping () -> Bool) -> [DownloadFileEntry] {
        guard let root = SafeFs.trustedPath(Env.downloads) else { return [] }
        var results: [DownloadFileEntry] = []

        func walk(_ dir: String, topLevel: Bool) {
            if shouldCancel() { return }
            guard let dp = opendir(dir) else { return }
            defer { closedir(dp) }
            let dfd = dirfd(dp)

            while let ent = readdir(dp) {
                if shouldCancel() { return }
                let name = withUnsafePointer(to: ent.pointee.d_name) {
                    $0.withMemoryRebound(to: CChar.self, capacity: Int(ent.pointee.d_namlen) + 1) {
                        String(cString: $0)
                    }
                }
                if name == "." || name == ".." || name == ".DS_Store" || name == ".localized" { continue }
                // Skip active incomplete browser downloads (.crdownload, .download, .part)
                let lower = name.lowercased()
                if lower.hasSuffix(".crdownload") || lower.hasSuffix(".download") || lower.hasSuffix(".part") {
                    continue
                }

                var st = stat()
                if fstatat(dfd, name, &st, AT_SYMLINK_NOFOLLOW) != 0 { continue }
                let kind = st.st_mode & S_IFMT
                if kind == S_IFLNK { continue }

                let full = "\(dir)/\(name)"
                if kind == S_IFDIR {
                    // Don't descend inside macOS bundles (.app, .dmg, .pkg, .download, .xcodeproj) as loose download folders
                    let bundleExts = [".app", ".pkg", ".mpkg", ".bundle", ".framework", ".xcarchive", ".photoslibrary"]
                    if bundleExts.contains(where: { lower.hasSuffix($0) }) {
                        if lower.hasSuffix(".pkg") || lower.hasSuffix(".mpkg") {
                            let (bytes, _) = FileOps.measure(full, minAge: nil, shouldCancel: shouldCancel)
                            let mod = SafeFs.modificationDate(st)
                            let ext = "." + (lower as NSString).pathExtension
                            results.append(DownloadFileEntry(
                                name: name, fullPath: full, parentDir: dir, ext: ext,
                                size: bytes, lastTouched: mod, isTopLevel: topLevel
                            ))
                        }
                        continue
                    }
                    walk(full, topLevel: false)
                } else if kind == S_IFREG {
                    let mod = SafeFs.modificationDate(st)
                    let atimeSec = Double(st.st_atimespec.tv_sec)
                    let ctimeSec = Double(st.st_ctimespec.tv_sec)
                    let latest = max(mod, Date(timeIntervalSince1970: max(atimeSec, ctimeSec)))
                    let extRaw = (lower as NSString).pathExtension
                    let ext = extRaw.isEmpty ? "" : ".\(extRaw)"
                    results.append(DownloadFileEntry(
                        name: name,
                        fullPath: full,
                        parentDir: dir,
                        ext: ext,
                        size: SafeFs.effectiveFileBytes(st),
                        lastTouched: latest,
                        isTopLevel: topLevel
                    ))
                }
            }
        }

        walk(root, topLevel: true)
        return results
    }
}

public struct ScanStep: Sendable {
    public let id: String
    public var title: String { titleProvider() }
    private let titleProvider: @Sendable () -> String
    public let run: @Sendable (ScanContext) -> CleanupCategory?

    public init(id: String, title: @escaping @Sendable () -> String, run: @escaping @Sendable (ScanContext) -> CleanupCategory?) {
        self.id = id
        self.titleProvider = title
        self.run = run
    }
}

/// Read-only macOS scanner covering 13 native cleanup categories. Nothing here ever deletes files.
public enum Scanner {
    private static let oneDay: TimeInterval = 86_400
    private static let sevenDays: TimeInterval = 7 * 86_400
    private static let thirtyDays: TimeInterval = 30 * 86_400
    private static let sixtyDays: TimeInterval = 60 * 86_400

    private static let installerExtensions: Set<String> = [
        ".dmg", ".pkg", ".mpkg"
    ]

    public static let steps: [ScanStep] = [
        ScanStep(id: "trash", title: { S.catTrash }, run: scanTrash),
        ScanStep(id: "temp", title: { S.catTemp }, run: scanTemp),
        ScanStep(id: "browser", title: { S.catBrowser }, run: scanBrowsers),
        ScanStep(id: "apps", title: { S.catApps }, run: scanApps),
        ScanStep(id: "devtools", title: { S.catDevTools }, run: scanDevTools),
        ScanStep(id: "xcode", title: { S.catXcode }, run: scanXcode),
        ScanStep(id: "logs", title: { S.catLogs }, run: scanLogs),
        ScanStep(id: "shaders", title: { S.catShaders }, run: scanShaders),
        ScanStep(id: "xcode_review", title: { S.catXcodeReview }, run: scanXcodeReview),
        ScanStep(id: "installers", title: { S.catInstallers }, run: scanInstallers),
        ScanStep(id: "downloads", title: { S.catDownloads }, run: scanBigDownloads),
        ScanStep(id: "games", title: { S.catGames }, run: scanGames),
        ScanStep(id: "leftovers", title: { S.catLeftovers }, run: scanLeftovers)
    ]

    // MARK: - Helpers

    private static func makeItem(
        name: String,
        minAge: TimeInterval? = nil,
        wholeFolder: Bool = false,
        ctx: ScanContext,
        paths: [String]
    ) -> CleanupItem? {
        var unique: [String] = []
        var seen = Set<String>()
        for p in paths where !p.isEmpty && FileOps.exists(p) {
            let norm = SafeFs.lexicalNormalize(p)
            if seen.insert(norm).inserted {
                unique.append(norm)
            }
        }
        guard !unique.isEmpty else { return nil }

        var totalBytes: Int64 = 0
        var totalFiles = 0
        for p in unique {
            let (b, f) = FileOps.measure(p, minAge: minAge, shouldCancel: ctx.shouldCancel)
            totalBytes += b
            totalFiles += f
        }
        guard totalBytes > 0 else { return nil }

        let formattedCount = NumberFormatter.localizedString(from: NSNumber(value: totalFiles), number: .decimal)
        return CleanupItem(
            name: name,
            paths: unique,
            size: totalBytes,
            fileCount: totalFiles,
            wholeFolder: wholeFolder,
            detail: "\(formattedCount) \(Loc.files(totalFiles))",
            minAge: minAge
        )
    }

    private static func add(_ cat: inout CleanupCategory, _ item: CleanupItem?) {
        if let item = item { cat.items.append(item) }
    }

    private static func sorted(_ cat: CleanupCategory) -> CleanupCategory {
        var copy = cat
        copy.items.sort { $0.size > $1.size }
        return copy
    }

    private static func subdirs(_ dir: String) -> [String] {
        guard let trusted = SafeFs.trustedPath(dir),
              let names = try? FileManager.default.contentsOfDirectory(atPath: trusted) else { return [] }
        return names.compactMap { name in
            let full = Env.join(trusted, name)
            var st = stat()
            guard lstat(full, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { return nil }
            return full
        }
    }

    private static func formatRunningNote(_ names: [String]) -> String? {
        guard !names.isEmpty else { return nil }
        if names.count == 1 { return S.runningNote(names[0]) }
        let andWord = Loc.t("、", " and ")
        let joined = names.dropLast().joined(separator: Loc.t("、", ", ")) + andWord + names.last!
        return S.runningNote(joined)
    }

    private static func chromiumProfileCaches(userDataRoot: String) -> [String] {
        guard FileOps.exists(userDataRoot) else { return [] }
        var out: [String] = [
            Env.join(userDataRoot, "ShaderCache"),
            Env.join(userDataRoot, "GrShaderCache"),
            Env.join(userDataRoot, "GraphiteDawnCache")
        ]
        for dir in subdirs(userDataRoot) {
            let n = (dir as NSString).lastPathComponent
            if n == "Default" || n == "Guest Profile" || n.hasPrefix("Profile ") {
                out.append(Env.join(dir, "Cache"))
                out.append(Env.join(dir, "Code Cache"))
                out.append(Env.join(dir, "GPUCache"))
            }
        }
        return out
    }

    // MARK: - 1. Trash

    @Sendable private static func scanTrash(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("trash")
        if FileManager.default.fileExists(atPath: Env.trash) && !SystemAccess.canReadDirectory(Env.trash) {
            cat.blockedByPermission = true
            cat.note = S.fdaBannerHint
            return cat
        }
        let (bytes, files) = FileOps.measure(Env.trash, minAge: nil, shouldCancel: ctx.shouldCancel)
        if bytes > 0 {
            let countStr = NumberFormatter.localizedString(from: NSNumber(value: files), number: .decimal)
            cat.items.append(CleanupItem(
                name: S.catTrash,
                paths: [Env.trash],
                size: bytes,
                fileCount: files,
                detail: "\(countStr) \(Loc.files(files))"
            ))
        }
        return cat
    }

    // MARK: - 2. Temp files (> 24 hours old)

    @Sendable private static func scanTemp(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("temp")
        add(&cat, makeItem(
            name: Loc.t("当前用户临时目录 (var/folders)", "macOS user temp folder"),
            minAge: oneDay,
            ctx: ctx,
            paths: [Env.userTemp]
        ))
        return sorted(cat)
    }

    // MARK: - 3. Browser caches

    @Sendable private static func scanBrowsers(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("browser")

        // Safari (WebKit network & image caches only; bookmarks/history live in ~/Library/Safari)
        add(&cat, makeItem(name: "Safari", ctx: ctx, paths: [
            Env.cache("com.apple.Safari"),
            Env.container("com.apple.Safari", "Library/Caches")
        ]))

        // Google Chrome
        add(&cat, makeItem(name: "Google Chrome", ctx: ctx, paths: [
            Env.cache("Google/Chrome")
        ] + chromiumProfileCaches(userDataRoot: Env.support("Google/Chrome"))))

        // Arc Browser
        add(&cat, makeItem(name: "Arc", ctx: ctx, paths: [
            Env.cache("company.thebrowser.Browser"),
            Env.cache("Arc")
        ] + chromiumProfileCaches(userDataRoot: Env.support("Arc/User Data"))))

        // Microsoft Edge
        add(&cat, makeItem(name: "Microsoft Edge", ctx: ctx, paths: [
            Env.cache("Microsoft Edge"),
            Env.cache("com.microsoft.edgemac")
        ] + chromiumProfileCaches(userDataRoot: Env.support("Microsoft Edge"))))

        // Brave Browser
        add(&cat, makeItem(name: "Brave", ctx: ctx, paths: [
            Env.cache("BraveSoftware/Brave-Browser")
        ] + chromiumProfileCaches(userDataRoot: Env.support("BraveSoftware/Brave-Browser"))))

        // Vivaldi
        add(&cat, makeItem(name: "Vivaldi", ctx: ctx, paths: [
            Env.cache("Vivaldi")
        ] + chromiumProfileCaches(userDataRoot: Env.support("Vivaldi"))))

        // Firefox
        let ffProfiles = subdirs(Env.cache("Firefox/Profiles")).map { Env.join($0, "cache2") }
        add(&cat, makeItem(name: "Firefox", ctx: ctx, paths: ffProfiles + [Env.cache("org.mozilla.firefox")]))

        // Opera / Opera GX
        add(&cat, makeItem(name: "Opera", ctx: ctx, paths: [
            Env.cache("com.operasoftware.Opera"),
            Env.cache("com.operasoftware.OperaGX")
        ]))

        if !cat.items.isEmpty {
            let running = SystemAccess.runningApps([
                ("com.apple.safari", "Safari"),
                ("com.google.chrome", "Chrome"),
                ("company.thebrowser.browser", "Arc"),
                ("com.microsoft.edgemac", "Edge"),
                ("com.brave.browser", "Brave"),
                ("org.mozilla.firefox", "Firefox"),
                ("com.vivaldi.vivaldi", "Vivaldi"),
                ("com.operasoftware.opera", "Opera")
            ])
            cat.note = formatRunningNote(running)
        }
        return sorted(cat)
    }

    // MARK: - 4. Desktop App Caches

    @Sendable private static func scanApps(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("apps")
        let electronBits = ["Cache", "Code Cache", "GPUCache", "DawnCache"]
        func bits(_ root: String) -> [String] { electronBits.map { Env.join(root, $0) } }

        // WeChat (Strictly Caches only — NEVER touch Message / xwechat_files!)
        add(&cat, makeItem(name: Loc.t("微信 (仅运行与网页缓存)", "WeChat (caches only)"), ctx: ctx, paths: [
            Env.container("com.tencent.xinWeChat", "Library/Caches"),
            Env.cache("com.tencent.xinWeChat")
        ]))

        // WeCom / DingTalk / Feishu / Lark
        add(&cat, makeItem(name: Loc.t("企业微信", "WeCom"), ctx: ctx, paths: [
            Env.container("com.tencent.WeWorkMac", "Library/Caches"),
            Env.cache("com.tencent.WeWorkMac")
        ]))
        add(&cat, makeItem(name: Loc.t("飞书 / Lark", "Feishu / Lark"), ctx: ctx, paths: [
            Env.cache("com.bytedance.lark"),
            Env.cache("com.electron.lark")
        ] + CacheFinder.chromiumCachesUnder(Env.support("LarkShell"))))
        add(&cat, makeItem(name: Loc.t("钉钉", "DingTalk"), ctx: ctx, paths: [
            Env.cache("com.alibaba.DingTalkMac")
        ] + CacheFinder.chromiumCachesUnder(Env.support("DingTalkMac"))))

        // Telegram
        add(&cat, makeItem(name: "Telegram", ctx: ctx, paths: [
            Env.container("ru.keepcoder.Telegram", "Library/Caches"),
            Env.cache("ru.keepcoder.Telegram")
        ]))

        // Discord
        add(&cat, makeItem(name: "Discord", ctx: ctx, paths:
            bits(Env.support("discord"))
            + bits(Env.support("discordptb"))
            + [Env.cache("com.hnc.Discord")]
        ))

        // Slack
        add(&cat, makeItem(name: "Slack", ctx: ctx, paths:
            bits(Env.support("Slack"))
            + [
                Env.support("Slack/Service Worker/CacheStorage"),
                Env.cache("com.tinyspeck.slackmacgap"),
                Env.container("com.tinyspeck.slackmacgap", "Library/Caches")
            ]
        ))

        // Microsoft Teams & Zoom
        add(&cat, makeItem(name: "Microsoft Teams", ctx: ctx, paths: [
            Env.cache("com.microsoft.teams2"),
            Env.container("com.microsoft.teams2", "Library/Caches")
        ] + bits(Env.support("Microsoft/Teams"))))
        add(&cat, makeItem(name: "Zoom", ctx: ctx, paths: [
            Env.cache("us.zoom.xos")
        ]))

        // Editors: VS Code, Cursor, Windsurf, JetBrains
        for (label, folder, bundleId) in [
            ("VS Code", "Code", "com.microsoft.VSCode"),
            ("Cursor", "Cursor", "com.todesktop.230313mzl4w4u92"),
            ("Windsurf", "Windsurf", "com.exafunction.windsurf")
        ] {
            let root = Env.support(folder)
            add(&cat, makeItem(name: label, ctx: ctx, paths:
                bits(root) + [
                    Env.join(root, "CachedData"),
                    Env.join(root, "CachedExtensionVSIXs"),
                    Env.cache(bundleId)
                ]
            ))
        }
        add(&cat, makeItem(name: "JetBrains IDEs", ctx: ctx, paths: [
            Env.cache("JetBrains")
        ]))

        // Spotify, NetEase Music, QQ Music
        add(&cat, makeItem(name: "Spotify", ctx: ctx, paths: [
            Env.cache("com.spotify.client"),
            Env.support("Spotify/PersistentCache/Storage")
        ]))
        add(&cat, makeItem(name: Loc.t("网易云音乐", "NetEase Music"), ctx: ctx, paths: [
            Env.cache("com.netease.163music"),
            Env.container("com.netease.163music", "Library/Caches")
        ]))
        add(&cat, makeItem(name: Loc.t("QQ 音乐", "QQ Music"), ctx: ctx, paths: [
            Env.container("com.tencent.QQMusicMac", "Library/Caches"),
            Env.cache("com.tencent.QQMusicMac")
        ]))

        // Design & Creative: Figma, Notion, Linear, Obsidian, Adobe
        add(&cat, makeItem(name: "Figma", ctx: ctx, paths:
            [Env.cache("com.figma.Desktop")] + CacheFinder.chromiumCachesUnder(Env.support("Figma"))
        ))
        add(&cat, makeItem(name: "Notion", ctx: ctx, paths:
            [Env.cache("notion.id")] + bits(Env.support("Notion"))
        ))
        add(&cat, makeItem(name: "Adobe Media & Common Cache", ctx: ctx, paths: [
            Env.cache("Adobe"),
            Env.support("Adobe/Common/Media Cache Files"),
            Env.support("Adobe/Common/Media Cache")
        ]))
        add(&cat, makeItem(name: Loc.t("Steam 内置网页缓存", "Steam web browser cache"), ctx: ctx, paths: [
            Env.support("Steam/config/htmlcache"),
            Env.cache("com.valvesoftware.steam")
        ]))

        if !cat.items.isEmpty {
            let running = SystemAccess.runningApps([
                ("xinwechat", Loc.t("微信", "WeChat")),
                ("lark", Loc.t("飞书", "Feishu")),
                ("discord", "Discord"),
                ("slack", "Slack"),
                ("vscode", "VS Code"),
                ("cursor", "Cursor"),
                ("spotify", "Spotify"),
                ("figma", "Figma")
            ])
            cat.note = formatRunningNote(running)
        }
        return sorted(cat)
    }

    // MARK: - 5. Developer Package Manager Caches

    @Sendable private static func scanDevTools(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("devtools")

        add(&cat, makeItem(name: Loc.t("Homebrew 下载包缓存", "Homebrew downloads cache"), ctx: ctx, paths: [
            Env.cache("Homebrew")
        ]))
        add(&cat, makeItem(name: Loc.t("npm 缓存", "npm cache"), ctx: ctx, paths: [
            Env.join(Env.home, ".npm/_cacache"),
            Env.cache("npm")
        ]))
        add(&cat, makeItem(name: Loc.t("pnpm / Yarn / Bun 缓存", "pnpm / Yarn / Bun caches"), ctx: ctx, paths: [
            Env.cache("pnpm"),
            Env.join(Env.home, ".local/share/pnpm/store"),
            Env.cache("Yarn"),
            Env.join(Env.home, ".bun/install/cache")
        ]))
        add(&cat, makeItem(name: Loc.t("Python (pip / uv / Poetry / Conda) 缓存", "Python (pip / uv / Poetry / Conda) caches"), ctx: ctx, paths: [
            Env.cache("pip"),
            Env.cache("uv"),
            Env.cache("pypoetry"),
            Env.join(Env.home, ".conda/pkgs"),
            Env.join(Env.home, "miniconda3/pkgs"),
            Env.join(Env.home, "anaconda3/pkgs")
        ]))
        add(&cat, makeItem(name: Loc.t("SwiftPM / CocoaPods 缓存", "SwiftPM & CocoaPods caches"), ctx: ctx, paths: [
            Env.cache("org.swift.swiftpm"),
            Env.cache("CocoaPods")
        ]))
        add(&cat, makeItem(name: Loc.t("Rust Cargo / Go 编译与包缓存", "Cargo & Go build/pkg caches"), ctx: ctx, paths: [
            Env.join(Env.home, ".cargo/registry/cache"),
            Env.cache("go-build")
        ]))
        add(&cat, makeItem(name: Loc.t("Gradle / Maven 构建缓存", "Gradle & Maven caches"), ctx: ctx, paths: [
            Env.join(Env.home, ".gradle/caches/build-cache-1"),
            Env.join(Env.home, ".gradle/caches/jars-9")
        ]))
        add(&cat, makeItem(name: Loc.t("Playwright / Cypress 测试浏览器缓存", "Playwright & Cypress caches"), ctx: ctx, paths: [
            Env.cache("ms-playwright"),
            Env.cache("Cypress")
        ]))

        return sorted(cat)
    }

    // MARK: - 6. Xcode Build & Preview Caches (Safe)

    @Sendable private static func scanXcode(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("xcode")

        add(&cat, makeItem(name: "Xcode DerivedData", ctx: ctx, paths: [
            Env.dev("Xcode/DerivedData")
        ]))
        add(&cat, makeItem(name: Loc.t("Xcode 运行与模块缓存", "Xcode app & module caches"), ctx: ctx, paths: [
            Env.cache("com.apple.dt.Xcode"),
            Env.dev("Xcode/UserData/IB Support")
        ]))
        add(&cat, makeItem(name: Loc.t("CoreSimulator 缓存", "CoreSimulator caches"), ctx: ctx, paths: [
            Env.dev("CoreSimulator/Caches")
        ]))

        if !cat.items.isEmpty {
            let running = SystemAccess.runningApps([("com.apple.dt.xcode", "Xcode")])
            cat.note = formatRunningNote(running)
        }
        return sorted(cat)
    }

    // MARK: - 7. Crash Reports & Old Logs

    @Sendable private static func scanLogs(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("logs")

        add(&cat, makeItem(
            name: Loc.t("应用崩溃诊断报告 (DiagnosticReports)", "macOS DiagnosticReports crash logs"),
            ctx: ctx,
            paths: [Env.join(Env.logs, "DiagnosticReports")]
        ))

        // Individual app log subfolders inside ~/Library/Logs (only files older than 7 days, excluding Roomy's own active log)
        let logSubdirs = subdirs(Env.logs).filter {
            let name = ($0 as NSString).lastPathComponent
            return name != "DiagnosticReports" && name != "Roomy"
        }
        add(&cat, makeItem(
            name: Loc.t("超过 7 天的旧应用运行日志", "App logs older than 7 days"),
            minAge: sevenDays,
            ctx: ctx,
            paths: logSubdirs
        ))

        return sorted(cat)
    }

    // MARK: - 8. Graphics & Game Shader Caches (Safe, unticked by default)

    @Sendable private static func scanShaders(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("shaders")

        let steamShaders = Steam.libraries().map { Env.join($0, "steamapps/shadercache") }
        add(&cat, makeItem(name: Loc.t("Steam 着色器缓存", "Steam shader cache"), ctx: ctx, paths: steamShaders))
        add(&cat, makeItem(name: "Blender / Unity / Unreal", ctx: ctx, paths: [
            Env.cache("org.blenderfoundation.blender"),
            Env.cache("com.unity3d.UnityEditor"),
            Env.cache("com.epicgames.UE4Editor")
        ]))

        return sorted(cat)
    }

    // MARK: - 9. Xcode DeviceSupport & Old Archives ("Your call")

    @Sendable private static func scanXcodeReview(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("xcode_review")

        for folder in ["iOS DeviceSupport", "watchOS DeviceSupport", "tvOS DeviceSupport", "visionOS DeviceSupport"] {
            let root = Env.dev("Xcode", folder)
            for versionDir in subdirs(root) {
                let verName = (versionDir as NSString).lastPathComponent
                let (bytes, files) = FileOps.measure(versionDir, minAge: nil, shouldCancel: ctx.shouldCancel)
                if bytes > 0 {
                    cat.items.append(CleanupItem(
                        name: "\(folder) · \(verName)",
                        paths: [versionDir],
                        size: bytes,
                        fileCount: files,
                        wholeFolder: true,
                        detail: Loc.t("真机调试符号包", "Device debug symbols")
                    ))
                }
            }
        }

        // Old .xcarchive bundles (> 30 days)
        add(&cat, makeItem(
            name: Loc.t("超过 30 天的 Xcode 历史归档 (Archives)", "Xcode Archives older than 30 days"),
            minAge: thirtyDays,
            ctx: ctx,
            paths: [Env.dev("Xcode/Archives")]
        ))

        return sorted(cat)
    }

    // MARK: - 10. Old DMG / PKG Installers in ~/Downloads (> 7 days, top-level only)

    @Sendable private static func scanInstallers(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("installers")
        let cutoff = Date().addingTimeInterval(-sevenDays)

        for f in ctx.downloadFiles {
            guard f.isTopLevel, installerExtensions.contains(f.ext), f.size > 0 else { continue }
            guard f.lastTouched <= cutoff else { continue }
            cat.items.append(CleanupItem(
                name: f.name,
                paths: [f.fullPath],
                size: f.size,
                fileCount: 1,
                isFile: !f.ext.hasSuffix("pkg") || !FileOps.isDirectory(f.fullPath),
                wholeFolder: FileOps.isDirectory(f.fullPath),
                detail: S.downloadedAgo(Format.ago(f.lastTouched))
            ))
        }
        return sorted(cat)
    }

    // MARK: - 11. Large Untouched Downloads (>= 250 MB, > 30 days)

    @Sendable private static func scanBigDownloads(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("downloads")
        let minSize: Int64 = 250 * 1024 * 1024
        let cutoff = Date().addingTimeInterval(-thirtyDays)

        for f in ctx.downloadFiles {
            if f.size < minSize { continue }
            if f.isTopLevel && installerExtensions.contains(f.ext) { continue }
            guard f.lastTouched <= cutoff else { continue }
            cat.items.append(CleanupItem(
                name: f.name,
                paths: [f.fullPath],
                size: f.size,
                fileCount: 1,
                isFile: true,
                detail: S.untouchedFor(Format.ago(f.lastTouched))
            ))
        }
        return sorted(cat)
    }

    // MARK: - 12. Forgotten Steam Games (>= 1 GB, > 60 days)

    @Sendable private static func scanGames(_ ctx: ScanContext) -> CleanupCategory? {
        var cat = Catalog.create("games")
        let cutoff = Date().addingTimeInterval(-sixtyDays)
        let minSize: Int64 = 1 << 30

        for g in Steam.games() {
            if g.size < minSize { continue }
            if let lp = g.lastPlayed, lp > cutoff { continue }
            cat.items.append(CleanupItem(
                name: g.name,
                paths: [g.installPath],
                size: g.size,
                detail: g.lastPlayed.map { S.lastPlayed(Format.ago($0)) } ?? S.neverPlayed,
                appId: g.appId
            ))
        }
        return sorted(cat)
    }

    // MARK: - 13. Leftover Folders from Uninstalled Mac Apps (>= 50 MB, > 90 days)

    @Sendable private static func scanLeftovers(_ ctx: ScanContext) -> CleanupCategory? {
        let installed = LeftoverFinder.installedTokens()
        let found = LeftoverFinder.find(installed: installed, now: Date(), shouldCancel: ctx.shouldCancel)
        guard !found.isEmpty else { return nil }

        var cat = Catalog.create("leftovers")
        for l in found {
            let name = (l.path as NSString).lastPathComponent
            let parentName = ((l.path as NSString).deletingLastPathComponent as NSString).lastPathComponent
            cat.items.append(CleanupItem(
                name: name,
                paths: [l.path],
                size: l.size,
                wholeFolder: true,
                detail: S.leftoverDetail(parentName, Format.ago(l.lastChange))
            ))
        }
        return sorted(cat)
    }
}

extension FileOps {
    static func isDirectory(_ path: String) -> Bool {
        var st = stat()
        return lstat(SafeFs.lexicalNormalize(path), &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR
    }
}
