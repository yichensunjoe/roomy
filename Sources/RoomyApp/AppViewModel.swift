import SwiftUI
import AppKit
import RoomyCore

public enum AppScreenState: Equatable {
    case home
    case scanning
    case results
    case cleaning
    case done
}

public enum ResultsTab: Equatable {
    case cleanup
    case spaceMap
}

public enum ScanStepProgressState: Equatable {
    case pending
    case active
    case done
}

@MainActor
public final class DriveViewModel: ObservableObject, @preconcurrency Identifiable {
    public var id: String { snapshot.root }
    @Published public private(set) var snapshot: VolumeSnapshot

    public init(_ snapshot: VolumeSnapshot) {
        self.snapshot = snapshot
    }

    public func update(_ snapshot: VolumeSnapshot) {
        self.snapshot = snapshot
    }

    public var root: String { snapshot.root }
    public var title: String {
        snapshot.isSystem ? snapshot.name : "\(snapshot.name) (\(snapshot.root))"
    }
    public var shortTitle: String { snapshot.name }
    public var total: Int64 { snapshot.totalBytes }
    public var free: Int64 { snapshot.freeBytes }
    public var used: Int64 { snapshot.usedBytes }
    public var usedFraction: Double { snapshot.usedFraction }

    public var subtitle: String {
        let purge = snapshot.purgeableBytes > (512 * 1024 * 1024) ? Format.bytes(snapshot.purgeableBytes) : nil
        return S.driveCapacity(Format.bytes(total), purgeable: purge)
    }
    public var freeNumber: String { Format.bytes(free) }
    public var freeRest: String { S.freeOf(Format.bytes(total)) }
    public var freeShort: String { S.freeBytes(Format.bytes(free)) }
    public var usedText: String { S.usedAmount(Format.bytes(used)) }
    public var percentText: String { S.percentFull(Int((usedFraction * 100.0).rounded())) }

    public var statusText: String {
        if usedFraction >= 0.90 { return S.almostFull }
        if usedFraction >= 0.75 { return S.gettingFull }
        return S.lookingGood
    }
    public var statusColor: Color {
        if usedFraction >= 0.90 { return RoomyTheme.danger }
        if usedFraction >= 0.75 { return RoomyTheme.warn }
        return RoomyTheme.accent
    }
    public var statusBg: Color {
        if usedFraction >= 0.90 { return RoomyTheme.dangerSoft }
        if usedFraction >= 0.75 { return RoomyTheme.warnSoft }
        return RoomyTheme.accentSoft
    }
    public var barColor: Color {
        if usedFraction >= 0.90 { return RoomyTheme.danger }
        if usedFraction >= 0.75 { return RoomyTheme.warn }
        return RoomyTheme.text
    }
}

@MainActor
public final class ScanStepViewModel: ObservableObject, Identifiable {
    public let id: String
    public let title: String
    @Published public var state: ScanStepProgressState = .pending
    @Published public var sizeText: String = ""

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }

    public func finish(with category: CleanupCategory?) {
        if let c = category {
            if c.blockedByPermission {
                sizeText = S.badgePermission
            } else if c.size > 0 {
                sizeText = Format.bytes(c.size)
            } else {
                sizeText = S.nothing
            }
        } else {
            sizeText = S.nothing
        }
        state = .done
    }
}

@MainActor
public final class ItemViewModel: ObservableObject, @preconcurrency Identifiable {
    public var id: UUID { model.id }
    public let model: CleanupItem
    public unowned let parent: CategoryViewModel
    @Published public var isSelected: Bool {
        didSet {
            if oldValue != isSelected && !suppressNotify {
                parent.itemSelectionDidChange()
            }
        }
    }
    private var suppressNotify = false

    public init(model: CleanupItem, parent: CategoryViewModel, selected: Bool) {
        self.model = model
        self.parent = parent
        self.isSelected = selected
    }

    public func setSilently(_ value: Bool) {
        suppressNotify = true
        isSelected = value
        suppressNotify = false
    }

    public var name: String { model.name }
    public var detail: String { model.detail ?? "" }
    public var sizeText: String { Format.bytes(model.size) }
    public var isSteam: Bool { parent.isSteam }
    public var selectable: Bool { parent.itemsSelectable }

    public func reveal() {
        SystemAccess.revealInFinder(model.primaryPath)
    }

