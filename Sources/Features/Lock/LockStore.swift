import Combine
import Foundation

@MainActor
final class LockStore: ObservableObject {
    @Published var lockState: VaultLockState = VaultLockState()
    @Published var autoLockMinutes: Int
    @Published var showPrivacyShield: Bool = false
    @Published var startupError: String? = nil

    nonisolated let core: Ssh1001CoreBridge
    nonisolated let keychain: KeychainMasterKeyStore
    let toast: ToastCenter

    /// Bumped on every lock/reset so in-flight loads can discard stale results.
    private(set) var loadEpoch: UInt64 = 0
    var enteredBackgroundAt: Date?
    var lastInteractionAt: Date = Date()

    /// Called after the vault becomes usable (unlock / reset).
    var onUnlocked: (() async -> Void)?
    /// Called after the vault locked; slices must drop all in-memory data.
    var onLockedCleanup: (() -> Void)?
    /// Escape hatch when core.initialize failed at startup due to corrupted vault/key mismatch.
    var onResetUninitializedVault: (() async throws -> VaultLockState)?

    private let defaults: UserDefaults
    static let kAutoLockMinutes = "ssh1001.autoLockMinutes"
    static let autoLockChoices = [0, 1, 5, 15, 30, 60]

    init(
        core: Ssh1001CoreBridge = .shared,
        keychain: KeychainMasterKeyStore = .shared,
        toast: ToastCenter,
        defaults: UserDefaults = .standard
    ) {
        self.core = core
        self.keychain = keychain
        self.toast = toast
        self.defaults = defaults
        let saved = defaults.object(forKey: Self.kAutoLockMinutes) as? Int ?? 5
        self.autoLockMinutes = Self.autoLockChoices.contains(saved) ? saved : 5
    }

    var isLocked: Bool { lockState.locked }

    var lockProtectionActive: Bool {
        lockState.hasPassword
    }

    func touchInteraction(now: Date = Date()) {
        lastInteractionAt = now
    }

    func shouldAutoLock(since: Date?, now: Date = Date()) -> Bool {
        guard let since, lockProtectionActive, !isLocked, autoLockMinutes > 0 else { return false }
        return now.timeIntervalSince(since) >= Double(autoLockMinutes * 60)
    }

    func refreshLockState() async {
        if let st: VaultLockState = try? await core.callEmpty("getVaultLockState") { lockState = st }
    }

    func unlockWithPassword(_ password: String) async -> Bool {
        do {
            let ok: Bool = try await core.call("unlockVault", ["password": password])
            guard ok else { return false }
            startupError = nil
            lastInteractionAt = Date()
            lockState = (try? await core.callEmpty("getVaultLockState")) ?? VaultLockState(locked: false, hasPassword: !password.isEmpty)
            await finishUnlock()
            return true
        } catch {
            return false
        }
    }

    func lockNow() async {
        guard lockState.hasPassword else { return }
        let _: Bool? = try? await core.callEmpty("stopWatchSyncInbox")
        let _: Bool? = try? await core.callEmpty("lockVault")
        applyLockedUICleanup()
    }

    func applyLockedUICleanup() {
        loadEpoch &+= 1
        lockState.locked = true
        onLockedCleanup?()
    }

    func setMasterPassword(current: String, newPassword: String) async -> Bool {
        do {
            let ok: Bool = try await core.call("setVaultPassword", ["currentPassword": current, "newPassword": newPassword])
            guard ok else { return false }
            keychain.clearLegacyBiometricItem()
            lastInteractionAt = Date()
            lockState = (try? await core.callEmpty("getVaultLockState")) ?? VaultLockState(locked: false, hasPassword: !newPassword.isEmpty)
            toast.show(newPassword.isEmpty ? "已关闭锁定" : "已更新锁定密码")
            return true
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return false
        }
    }

    func setAutoLockMinutes(_ minutes: Int) {
        let clamped = Self.autoLockChoices.contains(minutes) ? minutes : 0
        autoLockMinutes = clamped
        defaults.set(clamped, forKey: Self.kAutoLockMinutes)
        lastInteractionAt = Date()
    }

    func resetVault() async {
        do {
            if let err = startupError, !err.isEmpty, let recover = onResetUninitializedVault {
                let fresh = try await recover()
                startupError = nil
                lastInteractionAt = Date()
                lockState = fresh
                await finishUnlock()
                toast.show("已备份旧文件并重置")
                return
            }
            let _: Bool? = try? await core.callEmpty("stopWatchSyncInbox")
            let _: String = try await core.callEmpty("resetVaultWithBackup")
            applyLockedUICleanup()
            keychain.clearLegacyBiometricItem()
            startupError = nil
            lastInteractionAt = Date()
            var state: VaultLockState = (try? await core.callEmpty("getVaultLockState")) ?? VaultLockState(locked: false, hasPassword: false)
            state.locked = false
            lockState = state
            await finishUnlock()
            toast.show("已备份旧文件并重置")
        } catch {
            toast.show(error.localizedDescription, isError: true)
        }
    }

    private func finishUnlock() async {
        await onUnlocked?()
        let _: Bool? = try? await core.callEmpty("startWatchSyncInbox")
    }
}
