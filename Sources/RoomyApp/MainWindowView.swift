import SwiftUI
import AppKit
import RoomyCore

public struct MainWindowView: View {
    @ObservedObject public var vm: MainViewModel

    public init(vm: MainViewModel) {
        self.vm = vm
    }

    public var body: some View {
        ZStack {
            RoomyTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Divider().overlay(RoomyTheme.line.opacity(0.6))

                ZStack {
                    switch vm.state {
                    case .home:
                        HomeSectionView(vm: vm)
                    case .scanning:
                        ScanningSectionView(vm: vm)
                    case .results:
                        ResultsSectionView(vm: vm)
                    case .cleaning:
                        CleaningSectionView(vm: vm)
                    case .done:
                        DoneSectionView(vm: vm)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .ignoresSafeArea(.container, edges: .top)
            .disabled(vm.confirmVisible)

            if vm.confirmVisible {
                confirmOverlay
            }

            if vm.toastVisible {
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(RoomyTheme.accent)
                        Text(vm.toastText)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(RoomyTheme.text)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(RoomyTheme.surface2.opacity(0.96))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(RoomyTheme.line, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                    .padding(.bottom, 86)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $vm.showSettings) {
            if let form = vm.settingsForm {
                SettingsView(form: form)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            // Leave comfortable room when embedded with standard macOS traffic lights
            LogoMarkView(size: 20)
            Text("Roomy")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(RoomyTheme.text)
            if vm.isDemo {
                Text("DEMO")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(RoomyTheme.warn)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6).fill(RoomyTheme.warnSoft))
            }
            Spacer()
            Button {
                vm.showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(RoomyTheme.muted)
                    .frame(width: 32, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.clear))
            }
            .buttonStyle(.plain)
            .help(S.settingsTitle)
        }
        .padding(.leading, 80)
        .padding(.trailing, 16)
        .frame(height: 44)
    }

    private var confirmOverlay: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture {
                    vm.resolveConfirmation(false)
                }

            VStack(alignment: .leading, spacing: 0) {
                Text(vm.confirmTitle)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(RoomyTheme.text)

                Text(vm.confirmBody)
                    .font(.system(size: 13.5))
                    .foregroundStyle(RoomyTheme.muted)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .padding(.bottom, 22)

                HStack(spacing: 10) {
                    Spacer()
                    Button(S.cancel) {
                        vm.resolveConfirmation(false)
                    }
                    .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 18, verticalPadding: 10))
                    .keyboardShortcut(.cancelAction)

                    Button(vm.confirmYesLabel) {
                        vm.resolveConfirmation(true)
                    }
                    .buttonStyle(RoomyPrimaryButtonStyle(horizontalPadding: 20, verticalPadding: 10))
                    .keyboardShortcut(.defaultAction)
                }
            }
            .frame(width: 460)
            .roomyCard(cornerRadius: 18, padding: 26, fill: RoomyTheme.surface2)
            .shadow(color: .black.opacity(0.5), radius: 24, y: 10)
        }
    }
}

// MARK: - 1. Home

private struct HomeSectionView: View {
    @ObservedObject var vm: MainViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(S.heroTitle)
                .font(.system(size: 42, weight: .bold))
                .foregroundStyle(RoomyTheme.text)

            Text(S.heroSubtitle)
                .font(.system(size: 16))
                .foregroundStyle(RoomyTheme.muted)
                .padding(.top, 10)
                .padding(.bottom, 28)

            if let sys = vm.systemDrive {
                SystemDriveCard(drive: sys)
            }

            if !vm.otherDrives.isEmpty {
                HStack(spacing: 12) {
                    ForEach(vm.otherDrives) { drive in
                        ExternalDriveCard(drive: drive)
                    }
                }
                .padding(.top, 12)
            }

            HStack(spacing: 18) {
                Button {
                    Task { await vm.startScan() }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14, weight: .bold))
                        Text(S.scanMyMac)
                    }
                }
                .buttonStyle(RoomyPrimaryButtonStyle(horizontalPadding: 24, verticalPadding: 13))

                Text(S.scanHint)
                    .font(.system(size: 13))
                    .foregroundStyle(RoomyTheme.faint)
            }
            .padding(.top, 28)

            if vm.lifetimeFreedBytes >= (1 << 20) {
                Text(S.lifetimeFreed(Format.bytes(vm.lifetimeFreedBytes)))
                    .font(.system(size: 13))
                    .foregroundStyle(RoomyTheme.faint)
                    .padding(.top, 20)
            }

            if let ver = vm.availableUpdateVersion {
                Button {
                    SystemAccess.openURL(UpdateCheck.releasesPage)
                } label: {
                    Text(S.updateAvailable(ver))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(RoomyTheme.accent)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: 780, alignment: .leading)
        .padding(.horizontal, 48)
        .padding(.bottom, 28)
    }
}

