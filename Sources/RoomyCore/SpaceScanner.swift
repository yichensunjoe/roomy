import Foundation
import Darwin

public final class SpaceNode: @unchecked Sendable {
    public var name: String
    public let fullPath: String
    public weak var parent: SpaceNode?
    public var fileBytes: Int64 = 0
    public var fileCount: Int = 0
    public var size: Int64 = 0
    public var children: [SpaceNode] = []

    public init(name: String, fullPath: String, parent: SpaceNode? = nil) {
        self.name = name
        self.fullPath = fullPath
        self.parent = parent
    }
}

public struct BigFile: Sendable, Equatable, Identifiable {
    public var id: String { fullPath }
    public let fullPath: String
    public let size: Int64

    public init(fullPath: String, size: Int64) {
        self.fullPath = fullPath
        self.size = size
    }
}

/// Concurrent read-only macOS disk tree scanner.
/// Handles APFS root + `/System/Volumes/Data` firmlinks without double-counting, skips external mount points when scanning `/`,
/// and never follows symbolic links.
public final class SpaceScanner: @unchecked Sendable {
    public static let maxBigFiles = 40

    private let lock = NSLock()
    private var _files: Int64 = 0
    private var _bytes: Int64 = 0
    private var _bigFloor: Int64 = 50 * 1024 * 1024
    private var _big: [BigFile] = []

    public init() {}

    public var scannedFiles: Int64 {
        lock.lock(); defer { lock.unlock() }; return _files
    }

    public var scannedBytes: Int64 {
        lock.lock(); defer { lock.unlock() }; return _bytes
    }

    public var bigFiles: [BigFile] {
        lock.lock()
        defer { lock.unlock() }
        return Array(_big.sorted { $0.size > $1.size }.prefix(Self.maxBigFiles))
    }

    /// Virtual or duplicate mount prefixes on macOS root `/` that must be skipped to prevent double-counting firmlinks or hanging.
    private static let rootSkipPaths: Set<String> = [
        "/System/Volumes",
        "/dev",
        "/net",
        "/home",
        "/Network"
    ]

    public func scan(root rawRoot: String, shouldCancel: (() -> Bool)? = nil) -> SpaceNode {
        let normRoot = rawRoot == "/" ? "/" : SafeFs.lexicalNormalize(rawRoot)
        let allowedDevs = Self.allowedDevices(for: normRoot)
        let rootNode = SpaceNode(name: normRoot, fullPath: normRoot)
        scanNode(rootNode, depth: 0, isRootScan: normRoot == "/", allowedDevs: allowedDevs, shouldCancel: shouldCancel)
        return rootNode
    }

    private static func allowedDevices(for root: String) -> Set<dev_t> {
        var devs = Set<dev_t>()
        var st = stat()
        if lstat(root, &st) == 0 {
            devs.insert(st.st_dev)
        }
        if root == "/" {
            // On macOS Catalina+, /Users, /Applications, /Library, /private, /opt live on the APFS Data volume via firmlinks.
            var dataSt = stat()
            if lstat("/System/Volumes/Data", &dataSt) == 0 {
                devs.insert(dataSt.st_dev)
            }
        }
        return devs
    }

    private func scanNode(
        _ node: SpaceNode,
        depth: Int,
        isRootScan: Bool,
        allowedDevs: Set<dev_t>,
        shouldCancel: (() -> Bool)?
    ) {
        if shouldCancel?() == true { return }
        guard let dp = opendir(node.fullPath) else { return }

        var subdirs: [SpaceNode] = []
        var localBytes: Int64 = 0
        var localFiles: Int = 0
        var localBig: [BigFile] = []

        let dfd = dirfd(dp)
        let currentFloor: Int64 = { lock.lock(); defer { lock.unlock() }; return _bigFloor }()

        while let ent = readdir(dp) {
            if shouldCancel?() == true { break }
            let name = withUnsafePointer(to: ent.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(ent.pointee.d_namlen) + 1) {
                    String(cString: $0)
                }
            }
            if name == "." || name == ".." { continue }

            var st = stat()
            if fstatat(dfd, name, &st, AT_SYMLINK_NOFOLLOW) != 0 { continue }
            let kind = st.st_mode & S_IFMT
            if kind == S_IFLNK { continue } // Never follow symlinks

            if !allowedDevs.isEmpty && !allowedDevs.contains(st.st_dev) {
                // Crossed onto a separate mounted external drive or DMG
                continue
            }

            let childPath = node.fullPath == "/" ? "/\(name)" : "\(node.fullPath)/\(name)"

            if kind == S_IFDIR {
                if isRootScan && Self.rootSkipPaths.contains(childPath) { continue }
                if isRootScan && node.fullPath == "/Volumes" { continue }
                subdirs.append(SpaceNode(name: name, fullPath: childPath, parent: node))
            } else if kind == S_IFREG {
                let len = SafeFs.effectiveFileBytes(st)
                localBytes += len
                localFiles += 1
                if len >= currentFloor {
                    localBig.append(BigFile(fullPath: childPath, size: len))
                }
            }
        }
        closedir(dp)

        node.fileBytes = localBytes
        node.fileCount = localFiles
        recordProgress(files: Int64(localFiles), bytes: localBytes, bigCandidates: localBig)

        if depth < 2 && subdirs.count > 1 {
            DispatchQueue.concurrentPerform(iterations: subdirs.count) { idx in
                if shouldCancel?() == true { return }
                self.scanNode(subdirs[idx], depth: depth + 1, isRootScan: isRootScan, allowedDevs: allowedDevs, shouldCancel: shouldCancel)
            }
        } else {
            for sub in subdirs {
                if shouldCancel?() == true { break }
                scanNode(sub, depth: depth + 1, isRootScan: isRootScan, allowedDevs: allowedDevs, shouldCancel: shouldCancel)
            }
        }

        subdirs.sort { $0.size > $1.size }
        node.children = subdirs
        node.size = localBytes + subdirs.reduce(Int64(0)) { $0 + $1.size }
    }

    private func recordProgress(files: Int64, bytes: Int64, bigCandidates: [BigFile]) {
        lock.lock()
        defer { lock.unlock() }
        _files += files
        _bytes += bytes
        if !bigCandidates.isEmpty {
            for b in bigCandidates where b.size >= _bigFloor {
                _big.append(b)
            }
            if _big.count > Self.maxBigFiles * 2 {
                _big.sort { $0.size > $1.size }
                _big.removeSubrange(Self.maxBigFiles..<_big.count)
                if let last = _big.last {
                    _bigFloor = max(_bigFloor, last.size)
                }
            }
        }
    }
}
