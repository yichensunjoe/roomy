import Foundation
import Darwin

public struct LeftoverCandidate: Sendable, Equatable {
    public let path: String
    public let size: Int64
    public let lastChange: Date

    public init(path: String, size: Int64, lastChange: Date) {
        self.path = path
        self.size = size
        self.lastChange = lastChange
    }
}

/// Conservatively detects large, long-untouched folders in `~/Library/Application Support` and `~/Library/Containers`
/// that match no installed macOS app and no system/developer service. Always marked "Your call" and unticked.
public enum LeftoverFinder {
    public static let minIdleSeconds: TimeInterval = 90 * 86_400
    public static let minSizeBytes: Int64 = 50 * 1024 * 1024

    private static let neverSuggest: Set<String> = [
        "apple", "addressbook", "animoji", "appstore", "asksiri", "audio", "automator",
        "caches", "callhistorydb", "callhistorytransactions", "clouddocs", "com.apple",
        "configurationprofiles", "contactsd", "controlcenter", "coredata", "coredatamigration",
        "coresimulator", "crashreporter", "diskimages", "dock", " faces", "fileprovider",
        "garageband", "homed", "icloud", "icdd", "imovie", "knowledge", "launchservices",
        "llvm", "mail", "messages", "mobilesync", "music", "networkserviceproxy", "notes",
        "podcasts", " preferences", "preview", "quicklook", " reminders", "roomy", "safari",
        "screentime", "spotlight", "syncservices", "systempreferences", " ubiquity", "videosubscriptionsd",
        "google", "microsoft", "mozilla", "bravesoftware", "vivaldi", "operasoftware", "thebrowser",
        "adobe", "jetbrains", "code", "cursor", "windsurf", "xcode", "homebrew", "docker", "orbstack",
        "steam", "discord", "slack", "spotify", "telegram", "wechat", "xinwechat", "feishu", "lark",
        "ollama", "huggingface", "mineru", "conda", "pip", "npm", "pnpm", "yarn", "cargo", "rustup"
    ]

