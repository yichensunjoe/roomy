import Foundation

/// Tracks the cumulative disk space Roomy has freed on this Mac in its own small atomic JSON file.
public final class LifetimeStats {
    public static var defaultPath: String { Env.join(Env.roomySupport, "stats.json") }
    public let path: String

    private struct Payload: Codable {
        let freed: Int64
    }

    public init(path: String = LifetimeStats.defaultPath) {
        self.path = path
    }

    public var freed: Int64 {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let decoded = try? JSONDecoder().decode(Payload.self, from: data) else {
            return 0
        }
        return max(0, decoded.freed)
    }

    @discardableResult
    public func add(_ bytes: Int64) -> Int64 {
        let total = freed + max(0, bytes)
        do {
            let fm = FileManager.default
            let dir = (path as NSString).deletingLastPathComponent
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(Payload(freed: total))
            try data.write(to: URL(fileURLWithPath: path), options: .atomic)
        } catch {
            // Never let stats break a cleanup
        }
        return total
    }
}
