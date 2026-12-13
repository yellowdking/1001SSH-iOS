import SwiftUI

struct VaultLockView: View {
    @EnvironmentObject private var lock: LockStore

    @State private var password = ""
    @State private var isBusy = false
    @State private var errorMessage: String?
    @State private var showResetConfirm = false
    @State private var didAutoTriggerBiometrics = false
    @FocusState private var passwordFocused: Bool

    private var canUsePasscodeFallback: Bool {
        !lock.lockState.hasPassword && lock.biometricUnlockEnabled && lock.devicePasscodeAvailable
    }

    private var canUseBiometrics: Bool {
        lock.canUnlockWithBiometricsNow
    }

    private var biometricButtonTitle: String {
        lock.biometricAvailable ? lock.biometricTitle : "锁屏密码解锁"
    }

    private var biometricIconName: String {
        if !lock.biometricAvailable { return "key.fill" }
        return lock.biometricTitle.contains("面容") ? "faceid" : "touchid"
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

                        if lock.lockState.hasPassword {
                            VStack(spacing: 12) {
                                AgTextField(
                                    label: "主密码",
                                    placeholder: "输入主密码",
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

                        if canUseBiometrics {
                            AgSecondaryButton(
                                title: biometricButtonTitle,
                                icon: biometricIconName,
                                tint: AgPalette.cyan,
                                isLoading: isBusy && !lock.lockState.hasPassword
                            ) {
                                triggerBiometrics()
                            }
                        }

                            if !lock.lockState.hasPassword && !canUseBiometrics {
                                AgBanner(text: "未开启生物识别或锁屏密码", color: AgPalette.amber)
                            }

                            if let errorMessage, !errorMessage.isEmpty {
                                AgBanner(text: errorMessage, color: AgPalette.red)
                            }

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
                    .frame(maxWidth: 420)

                    Spacer(minLength: 20)
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: max(360, geo.size.height))
            }
        }
        .background(AgWorkspaceBackgroundView())
        .task {
            guard !didAutoTriggerBiometrics else { return }
            didAutoTriggerBiometrics = true
            if canUseBiometrics {
                triggerBiometrics()
            } else if lock.lockState.hasPassword {
                passwordFocused = true
            }
        }
        .alert("重置", isPresented: $showResetConfirm) {
            Button("取消", role: .cancel) {}
            Button("确认重置", role: .destructive) {
                performReset()
            }
        } message: {
            Text("确定清空现有配置并重新初始化？")
        }
    }

    private func submitPassword() {
        guard !isBusy else { return }
        if password.isEmpty {
            errorMessage = "请输入主密码"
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
                errorMessage = "主密码错误"
                AgHaptics.notify(.error)
            }
        }
    }

    private func triggerBiometrics() {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        Task {
            await lock.unlockWithBiometrics()
            isBusy = false
            if lock.lockState.locked && !lock.lockState.hasPassword {
                errorMessage = "验证未通过"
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
