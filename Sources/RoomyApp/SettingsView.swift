import SwiftUI
import RoomyCore

@MainActor
public final class SettingsFormModel: ObservableObject {
    public unowned let vm: MainViewModel
    @Published public var draft: Preferences
    @Published public var launchAtLogin: Bool
    @Published public var thresholdString: String
    @Published public var statusError: String?

    public init(vm: MainViewModel) {
        self.vm = vm
        let p = vm.preferences
        self.draft = p
        self.launchAtLogin = vm.isDemo ? false : SystemAccess.isLaunchAtLoginEnabled()
        self.thresholdString = String(p.lowSpaceGB)
    }

    public func save() -> Bool {
        guard let gb = Int(thresholdString.trimmingCharacters(in: .whitespaces)), (1...500).contains(gb) else {
            statusError = Loc.t("请输入 1 到 500 之间的可用空间阈值（GB）。", "Enter a free-space threshold between 1 and 500 GB.")
            return false
        }
        draft.lowSpaceGB = gb
        do {
            if !vm.isDemo {
                try SystemAccess.setLaunchAtLogin(enabled: launchAtLogin)
            }
            try vm.applyPreferences(draft)
            return true
        } catch {
            statusError = error.localizedDescription
            return false
        }
    }
}

public struct SettingsView: View {
    @ObservedObject public var form: SettingsFormModel
    @Environment(\.dismiss) private var dismiss

    public init(form: SettingsFormModel) {
        self.form = form
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(S.settingsTitle)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(RoomyTheme.text)
                Text(S.settingsHint)
                    .font(.system(size: 13))
                    .foregroundStyle(RoomyTheme.muted)
            }
            .padding(.bottom, 18)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Language & Trash mode
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text(S.languageLabel)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(RoomyTheme.text)
                            Spacer()
                            Picker("", selection: $form.draft.language) {
                                ForEach(AppLanguage.allCases, id: \.self) { lang in
                                    Text(lang.displayName).tag(lang)
                                }
                            }
                            .frame(width: 190)
                        }

                        Divider().overlay(RoomyTheme.line)

                        settingToggle(
                            isOn: $form.draft.trashReviewItems,
                            title: S.trashReviewItems,
                            hint: S.trashReviewHint
                        )
                    }
                    .roomyCard(cornerRadius: 16, padding: 18)

                    // Menu Bar & Launch at Login
                    VStack(alignment: .leading, spacing: 14) {
                        settingToggle(
                            isOn: $form.draft.runInMenuBar,
                            title: S.keepInMenuBar,
                            hint: S.keepInMenuBarHint
                        )

                        Divider().overlay(RoomyTheme.line)

                        settingToggle(
                            isOn: Binding(
                                get: { form.launchAtLogin },
                                set: { val in
                                    form.launchAtLogin = val
                                    if val { form.draft.runInMenuBar = true }
                                }
                            ),
                            title: S.launchAtLogin,
                            hint: S.launchAtLoginHint
                        )

                        HStack(spacing: 10) {
                            Button(Loc.t("系统登录项设置…", "macOS Login Items…")) {
                                SystemAccess.openLoginItemsSettings()
                            }
                            .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 12, verticalPadding: 6, fontSize: 12))

                            Button(S.grantFullDiskAccess) {
                                SystemAccess.openFullDiskAccessSettings()
                            }
                            .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 12, verticalPadding: 6, fontSize: 12))
                        }
                        .padding(.leading, 32)
                    }
                    .roomyCard(cornerRadius: 16, padding: 18)

                    // Low-space & Weekly Idle Checks
                    VStack(alignment: .leading, spacing: 14) {
                        settingToggle(
                            isOn: Binding(
                                get: { form.draft.lowSpaceAlerts },
                                set: { val in
                                    form.draft.lowSpaceAlerts = val
                                    if val { form.draft.runInMenuBar = true }
                                }
                            ),
                            title: S.lowSpaceAlerts,
                            hint: S.lowSpaceAlertsHint
                        )

                        HStack(spacing: 10) {
                            Text(Loc.t("低于", "Below"))
                                .font(.system(size: 13))
                                .foregroundStyle(RoomyTheme.muted)
                            TextField("15", text: $form.thresholdString)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 64)
                            Text(Loc.t("GB 时提醒，检查间隔：", "GB, check every:"))
                                .font(.system(size: 13))
                                .foregroundStyle(RoomyTheme.muted)
                            Picker("", selection: $form.draft.checkEveryMinutes) {
                                Text(Loc.t("30 分钟", "30 min")).tag(30)
                                Text(Loc.t("60 分钟", "60 min")).tag(60)
                            }
                            .frame(width: 110)
                        }
                        .padding(.leading, 32)

                        Divider().overlay(RoomyTheme.line)

                        settingToggle(
                            isOn: Binding(
                                get: { form.draft.weeklyChecks },
                                set: { val in
                                    form.draft.weeklyChecks = val
                                    if val { form.draft.runInMenuBar = true }
                                }
                            ),
                            title: S.weeklyCacheCheck,
                            hint: S.weeklyCacheHint
                        )

                        HStack(spacing: 8) {
                            Button(S.pauseForDay) {
                                form.draft.snoozedUntil = Date().addingTimeInterval(86_400)
                            }
                            .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 12, verticalPadding: 6, fontSize: 12))

                            Button(S.resumeReminders) {
                                form.draft.snoozedUntil = nil
                            }
                            .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 12, verticalPadding: 6, fontSize: 12))

                            Button(Loc.t("macOS 通知设置…", "macOS Notifications…")) {
                                SystemAccess.openNotificationSettings()
                            }
                            .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 12, verticalPadding: 6, fontSize: 12))
                        }
                        .padding(.leading, 32)
                    }
                    .roomyCard(cornerRadius: 16, padding: 18)

                    // Updates
                    VStack(alignment: .leading, spacing: 10) {
                        settingToggle(
                            isOn: $form.draft.checkForUpdates,
                            title: S.checkForUpdates,
                            hint: S.checkForUpdatesHint
                        )
                    }
                    .roomyCard(cornerRadius: 16, padding: 18)
                }
                .padding(.trailing, 4)
            }

            if let err = form.statusError {
                Text(err)
                    .font(.system(size: 12.5))
                    .foregroundStyle(RoomyTheme.warn)
                    .padding(.top, 10)
            }

            HStack {
                Text("Roomy \(CrashLog.appVersion) · macOS")
                    .font(.system(size: 12))
                    .foregroundStyle(RoomyTheme.faint)
                Spacer()
                Button(S.cancel) {
                    dismiss()
                }
                .buttonStyle(RoomySecondaryButtonStyle(horizontalPadding: 16, verticalPadding: 9))
                .keyboardShortcut(.cancelAction)

                Button(S.saveSettings) {
                    if form.save() {
                        dismiss()
                    }
                }
                .buttonStyle(RoomyPrimaryButtonStyle(horizontalPadding: 20, verticalPadding: 9))
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 16)
        }
        .padding(24)
        .frame(width: 590, height: 660)
        .background(RoomyTheme.bg)
        .preferredColorScheme(.dark)
    }

    private func settingToggle(isOn: Binding<Bool>, title: String, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 10) {
                RoomyCheckbox(state: isOn.wrappedValue ? .checked : .unchecked, label: title) {
                    isOn.wrappedValue.toggle()
                }
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(RoomyTheme.text)
                    .onTapGesture { isOn.wrappedValue.toggle() }
            }
            Text(hint)
                .font(.system(size: 12))
                .foregroundStyle(RoomyTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 32)
        }
    }
}