    public func uninstallInSteam() {
        guard let appId = model.appId, !appId.isEmpty, appId != "0" else { return }
        SystemAccess.openURL("steam://uninstall/\(appId)")
    }
}

@MainActor
public final class CategoryViewModel: ObservableObject, @preconcurrency Identifiable {
    public static let maxCollapsedVisible = 40
    public var id: String { model.id }
    public let model: CleanupCategory
    public unowned let owner: MainViewModel

    @Published public var items: [ItemViewModel] = []
    @Published public var isExpanded: Bool = false
    @Published public var showAllItems: Bool = false

    public init(model: CleanupCategory, owner: MainViewModel) {
        self.model = model
        self.owner = owner
        let canPick = !model.blockedByPermission && model.size > 0 && (model.action == .delete || model.action == .emptyTrash)
        let defaultSel = model.selectedByDefault && canPick
        self.items = model.items.map { ItemViewModel(model: $0, parent: self, selected: defaultSel) }
    }

    public var title: String { model.title }
    public var description: String { model.description }
    public var symbol: String { model.symbol }
    public var note: String? { model.note }
    public var isSafe: Bool { model.safety == .safe }
    public var isBlocked: Bool { model.blockedByPermission }
    public var isSteam: Bool { model.action == .steamUninstall }
    public var canSelect: Bool {
        !model.blockedByPermission && model.size > 0 && (model.action == .delete || model.action == .emptyTrash)
    }
    public var itemsSelectable: Bool { canSelect && items.count > 1 }
    public var showItemList: Bool { model.showItems && !items.isEmpty }
    public var hasDetails: Bool { showItemList || isBlocked }

    public var visibleItems: [ItemViewModel] {
        showAllItems ? items : Array(items.prefix(Self.maxCollapsedVisible))
    }
    public var canToggleMore: Bool {
        showItemList && items.count > Self.maxCollapsedVisible
    }
    public var toggleMoreText: String {
        showAllItems ? S.showFewerItems : S.moreItems(items.count - Self.maxCollapsedVisible)
    }

    public var size: Int64 { model.size }
    public var sizeText: String { isBlocked ? "—" : Format.bytes(size) }

    public var badgeText: String {
        if isBlocked { return S.badgePermission }
        return isSafe ? S.badgeSafe : S.badgeYourCall
    }
    public var badgeFg: Color {
        if isBlocked { return RoomyTheme.muted }
        return isSafe ? RoomyTheme.accent : RoomyTheme.warn
    }
    public var badgeBg: Color {
        if isBlocked { return RoomyTheme.mutedSoft }
        return isSafe ? RoomyTheme.accentSoft : RoomyTheme.warnSoft
    }

    public var selectionState: CheckSelectionState {
        guard canSelect, !items.isEmpty else { return .unchecked }
        let selectedCount = items.filter(\.isSelected).count
        if selectedCount == 0 { return .unchecked }
        if selectedCount == items.count { return .checked }
        return .mixed
    }

    public func toggleCategorySelection() {
        guard canSelect else { return }
        let target = selectionState != .checked
        for item in items { item.setSilently(target) }
        objectWillChange.send()
        owner.recalculateSelection()
    }

    public func itemSelectionDidChange() {
        objectWillChange.send()
        owner.recalculateSelection()
    }

    public var selectedSize: Int64 {
        guard canSelect else { return 0 }
        return items.filter(\.isSelected).reduce(Int64(0)) { $0 + $1.model.size }
    }

    public var selectedItems: [CleanupItem] {
        items.filter(\.isSelected).map(\.model)
    }
}

public struct SpaceRowItem: Identifiable {
    public let id = UUID()
    public let name: String
    public let fullPath: String?
    public let size: Int64
    public let parentSize: Int64
    public let fractionOfMax: Double
    public let symbol: String
    public let symbolColor: Color
    public let barColor: Color
    public let canDrillDown: Bool
    public let canReveal: Bool
    public let targetNode: SpaceNode?

    public var sizeText: String { Format.bytes(size) }
    public var percentText: String {
        guard parentSize > 0 else { return "" }
        let pct = Int((Double(size) * 100.0 / Double(parentSize)).rounded())
        return "\(pct)%"
    }
}

public struct CrumbItem: Identifiable {
    public let id = UUID()
    public let name: String
    public let isFirst: Bool
    public let node: SpaceNode
}

