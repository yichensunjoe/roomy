import Foundation

public struct SemanticVersion: Comparable, Equatable, CustomStringConvertible, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(_ major: Int, _ minor: Int, _ patch: Int = 0) {
        self.major = major
        self.minor = minor
        self.patch = max(0, patch)
    }

    public var description: String { "\(major).\(minor).\(patch)" }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

/// Checks GitHub Releases (`yichensunjoe/roomy`) once on launch when enabled. Sends no device data and downloads nothing.
public enum UpdateCheck {
    public static let repoURL = "https://github.com/yichensunjoe/roomy"
    public static var releasesPage: String { repoURL + "/releases" }

    private static var latestReleaseAPIURL: URL? {
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "api.github.com"
        comps.path = "/repos/yichensunjoe/roomy/releases/latest"
        return comps.url
    }

    public static func parseTag(_ raw: String?) -> SemanticVersion? {
        guard var s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3 else { return nil }
        guard let major = Int(parts[0]), let minor = Int(parts[1]), major >= 0, minor >= 0 else { return nil }
        let patch: Int
        if parts.count == 3 {
            guard let p = Int(parts[2]), p >= 0 else { return nil }
            patch = p
        } else {
            patch = 0
        }
        return SemanticVersion(major, minor, patch)
    }

    public static func isNewer(latest: SemanticVersion, than current: SemanticVersion) -> Bool {
        latest > current
    }

    public static func checkNewerVersion(current: SemanticVersion) async -> SemanticVersion? {
        guard let url = latestReleaseAPIURL else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 8.0)
        req.setValue("Roomy-macOS/\(current.description)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  let latest = parseTag(tag),
                  isNewer(latest: latest, than: current) else {
                return nil
            }
            return latest
        } catch {
            return nil
        }
    }
}
