import SwiftUI

struct SettingsWebdavCard: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    // Volatile @State only — NEVER persist WebDAV credentials to @SceneStorage.
    @State private var editing = false
    @State private var enabledDraft = false
    @State private var insecureDraft = false
    @State private var urlInput = ""
    @State private var usernameInput = ""
    @State private var passwordInput = ""
    @State private var syncPasswordInput = ""

    @State private var confirmRestore = false
    @State private var confirmClear = false
    @State private var confirmOverwriteEmpty = false

    private var view: WebDAVSyncView { settingsStore.webdavView }
    private var busyAction: String { settingsStore.webdavBusyAction }
    private var isBusy: Bool { !busyAction.isEmpty || view.syncing }
    private var showHiddenCard: Bool { view.configured && !editing }

    private var statusBadge: WebdavStatusFeedback? {
        if view.syncing {
            return WebdavStatusFeedback(ok: true, text: "同步中...")
        }
        if let fb = settingsStore.webdavFeedback {
            return fb
        }
        if !view.lastError.isEmpty {
            return WebdavStatusFeedback(ok: false, text: view.lastError)
        }
        if let hm = formatClock(view.lastSyncAt) {
            return WebdavStatusFeedback(ok: true, text: "已同步 \(hm)")
        }
        return nil
    }

    var body: some View {
        AgCard {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 8) {
                    Text("WebDAV 同步")
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundColor(AgPalette.textPrimary)
                    Spacer()
                    if let st = statusBadge {
                        Text(st.text)
                            .font(AgFont.mono(11.5))
                            .foregroundColor(st.ok ? AgPalette.green : AgPalette.red)
                            .lineLimit(1)
                    }
                }

                AgSwitchRow(
                    title: "自动同步",
                    isOn: Binding(
                        get: { showHiddenCard ? view.enabled : enabledDraft },
                        set: { nextEnabled in
                            if showHiddenCard {
                                let req = SettingsStore.buildWebdavSaveRequest(
                                    view: view,
                                    enabled: nextEnabled,
                                    urlInput: "",
                                    usernameInput: "",
                                    passwordInput: "",
                                    syncPasswordInput: "",
                                    insecureSkipVerify: view.insecureSkipVerify
                                )
                                Task { _ = await settingsStore.saveWebdavConfig(req, showToast: false) }
                            } else {
                                enabledDraft = nextEnabled
                                settingsStore.clearWebdavFeedback()
                            }
                        }
                    ),
                    disabled: isBusy
                )

                if showHiddenCard {
                    hiddenConfiguredContent
                } else {
                    editFormContent
                }
            }
        }
        .task {
            await settingsStore.refreshWebdavConfig()
            syncFlagsFromView()
        }
        .onChange(of: view) { _ in
            if !editing {
                syncFlagsFromView()
            }
        }
        .alert("恢复配置", isPresented: $confirmRestore) {
            Button("取消", role: .cancel) {}
            Button("恢复") {
                let req = buildRequest(enabled: showHiddenCard ? view.enabled : enabledDraft)
                Task {
                    if await settingsStore.restoreWebdavSync(req) {
                        clearTypedInputs()
                        editing = false
                    }
                }
            }
        } message: {
            Text("确定从 WebDAV 恢复配置吗？")
        }
        .alert("清除配置", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清除", role: .destructive) {
                Task {
                    if await settingsStore.clearWebdavConfig() {
                        clearTypedInputs()
                        editing = false
                    }
                }
            }
        } message: {
            Text("确定清除已保存的 WebDAV 配置吗？")
        }
        .alert("覆盖云端备份", isPresented: $confirmOverwriteEmpty) {
            Button("取消", role: .cancel) {}
            Button("覆盖", role: .destructive) {
                let req = buildRequest(enabled: showHiddenCard ? view.enabled : enabledDraft)
                Task {
                    if await settingsStore.syncWebdavNow(req, forceOverwriteEmpty: true) == .success {
                        clearTypedInputs()
                        editing = false
                    }
                }
            }
        } message: {
            Text("云端已有备份，本地为空，确定覆盖吗？")
        }
    }

    private var hiddenConfiguredContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(AgPalette.green)
                Text("已加密保存")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(AgPalette.green)
            }

            HStack(spacing: 8) {
                AgSecondaryButton(
                    title: "测试连通",
                    tint: AgPalette.textPrimary,
                    isLoading: busyAction == "test"
                ) {
                    Task { await settingsStore.testWebdavConnection(buildRequest(enabled: view.enabled)) }
                }
                .disabled(isBusy)

                AgSecondaryButton(
                    title: "恢复",
                    tint: AgPalette.indigo,
                    isLoading: busyAction == "restore"
                ) {
                    confirmRestore = true
                }
                .disabled(isBusy)
            }

            HStack(spacing: 8) {
                AgSecondaryButton(
                    title: "立即同步",
                    tint: AgPalette.cyan,
                    isLoading: busyAction == "sync" || view.syncing
                ) {
                    runSyncNow(enabled: view.enabled)
                }
                .disabled(isBusy)

                AgSecondaryButton(
                    title: "修改",
                    tint: AgPalette.textPrimary
                ) {
                    clearTypedInputs()
                    syncFlagsFromView()
                    settingsStore.clearWebdavFeedback()
                    editing = true
                }
                .disabled(isBusy)
            }
        }
    }

    private var editFormContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            AgTextField(
                label: "地址",
                placeholder: view.hasUrl ? "已保存" : "https://192.168.1.10:5006/1001ssh",
                text: $urlInput,
                monospaced: true,
                keyboard: .URL
            )
            .disabled(isBusy)
            .onChange(of: urlInput) { _ in settingsStore.clearWebdavFeedback() }

            HStack(spacing: 10) {
                AgTextField(
                    label: "账号",
                    placeholder: view.hasUsername ? "已保存" : "",
                    text: $usernameInput,
                    monospaced: true,
                    keyboard: .asciiCapable
                )
                .disabled(isBusy)
                .onChange(of: usernameInput) { _ in settingsStore.clearWebdavFeedback() }

                AgTextField(
                    label: "密码",
                    placeholder: view.hasPassword ? "已保存" : "",
                    text: $passwordInput,
                    isSecure: true
                )
                .disabled(isBusy)
                .onChange(of: passwordInput) { _ in settingsStore.clearWebdavFeedback() }
            }

            AgTextField(
                label: "同步密码",
                placeholder: view.hasSyncPassword ? "已保存" : "",
                text: $syncPasswordInput,
                isSecure: true
            )
            .disabled(isBusy)
            .onChange(of: syncPasswordInput) { _ in settingsStore.clearWebdavFeedback() }

            AgSwitchRow(
                title: "跳过证书校验",
                isOn: $insecureDraft,
                disabled: isBusy
            )

            if view.configured {
                HStack(spacing: 8) {
                    AgSecondaryButton(
                        title: "清除",
                        tint: AgPalette.red,
                        isLoading: busyAction == "clear"
                    ) {
                        confirmClear = true
                    }
                    .disabled(isBusy)

                    AgSecondaryButton(
                        title: "取消",
                        tint: AgPalette.textMuted
                    ) {
                        clearTypedInputs()
                        syncFlagsFromView()
                        settingsStore.clearWebdavFeedback()
                        editing = false
                    }
                    .disabled(isBusy)
                }

                HStack(spacing: 8) {
                    AgSecondaryButton(
                        title: "测试连通",
                        tint: AgPalette.textPrimary,
                        isLoading: busyAction == "test"
                    ) {
                        Task { await settingsStore.testWebdavConnection(buildRequest(enabled: enabledDraft)) }
                    }
                    .disabled(isBusy)

                    AgPrimaryButton(
                        title: "保存",
                        isLoading: busyAction == "save"
                    ) {
                        saveConfig()
                    }
                    .disabled(isBusy)
                }
            } else {
                HStack(spacing: 8) {
                    AgSecondaryButton(
                        title: "测试连通",
                        tint: AgPalette.textPrimary,
                        isLoading: busyAction == "test"
                    ) {
                        Task { await settingsStore.testWebdavConnection(buildRequest(enabled: enabledDraft)) }
                    }
                    .disabled(isBusy)

                    AgSecondaryButton(
                        title: "恢复",
                        tint: AgPalette.indigo,
                        isLoading: busyAction == "restore"
                    ) {
                        confirmRestore = true
                    }
                    .disabled(isBusy)
                }

                HStack(spacing: 8) {
                    AgSecondaryButton(
                        title: "保存",
                        tint: AgPalette.textPrimary,
                        isLoading: busyAction == "save"
                    ) {
                        saveConfig()
                    }
                    .disabled(isBusy)

                    AgPrimaryButton(
                        title: "立即同步",
                        isLoading: busyAction == "sync" || view.syncing
                    ) {
                        runSyncNow(enabled: enabledDraft)
                    }
                    .disabled(isBusy)
                }
            }
        }
    }

    private func buildRequest(enabled: Bool) -> WebDAVSyncSaveRequest {
        SettingsStore.buildWebdavSaveRequest(
            view: view,
            enabled: enabled,
            urlInput: urlInput,
            usernameInput: usernameInput,
            passwordInput: passwordInput,
            syncPasswordInput: syncPasswordInput,
            insecureSkipVerify: insecureDraft
        )
    }

    private func saveConfig() {
        let req = buildRequest(enabled: enabledDraft)
        if req.url.isEmpty && !req.keepExistingUrl {
            settingsStore.webdavFeedback = WebdavStatusFeedback(ok: false, text: "请输入地址")
            return
        }
        if req.syncPassword.isEmpty && !req.keepExistingSyncPassword {
            settingsStore.webdavFeedback = WebdavStatusFeedback(ok: false, text: "请设置同步密码")
            return
        }
        AgKeyboard.dismiss()
        Task {
            if await settingsStore.saveWebdavConfig(req) {
                clearTypedInputs()
                editing = false
            }
        }
    }

    private func runSyncNow(enabled: Bool) {
        let req = buildRequest(enabled: enabled)
        AgKeyboard.dismiss()
        Task {
            let status = await settingsStore.syncWebdavNow(req, forceOverwriteEmpty: false)
            switch status {
            case .success:
                clearTypedInputs()
                editing = false
            case .remoteExistsGuard:
                confirmOverwriteEmpty = true
            case .failure:
                break
            }
        }
    }

    private func syncFlagsFromView() {
        enabledDraft = view.enabled
        insecureDraft = view.insecureSkipVerify
    }

    private func clearTypedInputs() {
        urlInput = ""
        usernameInput = ""
        passwordInput = ""
        syncPasswordInput = ""
    }

    private func formatClock(_ iso: String) -> String? {
        guard let dt = SyncFormatters.parseISODate(iso) else { return nil }
        let cal = Calendar.current
        let hh = cal.component(.hour, from: dt)
        let mm = cal.component(.minute, from: dt)
        return String(format: "%02d:%02d", hh, mm)
    }
}