private struct SystemDriveCard: View {
    @ObservedObject var drive: DriveViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(RoomyTheme.surface2)
                        .frame(width: 44, height: 44)
                    Image(systemName: "internaldrive")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(RoomyTheme.muted)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(drive.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(RoomyTheme.text)
                    Text(drive.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(RoomyTheme.muted)
                }

                Spacer()

                Text(drive.statusText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(drive.statusColor)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(drive.statusBg)
                    )
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(drive.freeNumber)
                    .font(.system(size: 48, weight: .bold))
                    .foregroundStyle(RoomyTheme.text)
                Text(drive.freeRest)
                    .font(.system(size: 16.5))
                    .foregroundStyle(RoomyTheme.muted)
            }
            .padding(.top, 22)
            .padding(.bottom, 14)

            UsageBarView(fraction: drive.usedFraction, fill: drive.barColor, height: 12)

            HStack {
                Text(drive.usedText)
                    .font(.system(size: 12))
                    .foregroundStyle(RoomyTheme.faint)
                Spacer()
                Text(drive.percentText)
                    .font(.system(size: 12))
                    .foregroundStyle(RoomyTheme.faint)
            }
            .padding(.top, 10)
        }
        .roomyCard(cornerRadius: 18, padding: 26)
    }
}

private struct ExternalDriveCard: View {
    @ObservedObject var drive: DriveViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(drive.shortTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(RoomyTheme.text)
                    .lineLimit(1)
                Spacer()
                Text(drive.percentText)
                    .font(.system(size: 12))
                    .foregroundStyle(RoomyTheme.faint)
            }
            UsageBarView(fraction: drive.usedFraction, fill: drive.barColor, height: 6)
            Text(drive.freeShort)
                .font(.system(size: 12))
                .foregroundStyle(RoomyTheme.muted)
        }
        .frame(maxWidth: .infinity)
        .roomyCard(cornerRadius: 14, padding: 15)
    }
}

// MARK: - 2. Scanning

private struct ScanningSectionView: View {
    @ObservedObject var vm: MainViewModel
    private let columns = [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoomySpinnerView(size: 108, lineWidth: 7)
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(RoomyTheme.accent)
            }

            Text(S.scanning)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(RoomyTheme.text)
                .padding(.top, 26)
                .padding(.bottom, 6)

            HStack(spacing: 0) {
                Text(S.foundPrefix)
                    .foregroundStyle(RoomyTheme.muted)
                Text(Format.bytes(vm.scanFoundBytes))
                    .fontWeight(.semibold)
                    .foregroundStyle(RoomyTheme.accent)
                Text(S.foundSuffix)
                    .foregroundStyle(RoomyTheme.muted)
            }
            .font(.system(size: 15))

            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(vm.scanSteps) { step in
                    ScanStepRow(step: step)
                }
            }
            .roomyCard(cornerRadius: 18, padding: 18)
            .frame(width: 660)
            .padding(.top, 26)
        }
        .padding(.bottom, 20)
    }
}

private struct ScanStepRow: View {
    @ObservedObject var step: ScanStepViewModel

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: iconName)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(iconColor)
                .frame(width: 16)
            Text(step.title)
                .font(.system(size: 13))
                .foregroundStyle(step.state == .pending ? RoomyTheme.faint : RoomyTheme.text)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(step.sizeText)
                .font(.system(size: 12))
                .foregroundStyle(RoomyTheme.muted)
        }
        .frame(height: 26)
    }

    private var iconName: String {
        switch step.state {
        case .done: return "checkmark"
        case .active: return "arrow.triangle.2.circlepath"
        case .pending: return "chevron.right"
        }
    }

    private var iconColor: Color {
        switch step.state {
        case .done: return RoomyTheme.accent
        case .active: return RoomyTheme.accent2
        case .pending: return RoomyTheme.faint
        }
    }
}

// MARK: - 3. Results (Cleanup & Space Map)