public struct BigFileRowItem: Identifiable {
    public var id: String { file.fullPath }
    public let file: BigFile
    public let name: String
    public let hint: String
    public let sizeText: String

    public init(_ file: BigFile) {
        self.file = file
        self.name = (file.fullPath as NSString).lastPathComponent
        let folder = (file.fullPath as NSString).deletingLastPathComponent
        self.hint = DiskLabel.describe(file.fullPath) ?? folder
        self.sizeText = Format.bytes(file.size)
    }
}

@MainActor
public final class SpaceMapViewModel: ObservableObject {
    public unowned let owner: MainViewModel
    @Published public var selectedDriveRoot: String = "/"
    @Published public private(set) var isScanning = false
    @Published public private(set) var hasData = false
    @Published public private(set) var progressText = ""
    @Published public private(set) var currentSizeText = ""
    @Published public private(set) var rows: [SpaceRowItem] = []
    @Published public private(set) var crumbs: [CrumbItem] = []
    @Published public private(set) var bigFiles: [BigFileRowItem] = []
    @Published public private(set) var canGoUp = false
    @Published public var hoveredRowId: UUID?

    private var rootNode: SpaceNode?
    private var currentNode: SpaceNode?
    private var mappedDrive: DriveViewModel?
    private var unseenBytes: Int64 = 0

    public init(owner: MainViewModel) {
        self.owner = owner
    }

    public var currentFolderPath: String? {
        guard let cur = currentNode else { return nil }
        return cur.parent == nil ? (mappedDrive?.root ?? cur.fullPath) : cur.fullPath
    }

    public func ensureScanned() {
        if !hasData && !isScanning {
            Task { await scan() }
        }
    }

    public func selectDrive(_ drive: DriveViewModel) {
        guard !isScanning else { return }
        selectedDriveRoot = drive.root
        Task { await scan(drive: drive) }
    }

    public func loadDemoImmediately() {
        guard let drive = owner.systemDrive else { return }
        selectedDriveRoot = drive.root
        let root = DemoData.spaceTree()
        root.name = drive.shortTitle
        rootNode = root
        mappedDrive = drive
        unseenBytes = max(0, drive.used - root.size)
        bigFiles = DemoData.bigFiles().map(BigFileRowItem.init)
        navigate(to: root)
        hasData = true
    }

