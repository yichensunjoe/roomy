import Foundation

public enum Safety: String, Codable, Sendable {
    case safe
    case review
}

public enum CleanAction: String, Codable, Sendable {
    /// Delete files (for cache folders: delete contents, keep the folder itself unless wholeFolder is set).
    case delete
    /// Empty the macOS user Trash (~/.Trash).
    case emptyTrash
    /// Hand off to Steam's native uninstaller (`steam://uninstall/<appid>`).
    case steamUninstall
    /// Run `xcrun simctl delete unavailable` to remove obsolete Xcode simulator devices.
    case deleteUnavailableSimulators
}

public struct CleanupItem: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var name: String
    public var paths: [String]
    public var size: Int64
    public var fileCount: Int
    public var isFile: Bool
    /// When true, remove (or move to Trash) the folder itself rather than only its contents.
    public var wholeFolder: Bool
    public var detail: String?
    public var minAge: TimeInterval?
    public var appId: String?
    public var customAction: CleanAction?

    public var primaryPath: String { paths.first ?? "" }

    public init(
        id: UUID = UUID(),
        name: String,
        paths: [String],
        size: Int64,
        fileCount: Int = 0,
        isFile: Bool = false,
        wholeFolder: Bool = false,
        detail: String? = nil,
        minAge: TimeInterval? = nil,
        appId: String? = nil,
        customAction: CleanAction? = nil
    ) {
        self.id = id
        self.name = name
        self.paths = paths
        self.size = size
        self.fileCount = fileCount
        self.isFile = isFile
        self.wholeFolder = wholeFolder
        self.detail = detail
        self.minAge = minAge
        self.appId = appId
        self.customAction = customAction
    }
}

public struct CleanupCategory: Identifiable, Sendable, Equatable {
    public let id: String
    public var title: String
    public var description: String
    /// SF Symbol name on macOS
    public var symbol: String
    public var safety: Safety
    public var action: CleanAction
    public var selectedByDefault: Bool
    public var showItems: Bool
    public var blockedByPermission: Bool
    public var note: String?
    public var items: [CleanupItem]

    public var size: Int64 {
        items.reduce(0) { $0 + $1.size }
    }

    public init(
        id: String,
        title: String,
        description: String,
        symbol: String,
        safety: Safety = .safe,
        action: CleanAction = .delete,
        selectedByDefault: Bool = false,
        showItems: Bool = true,
        blockedByPermission: Bool = false,
        note: String? = nil,
        items: [CleanupItem] = []
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.symbol = symbol
        self.safety = safety
        self.action = action
        self.selectedByDefault = selectedByDefault
        self.showItems = showItems
        self.blockedByPermission = blockedByPermission
        self.note = note
        self.items = items
    }
}

public enum Catalog {
    public static func create(_ id: String) -> CleanupCategory {
        switch id {
        case "trash":
            return CleanupCategory(
                id: id, title: S.catTrash, description: S.catTrashDesc,
                symbol: "trash", safety: .safe, action: .emptyTrash,
                selectedByDefault: true, showItems: false
            )
        case "temp":
            return CleanupCategory(
                id: id, title: S.catTemp, description: S.catTempDesc,
                symbol: "clock.arrow.circlepath", safety: .safe, action: .delete,
                selectedByDefault: true
            )
        case "browser":
            return CleanupCategory(
                id: id, title: S.catBrowser, description: S.catBrowserDesc,
                symbol: "globe", safety: .safe, action: .delete,
                selectedByDefault: true
            )
        case "apps":
            return CleanupCategory(
                id: id, title: S.catApps, description: S.catAppsDesc,
                symbol: "square.grid.2x2", safety: .safe, action: .delete,
                selectedByDefault: true
            )
        case "devtools":
            return CleanupCategory(
                id: id, title: S.catDevTools, description: S.catDevToolsDesc,
                symbol: "shippingbox.and.arrow.backward", safety: .safe, action: .delete,
                selectedByDefault: true
            )
        case "xcode":
            return CleanupCategory(
                id: id, title: S.catXcode, description: S.catXcodeDesc,
                symbol: "hammer", safety: .safe, action: .delete,
                selectedByDefault: true
            )
        case "logs":
            return CleanupCategory(
                id: id, title: S.catLogs, description: S.catLogsDesc,
                symbol: "ladybug", safety: .safe, action: .delete,
                selectedByDefault: true
            )
        case "shaders":
            return CleanupCategory(
                id: id, title: S.catShaders, description: S.catShadersDesc,
                symbol: "sparkles", safety: .safe, action: .delete,
                selectedByDefault: false
            )
        case "xcode_review":
            return CleanupCategory(
                id: id, title: S.catXcodeReview, description: S.catXcodeReviewDesc,
                symbol: "iphone.and.arrow.forward", safety: .review, action: .delete,
                selectedByDefault: false
            )
        case "installers":
            return CleanupCategory(
                id: id, title: S.catInstallers, description: S.catInstallersDesc,
                symbol: "opticaldiscdrive", safety: .review, action: .delete,
                selectedByDefault: false
            )
        case "downloads":
            return CleanupCategory(
                id: id, title: S.catDownloads, description: S.catDownloadsDesc,
                symbol: "arrow.down.circle", safety: .review, action: .delete,
                selectedByDefault: false
            )
        case "games":
            return CleanupCategory(
                id: id, title: S.catGames, description: S.catGamesDesc,
                symbol: "gamecontroller", safety: .review, action: .steamUninstall,
                selectedByDefault: false
            )
        case "leftovers":
            return CleanupCategory(
                id: id, title: S.catLeftovers, description: S.catLeftoversDesc,
                symbol: "folder.badge.questionmark", safety: .review, action: .delete,
                selectedByDefault: false
            )
        default:
            fatalError("Unknown category id: \(id)")
        }
    }
}
