import Foundation

/// Writes local diagnostic entries to `~/Library/Logs/Roomy/crash.log` (capped at 256 KB, boundary-trimmed).
/// Never uploads anything off this Mac.
public enum CrashLog {
    public static let maxBytes: Int64 = 256 * 1024
    public static var filePath: String = Env.join(Env.roomyLogs, "crash.log")
    public static let appVersion = "0.2.0"

    public static func write(error: String, context: String) {
        do {
            let fm = FileManager.default
            let dir = (filePath as NSString).deletingLastPathComponent
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)

            if let attrs = try? fm.attributesOfItem(atPath: filePath),
               let size = attrs[.size] as? Int64,
               size > maxBytes,
               let old = try? String(contentsOfFile: filePath, encoding: .utf8) {
                let halfIndex = old.index(old.startIndex, offsetBy: old.count / 2)
                let tail = String(old[halfIndex...])
                let trimmed: String
                if let boundary = tail.range(of: "\n===== ") {
                    trimmed = String(tail[tail.index(after: boundary.lowerBound)...])
                } else if let lineBreak = tail.firstIndex(of: "\n") {
                    trimmed = String(tail[tail.index(after: lineBreak)...])
                } else {
                    trimmed = tail
                }
                try? trimmed.write(toFile: filePath, atomically: true, encoding: .utf8)
            }

            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.dateFormat = "yyyy-MM-dd HH:mm:ss Z"

            let osVer = ProcessInfo.processInfo.operatingSystemVersionString
            let entry = """
            ===== \(fmt.string(from: Date())) · \(context)
            Roomy \(appVersion) · macOS \(osVer) · arm64/x86_64
            Args: \(ProcessInfo.processInfo.arguments.dropFirst().joined(separator: " "))
            \(error)

            """

            if fm.fileExists(atPath: filePath),
               let handle = try? FileHandle(forWritingTo: URL(fileURLWithPath: filePath)) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                if let data = entry.data(using: .utf8) {
                    try? handle.write(contentsOf: data)
                }
            } else {
                try entry.write(toFile: filePath, atomically: true, encoding: .utf8)
            }
        } catch {
            // Never throw from CrashLog
        }
    }
}
