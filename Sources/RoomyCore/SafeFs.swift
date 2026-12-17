import Foundation
import Darwin

/// Descriptor-level POSIX/Darwin filesystem primitives that never traverse symlinks.
/// Mirrors Roomy's handle-based safety model on macOS using `lstat`, `O_NOFOLLOW`, `fcntl(F_GETPATH)`, and `unlinkat`.
public enum SafeFs {
    private static let rootSymlinkMap: [(alias: String, real: String)] = [
        ("/var/", "/private/var/"),
        ("/tmp/", "/private/tmp/"),
        ("/etc/", "/private/etc/")
    ]

    /// Expands only macOS's three standard top-level `/var`, `/tmp`, `/etc` root symlinks to `/private/...`.
    /// No other symlink anywhere on the system is ever expanded or followed.
    public static func canonicalizeSystemRootSymlink(_ raw: String) -> String {
        let trimmed = raw.count > 1 && raw.hasSuffix("/") ? String(raw.dropLast()) : raw
        if trimmed == "/var" { return "/private/var" }
        if trimmed == "/tmp" { return "/private/tmp" }
        if trimmed == "/etc" { return "/private/etc" }
        for (alias, real) in rootSymlinkMap where trimmed.hasPrefix(alias) {
            return real + trimmed.dropFirst(alias.count)
        }
        return trimmed
    }

    /// Pure lexical normalization (`.` and `..` removal without following symlinks).
    public static func lexicalNormalize(_ rawPath: String) -> String {
        var p = rawPath
        if p == "~" {
            p = Env.home
        } else if p.hasPrefix("~/") {
            p = Env.home + String(p.dropFirst(1))
        }
        if !p.hasPrefix("/") {
            let cwd = FileManager.default.currentDirectoryPath
            p = cwd + "/" + p
        }
        let parts = p.split(separator: "/", omittingEmptySubsequences: true)
        var stack: [Substring] = []
        for part in parts {
            if part == "." { continue }
            if part == ".." {
                if !stack.isEmpty { stack.removeLast() }
            } else {
                stack.append(part)
            }
        }
        let joined = "/" + stack.joined(separator: "/")
        return canonicalizeSystemRootSymlink(joined)
    }

