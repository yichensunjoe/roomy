import Foundation

public struct CleanJob: Sendable {
    public let category: CleanupCategory
    public let items: [CleanupItem]

    public init(category: CleanupCategory, items: [CleanupItem]) {
        self.category = category
        self.items = items
    }
}

public struct CleanResult: Sendable, Equatable {
    public let freed: Int64
    public let skipped: Int64
    public let files: Int
    /// Bytes moved to macOS Trash (not counted in `freed` until Trash is emptied).
    public let trashed: Int64

    public init(freed: Int64, skipped: Int64, files: Int, trashed: Int64 = 0) {
        self.freed = freed
        self.skipped = skipped
        self.files = files
        self.trashed = trashed
    }
}

public enum Cleaner {
    public static func reviewIsDownloadsOnly(_ reviewJobs: [CleanJob]) -> Bool {
        reviewJobs.allSatisfy { $0.category.id == "installers" || $0.category.id == "downloads" }
    }

    /// Runs the selected cleanup jobs sequentially with progress callbacks.
    /// When `trashReviewItems` is true, Emptying Trash runs *first* so newly trashed review files are never immediately wiped.
    public static func run(
        jobs rawJobs: [CleanJob],
        trashReviewItems: Bool = false,
        shouldCancel: (() -> Bool)? = nil,
        onProgress: ((Double, String) -> Void)? = nil
    ) -> CleanResult {
        var jobs = rawJobs
        if trashReviewItems {
            jobs.sort { lhs, rhs in
                let lPriority = lhs.category.action == .emptyTrash ? 0 : 1
                let rPriority = rhs.category.action == .emptyTrash ? 0 : 1
                return lPriority < rPriority
            }
        }

        let totalBytes = max(1, jobs.reduce(Int64(0)) { acc, j in
            acc + j.items.reduce(Int64(0)) { $0 + $1.size }
        })

        var doneBytes: Int64 = 0
        var freedBytes: Int64 = 0
        var skippedBytes: Int64 = 0
        var trashedBytes: Int64 = 0
        var fileCount = 0

        for job in jobs {
            if shouldCancel?() == true { break }
            let stepLabel = S.cleaningCategory(job.category.title)
            onProgress?(Double(doneBytes) / Double(totalBytes), stepLabel)

            if job.category.action == .emptyTrash {
                let targetSize = job.items.reduce(Int64(0)) { $0 + $1.size }
                let r = FileOps.emptyUserTrash(shouldCancel: shouldCancel)
                freedBytes += r.freed
                filesAdd(&fileCount, r.files)
                skippedBytes += max(0, targetSize - r.freed)
                doneBytes += targetSize
                onProgress?(Double(doneBytes) / Double(totalBytes), stepLabel)
                continue
            }

            guard job.category.action == .delete else { continue }
            let useTrash = trashReviewItems && job.category.safety == .review
            let userOwnedOnly = (job.category.id == "temp")

            for item in job.items {
                if shouldCancel?() == true { break }
                var got: Int64 = 0

                for path in item.paths {
                    do {
                        if useTrash && (item.isFile || item.wholeFolder) {
                            let r = try FileOps.trash(path, minAge: item.minAge)
                            trashedBytes += r.freed
                            got += r.freed
                            filesAdd(&fileCount, r.files)
                        } else {
                            let r = try FileOps.delete(
                                path,
                                minAge: item.minAge,
                                onlyOwnedByCurrentUser: userOwnedOnly,
                                shouldCancel: shouldCancel
                            )
                            freedBytes += r.freed
                            got += r.freed
                            filesAdd(&fileCount, r.files)
                            if item.wholeFolder {
                                FileOps.removeIfEmpty(path)
                            }
                        }
                    } catch {
                        // Protected or inaccessible path: skip safely
                    }
                }

                skippedBytes += max(0, item.size - got)
                doneBytes += item.size
                onProgress?(min(1.0, Double(doneBytes) / Double(totalBytes)), stepLabel)
            }
        }

        onProgress?(1.0, S.allDone)
        return CleanResult(freed: freedBytes, skipped: skippedBytes, files: fileCount, trashed: trashedBytes)
    }

    private static func filesAdd(_ target: inout Int, _ delta: Int) {
        target += max(0, delta)
    }
}