private struct ResultsSectionView: View {
    @ObservedObject var vm: MainViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(S.weFound)
                        .font(.system(size: 14.5))
                        .foregroundStyle(RoomyTheme.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(Format.bytes(vm.safeTotalBytes))
                            .font(.system(size: 46, weight: .bold))
                            .foregroundStyle(RoomyTheme.text)
                        Text(S.safeToClean)
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(RoomyTheme.text)
                    }
                    Text(vm.reviewSummaryText)
                        .font(.system(size: 13))
                        .foregroundStyle(RoomyTheme.faint)
                }

                Spacer()

                HStack(spacing: 4) {
                    tabButton(title: S.tabCleanup, tab: .cleanup)
                    tabButton(title: S.tabSpaceMap, tab: .spaceMap)
                }
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(RoomyTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(RoomyTheme.line, lineWidth: 1)
                )
            }
            .padding(.horizontal, 38)
            .padding(.top, 16)
            .padding(.bottom, 16)

            if vm.activeTab == .cleanup {
                CleanupListSection(vm: vm)
            } else {
                SpaceMapSection(spaceVM: vm.spaceMap, volumes: vm.volumes)
            }
        }
    }

    private func tabButton(title: String, tab: ResultsTab) -> some View {
        let active = vm.activeTab == tab
        return Button {
            vm.activeTab = tab
            if tab == .spaceMap {
                vm.spaceMap.ensureScanned()
            }
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(active ? RoomyTheme.text : RoomyTheme.muted)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(active ? RoomyTheme.hover : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct CleanupListSection: View {
    @ObservedObject var vm: MainViewModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 10) {
                    if vm.showPermissionBanner {
                        HStack(spacing: 14) {
                            Image(systemName: "lock.shield")
                                .font(.system(size: 18))
                                .foregroundStyle(RoomyTheme.warn)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(S.fdaBannerTitle)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(RoomyTheme.text)
                                Text(S.fdaBannerHint)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(RoomyTheme.muted)
                            }
                            Spacer()
                            Button(S.grantFullDiskAccess) {
                                SystemAccess.openFullDiskAccessSettings()
                            }
                            .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 14, verticalPadding: 8, fontSize: 12.5))
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(RoomyTheme.warn.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(RoomyTheme.warn.opacity(0.24), lineWidth: 1)
                        )
                    }

                    if vm.categories.isEmpty {
                        VStack(spacing: 8) {
                            Text(S.cleanAlreadyTitle)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(RoomyTheme.text)
                            Text(S.cleanAlreadyHint)
                                .font(.system(size: 13.5))
                                .foregroundStyle(RoomyTheme.muted)
                        }
                        .padding(.top, 54)
                    } else {
                        ForEach(vm.categories) { cat in
                            CategoryCardView(cat: cat)
                        }
                    }
                }
                .padding(.horizontal, 38)
                .padding(.bottom, 18)
            }

            // Bottom sticky action bar
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(S.selectedToClean)
                        .font(.system(size: 12))
                        .foregroundStyle(RoomyTheme.muted)
                    Text(Format.bytes(vm.selectedTotalBytes))
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(RoomyTheme.text)
                }

                Spacer()

                HStack(spacing: 10) {
                    Button(S.scanAgain) {
                        Task { await vm.startScan() }
                    }
                    .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 18, verticalPadding: 11))

                    Button {
                        Task { await vm.startClean() }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "trash")
                                .font(.system(size: 13.5, weight: .semibold))
                            Text(vm.cleanButtonTitle)
                        }
                    }
                    .buttonStyle(RoomyPrimaryButtonStyle(horizontalPadding: 22, verticalPadding: 12))
                    .disabled(vm.selectedTotalBytes <= 0)
                    .opacity(vm.selectedTotalBytes > 0 ? 1.0 : 0.4)
                }
            }
            .padding(.horizontal, 38)
            .padding(.vertical, 14)
            .background(RoomyTheme.surface)
            .overlay(alignment: .top) {
                Rectangle().fill(RoomyTheme.line).frame(height: 1)
            }
        }
    }
}