    /// Returns the verified real path if and only if `path` exists and NEITHER the target itself
    /// NOR any ancestor directory in `path` is a symbolic link.
    public static func trustedPath(_ rawPath: String) -> String? {
        guard !rawPath.isEmpty else { return nil }
        let expected = lexicalNormalize(rawPath)
        if expected == "/" { return "/" }

        // Check every prefix component with lstat so an ancestor symlink is caught immediately.
        let components = expected.split(separator: "/", omittingEmptySubsequences: true)
        var prefix = ""
        for comp in components {
            prefix += "/" + comp
            var st = stat()
            if lstat(prefix, &st) != 0 { return nil }
            if (st.st_mode & S_IFMT) == S_IFLNK {
                return nil
            }
        }

        // Open with O_NOFOLLOW and verify kernel vnode path via fcntl(F_GETPATH).
        let fd = open(expected, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        guard let kernelPath = pathForDescriptor(fd) else { return nil }
        let normKernel = canonicalizeFirmlinkPrefix(canonicalizeSystemRootSymlink(kernelPath))
        guard normKernel == expected else { return nil }
        return expected
    }

    public static func pathForDescriptor(_ fd: Int32) -> String? {
        var buf = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fcntl(fd, F_GETPATH, &buf) == 0 else { return nil }
        let str = String(cString: buf)
        return str.count > 1 && str.hasSuffix("/") ? String(str.dropLast()) : str
    }

    /// On macOS APFS, `/System/Volumes/Data/Users/...` is firmlinked to `/Users/...`.
    private static func canonicalizeFirmlinkPrefix(_ p: String) -> String {
        let prefix = "/System/Volumes/Data/"
        guard p.hasPrefix(prefix) else { return p }
        let candidate = "/" + p.dropFirst(prefix.count)
        let firmlinkRoots = ["/Users/", "/Applications/", "/Library/", "/opt/", "/private/"]
        if firmlinkRoots.contains(where: { candidate.hasPrefix($0) || candidate == String($0.dropLast()) }) {
            return candidate
        }
        return p
    }

    public static func isInside(_ candidate: String, root: String) -> Bool {
        if root == "/" { return candidate.hasPrefix("/") }
        if candidate == root { return true }
        let prefix = root.hasSuffix("/") ? root : root + "/"
        return candidate.hasPrefix(prefix)
    }

    /// Physical allocated bytes on disk (returns 0 for evicted iCloud dataless placeholders, and caps sparse files at physical allocation).
    public static func effectiveFileBytes(_ st: stat) -> Int64 {
        if (st.st_flags & UInt32(SF_DATALESS)) != 0 {
            return 0
        }
        let logical = max(0, Int64(st.st_size))
        if st.st_blocks > 0 {
            let allocated = Int64(st.st_blocks) * 512
            return min(logical, allocated)
        }
        return logical
    }

    public static func modificationDate(_ st: stat) -> Date {
        let sec = Double(st.st_mtimespec.tv_sec) + Double(st.st_mtimespec.tv_nsec) / 1_000_000_000.0
        return Date(timeIntervalSince1970: sec)
    }

    /// Deletes a non-symlink file or an empty subdirectory strictly inside `trustedRoot` using descriptor-pinned `unlinkat`.
    public static func deleteEntry(at rawPath: String, inside trustedRoot: String, isDirectory: Bool) -> Bool {
        let full = lexicalNormalize(rawPath)
        guard isInside(full, root: trustedRoot) else { return false }

        let url = URL(fileURLWithPath: full)
        let parent = url.deletingLastPathComponent().path
        let name = url.lastPathComponent
        guard !name.isEmpty, name != ".", name != ".." else { return false }

        // When removing an empty top-level leftover folder itself (full == trustedRoot), parent is one level above trustedRoot;
        // verify parent itself is a trusted non-symlink directory.
        if full == trustedRoot {
            guard isDirectory, trustedPath(parent) == parent else { return false }
        } else {
            guard isInside(parent, root: trustedRoot) else { return false }
        }

        let dirfd = open(parent, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard dirfd >= 0 else { return false }
        defer { close(dirfd) }

        guard let rawDirKernel = pathForDescriptor(dirfd) else { return false }
        let dirKernel = canonicalizeFirmlinkPrefix(canonicalizeSystemRootSymlink(rawDirKernel))
        if full == trustedRoot {
            guard dirKernel == parent else { return false }
        } else {
            guard isInside(dirKernel, root: trustedRoot) else { return false }
        }

        var st = stat()
        guard fstatat(dirfd, name, &st, AT_SYMLINK_NOFOLLOW) == 0 else { return false }

        // Never delete or follow symbolic links, sockets, FIFOs, or device nodes.
        let kind = st.st_mode & S_IFMT
        if isDirectory {
            guard kind == S_IFDIR else { return false }
            if (st.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE)) != 0 { return false }
            return unlinkat(dirfd, name, AT_REMOVEDIR) == 0
        } else {
            guard kind == S_IFREG else { return false }
            if (st.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE)) != 0 { return false }

            // Skip files currently holding an advisory exclusive lock.
            let checkFd = openat(dirfd, name, O_RDONLY | O_NOFOLLOW | O_EXLOCK | O_NONBLOCK)
            if checkFd < 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK || errno == EBUSY {
                    return false
                }
            } else {
                close(checkFd)
            }

            // Clear user read-only mode inside cache folders (e.g. 0444 pack/cache files) if owned by current user.
            if st.st_uid == geteuid() && (st.st_mode & S_IWUSR) == 0 {
                _ = fchmodat(dirfd, name, st.st_mode | S_IWUSR, AT_SYMLINK_NOFOLLOW)
            }
            return unlinkat(dirfd, name, 0) == 0
        }
    }
}