    public func scan(drive explicitDrive: DriveViewModel? = nil) async {
        guard !isScanning else { return }
        guard let drive = explicitDrive ?? owner.volumes.first(where: { $0.root == selectedDriveRoot }) ?? owner.systemDrive else {
            return
        }
        selectedDriveRoot = drive.root
        isScanning = true
        let hadPrevious = rootNode != nil
        hasData = false
        progressText = S.starting

        defer { isScanning = false }

        if owner.isDemo {
            for i in 1...8 {
                let count = i * 42_180
                let countStr = NumberFormatter.localizedString(from: NSNumber(value: count), number: .decimal)
                let b = Int64(Double(i) * 52.4 * Double(1 << 30))
                progressText = "\(countStr) \(Loc.files(count)) · \(Format.bytes(b))"
                try? await Task.sleep(nanoseconds: 90_000_000)
            }
            loadDemoImmediately()
            return
        }

        let scanner = SpaceScanner()
        let rootPath = drive.root

        let progressTask = Task { @MainActor in
            while !Task.isCancelled {
                let files = Int(scanner.scannedFiles)
                let bytes = scanner.scannedBytes
                let countStr = NumberFormatter.localizedString(from: NSNumber(value: files), number: .decimal)
                self.progressText = "\(countStr) \(Loc.files(files)) · \(Format.bytes(bytes))"
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
        }

        let scannedRoot = await Task.detached(priority: .userInitiated) {
            scanner.scan(root: rootPath)
        }.value
        progressTask.cancel()

        scannedRoot.name = drive.shortTitle
        rootNode = scannedRoot
        mappedDrive = drive
        unseenBytes = max(0, drive.used - scannedRoot.size)
        bigFiles = scanner.bigFiles.map(BigFileRowItem.init)
        navigate(to: scannedRoot)
        hasData = true
        if !hasData && hadPrevious {
            hasData = true
        }
    }

    public func navigate(to node: SpaceNode) {
        currentNode = node
        let atRoot = (node.parent == nil)
        let denom = max(1, atRoot ? (node.size + unseenBytes) : node.size)

        var built: [SpaceRowItem] = []
        for child in node.children.filter({ $0.size > 0 }).prefix(80) {
            built.append(SpaceRowItem(
                name: child.name,
                fullPath: child.fullPath,
                size: child.size,
                parentSize: denom,
                fractionOfMax: 0,
                symbol: "folder.fill",
                symbolColor: RoomyTheme.accent2,
                barColor: RoomyTheme.text,
                canDrillDown: !child.children.isEmpty || child.fileCount > 0,
                canReveal: true,
                targetNode: child
            ))
        }

        if node.fileBytes > 0 {
            let countStr = NumberFormatter.localizedString(from: NSNumber(value: node.fileCount), number: .decimal)
            let label = atRoot ? S.systemFilesRoot : S.filesInFolder(countStr)
            built.append(SpaceRowItem(
                name: label,
                fullPath: node.fullPath,
                size: node.fileBytes,
                parentSize: denom,
                fractionOfMax: 0,
                symbol: "doc.on.doc",
                symbolColor: RoomyTheme.muted,
                barColor: RoomyTheme.muted,
                canDrillDown: false,
                canReveal: true,
                targetNode: nil
            ))
        }

        if atRoot && unseenBytes > (1 << 30) {
            built.append(SpaceRowItem(
                name: S.lockedSystemFiles,
                fullPath: nil,
                size: unseenBytes,
                parentSize: denom,
                fractionOfMax: 0,
                symbol: "lock.shield",
                symbolColor: RoomyTheme.faint,
                barColor: RoomyTheme.faint,
                canDrillDown: false,
                canReveal: false,
                targetNode: nil
            ))
        }

        built.sort { $0.size > $1.size }
        let maxRow = max(1, built.first?.size ?? 1)
        rows = built.map { r in
            SpaceRowItem(
                name: r.name,
                fullPath: r.fullPath,
                size: r.size,
                parentSize: r.parentSize,
                fractionOfMax: max(0.008, Double(r.size) / Double(maxRow)),
                symbol: r.symbol,
                symbolColor: r.symbolColor,
                barColor: r.barColor,
                canDrillDown: r.canDrillDown,
                canReveal: r.canReveal,
                targetNode: r.targetNode
            )
        }

        var chain: [SpaceNode] = []
        var cursor: SpaceNode? = node
        while let c = cursor {
            chain.insert(c, at: 0)
            cursor = c.parent
        }
        crumbs = chain.enumerated().map { idx, n in
            CrumbItem(name: n.name, isFirst: idx == 0, node: n)
        }

        currentSizeText = Format.bytes(node.size)
        canGoUp = node.parent != nil
    }

    public func goUp() {
        if let parent = currentNode?.parent {
            navigate(to: parent)
        }
    }

    public func copyPath(_ path: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
        owner.showToast(S.pathCopied)
    }

    public func exportReport() {
        guard let root = rootNode, let drive = mappedDrive else { return }
        let panel = NSSavePanel()
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let safeName = drive.shortTitle.replacingOccurrences(of: " ", with: "-").lowercased()
        panel.nameFieldStringValue = "roomy-space-report-\(safeName)-\(fmt.string(from: Date())).txt"
        panel.allowedContentTypes = [.plainText]

        guard panel.runModal() == .OK, let url = panel.url else { return }
        let report = SpaceReport.build(
            root: root,
            rootPath: drive.root,
            bigFiles: bigFiles.map(\.file),
            driveTotal: drive.total,
            driveFree: drive.free
        )
        do {
            try report.write(to: url, atomically: true, encoding: .utf8)
            owner.showToast(S.reportSaved)
            SystemAccess.revealInFinder(url.path)
        } catch {
            owner.showToast(error.localizedDescription)
        }
    }
}

@MainActor
public final class MainViewModel: ObservableObject {
    public let isDemo: Bool
    public let preferencesStore = PreferencesStore()
    public let lifetimeStats = LifetimeStats()

    @Published public var preferences: Preferences
    @Published public var state: AppScreenState = .home
    @Published public var activeTab: ResultsTab = .cleanup

    @Published public var volumes: [DriveViewModel] = []
    @Published public var scanSteps: [ScanStepViewModel] = []
    @Published public var categories: [CategoryViewModel] = []

    @Published public var scanFoundBytes: Int64 = 0
    @Published public var selectedTotalBytes: Int64 = 0
    @Published public var lifetimeFreedBytes: Int64 = 0
    @Published public var availableUpdateVersion: String?