private struct CategoryCardView: View {
    @ObservedObject var cat: CategoryViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                if cat.canSelect {
                    RoomyCheckbox(state: cat.selectionState, label: cat.title) {
                        cat.toggleCategorySelection()
                    }
                    .frame(width: 28, alignment: .leading)
                } else {
                    Spacer().frame(width: 28)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(RoomyTheme.surface2)
                        .frame(width: 44, height: 44)
                    Image(systemName: cat.symbol)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(cat.badgeFg)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(cat.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(RoomyTheme.text)
                    Text(cat.description)
                        .font(.system(size: 13))
                        .foregroundStyle(RoomyTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)

                    if let note = cat.note, !note.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 11.5))
                            Text(note)
                                .font(.system(size: 12))
                        }
                        .foregroundStyle(RoomyTheme.warn)
                        .padding(.top, 3)
                    }
                }

                Spacer(minLength: 10)

                Text(cat.sizeText)
                    .font(.system(size: 17.5, weight: .semibold))
                    .foregroundStyle(RoomyTheme.text)

                Text(cat.badgeText)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(cat.badgeFg)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(cat.badgeBg)
                    )

                if cat.hasDetails {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            cat.isExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: cat.isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(RoomyTheme.muted)
                            .frame(width: 32, height: 32)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.clear))
                    }
                    .buttonStyle(.plain)
                    .help(S.showDetails)
                } else {
                    Spacer().frame(width: 32)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 15)

            if cat.isExpanded && cat.hasDetails {
                Divider().overlay(RoomyTheme.line)
                VStack(alignment: .leading, spacing: 2) {
                    if cat.isBlocked {
                        Button(S.grantFullDiskAccess) {
                            SystemAccess.openFullDiskAccessSettings()
                        }
                        .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 14, verticalPadding: 8, fontSize: 12.5))
                        .padding(.leading, 42)
                        .padding(.vertical, 6)
                    }

                    if cat.showItemList {
                        ForEach(cat.visibleItems) { item in
                            CategoryItemRowView(item: item)
                        }
                    }

                    if cat.canToggleMore {
                        Button(cat.toggleMoreText) {
                            cat.showAllItems.toggle()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(RoomyTheme.muted)
                        .padding(.leading, 42)
                        .padding(.top, 6)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
        }
        .roomyCard(cornerRadius: 16, padding: 0)
    }
}

private struct CategoryItemRowView: View {
    @ObservedObject var item: ItemViewModel

    var body: some View {
        HStack(spacing: 12) {
            if item.selectable {
                RoomyCheckbox(state: item.isSelected ? .checked : .unchecked, label: item.name) {
                    item.isSelected.toggle()
                }
                .frame(width: 28, alignment: .leading)
            } else {
                Spacer().frame(width: 28)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.system(size: 13.5))
                    .foregroundStyle(RoomyTheme.text)
                    .lineLimit(1)
                if !item.detail.isEmpty {
                    Text(item.detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(RoomyTheme.faint)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text(item.sizeText)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(RoomyTheme.text)

            if item.isSteam {
                Button(S.uninstallInSteam) {
                    item.uninstallInSteam()
                }
                .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 11, verticalPadding: 5, fontSize: 12))
            }

            Button {
                item.reveal()
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 13))
                    .foregroundStyle(RoomyTheme.muted)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .help(S.showInFinder)
        }
        .frame(height: 44)
    }
}

// MARK: - Space Map Tab

private struct SpaceMapSection: View {
    @ObservedObject var spaceVM: SpaceMapViewModel
    let volumes: [DriveViewModel]

    var body: some View {
        HStack(spacing: 16) {
            // Left: Folder drill-down card
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    ForEach(volumes) { vol in
                        let selected = spaceVM.selectedDriveRoot == vol.root
                        Button {
                            spaceVM.selectDrive(vol)
                        } label: {
                            Text(vol.shortTitle)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(selected ? RoomyTheme.ink : RoomyTheme.muted)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(selected ? RoomyTheme.text : RoomyTheme.surface2)
                                )
                                .overlay(
                                    Capsule().strokeBorder(selected ? Color.clear : RoomyTheme.line, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    if spaceVM.hasData {
                        Button(S.exportReport) {
                            spaceVM.exportReport()
                        }
                        .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 13, verticalPadding: 7, fontSize: 12.5))
                        .help(S.exportReportHint)
                    }

                    Button(spaceVM.hasData ? S.rescan : S.scan) {
                        Task { await spaceVM.scan() }
                    }
                    .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 14, verticalPadding: 7, fontSize: 12.5))
                    .disabled(spaceVM.isScanning)
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 8)

