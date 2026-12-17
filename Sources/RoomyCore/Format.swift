import Foundation

public enum Format {
    private static let units = ["B", "KB", "MB", "GB", "TB"]

    /// Formats byte counts using 1024-based binary units (KB/MB/GB/TB) with Roomy's 1023.5 step-up rule
    /// so values that would round to "1024 MB" display cleanly as "1 GB".
    public static func bytes(_ count: Int64) -> String {
        if count <= 0 { return "0 B" }
        var v = Double(count)
        var i = 0
        while v >= 1023.5 && i < units.count - 1 {
            v /= 1024.0
            i += 1
        }
        let num: String
        if i == 0 || v >= 100.0 {
            num = String(format: "%.0f", v)
        } else if v >= 10.0 {
            num = trimTrailingZeros(String(format: "%.1f", v))
        } else {
            num = trimTrailingZeros(String(format: "%.2f", v))
        }
        return "\(num) \(units[i])"
    }

    private static func trimTrailingZeros(_ s: String) -> String {
        guard s.contains(".") else { return s }
        var out = s
        while out.hasSuffix("0") { out.removeLast() }
        if out.hasSuffix(".") { out.removeLast() }
        return out
    }

    public static func ago(_ when: Date, now: Date = Date()) -> String {
        let days = now.timeIntervalSince(when) / 86_400.0
        if days < 1.0 { return S.today }
        if days < 2.0 { return S.yesterday }
        if days < 14.0 { return S.agoDays(Int(days)) }
        if days < 60.0 { return S.agoWeeks(Int(days / 7.0)) }
        if days < 365.0 { return S.agoMonths(Int(days / 30.0)) }
        return S.agoYears(max(1, Int(days / 365.0)))
    }
}