    // Cleaning & Done state
    @Published public var cleanProgress: Double = 0
    @Published public var cleanStepText: String = ""
    @Published public var freedBytes: Int64 = 0
    @Published public var skippedBytes: Int64 = 0
    @Published public var trashedBytes: Int64 = 0
    @Published public var beforeFraction: Double = 0
    @Published public var afterFraction: Double = 0
    @Published public var beforeText: String = ""
    @Published public var afterText: String = ""
    @Published public var beforeColor: Color = RoomyTheme.warn
    @Published public var doneSubtitle: String = ""

    // Confirm Modal
    @Published public var confirmVisible = false
    @Published public var confirmTitle = ""
    @Published public var confirmBody = ""
    @Published public var confirmYesLabel = ""
    private var confirmContinuation: CheckedContinuation<Bool, Never>?

    // Settings & Toast
    @Published public var showSettings = false {
        didSet {
            if showSettings {
                settingsForm = SettingsFormModel(vm: self)
            }
        }
    }
    @Published public var settingsForm: SettingsFormModel?
    @Published public var toastText = ""
    @Published public var toastVisible = false
    private var toastGeneration = 0

    public lazy var spaceMap = SpaceMapViewModel(owner: self)
    public var onPreferencesApplied: ((Preferences) -> Void)?

    private var busy = false
    private var demoFreedDelta: Int64 = 0

    public init(demo: Bool = false) {
        self.isDemo = demo
        let loaded = demo ? Preferences() : preferencesStore.load()
        self.preferences = loaded
        Loc.overrideLanguage = loaded.language
        self.lifetimeFreedBytes = demo ? 68_400_000_000 : lifetimeStats.freed
        refreshVolumes()
    }

    public var systemDrive: DriveViewModel? {
        volumes.first(where: { $0.snapshot.isSystem }) ?? volumes.first
    }

    public var otherDrives: [DriveViewModel] {
        guard let sys = systemDrive else { return [] }
        return volumes.filter { $0.id != sys.id }
    }

    public func refreshVolumes() {
        let snaps = isDemo ? DemoData.volumes(freedDelta: demoFreedDelta) : Env.mountedVolumes()
        var next: [DriveViewModel] = []
        for snap in snaps {
            if let existing = volumes.first(where: { $0.root == snap.root }) {
                existing.update(snap)
                next.append(existing)
            } else {
                next.append(DriveViewModel(snap))
            }
        }
        volumes = next
    }

    public func checkUpdatesOnLaunch() async {
        guard !isDemo && preferences.checkForUpdates else { return }
        let current = SemanticVersion(0, 2, 0)
        if let newer = await UpdateCheck.checkNewerVersion(current: current) {
            availableUpdateVersion = newer.description
        }
    }

    // MARK: - Scan

    public func startScan() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        let steps = Scanner.steps
        scanSteps = steps.map { ScanStepViewModel(id: $0.id, title: $0.title) }
        scanFoundBytes = 0
        activeTab = .cleanup
        state = .scanning

        let ctx = ScanContext(hasFullDiskAccess: isDemo ? true : SystemAccess.hasFullDiskAccess())
        var foundCategories: [CleanupCategory] = []

        for (index, step) in steps.enumerated() {
            let row = scanSteps[index]
            row.state = .active
            let start = ContinuousClock.now

            let cat: CleanupCategory?
            if isDemo {
                cat = DemoData.category(step.id)
            } else {
                cat = await Task.detached(priority: .userInitiated) {
                    step.run(ctx)
                }.value
            }

            let minDelayMs: Int64 = isDemo ? 140 : 65
            let elapsed = start.duration(to: .now)
            let elapsedMs = elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000
            if elapsedMs < minDelayMs {
                try? await Task.sleep(nanoseconds: UInt64(minDelayMs - elapsedMs) * 1_000_000)
            }

            row.finish(with: cat)
            if let cat = cat {
                foundCategories.append(cat)
                if cat.safety == .safe && !cat.blockedByPermission {
                    scanFoundBytes += cat.size
                }
            }
        }

        buildCategoryViewModels(from: foundCategories)
        try? await Task.sleep(nanoseconds: 250_000_000)
        state = .results
    }

