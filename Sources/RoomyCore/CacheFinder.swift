import Foundation
import Darwin

public enum CacheFinder {
    private static let chromiumDirNames: Set<String> = ["Cache", "Code Cache", "GPUCache"]

    /// Finds embedded Chromium/Electron cache folders inside an app support directory:
    /// `"Cache"`, `"Code Cache"`, and `"GPUCache"` sitting next to each other (or `"Cache/Cache_Data"`).
    /// Matching that exact layout guarantees only embedded web caches are selected, never user data named "cache".
    public static func chromiumCachesUnder(_ root: String, maxDepth: Int = 5) -> [String] {
        guard let trustedRoot = SafeFs.trustedPath(root) else { return [] }
        var found: [String] = []

        func walk(_ dir: String, depth: Int) {
            if depth > maxDepth { return }
            guard let dp = opendir(dir) else { return }
            defer { closedir(dp) }
            let dfd = dirfd(dp)

            var childDirs: [String] = []
            while let ent = readdir(dp) {
                let name = withUnsafePointer(to: ent.pointee.d_name) {
                    $0.withMemoryRebound(to: CChar.self, capacity: Int(ent.pointee.d_namlen) + 1) {
                        String(cString: $0)
                    }
                }
                if name == "." || name == ".." { continue }
                var st = stat()
                if fstatat(dfd, name, &st, AT_SYMLINK_NOFOLLOW) != 0 { continue }
                if (st.st_mode & S_IFMT) == S_IFDIR {
                    childDirs.append(name)
                }
            }

            let childSet = Set(childDirs)
            let hasSiblingIndicator = childSet.contains("Code Cache") || childSet.contains("GPUCache")

            for name in childDirs.sorted() {
                let full = "\(dir)/\(name)"
                if chromiumDirNames.contains(name) {
                    let hasCacheData = name == "Cache" && FileOps.exists("\(full)/Cache_Data")
                    if hasSiblingIndicator || hasCacheData {
                        if !found.contains(where: { SafeFs.isInside(full, root: $0) }) {
                            found.append(full)
                        }
                        continue
                    }
                }
                walk(full, depth: depth + 1)
            }
        }

        walk(trustedRoot, depth: 1)
        return found
    }
}
