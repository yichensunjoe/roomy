import Foundation

/// Synthetic macOS data for `--demo` and `--shots`, ensuring screenshots and demos never expose real personal files.
public enum DemoData {
    private static let mb: Int64 = 1024 * 1024
    private static let gb: Int64 = 1024 * 1024 * 1024
    private static func g(_ v: Double) -> Int64 { Int64(v * Double(gb)) }
    private static func m(_ v: Double) -> Int64 { Int64(v * Double(mb)) }

    public static func volumes(freedDelta: Int64 = 0) -> [VolumeSnapshot] {
        [
            VolumeSnapshot(
                root: "/",
                name: "Macintosh HD",
                totalBytes: g(494.4),
                freeBytes: g(21.8) + freedDelta,
                rawFreeBytes: g(16.4) + freedDelta,
                isSystem: true
            ),
            VolumeSnapshot(
                root: "/Volumes/StudioSSD",
                name: "StudioSSD",
                totalBytes: g(931.5),
                freeBytes: g(348.2),
                rawFreeBytes: g(348.2),
                isSystem: false
            )
        ]
    }

    private static func item(_ name: String, _ size: Int64, _ detail: String, isFile: Bool = false, whole: Bool = false) -> CleanupItem {
        CleanupItem(
            name: name,
            paths: ["/Users/you/Demo/\(name)"],
            size: size,
            fileCount: max(1, Int(size / (2 * mb))),
            isFile: isFile,
            wholeFolder: whole,
            detail: detail
        )
    }

    public static func category(_ id: String) -> CleanupCategory? {
        var c = Catalog.create(id)
        switch id {
        case "trash":
            c.items.append(item(S.catTrash, g(4.18), Loc.t("168 个文件", "168 files")))
        case "temp":
            c.items.append(item(Loc.t("当前用户临时目录 (var/folders)", "macOS user temp folder"), g(2.34), Loc.t("9,410 个文件", "9,410 files")))
        case "browser":
            c.items.append(item("Google Chrome", g(2.42), Loc.t("11,204 个文件", "11,204 files")))
            c.items.append(item("Safari", g(1.16), Loc.t("4,892 个文件", "4,892 files")))
            c.items.append(item("Arc", m(780), Loc.t("3,410 个文件", "3,410 files")))
        case "apps":
            c.items.append(item(Loc.t("微信 (仅运行与网页缓存)", "WeChat (caches only)"), g(3.15), Loc.t("14,820 个文件", "14,820 files")))
            c.items.append(item("Cursor", g(1.64), Loc.t("5,310 个文件", "5,310 files")))
            c.items.append(item("Discord", g(1.21), Loc.t("6,012 个文件", "6,012 files")))
            c.items.append(item("VS Code", m(890), Loc.t("3,104 个文件", "3,104 files")))
            c.items.append(item("Spotify", m(640), Loc.t("1,920 个文件", "1,920 files")))
        case "devtools":
            c.items.append(item(Loc.t("Homebrew 下载包缓存", "Homebrew downloads cache"), g(5.82), Loc.t("142 个文件", "142 files")))
            c.items.append(item(Loc.t("Python (pip / uv / Poetry / Conda) 缓存", "Python (pip / uv / Conda) caches"), g(3.94), Loc.t("8,740 个文件", "8,740 files")))
            c.items.append(item(Loc.t("npm 缓存", "npm cache"), g(2.46), Loc.t("38,410 个文件", "38,410 files")))
            c.items.append(item(Loc.t("SwiftPM / CocoaPods 缓存", "SwiftPM & CocoaPods caches"), g(1.12), Loc.t("4,220 个文件", "4,220 files")))
        case "xcode":
            c.items.append(item("Xcode DerivedData", g(14.60), Loc.t("62,180 个文件", "62,180 files")))
            c.items.append(item(Loc.t("CoreSimulator 缓存", "CoreSimulator caches"), g(2.15), Loc.t("3,840 个文件", "3,840 files")))
        case "logs":
            c.items.append(item(Loc.t("应用崩溃诊断报告 (DiagnosticReports)", "macOS DiagnosticReports crash logs"), m(620), Loc.t("94 个文件", "94 files")))
            c.items.append(item(Loc.t("超过 7 天的旧应用运行日志", "App logs older than 7 days"), m(490), Loc.t("512 个文件", "512 files")))
        case "shaders":
            c.items.append(item("Blender / Unity / Unreal", g(1.84), Loc.t("2,910 个文件", "2,910 files")))
            c.items.append(item(Loc.t("Steam 着色器缓存", "Steam shader cache"), m(920), Loc.t("3,402 个文件", "3,402 files")))
        case "xcode_review":
            c.items.append(item("iOS DeviceSupport · 17.5 (21F79)", g(5.42), Loc.t("真机调试符号包", "Device debug symbols"), whole: true))
            c.items.append(item(Loc.t("超过 30 天的 Xcode 历史归档 (Archives)", "Xcode Archives older than 30 days"), g(3.28), Loc.t("4 个归档包", "4 archives")))
        case "installers":
            c.items.append(item("Docker-Desktop-arm64.dmg", m(648), Loc.t("下载于 4 个月前", "Downloaded 4 months ago"), isFile: true))
            c.items.append(item("Blender-4.3.2-macos-arm64.dmg", m(346), Loc.t("下载于 3 个月前", "Downloaded 3 months ago"), isFile: true))
            c.items.append(item("Cursor-darwin-arm64.dmg", m(192), Loc.t("下载于 6 周前", "Downloaded 6 weeks ago"), isFile: true))
            c.items.append(item("OBS-Studio-31.0-macOS-Apple.dmg", m(174), Loc.t("下载于 5 个月前", "Downloaded 5 months ago"), isFile: true))
        case "downloads":
            c.items.append(item("macOS_Restore_UniversalMac.ipsw", g(14.20), Loc.t("上次访问/修改：6 个月前", "Last touched 6 months ago"), isFile: true))
            c.items.append(item("Keynote-4K-Master-Export.mov", g(4.85), Loc.t("上次访问/修改：3 个月前", "Last touched 3 months ago"), isFile: true))
            c.items.append(item("training-corpus-v2.tar.zst", g(2.60), Loc.t("上次访问/修改：2 个月前", "Last touched 2 months ago"), isFile: true))
        case "games":
            c.items.append(CleanupItem(name: "Baldur's Gate 3", paths: ["/Users/you/Library/Application Support/Steam/steamapps/common/Baldurs Gate 3"], size: g(124.8), detail: Loc.t("上次游玩：7 个月前", "Last played 7 months ago"), appId: "1086940"))
            c.items.append(CleanupItem(name: "Cyberpunk 2077", paths: ["/Users/you/Library/Application Support/Steam/steamapps/common/Cyberpunk 2077"], size: g(72.4), detail: Loc.t("上次游玩：4 个月前", "Last played 4 months ago"), appId: "1091500"))
        case "leftovers":
            c.items.append(item("com.oldvendor.TrialVideoSuite", g(1.62), Loc.t("位于 Containers · 8 个月前起未改动", "In Containers · untouched since 8 months ago"), whole: true))
            c.items.append(item("LegacyCADPreview", m(740), Loc.t("位于 Application Support · 1 年前起未改动", "In Application Support · untouched since a year ago"), whole: true))
        default:
            return nil
        }
        return c
    }