    public func populateDemoStateForScreenshot(screen: AppScreenState, tab: ResultsTab = .cleanup) {
        refreshVolumes()
        let cats = Scanner.steps.compactMap { DemoData.category($0.id) }
        scanSteps = Scanner.steps.enumerated().map { idx, s in
            let vm = ScanStepViewModel(id: s.id, title: s.title)
            if idx < 7 {
                vm.finish(with: DemoData.category(s.id))
            } else if idx == 7 {
                vm.state = .active
            }
            return vm
        }
        scanFoundBytes = cats.prefix(7).filter { $0.safety == .safe }.reduce(0) { $0 + $1.size }
        buildCategoryViewModels(from: cats)
        if let xcodeCat = categories.first(where: { $0.id == "devtools" }) {
            xcodeCat.isExpanded = true
        }
        spaceMap.loadDemoImmediately()
        activeTab = tab

        if screen == .done {
            let sys = systemDrive
            beforeFraction = sys?.usedFraction ?? 0.95
            beforeColor = RoomyTheme.danger
            beforeText = S.freeBytes("21.8 GB")
            freedBytes = 41_900_000_000
            demoFreedDelta = freedBytes
            refreshVolumes()
            afterFraction = systemDrive?.usedFraction ?? 0.87
            afterText = S.freeBytes(Format.bytes(systemDrive?.free ?? 63_700_000_000))
            doneSubtitle = S.driveNowFree("Macintosh HD", Format.bytes(systemDrive?.free ?? 63_700_000_000))
        }
        state = screen
    }

    private func buildCategoryViewModels(from list: [CleanupCategory]) {
        let shown = list.filter { $0.blockedByPermission || $0.size > 0 }
        let ordered = shown.filter { $0.safety == .safe && !$0.blockedByPermission }.sorted { $0.size > $1.size }
            + shown.filter { $0.blockedByPermission }
            + shown.filter { $0.safety == .review && !$0.blockedByPermission }.sorted { $0.size > $1.size }
        categories = ordered.map { CategoryViewModel(model: $0, owner: self) }
        recalculateSelection()
    }

    public var safeTotalBytes: Int64 {
        categories.filter { $0.isSafe && $0.canSelect }.reduce(0) { $0 + $1.size }
    }

    public var reviewTotalBytes: Int64 {
        categories.filter { !$0.isSafe && !$0.isBlocked }.reduce(0) { $0 + $1.size }
    }

    public var reviewSummaryText: String {
        reviewTotalBytes > 0 ? S.plusMore(Format.bytes(reviewTotalBytes)) : S.everythingFound
    }

    public var showPermissionBanner: Bool {
        !isDemo && (!SystemAccess.hasFullDiskAccess() || categories.contains(where: \.isBlocked))
    }

    public var cleanButtonTitle: String {
        selectedTotalBytes > 0 ? S.cleanUpAmount(Format.bytes(selectedTotalBytes)) : S.pickSomething
    }

    public func recalculateSelection() {
        selectedTotalBytes = categories.reduce(0) { $0 + $1.selectedSize }
    }

    // MARK: - Clean

