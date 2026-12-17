import Foundation

public enum SpaceReport {
    public static let maxDepth = 5
    public static let minFolderSize: Int64 = 500 * 1024 * 1024

    public static func build(
        root: SpaceNode,
        rootPath: String,
        bigFiles: [BigFile],
        driveTotal: Int64?,
        driveFree: Int64?,
        when: Date = Date(),
        title: String = S.reportTitle,
        foldersHeading: String = S.reportFolders,
        filesHeading: String = S.reportFiles
    ) -> String {
        var lines: [String] = []
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm"

        lines.append("\(title) · \(rootPath) · \(fmt.string(from: when))")
        if let total = driveTotal, let free = driveFree {
            let used = max(0, total - free)
            lines.append("\(Format.bytes(used)) used of \(Format.bytes(total)), \(Format.bytes(free)) free")
        }
        lines.append("Folders shown down to \(maxDepth) levels and \(Format.bytes(minFolderSize)) or more.")
        lines.append("")

        lines.append(foldersHeading)
        lines.append(String(repeating: "-", count: max(8, foldersHeading.count)))

        func walk(_ node: SpaceNode, depth: Int) {
            let bigChildren = node.children.filter { $0.size >= minFolderSize }.sorted { $0.size > $1.size }
            for child in bigChildren {
                let sizeCol = leftPad(Format.bytes(child.size), width: 10)
                let indent = String(repeating: " ", count: depth * 2)
                lines.append("\(sizeCol)  \(indent)\(child.fullPath)")
                if depth + 1 < maxDepth {
                    walk(child, depth: depth + 1)
                }
            }
        }
        walk(root, depth: 0)
        lines.append("")

        lines.append(filesHeading)
        lines.append(String(repeating: "-", count: max(8, filesHeading.count)))
        for f in bigFiles.sorted(by: { $0.size > $1.size }) {
            let sizeCol = leftPad(Format.bytes(f.size), width: 10)
            if let hint = DiskLabel.describe(f.fullPath) {
                lines.append("\(sizeCol)  \(f.fullPath)  [\(hint)]")
            } else {
                lines.append("\(sizeCol)  \(f.fullPath)")
            }
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private static func leftPad(_ s: String, width: Int) -> String {
        if s.count >= width { return s }
        return String(repeating: " ", count: width - s.count) + s
    }
}