    // MARK: - Demo Space Map

    private struct Spec {
        let name: String
        let gb: Double
        let kids: [Spec]
        init(_ name: String, _ gb: Double, _ kids: [Spec] = []) {
            self.name = name
            self.gb = gb
            self.kids = kids
        }
    }

    public static func spaceTree() -> SpaceNode {
        let spec = Spec("Macintosh HD", 0, [
            Spec("Users", 318.4, [
                Spec("you", 317.8, [
                    Spec("Library", 142.6, [
                        Spec("Developer", 54.8, [
                            Spec("CoreSimulator", 29.4),
                            Spec("Xcode", 25.4)
                        ]),
                        Spec("Containers", 41.2, [
                            Spec("com.docker.docker", 24.6),
                            Spec("com.tencent.xinWeChat", 12.8),
                            Spec("com.utmapp.UTM", 3.8)
                        ]),
                        Spec("Caches", 26.4, [
                            Spec("Homebrew", 5.8),
                            Spec("pip", 3.9),
                            Spec("Google", 2.4),
                            Spec("JetBrains", 2.1)
                        ]),
                        Spec("Application Support", 20.2, [
                            Spec("MobileSync", 11.4),
                            Spec("Cursor", 2.8),
                            Spec("Code", 2.2),
                            Spec("discord", 1.5)
                        ])
                    ]),
                    Spec(".ollama", 64.2, [
                        Spec("models", 64.2)
                    ]),
                    Spec("Downloads", 38.4),
                    Spec("Movies", 34.6),
                    Spec("Projects", 22.8),
                    Spec("Documents", 9.4),
                    Spec("Pictures", 5.8)
                ]),
                Spec("Shared", 0.6)
            ]),
            Spec("Applications", 68.2, [
                Spec("Xcode.app", 28.4),
                Spec("Blender.app", 1.4),
                Spec("Docker.app", 1.9)
            ]),
            Spec("Library", 19.8),
            Spec("System", 16.4),
            Spec("opt", 14.2, [
                Spec("homebrew", 14.2)
            ]),
            Spec("private", 11.6, [
                Spec("var", 11.6)
            ])
        ])

        func build(_ s: Spec, parent: SpaceNode?, path: String) -> SpaceNode {
            let node = SpaceNode(name: s.name, fullPath: path, parent: parent)
            let children = s.kids.map { k in
                let childPath = path == "/" ? "/\(k.name)" : "\(path)/\(k.name)"
                return build(k, parent: node, path: childPath)
            }.sorted { $0.size > $1.size }
            node.children = children
            let kidBytes = children.reduce(Int64(0)) { $0 + $1.size }
            let own = parent == nil ? g(2.0) : max(0, g(s.gb) - kidBytes)
            node.fileBytes = own
            node.fileCount = own > 0 ? max(1, Int(own / (4 * mb))) : 0
            node.size = own + kidBytes
            return node
        }

        return build(spec, parent: nil, path: "/")
    }

    public static func bigFiles() -> [BigFile] {
        [
            BigFile(fullPath: "/Users/you/.ollama/models/blobs/sha256-qwen4-35b-a3b-q4km", size: g(22.4)),
            BigFile(fullPath: "/Users/you/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw", size: g(19.8)),
            BigFile(fullPath: "/Users/you/Downloads/macOS_Restore_UniversalMac.ipsw", size: g(14.2)),
            BigFile(fullPath: "/Users/you/.cache/huggingface/hub/models--minerU/snapshots/model.safetensors", size: g(8.6)),
            BigFile(fullPath: "/Users/you/Downloads/Keynote-4K-Master-Export.mov", size: g(4.85)),
            BigFile(fullPath: "/private/var/vm/sleepimage", size: g(4.0)),
            BigFile(fullPath: "/Users/you/Movies/ScreenFlow-Demo-Master.mp4", size: g(3.4)),
            BigFile(fullPath: "/Users/you/Downloads/training-corpus-v2.tar.zst", size: g(2.6)),
            BigFile(fullPath: "/Users/you/Library/Application Support/MobileSync/Backup/00008130/Manifest.db", size: g(2.1))
        ]
    }
}