    public func startClean() async {
        guard !busy else { return }
        let jobs = categories
            .filter(\.canSelect)
            .map { CleanJob(category: $0.model, items: $0.selectedItems) }
            .filter { !$0.items.isEmpty }
        guard !jobs.isEmpty else { return }

        let latestPrefs = isDemo ? preferences : preferencesStore.load()
        let useTrash = latestPrefs.trashReviewItems

        let reviewJobs = jobs.filter { $0.category.safety == .review }
        let reviewItems = reviewJobs.flatMap(\.items)
        if !reviewItems.isEmpty {
            let totalReviewBytes = reviewItems.reduce(Int64(0)) { $0 + $1.size }
            let summary = S.pickedSummary(
                count: reviewItems.count,
                size: Format.bytes(totalReviewBytes),
                downloadsOnly: Cleaner.reviewIsDownloadsOnly(reviewJobs)
            )
            let approved: Bool
            if useTrash {
                approved = await requestConfirmation(
                    title: S.moveToTrashTitle,
                    body: summary + " " + S.moveToTrashWarning,
                    yesLabel: S.moveToTrash
                )
            } else {
                approved = await requestConfirmation(
                    title: S.deleteForGoodTitle,
                    body: summary + " " + S.deleteWarning,
                    yesLabel: S.deletePermanently
                )
            }
            guard approved else { return }
        }

        busy = true
        defer { busy = false }

        let sys = systemDrive
        beforeFraction = sys?.usedFraction ?? 0
        beforeColor = sys?.barColor ?? RoomyTheme.warn
        beforeText = sys.map { S.freeBytes(Format.bytes($0.free)) } ?? ""
        cleanProgress = 0
        cleanStepText = S.gettingStarted
        state = .cleaning

        let result: CleanResult
        if isDemo {
            let total = jobs.reduce(Int64(0)) { $0 + $1.items.reduce(0) { $0 + $1.size } }
            var done: Int64 = 0
            for job in jobs {
                cleanStepText = S.cleaningCategory(job.category.title)
                done += job.items.reduce(0) { $0 + $1.size }
                cleanProgress = Double(done) / Double(max(1, total))
                try? await Task.sleep(nanoseconds: 240_000_000)
            }
            let demoTrashed = useTrash ? reviewItems.reduce(Int64(0)) { $0 + $1.size } : 0
            let demoFreed = max(0, total - demoTrashed)
            demoFreedDelta += demoFreed
            result = CleanResult(freed: demoFreed, skipped: 0, files: 42_180, trashed: demoTrashed)
        } else {
            result = await Task.detached(priority: .userInitiated) {
                Cleaner.run(jobs: jobs, trashReviewItems: useTrash, onProgress: { fraction, step in
                    Task { @MainActor in
                        self.cleanProgress = fraction
                        self.cleanStepText = step
                    }
                })
            }.value
            try? await Task.sleep(nanoseconds: 350_000_000)
        }

        freedBytes = result.freed
        skippedBytes = result.skipped
        trashedBytes = result.trashed
        if result.freed > 0 {
            if isDemo {
                lifetimeFreedBytes += result.freed
            } else {
                lifetimeFreedBytes = lifetimeStats.add(result.freed)
            }
        }

        refreshVolumes()
        if let updatedSys = systemDrive {
            afterFraction = updatedSys.usedFraction
            afterText = S.freeBytes(Format.bytes(updatedSys.free))
            doneSubtitle = S.driveNowFree(updatedSys.shortTitle, Format.bytes(updatedSys.free))
        }
        state = .done
    }

    public func goHome() {
        refreshVolumes()
        state = .home
    }

    // MARK: - Share Card

    public func makeShareCardData() -> ShareCardData {
        ShareCardData(
            freedText: Format.bytes(freedBytes > 0 ? freedBytes : trashedBytes),
            subtitle: doneSubtitle,
            beforeFraction: beforeFraction,
            afterFraction: afterFraction,
            beforeText: beforeText,
            afterText: afterText,
            beforeColor: beforeColor
        )
    }

    public func shareResultCard() {
        let view = ShareCardView(data: makeShareCardData())
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            return
        }

        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([nsImage])

        if !isDemo {
            let dir = Env.join(Env.pictures, "Roomy")
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd-HHmmss"
            let outPath = Env.join(dir, "roomy-freed-\(fmt.string(from: Date())).png")
            try? png.write(to: URL(fileURLWithPath: outPath))
        }
        showToast(S.shareCopiedToast)
    }

    // MARK: - Settings

    public func applyPreferences(_ updated: Preferences) throws {
        let norm = updated.normalized()
        if !isDemo {
            try preferencesStore.save(norm)
        }
        Loc.overrideLanguage = norm.language
        preferences = norm
        refreshVolumes()
        onPreferencesApplied?(norm)
    }

    // MARK: - Confirm Dialog & Toast

    public func requestConfirmation(title: String, body: String, yesLabel: String) async -> Bool {
        if let pending = confirmContinuation {
            confirmContinuation = nil
            pending.resume(returning: false)
        }
        confirmTitle = title
        confirmBody = body
        confirmYesLabel = yesLabel
        confirmVisible = true

        return await withCheckedContinuation { cont in
            self.confirmContinuation = cont
        }
    }

    public func resolveConfirmation(_ accepted: Bool) {
        confirmVisible = false
        if let pending = confirmContinuation {
            confirmContinuation = nil
            pending.resume(returning: accepted)
        }
    }

    public func showToast(_ message: String) {
        toastText = message
        toastGeneration += 1
        let gen = toastGeneration
        withAnimation(.easeOut(duration: 0.18)) {
            toastVisible = true
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_400_000_000)
            if self.toastGeneration == gen {
                withAnimation(.easeIn(duration: 0.2)) {
                    self.toastVisible = false
                }
            }
        }
    }
}