                if spaceVM.hasData {
                    HStack(spacing: 6) {
                        Button {
                            spaceVM.goUp()
                        } label: {
                            Image(systemName: "arrow.left")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(spaceVM.canGoUp ? RoomyTheme.text : RoomyTheme.faint)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .disabled(!spaceVM.canGoUp)
                        .help(S.upFolder)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                ForEach(spaceVM.crumbs) { crumb in
                                    if !crumb.isFirst {
                                        Text("›")
                                            .font(.system(size: 13))
                                            .foregroundStyle(RoomyTheme.faint)
                                            .padding(.horizontal, 2)
                                    }
                                    Button {
                                        spaceVM.navigate(to: crumb.node)
                                    } label: {
                                        Text(crumb.name)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(RoomyTheme.text)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Spacer()

                        Text(spaceVM.currentSizeText)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(RoomyTheme.muted)

                        if let curPath = spaceVM.currentFolderPath {
                            Button {
                                SystemAccess.openInFinder(curPath)
                            } label: {
                                Image(systemName: "arrow.up.forward.square")
                                    .font(.system(size: 13))
                                    .foregroundStyle(RoomyTheme.muted)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .help(S.openInFinder)

                            Button {
                                spaceVM.copyPath(curPath)
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(RoomyTheme.muted)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .help(S.copyPath)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                }

                ZStack {
                    if spaceVM.isScanning {
                        VStack(spacing: 14) {
                            RoomySpinnerView(size: 52, lineWidth: 5)
                            Text(S.mappingDrive)
                                .font(.system(size: 16.5, weight: .semibold))
                                .foregroundStyle(RoomyTheme.text)
                            Text(spaceVM.progressText)
                                .font(.system(size: 13))
                                .foregroundStyle(RoomyTheme.muted)
                        }
                    } else if spaceVM.hasData {
                        ScrollView {
                            VStack(spacing: 2) {
                                ForEach(spaceVM.rows) { row in
                                    SpaceMapRowView(row: row, spaceVM: spaceVM)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.bottom, 12)
                        }
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "externaldrive.badge.magnifyingglass")
                                .font(.system(size: 32))
                                .foregroundStyle(RoomyTheme.faint)
                            Text(S.spaceMapTitle)
                                .font(.system(size: 16.5, weight: .semibold))
                                .foregroundStyle(RoomyTheme.text)
                            Text(S.spaceMapHint)
                                .font(.system(size: 13))
                                .foregroundStyle(RoomyTheme.muted)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .roomyCard(cornerRadius: 18, padding: 0)

            // Right: Biggest files card
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(S.biggestFiles)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(RoomyTheme.text)
                    Text(S.biggestFilesHint)
                        .font(.system(size: 12))
                        .foregroundStyle(RoomyTheme.muted)
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 10)

                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(spaceVM.bigFiles) { bf in
                            Button {
                                SystemAccess.revealInFinder(bf.file.fullPath)
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(bf.name)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(RoomyTheme.text)
                                            .lineLimit(1)
                                        Text(bf.hint)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(RoomyTheme.faint)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Text(bf.sizeText)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(RoomyTheme.text)
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 50)
                                .background(RoundedRectangle(cornerRadius: 9).fill(Color.clear))
                            }
                            .buttonStyle(.plain)
                            .help(bf.file.fullPath)
                            .contextMenu {
                                Button(S.showInFinder) { SystemAccess.revealInFinder(bf.file.fullPath) }
                                Button(S.copyPath) { spaceVM.copyPath(bf.file.fullPath) }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 10)
                }
            }
            .frame(width: 330)
            .roomyCard(cornerRadius: 18, padding: 0)
        }
        .padding(.horizontal, 38)
        .padding(.bottom, 22)
    }
}

private struct SpaceMapRowView: View {
    let row: SpaceRowItem
    @ObservedObject var spaceVM: SpaceMapViewModel

    var body: some View {
        let hovering = (spaceVM.hoveredRowId == row.id)
        HStack(spacing: 12) {
            Image(systemName: row.symbol)
                .font(.system(size: 14))
                .foregroundStyle(row.symbolColor)
                .frame(width: 20)

            Text(row.name)
                .font(.system(size: 13.5))
                .foregroundStyle(RoomyTheme.text)
                .lineLimit(1)
                .frame(minWidth: 150, maxWidth: 220, alignment: .leading)

            UsageBarView(fraction: row.fractionOfMax, fill: row.barColor, height: 8)

            Text(row.sizeText)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(RoomyTheme.text)
                .frame(width: 82, alignment: .trailing)

            Text(row.percentText)
                .font(.system(size: 12))
                .foregroundStyle(RoomyTheme.faint)
                .frame(width: 44, alignment: .trailing)

            if row.canReveal, let path = row.fullPath {
                Button {
                    SystemAccess.revealInFinder(path)
                } label: {
                    Image(systemName: "arrow.up.forward.square")
                        .font(.system(size: 12.5))
                        .foregroundStyle(RoomyTheme.muted)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .help(S.showInFinder)
            } else {
                Spacer().frame(width: 28)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(hovering ? RoomyTheme.surface2 : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { spaceVM.hoveredRowId = row.id }
            else if spaceVM.hoveredRowId == row.id { spaceVM.hoveredRowId = nil }
        }
        .onTapGesture {
            if let target = row.targetNode, row.canDrillDown {
                spaceVM.navigate(to: target)
            }
        }
        .contextMenu {
            if let path = row.fullPath {
                Button(S.showInFinder) { SystemAccess.revealInFinder(path) }
                Button(S.copyPath) { spaceVM.copyPath(path) }
            }
        }
    }
}

// MARK: - 4. Cleaning

private struct CleaningSectionView: View {
    @ObservedObject var vm: MainViewModel

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoomySpinnerView(size: 108, lineWidth: 7)
                Image(systemName: "trash")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(RoomyTheme.accent)
            }

            Text(S.cleaningUp)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(RoomyTheme.text)
                .padding(.top, 26)
                .padding(.bottom, 6)

            Text(vm.cleanStepText)
                .font(.system(size: 15))
                .foregroundStyle(RoomyTheme.muted)

            UsageBarView(fraction: vm.cleanProgress, fill: RoomyTheme.text, height: 8)
                .frame(width: 460)
                .padding(.top, 26)

            Text(S.inUseSkipped)
                .font(.system(size: 12.5))
                .foregroundStyle(RoomyTheme.faint)
                .padding(.top, 14)
        }
    }
}

// MARK: - 5. Done

private struct DoneSectionView: View {
    @ObservedObject var vm: MainViewModel

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(RoomyTheme.text)
                    .frame(width: 82, height: 82)
                Image(systemName: "checkmark")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(RoomyTheme.ink)
            }

            Text(S.youJustFreed)
                .font(.system(size: 17.5))
                .foregroundStyle(RoomyTheme.muted)
                .padding(.top, 24)

            Text(Format.bytes(vm.freedBytes))
                .font(.system(size: 72, weight: .bold))
                .foregroundStyle(RoomyTheme.text)
                .padding(.vertical, 2)

            Text(vm.doneSubtitle)
                .font(.system(size: 15))
                .foregroundStyle(RoomyTheme.muted)

            VStack(spacing: 14) {
                VStack(spacing: 7) {
                    HStack {
                        Text(S.before)
                            .font(.system(size: 12))
                            .foregroundStyle(RoomyTheme.muted)
                        Spacer()
                        Text(vm.beforeText)
                            .font(.system(size: 12))
                            .foregroundStyle(RoomyTheme.muted)
                    }
                    UsageBarView(fraction: vm.beforeFraction, fill: vm.beforeColor, height: 10)
                }

                VStack(spacing: 7) {
                    HStack {
                        Text(S.after)
                            .font(.system(size: 12))
                            .foregroundStyle(RoomyTheme.muted)
                        Spacer()
                        Text(vm.afterText)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(RoomyTheme.accent)
                    }
                    UsageBarView(fraction: vm.afterFraction, fill: RoomyTheme.accent, height: 10)
                }
            }
            .frame(width: 560)
            .roomyCard(cornerRadius: 18, padding: 20)
            .padding(.top, 24)

            if vm.trashedBytes > 0 {
                Text(S.trashedMessage(Format.bytes(vm.trashedBytes)))
                    .font(.system(size: 12.5))
                    .foregroundStyle(RoomyTheme.faint)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 560)
                    .padding(.top, 12)
            }

            if vm.skippedBytes > (100 * 1024 * 1024) {
                Text(S.skippedMessage(Format.bytes(vm.skippedBytes)))
                    .font(.system(size: 12.5))
                    .foregroundStyle(RoomyTheme.faint)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 560)
                    .padding(.top, 10)
            }

            HStack(spacing: 12) {
                Button {
                    vm.shareResultCard()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(S.shareResult)
                    }
                }
                .buttonStyle(RoomyPrimaryButtonStyle(horizontalPadding: 22, verticalPadding: 12))

                Button(S.done) {
                    vm.goHome()
                }
                .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 22, verticalPadding: 12))
            }
            .padding(.top, 24)
        }
        .padding(.bottom, 20)
    }
}
