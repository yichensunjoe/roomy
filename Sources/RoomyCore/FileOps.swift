import Foundation
import Darwin

public struct DeleteResult: Sendable, Equatable {
    public var freed: Int64
    public var files: Int
    public var failed: Int

    public init(freed: Int64 = 0, files: Int = 0, failed: Int = 0) {
        self.freed = freed
        self.files = files
        self.failed = failed
    }
}

public enum ProtectedPathError: Error, LocalizedError {
    case refused(String)

    public var errorDescription: String? {
        switch self {
        case .refused(let p):
            return "Refusing to clean protected macOS or personal location: \(p)"
        }
    }
}

/// Measuring, deleting, and trashing with strict macOS folder guardrails.
public enum FileOps {
    /// Directories that must NEVER be passed as a deletion target themselves.
    private static var exactProtected: Set<String> {
        let h = SafeFs.lexicalNormalize(Env.home)
        let list: [String] = [
            "/", "/System", "/Library", "/Applications", "/Users", "/Volumes",
            "/usr", "/bin", "/sbin", "/etc", "/private", "/private/etc", "/private/var", "/private/tmp",
            "/dev", "/opt", "/cores",
            h,
            (h as NSString).deletingLastPathComponent,
            Env.join(h, "Applications"),
            Env.join(h, "Desktop"),
            Env.join(h, "Documents"),
            Env.join(h, "Downloads"),
            Env.join(h, "Movies"),
            Env.join(h, "Music"),
            Env.join(h, "Pictures"),
            Env.join(h, "Public"),
            Env.join(h, "Library"),
            Env.join(h, "Library/Application Support"),
            Env.join(h, "Library/Caches"),
            Env.join(h, "Library/Containers"),
            Env.join(h, "Library/Group Containers"),
            Env.join(h, "Library/Preferences"),
            Env.join(h, "Library/Developer"),
            Env.join(h, "Library/Logs"),
            Env.join(h, ".Trash")
        ]
        return Set(list.map(SafeFs.lexicalNormalize))
    }

    /// Sensitive personal/system vaults where neither the root NOR any child inside may ever be touched by Roomy.
    private static var subtreeProtected: [String] {
        let h = SafeFs.lexicalNormalize(Env.home)
        return [
            "/System",
            "/usr",
            "/bin",
            "/sbin",
            "/private/etc",
            Env.join(h, "Desktop"),
            Env.join(h, "Documents"),
            Env.join(h, "Movies"),
            Env.join(h, "Music"),
            Env.join(h, "Pictures"),
            Env.join(h, "Library/Keychains"),
            Env.join(h, "Library/Mail"),
            Env.join(h, "Library/Messages"),
            Env.join(h, "Library/Application Support/MobileSync"), // iOS local backups
            Env.join(h, "Library/Mobile Documents"),               // iCloud Drive
            Env.join(h, "Library/Photos"),
            Env.join(h, "Library/Calendars"),
            Env.join(h, "Library/Contacts"),
            Env.join(h, "Library/Notes"),
            Env.join(h, "Library/Safari"),                         // Bookmarks & history (caches live in ~/Library/Caches/com.apple.Safari)
            Env.join(h, ".ssh"),
            Env.join(h, ".gnupg")
        ].map(SafeFs.lexicalNormalize)
    }

    /// Runtime socket/lock folders inside macOS temp directories that must never be entered or deleted.
    private static let protectedTempDirNames: Set<String> = [
        ".x11-unix", ".font-unix", ".xim-unix", ".ice-unix", "TemporaryItems"
    ]

    private static func isRuntimeProtectedDirName(_ name: String) -> Bool {
        let lower = name.lowercased()
        if protectedTempDirNames.contains(lower) || name == "TemporaryItems" { return true }
        if lower.hasPrefix("com.apple.launchd") || lower.hasPrefix("ssh-") { return true }
        return false
    }

    /// Last line of defence: throws if `path` is a drive root, top-level personal/system folder, or inside a personal vault.
    public static func guardPath(_ rawPath: String) throws {
        let norm = SafeFs.lexicalNormalize(rawPath)
        if norm.count <= 1 || exactProtected.contains(norm) {
            throw ProtectedPathError.refused(rawPath)
        }
        for vault in subtreeProtected where SafeFs.isInside(norm, root: vault) {
            throw ProtectedPathError.refused(rawPath)
        }
    }