    public static func normalize(_ s: String) -> String {
        String(s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }

    /// Collects normalized app names, bundle identifiers, and vendor tokens from `/Applications`, `~/Applications`,
    /// `/System/Applications`, and Homebrew Caskroom.
    public static func installedTokens(extraAppDirectories: [String] = []) -> Set<String> {
        var tokens = Set<String>()

        func addToken(_ raw: String?) {
            guard let raw = raw, !raw.isEmpty else { return }
            let n = normalize(raw)
            if n.count >= 3 { tokens.insert(n) }
            let parts = raw.components(separatedBy: CharacterSet(charactersIn: " ._()-/,"))
            for part in parts {
                let w = normalize(part)
                if w.count >= 4 && w != "app" && w != "macos" {
                    tokens.insert(w)
                }
            }
        }

        let appDirs = [
            "/Applications",
            "/Applications/Utilities",
            "/System/Applications",
            "/System/Applications/Utilities",
            Env.join(Env.home, "Applications"),
            "/opt/homebrew/Caskroom",
            "/usr/local/Caskroom"
        ] + extraAppDirectories

        for dir in appDirs {
            guard let entries = try? FileManager.default.contentsOfDirectory(atPath: dir) else { continue }
            for entry in entries {
                let full = Env.join(dir, entry)
                if entry.hasSuffix(".app") {
                    let baseName = String(entry.dropLast(4))
                    addToken(baseName)
                    let plistPath = Env.join(full, "Contents/Info.plist")
                    if let dict = NSDictionary(contentsOfFile: plistPath) {
                        addToken(dict["CFBundleIdentifier"] as? String)
                        addToken(dict["CFBundleName"] as? String)
                        addToken(dict["CFBundleDisplayName"] as? String)
                        addToken(dict["CFBundleExecutable"] as? String)
                    }
                } else {
                    addToken(entry)
                    // Check one level deeper for suite folders (e.g. /Applications/Adobe .../*.app)
                    if let subEntries = try? FileManager.default.contentsOfDirectory(atPath: full) {
                        for sub in subEntries where sub.hasSuffix(".app") {
                            addToken(String(sub.dropLast(4)))
                            let plistPath = Env.join(full, sub, "Contents/Info.plist")
                            if let dict = NSDictionary(contentsOfFile: plistPath) {
                                addToken(dict["CFBundleIdentifier"] as? String)
                                addToken(dict["CFBundleName"] as? String)
                            }
                        }
                    }
                }
            }
        }

        return tokens
    }

    public static func belongsToInstalled(_ folderName: String, installed: Set<String>) -> Bool {
        let lower = folderName.lowercased()
        if lower.hasPrefix("com.apple.") || lower.hasPrefix("group.com.apple.") {
            return true
        }
        let n = normalize(folderName)
        if n.count < 4 { return true }
        if neverSuggest.contains(n) || neverSuggest.contains(lower) { return true }

        for token in installed where token.count >= 4 {
            if n.contains(token) || token.contains(n) {
                return true
            }
        }
        return false
    }

    private static func measureFolderAndNewestChange(_ root: String, shouldCancel: (() -> Bool)?) -> (size: Int64, newest: Date) {
        var rootStat = stat()
        guard lstat(root, &rootStat) == 0 else { return (0, .distantPast) }
        var totalSize: Int64 = 0
        var newest = SafeFs.modificationDate(rootStat)

        func walk(_ dir: String) {
            if shouldCancel?() == true { return }
            guard let dp = opendir(dir) else { return }
            defer { closedir(dp) }
            let dfd = dirfd(dp)

            while let ent = readdir(dp) {
                if shouldCancel?() == true { return }
                let name = withUnsafePointer(to: ent.pointee.d_name) {
                    $0.withMemoryRebound(to: CChar.self, capacity: Int(ent.pointee.d_namlen) + 1) {
                        String(cString: $0)
                    }
                }
                if name == "." || name == ".." { continue }
                var st = stat()
                if fstatat(dfd, name, &st, AT_SYMLINK_NOFOLLOW) != 0 { continue }
                let kind = st.st_mode & S_IFMT
                if kind == S_IFLNK { continue }

                let mod = SafeFs.modificationDate(st)
                if mod > newest { newest = mod }

                if kind == S_IFDIR {
                    walk("\(dir)/\(name)")
                } else if kind == S_IFREG {
                    totalSize += SafeFs.effectiveFileBytes(st)
                }
            }
        }

        walk(root)
        return (totalSize, newest)
    }

    public static func defaultRoots() -> [String] {
        [Env.appSupport, Env.containers]
    }

    public static func find(
        roots: [String] = defaultRoots(),
        installed: Set<String>,
        now: Date = Date(),
        shouldCancel: (() -> Bool)? = nil
    ) -> [LeftoverCandidate] {
        var found: [LeftoverCandidate] = []

        for root in roots {
            if shouldCancel?() == true { break }
            guard let trustedRoot = SafeFs.trustedPath(root),
                  let entries = try? FileManager.default.contentsOfDirectory(atPath: trustedRoot) else { continue }

            for name in entries {
                if shouldCancel?() == true { break }
                if name.hasPrefix(".") || name.hasPrefix("{") { continue }
                if belongsToInstalled(name, installed: installed) { continue }

                let full = Env.join(trustedRoot, name)
                guard (try? FileOps.guardPath(full)) != nil else { continue }
                guard let verified = SafeFs.trustedPath(full) else { continue }

                var st = stat()
                guard lstat(verified, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { continue }

                let (size, newest) = measureFolderAndNewestChange(verified, shouldCancel: shouldCancel)
                if size < minSizeBytes { continue }
                if now.timeIntervalSince(newest) < minIdleSeconds { continue }

                found.append(LeftoverCandidate(path: verified, size: size, lastChange: newest))
            }
        }

        return found.sorted { $0.size > $1.size }
    }
}
