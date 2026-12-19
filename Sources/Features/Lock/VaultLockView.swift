import SwiftUI

struct VaultLockView: View {
    @EnvironmentObject private var lock: LockStore

    @State private var password = ""
    @State private var isBusy = false
    @State private var errorMessage: String?
    @State private var showResetConfirm = false
    @FocusState private var passwordFocused: Bool

    private var hasStartupError: Bool {
        if let err = lock.startupError, !err.isEmpty { return true }
        return false
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 20) {
                    Spacer(minLength: 20)

                    AgCard(borderColor: AgPalette.borderStrong, padding: 20) {
                        VStack(spacing: 16) {
                            AgBrandIcon(size: 52)

                            Text("1001SSH 已锁定")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundColor(AgPalette.textPrimary)

                            if lock.lockState.hasPassword && !hasStartupError {
                                VStack(spacing: 12) {
                                    AgTextField(
                                        label: "锁定密码",
                                        placeholder: "输入密码",
                                        text: $password,
                                        isSecure: true
                                    )
                                    .focused($passwordFocused)
                                    .submitLabel(.go)
                                    .onSubmit {
                                        submitPassword()
                                    }
                                    .onChange(of: password) { _ in
                                        if errorMessage != nil {
                                            errorMessage = nil
                                        }
                                    }

                                    AgPrimaryButton(
                                        title: "解锁",
                                        icon: "lock.open.fill",
                                        isLoading: isBusy
                                    ) {
                                        submitPassword()
                                    }
                                }
                            }

                            if let displayedError = lock.startupError ?? errorMessage, !displayedError.isEmpty {
                                AgBanner(text: displayedError, color: AgPalette.red)
                            }

                            if hasStartupError {
                                AgSecondaryButton(
                                    title: "重置",
                                    tint: AgPalette.red,
                                    isLoading: isBusy
                                ) {
                                    showResetConfirm = true
                                }
                            } else {
                                Button {
                                    showResetConfirm = true
                                } label: {
                                    Text("重置")
                                        .font(.system(size: 13))
                                        .foregroundColor(AgPalette.textMuted)
                                        .padding(.top, 4)
                                }
                                .buttonStyle(.plain)
                                .disabled(isBusy)
                            }
                        }
                    }
                    .frame(maxWidth: 420)

                    Spacer(minLength: 20)
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: max(360, geo.size.height))
            }
        }
        .background(AgWorkspaceBackgroundView())
        .task {
            if lock.lockState.hasPassword && !hasStartupError {
                passwordFocused = true
            }
        }
        .alert("重置", isPresented: $showResetConfirm) {
            Button("取消", role: .cancel) {}
            Button("确认重置", role: .destructive) {
                performReset()
            }
        } message: {
            Text("将备份旧数据并清空本地主机与密钥，确定继续？")
        }
    }

    private func submitPassword() {
        guard !isBusy else { return }
        if password.isEmpty {
            errorMessage = "请输入密码"
            return
        }
        isBusy = true
        errorMessage = nil
        let input = password
        Task {
            let ok = await lock.unlockWithPassword(input)
            isBusy = false
            if ok {
                password = ""
            } else {
                errorMessage = "密码错误"
                AgHaptics.notify(.error)
            }
        }
    }

    private func performReset() {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        Task {
            await lock.resetVault()
            password = ""
            isBusy = false
        }
    }
}