    public static func exists(_ path: String) -> Bool {
        var st = stat()
        return lstat(SafeFs.lexicalNormalize(path), &st) == 0 && (st.st_mode & S_IFMT) != S_IFLNK
    }

    private static func cutoffDate(_ minAge: TimeInterval?) -> Date {
        if let age = minAge { return Date().addingTimeInterval(-age) }
        return Date.distantFuture
    }

    /// Measures real non-symlink files at `path` older than `minAge`. Read-only.
    public static func measure(
        _ path: String,
        minAge: TimeInterval? = nil,
        shouldCancel: (() -> Bool)? = nil
    ) -> (bytes: Int64, files: Int) {
        guard let root = SafeFs.trustedPath(path) else { return (0, 0) }
        let cutoff = cutoffDate(minAge)

        var rootStat = stat()
        guard lstat(root, &rootStat) == 0 else { return (0, 0) }
        let kind = rootStat.st_mode & S_IFMT
        if kind == S_IFLNK { return (0, 0) }

        if kind == S_IFREG {
            let mod = SafeFs.modificationDate(rootStat)
            return mod <= cutoff ? (SafeFs.effectiveFileBytes(rootStat), 1) : (0, 0)
        }
        guard kind == S_IFDIR else { return (0, 0) }

        var totalBytes: Int64 = 0
        var totalFiles = 0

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
                let entryKind = st.st_mode & S_IFMT
                if entryKind == S_IFLNK { continue } // Never follow symlinks

                if entryKind == S_IFDIR {
                    if isRuntimeProtectedDirName(name) { continue }
                    walk(dir == "/" ? "/\(name)" : "\(dir)/\(name)")
                } else if entryKind == S_IFREG {
                    if SafeFs.modificationDate(st) <= cutoff {
                        totalBytes += SafeFs.effectiveFileBytes(st)
                        totalFiles += 1
                    }
                }
            }
        }

        walk(root)
        return (totalBytes, totalFiles)
    }

    /// Deletes a single file or the contents of a directory (keeping `path` directory itself).
    /// Enforces `guardPath`, refuses symlinks at any level, skips in-use/locked files, and tidies empty subfolders.
    public static func delete(
        _ path: String,
        minAge: TimeInterval? = nil,
        onlyOwnedByCurrentUser: Bool = false,
        shouldCancel: (() -> Bool)? = nil
    ) throws -> DeleteResult {
        try guardPath(path)
        guard let root = SafeFs.trustedPath(path) else { return DeleteResult() }
        try guardPath(root)

        let cutoff = cutoffDate(minAge)
        let myUid = geteuid()

        var rootStat = stat()
        guard lstat(root, &rootStat) == 0 else { return DeleteResult() }
        let kind = rootStat.st_mode & S_IFMT

        if kind == S_IFREG {
            if onlyOwnedByCurrentUser && rootStat.st_uid != myUid { return DeleteResult() }
            if SafeFs.modificationDate(rootStat) > cutoff { return DeleteResult() }
            let len = SafeFs.effectiveFileBytes(rootStat)
            return SafeFs.deleteEntry(at: root, inside: root, isDirectory: false)
                ? DeleteResult(freed: len, files: 1, failed: 0)
                : DeleteResult(freed: 0, files: 0, failed: 1)
        }
        guard kind == S_IFDIR else { return DeleteResult() }

        var filesToDelete: [(path: String, bytes: Int64)] = []
        var subdirs: [String] = []

        func collect(_ dir: String) {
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
                let entryKind = st.st_mode & S_IFMT
                if entryKind == S_IFLNK { continue }

                let childPath = dir == "/" ? "/\(name)" : "\(dir)/\(name)"
                if entryKind == S_IFDIR {
                    if isRuntimeProtectedDirName(name) { continue }
                    if !onlyOwnedByCurrentUser || st.st_uid == myUid {
                        subdirs.append(childPath)
                    }
                    collect(childPath)
                } else if entryKind == S_IFREG {
                    if onlyOwnedByCurrentUser && st.st_uid != myUid { continue }
                    if SafeFs.modificationDate(st) <= cutoff {
                        filesToDelete.append((childPath, SafeFs.effectiveFileBytes(st)))
                    }
                }
            }
        }

        collect(root)

        var freed: Int64 = 0
        var ok = 0
        var failed = 0

        for item in filesToDelete {
            if shouldCancel?() == true { break }
            if SafeFs.deleteEntry(at: item.path, inside: root, isDirectory: false) {
                freed += item.bytes
                ok += 1
            } else {
                failed += 1
            }
        }

        // Remove now-empty subdirectories deepest-first, never removing `root` itself.
        for dir in subdirs.sorted(by: { $0.count > $1.count }) {
            _ = SafeFs.deleteEntry(at: dir, inside: root, isDirectory: true)
        }

        return DeleteResult(freed: freed, files: ok, failed: failed)
    }

    /// Removes `path` itself only if it is empty, trusted, and not protected.
    public static func removeIfEmpty(_ path: String) {
        guard let real = SafeFs.trustedPath(path) else { return }
        guard (try? guardPath(real)) != nil else { return }
        _ = SafeFs.deleteEntry(at: real, inside: real, isDirectory: true)
    }

    /// Moves a single file or whole folder to macOS Trash (`~/.Trash`) with Finder restore support.
    public static func trash(_ path: String, minAge: TimeInterval? = nil) throws -> DeleteResult {
        try guardPath(path)
        guard let real = SafeFs.trustedPath(path) else { return DeleteResult() }
        try guardPath(real)

        var st = stat()
        guard lstat(real, &st) == 0 else { return DeleteResult() }
        let kind = st.st_mode & S_IFMT
        if kind == S_IFLNK { return DeleteResult() }

        if kind == S_IFREG {
            if SafeFs.modificationDate(st) > cutoffDate(minAge) { return DeleteResult() }
            let len = SafeFs.effectiveFileBytes(st)
            do {
                try FileManager.default.trashItem(at: URL(fileURLWithPath: real), resultingItemURL: nil)
                return DeleteResult(freed: len, files: 1, failed: 0)
            } catch {
                return DeleteResult(freed: 0, files: 0, failed: 1)
            }
        } else if kind == S_IFDIR {
            let (bytes, count) = measure(real, minAge: nil)
            do {
                try FileManager.default.trashItem(at: URL(fileURLWithPath: real), resultingItemURL: nil)
                return DeleteResult(freed: bytes, files: max(1, count), failed: 0)
            } catch {
                return DeleteResult(freed: 0, files: 0, failed: 1)
            }
        }
        return DeleteResult()
    }

    /// Empties `~/.Trash` contents safely without deleting `~/.Trash` itself or following symlinks.
    public static func emptyUserTrash(shouldCancel: (() -> Bool)? = nil) -> DeleteResult {
        guard let trashRoot = SafeFs.trustedPath(Env.trash) else { return DeleteResult() }
        guard let dp = opendir(trashRoot) else { return DeleteResult() }
        defer { closedir(dp) }
        let dfd = dirfd(dp)

        var topEntries: [(name: String, path: String, isDir: Bool, isSymlink: Bool, bytes: Int64)] = []
        while let ent = readdir(dp) {
            let name = withUnsafePointer(to: ent.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(ent.pointee.d_namlen) + 1) {
                    String(cString: $0)
                }
            }
            if name == "." || name == ".." || name == ".DS_Store" { continue }
            var st = stat()
            if fstatat(dfd, name, &st, AT_SYMLINK_NOFOLLOW) != 0 { continue }
            let kind = st.st_mode & S_IFMT
            let childPath = "\(trashRoot)/\(name)"
            topEntries.append((
                name: name,
                path: childPath,
                isDir: kind == S_IFDIR,
                isSymlink: kind == S_IFLNK,
                bytes: kind == S_IFREG ? SafeFs.effectiveFileBytes(st) : 0
            ))
        }

        var freed: Int64 = 0
        var files = 0
        var failed = 0

        for entry in topEntries {
            if shouldCancel?() == true { break }
            if entry.isSymlink {
                // Unlink the symlink entry in Trash itself, NEVER its target.
                if unlinkat(dfd, entry.name, 0) == 0 { files += 1 } else { failed += 1 }
            } else if entry.isDir {
                if let r = try? delete(entry.path, minAge: nil, shouldCancel: shouldCancel) {
                    freed += r.freed
                    files += r.files
                    failed += r.failed
                    _ = SafeFs.deleteEntry(at: entry.path, inside: trashRoot, isDirectory: true)
                } else {
                    failed += 1
                }
            } else {
                if SafeFs.deleteEntry(at: entry.path, inside: trashRoot, isDirectory: false) {
                    freed += entry.bytes
                    files += 1
                } else {
                    failed += 1
                }
            }
        }
        return DeleteResult(freed: freed, files: files, failed: failed)
    }
}
