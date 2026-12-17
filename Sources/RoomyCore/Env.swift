import Foundation

public struct VolumeSnapshot: Sendable, Equatable, Identifiable {
    public var id: String { root }
    public let root: String
    public let name: String
    public let totalBytes: Int64
    /// Available capacity matching Finder / macOS Storage (includes APFS purgeable space when reported).
    public let freeBytes: Int64
    /// Immediately unallocated APFS free bytes without purgeable reclamation.
    public let rawFreeBytes: Int64
    public let isSystem: Bool

    public init(root: String, name: String, totalBytes: Int64, freeBytes: Int64, rawFreeBytes: Int64, isSystem: Bool) {
        self.root = root
        self.name = name
        self.totalBytes = totalBytes
        self.freeBytes = freeBytes
        self.rawFreeBytes = rawFreeBytes
        self.isSystem = isSystem
    }

    public var usedBytes: Int64 { max(0, totalBytes - freeBytes) }
    public var purgeableBytes: Int64 { max(0, freeBytes - rawFreeBytes) }
    public var usedFraction: Double { totalBytes > 0 ? min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes))) : 0 }
}

public enum Env {
    public static let home: String = FileManager.default.homeDirectoryForCurrentUser.path
    public static let library: String = join(home, "Library")
    public static let caches: String = join(library, "Caches")
    public static let appSupport: String = join(library, "Application Support")
    public static let containers: String = join(library, "Containers")
    public static let groupContainers: String = join(library, "Group Containers")
    public static let logs: String = join(library, "Logs")
    public static let developer: String = join(library, "Developer")
    public static let downloads: String = join(home, "Downloads")
    public static let pictures: String = join(home, "Pictures")
    public static let trash: String = join(home, ".Trash")
    public static let roomySupport: String = join(appSupport, "Roomy")
    public static let roomyLogs: String = join(logs, "Roomy")

    public static var userTemp: String {
        let raw = NSTemporaryDirectory()
        return SafeFs.canonicalizeSystemRootSymlink(raw.hasSuffix("/") && raw.count > 1 ? String(raw.dropLast()) : raw)
    }

    public static func join(_ base: String, _ parts: String...) -> String {
        parts.reduce(URL(fileURLWithPath: base)) { $0.appendingPathComponent($1) }.path
    }

    public static func cache(_ parts: String...) -> String {
        parts.reduce(URL(fileURLWithPath: caches)) { $0.appendingPathComponent($1) }.path
    }

    public static func support(_ parts: String...) -> String {
        parts.reduce(URL(fileURLWithPath: appSupport)) { $0.appendingPathComponent($1) }.path
    }

    public static func container(_ bundleID: String, _ parts: String...) -> String {
        let root = URL(fileURLWithPath: containers).appendingPathComponent(bundleID).appendingPathComponent("Data")
        return parts.reduce(root) { $0.appendingPathComponent($1) }.path
    }

    public static func dev(_ parts: String...) -> String {
        parts.reduce(URL(fileURLWithPath: developer)) { $0.appendingPathComponent($1) }.path
    }

    /// Queries mounted user-visible volumes on macOS, skipping hidden internal APFS helper partitions (/System/Volumes/*).
    public static func mountedVolumes() -> [VolumeSnapshot] {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeIsBrowsableKey,
            .volumeIsLocalKey,
            .volumeIsReadOnlyKey
        ]
        guard let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: [.skipHiddenVolumes]) else {
            return fallbackRootVolume()
        }

        var list: [VolumeSnapshot] = []
        var seenRoots = Set<String>()

        for url in urls {
            let path = url.path
            // Skip internal APFS partitions, recovery/preboot/VM, disk image mounts that are read-only installers, and /dev
            if path.hasPrefix("/System/Volumes/") || path.hasPrefix("/private/") || path == "/dev" {
                continue
            }
            guard let vals = try? url.resourceValues(forKeys: keys) else { continue }
            let isRoot = (path == "/")
            if !isRoot {
                // Skip read-only mounted .dmg installer volumes so we don't list temporary DMG mounts as drives to clean
                if vals.volumeIsReadOnly == true { continue }
                if vals.volumeIsLocal == false { continue }
            }
            guard let total = vals.volumeTotalCapacity, total > 0 else { continue }
            let rawFree = Int64(vals.volumeAvailableCapacity ?? 0)
            let importantFree = vals.volumeAvailableCapacityForImportantUsage ?? rawFree
            let effectiveFree = min(Int64(total), max(rawFree, importantFree))
            let name = vals.volumeName ?? (isRoot ? "Macintosh HD" : url.lastPathComponent)

            if seenRoots.insert(path).inserted {
                list.append(VolumeSnapshot(
                    root: path,
                    name: name,
                    totalBytes: Int64(total),
                    freeBytes: effectiveFree,
                    rawFreeBytes: rawFree,
                    isSystem: isRoot
                ))
            }
        }

        if !list.contains(where: { $0.isSystem }) {
            list.insert(contentsOf: fallbackRootVolume(), at: 0)
        }
        return list.sorted { lhs, rhs in
            if lhs.isSystem != rhs.isSystem { return lhs.isSystem }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private static func fallbackRootVolume() -> [VolumeSnapshot] {
        let rootURL = URL(fileURLWithPath: "/")
        let vals = try? rootURL.resourceValues(forKeys: [
            .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey
        ])
        let total = Int64(vals?.volumeTotalCapacity ?? 0)
        let raw = Int64(vals?.volumeAvailableCapacity ?? 0)
        let imp = vals?.volumeAvailableCapacityForImportantUsage ?? raw
        return [VolumeSnapshot(
            root: "/",
            name: vals?.volumeName ?? "Macintosh HD",
            totalBytes: total,
            freeBytes: max(raw, imp),
            rawFreeBytes: raw,
            isSystem: true
        )]
    }
}
