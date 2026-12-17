import Foundation

public struct SteamGame: Sendable, Equatable {
    public let appId: String
    public let name: String
    public let size: Int64
    public let lastPlayed: Date?
    public let installPath: String

    public init(appId: String, name: String, size: Int64, lastPlayed: Date?, installPath: String) {
        self.appId = appId
        self.name = name
        self.size = size
        self.lastPlayed = lastPlayed
        self.installPath = installPath
    }
}

/// Reads Steam's macOS library folders (`~/Library/Application Support/Steam` + external libraries). Read-only.
public enum Steam {
    private static let redistributablesAppId = "228980"

    public static func defaultRoot() -> String? {
        let path = Env.support("Steam")
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue ? path : nil
    }

    public static func libraries(steamRoot: String? = defaultRoot()) -> [String] {
        guard let root = steamRoot else { return [] }
        var libs: [String] = [root]

        let vdfPath = Env.join(root, "steamapps/libraryfolders.vdf")
        if let text = try? String(contentsOfFile: vdfPath, encoding: .utf8),
           let regex = try? NSRegularExpression(pattern: #""path"\s+"([^"]+)""#) {
            let ns = text as NSString
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let raw = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: #"\\"#, with: "/")
                libs.append(raw)
            }
        }

        var unique: [String] = []
        var seen = Set<String>()
        for lib in libs {
            let norm = SafeFs.lexicalNormalize(lib)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: norm, isDirectory: &isDir), isDir.boolValue {
                if seen.insert(norm).inserted {
                    unique.append(norm)
                }
            }
        }
        return unique
    }

    public static func games(in libraries: [String] = libraries()) -> [SteamGame] {
        var list: [SteamGame] = []

        for lib in libraries {
            let steamapps = Env.join(lib, "steamapps")
            guard let files = try? FileManager.default.contentsOfDirectory(atPath: steamapps) else { continue }
            for file in files where file.hasPrefix("appmanifest_") && file.hasSuffix(".acf") {
                let acfPath = Env.join(steamapps, file)
                guard let text = try? String(contentsOfFile: acfPath, encoding: .utf8) else { continue }

                func value(_ key: String) -> String? {
                    guard let rx = try? NSRegularExpression(pattern: "\"\(NSRegularExpression.escapedPattern(for: key))\"\\s+\"([^\"]*)\"", options: [.caseInsensitive]) else {
                        return nil
                    }
                    let ns = text as NSString
                    guard let m = rx.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
                    return ns.substring(with: m.range(at: 1))
                }

                guard let id = value("appid"),
                      let name = value("name"),
                      let installDir = value("installdir"),
                      id != redistributablesAppId else { continue }

                let installPath = Env.join(steamapps, "common", installDir)
                var isDir: ObjCBool = false
                // Ignore stale manifests whose actual game folder was already deleted.
                guard FileManager.default.fileExists(atPath: installPath, isDirectory: &isDir), isDir.boolValue else { continue }

                let size = Int64(value("SizeOnDisk") ?? "") ?? 0
                let lastPlayed: Date?
                if let lpStr = value("LastPlayed"), let ts = TimeInterval(lpStr), ts > 0 {
                    lastPlayed = Date(timeIntervalSince1970: ts)
                } else {
                    lastPlayed = nil
                }

                list.append(SteamGame(appId: id, name: name, size: size, lastPlayed: lastPlayed, installPath: installPath))
            }
        }

        // Deduplicate by appId, keeping the most recently played copy (mirrors upstream PR #31 fix).
        var grouped: [String: SteamGame] = [:]
        for game in list {
            if let existing = grouped[game.appId] {
                let eDate = existing.lastPlayed ?? .distantPast
                let nDate = game.lastPlayed ?? .distantPast
                if nDate > eDate { grouped[game.appId] = game }
            } else {
                grouped[game.appId] = game
            }
        }
        return Array(grouped.values).sorted { $0.size > $1.size }
    }
}
