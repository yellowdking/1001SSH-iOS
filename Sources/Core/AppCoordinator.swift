import Combine
import Foundation
import SwiftUI
import UIKit

@MainActor
final class AppCoordinator: ObservableObject {
    @Published var isInitializing: Bool = true

    let toast: ToastCenter
    let router: AppRouter
    let lock: LockStore
    let hosts: HostsStore
    let settings: SettingsStore
    let keys: KeysStore
    let terminal: TerminalStore
    let sftp: SftpStore
    let tools: ToolsStore
    let sync: SyncStore
    let diagnostics: DiagnosticsStore
    let tunnels: TunnelsStore
    let ops: OpsStore
    let batch: BatchStore
    let snapshots: SnapshotsStore

    nonisolated let core: Ssh1001CoreBridge
    nonisolated let keychain: KeychainMasterKeyStore
    nonisolated let bgGuard: BackgroundSessionGuard

    private var hasBootstrapped = false
    private var lastAppliedAutocompleteEnabled: Bool = true
    private var lastAppliedAutocompleteHistory: Bool = true
    @Published private(set) var pendingNetworkHandoff = false
    private var cancellables = Set<AnyCancellable>()

    init(
        core: Ssh1001CoreBridge = .shared,
        keychain: KeychainMasterKeyStore = .shared,
        bgGuard: BackgroundSessionGuard = .shared,
        defaults: UserDefaults = .standard
    ) {
        self.core = core
        self.keychain = keychain
        self.bgGuard = bgGuard
        let toast = ToastCenter()
        let router = AppRouter()
        let lock = LockStore(core: core, keychain: keychain, toast: toast, defaults: defaults)
        let hosts = HostsStore(core: core, lock: lock, toast: toast)
        let settings = SettingsStore(core: core, lock: lock, toast: toast, defaults: defaults)
        self.toast = toast
        self.router = router
        self.lock = lock
        self.hosts = hosts
        self.settings = settings
        self.keys = KeysStore(core: core, lock: lock, toast: toast, hosts: hosts, settings: settings)
        let terminal = TerminalStore(core: core, lock: lock, toast: toast, router: router, hosts: hosts, settings: settings, bgGuard: bgGuard)
        self.terminal = terminal
        self.sftp = SftpStore(core: core, lock: lock)
        self.tools = ToolsStore(core: core, lock: lock, toast: toast, terminal: terminal)
        self.sync = SyncStore(core: core, lock: lock, toast: toast)
        self.diagnostics = DiagnosticsStore(core: core, lock: lock, toast: toast)
        self.tunnels = TunnelsStore(core: core, lock: lock, toast: toast)
        self.ops = OpsStore(core: core, lock: lock, toast: toast)
        self.batch = BatchStore(core: core, lock: lock, toast: toast)
        self.snapshots = SnapshotsStore(core: core, lock: lock, toast: toast)
        wireStores()
    }

    private func wireStores() {
        lastAppliedAutocompleteEnabled = settings.settings.autocompleteEnabled
        lastAppliedAutocompleteHistory = settings.settings.autocompleteFromHistory
        settings.onSettingsChanged = { [weak self] cfg in
            guard let self else { return }
            self.terminal.applyKeywordHighlight(cfg.keywordHighlightEnabled)
            let acChanged = (cfg.autocompleteEnabled != self.lastAppliedAutocompleteEnabled)
                || (cfg.autocompleteFromHistory != self.lastAppliedAutocompleteHistory)
            self.lastAppliedAutocompleteEnabled = cfg.autocompleteEnabled
            self.lastAppliedAutocompleteHistory = cfg.autocompleteFromHistory
            if !cfg.autocompleteEnabled {
                self.terminal.clearCompletions()
            } else if acChanged {
                self.terminal.refreshActiveCompletionsImmediate()
            }
            if let sid = self.terminal.activeSessionId, !sid.isEmpty {
                Task { _ = try? await self.terminal.sessionProxyGetStatus(sessionId: sid) }
            }
        }
        terminal.onSessionsChanged = { [weak self] activeIds in self?.ops.pruneClosedSessions(activeSessionIds: activeIds) }
        hosts.onServerDeleted = { [weak self] in
            guard let self else { return }
            await self.keys.refresh()
            await self.tunnels.refresh()
            await self.snapshots.refresh()
        }
        hosts.onServerSaved = { [weak self] in
            guard let self else { return }
            await self.keys.refresh()
        }
        lock.onUnlocked = { [weak self] in
            guard let self else { return }
            await self.refreshAll()
            if self.pendingNetworkHandoff && self.router.isSceneActive && !self.lock.isLocked {
                self.pendingNetworkHandoff = false
                let _: Bool? = try? await self.core.callEmpty("restartWatchSyncInbox")
                await self.sync.refreshSyncInboxQuietly()
            }
        }
        lock.onLockedCleanup = { [weak self] in self?.resetAllStores() }
        lock.onResetUninitializedVault = { [weak self] in
            guard let self else { throw Ssh1001CoreError.notInitialized }
            return try await self.discardAndReinitializeVault()
        }
        sync.onDataImported = { [weak self] in await self?.refreshAll() }
        snapshots.onSnapshotRestored = { [weak self] in await self?.refreshAll() }
        settings.onWebdavRestored = { [weak self] in await self?.refreshAll() }
        // Inspect emitted newState directly (or after didSet on main queue) because @Published emits during willSet.
        lock.$lockState
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newState in
                guard let self else { return }
                let active = !newState.locked && self.router.selectedTab == .terminal && (self.terminal.activeSession?.isConnected == true)
                self.bgGuard.updateIdleTimer(activeTerminalVisible: active)
            }
            .store(in: &cancellables)
    }

    func resetAllStores() {
        terminal.reset()
        sftp.reset()
        sync.reset()
        hosts.reset()
        keys.reset()
        tools.reset()
        settings.reset()
        diagnostics.reset()
        tunnels.reset()
        ops.reset()
        batch.reset()
        snapshots.reset()
        terminal.syncIdleTimerState()
    }

    // MARK: - Bootstrap

    func bootstrap() {
        guard !hasBootstrapped else { return }
        hasBootstrapped = true
        Task { await performBootstrap() }
    }

    private func performBootstrap() async {
        do {
            let (dataDir, tempDir) = try prepareSandboxDirectories()
            sftp.tempDir = tempDir
            let deviceKeyHex = try keychain.loadOrCreateDeviceKeyHex()
            let devName = UIDevice.current.name.trimmingCharacters(in: .whitespacesAndNewlines)
            wireCoreCallbacks()

            let initState = try await core.initialize(
                dataDir: dataDir.path, tempDir: tempDir.path,
                deviceName: devName.isEmpty ? AgDevice.defaultDeviceLabel : devName,
                appVersion: settings.appVersion, deviceKeyHex: deviceKeyHex
            )
            lock.startupError = nil
            lock.lockState = initState
            lock.touchInteraction()
            isInitializing = false
            bgGuard.startMonitoringNetwork()

            if !initState.locked {
                await refreshAll()
                let _: Bool? = try? await core.callEmpty("startWatchSyncInbox")
                if settings.settings.checkUpdatesOnStartup { Task { await settings.checkUpdatesQuietly() } }
            }
        } catch {
            lock.startupError = error.localizedDescription
            lock.lockState = VaultLockState(locked: true, hasPassword: false)
            isInitializing = false
            toast.show(error.localizedDescription, isError: true)
        }
    }

    private func discardAndReinitializeVault() async throws -> VaultLockState {
        let (dataDir, tempDir) = try prepareSandboxDirectories()
        sftp.tempDir = tempDir
        let vaultFile = dataDir.appendingPathComponent("gsshconfig/vault.gsv")
        let fm = FileManager.default
        if fm.fileExists(atPath: vaultFile.path) {
            let backup = vaultFile.deletingLastPathComponent()
                .appendingPathComponent("vault.gsv.bak.\(Int(Date().timeIntervalSince1970))")
            try fm.moveItem(at: vaultFile, to: backup)
        }
        keychain.resetDeviceKey()
        let deviceKeyHex = try keychain.loadOrCreateDeviceKeyHex()
        let devName = UIDevice.current.name.trimmingCharacters(in: .whitespacesAndNewlines)
        wireCoreCallbacks()
        let state = try await core.initialize(
            dataDir: dataDir.path, tempDir: tempDir.path,
            deviceName: devName.isEmpty ? AgDevice.defaultDeviceLabel : devName,
            appVersion: settings.appVersion, deviceKeyHex: deviceKeyHex
        )
        bgGuard.startMonitoringNetwork()
        return state
    }

    private func prepareSandboxDirectories() throws -> (URL, URL) {
        let fm = FileManager.default
        let appSupport = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var dataDir = appSupport.appendingPathComponent("1001SSH", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? dataDir.setResourceValues(resourceValues)

        let tempDir = fm.temporaryDirectory.appendingPathComponent("1001SSH-Temp", isDirectory: true)
        if fm.fileExists(atPath: tempDir.path) { try? fm.removeItem(at: tempDir) }
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        return (dataDir, tempDir)
    }

    private func wireCoreCallbacks() {
        let registry = terminal.controllerRegistry
        core.onTerminalData = { sessionId, bytes in registry.feedOrBuffer(sessionId: sessionId, data: bytes) }
        core.onEvent = { [weak self] envelope in Task { @MainActor [weak self] in self?.handleCoreEvent(envelope) } }
        core.onWriteFailure = { [weak self] message in
            Task { @MainActor [weak self] in self?.toast.show(message, isError: true) }
        }
        bgGuard.onNetworkHandoff = { [weak self] in Task { @MainActor [weak self] in await self?.handleNetworkHandoff() } }
    }

    // MARK: - Loading

    func refreshAll() async {
        let epoch = lock.loadEpoch
        async let h: Void = hosts.refresh()
        async let k: Void = keys.refresh()
        async let s: Void = settings.refresh()
        async let t: Void = tools.refresh()
        async let o: Void = sync.refreshOverview()
        async let tn: Void = tunnels.refresh()
        async let sn: Void = snapshots.refresh()
        _ = await (h, k, s, t, o, tn, sn)
        guard !lock.isLocked, lock.loadEpoch == epoch else { return }
        Task { [weak self] in await self?.sync.refreshSyncInboxQuietly() }
    }

    func handleNetworkHandoff() async {
        guard router.isSceneActive else {
            pendingNetworkHandoff = true
            return
        }
        guard !lock.isLocked else {
            pendingNetworkHandoff = true
            return
        }
        pendingNetworkHandoff = false
        let _: Bool? = try? await core.callEmpty("restartWatchSyncInbox")
        await sync.refreshSyncInboxQuietly()
    }

    // MARK: - Core event routing

    func handleCoreEvent(_ env: CoreEventEnvelope) {
        switch env.type {
        case "session:status":
            if let session = env.session { terminal.handleSessionStatus(session) }
        case "host:os":
            if let hostOs = env.hostOs { hosts.applyHostOS(serverId: hostOs.serverId, osId: hostOs.osId) }
        case "session:cwd":
            let resolvedPath = (env.cwd?.isEmpty == false ? env.cwd : env.path) ?? ""
            if let sid = env.sessionId, !sid.isEmpty, !resolvedPath.isEmpty {
                terminal.handleCoreSessionCwdEvent(sessionId: sid, path: resolvedPath)
            }
        case "autocomplete:dir-ready":
            if let sid = env.sessionId, !sid.isEmpty, sid == terminal.activeSessionId {
                terminal.refreshActiveCompletionsImmediate()
            }
        case "sftp:progress":
            if let prog = env.progress { sftp.handleProgress(prog) }
        case "sftp:peer-done":
            sftp.handlePeerDone(sessionId: env.sessionId ?? "", dstDir: env.path ?? "")
        case "sync:inbox":
            if let items = env.items { sync.handleInbox(items) }
        case "sync:flow":
            if let status = env.status { sync.handleFlow(status) }
        case "history:updated":
            if !lock.isLocked { Task { await tools.refreshHistory(serverId: env.serverId ?? "") } }
        case "tunnel:status":
            if let tunnel = env.tunnel { tunnels.applyTunnelEvent(tunnel) }
        case "setip:sync-prompt":
            if !lock.isLocked, let prompt = env.setipPrompt {
                terminal.handleSetipSyncPrompt(prompt)
            }
        case "compose:update-available":
            if !lock.isLocked, let prompt = env.composePrompt {
                terminal.handleComposeUpdateAvailable(prompt)
            }
        case "compose:update-cleared":
            if !lock.isLocked {
                let sid = env.sessionId ?? ""
                let dir = (env.dir?.isEmpty == false ? env.dir : env.path) ?? ""
                terminal.handleComposeUpdateCleared(sessionId: sid, dir: dir)
            }
        case "compose:update-progress":
            if !lock.isLocked, let prog = env.composeProgress {
                terminal.handleComposeUpdateProgress(prog)
                ops.handleComposeUpdateProgress(prog)
            }
        case "docker:update-summary":
            if !lock.isLocked, var summary = env.dockerUpdate {
                if summary.sessionId.isEmpty, let sid = env.sessionId, !sid.isEmpty {
                    summary.sessionId = sid
                }
                terminal.handleDockerUpdateSummary(summary)
                ops.handleDockerUpdateSummary(summary)
            }
        case "proxy:session-status":
            if !lock.isLocked, let st = env.remoteProxy {
                terminal.handleRemoteProxyStatus(st)
            }
        case "proxy:download-progress":
            if !lock.isLocked, let prog = env.proxyDownload {
                terminal.handleProxyDownloadProgress(prog)
                ops.handleProxyDownloadProgress(prog)
            }
        case "webdav:status":
            if !lock.isLocked, let wd = env.webdav {
                settings.handleWebdavStatus(wd)
            }
        case "ops:health-report":
            if !lock.isLocked, var rep = env.healthReport {
                if rep.sessionId.isEmpty, let sid = env.sessionId, !sid.isEmpty {
                    rep.sessionId = sid
                }
                ops.handleHealthReport(rep)
            }
        case "ops:health-progress":
            if !lock.isLocked, var prog = env.healthProgress {
                if prog.sessionId.isEmpty, let sid = env.sessionId, !sid.isEmpty {
                    prog.sessionId = sid
                }
                ops.handleHealthProgress(prog)
            }
        case "vault:locked":
            lock.applyLockedUICleanup()
        default:
            break
        }
    }

    // MARK: - v2.5.0 Session Proxy & Proxy Download RPC Wrappers

    @discardableResult
    func sessionProxyGetStatus(sessionId: String) async throws -> RemoteProxyStatus {
        try await terminal.sessionProxyGetStatus(sessionId: sessionId)
    }

    @discardableResult
    func sessionProxySetEnabled(sessionId: String, enabled: Bool, injectEnv: Bool = true) async throws -> RemoteProxyStatus {
        try await terminal.sessionProxySetEnabled(sessionId: sessionId, enabled: enabled, injectEnv: injectEnv)
    }

    @discardableResult
    func sessionProxySystemUpdate(sessionId: String, mode: String) async throws -> RemoteProxyStatus {
        try await terminal.sessionProxySystemUpdate(sessionId: sessionId, mode: mode)
    }

    @discardableResult
    func sessionProxyDownload(_ req: ProxyDownloadRequest) async throws -> ProxyDownloadResult {
        try await terminal.sessionProxyDownload(req)
    }

    // MARK: - Scene lifecycle

    func handleScenePhase(_ phase: ScenePhase) {
        let protected = lock.lockProtectionActive
        switch phase {
        case .inactive:
            router.isSceneActive = false
            if protected || lock.isLocked { lock.showPrivacyShield = true }
            bgGuard.updateIdleTimer(activeTerminalVisible: false)
        case .background:
            router.isSceneActive = false
            if lock.enteredBackgroundAt == nil { lock.enteredBackgroundAt = Date() }
            if protected || lock.isLocked { lock.showPrivacyShield = true }
            let hasWork = terminal.hasActiveWork || sftp.hasActiveTransfers
                || sync.activeSyncFlow?.isActiveFlow == true || tunnels.hasRunningTunnels || batch.isExecuting
                || ops.hasActiveHealthWork
            bgGuard.handleDidEnterBackground(hasActiveWork: hasWork)
        case .active:
            router.isSceneActive = true
            var willLock = false
            if lock.shouldAutoLock(since: lock.enteredBackgroundAt) {
                willLock = true
                lock.enteredBackgroundAt = nil
                lock.applyLockedUICleanup()
                lock.showPrivacyShield = false
                Task { await lock.lockNow() }
            } else {
                lock.enteredBackgroundAt = nil
                lock.showPrivacyShield = false
                lock.touchInteraction()
            }
            let activeTerm = !lock.isLocked && router.selectedTab == .terminal && (terminal.activeSession?.isConnected == true)
            bgGuard.handleWillEnterForeground(activeTerminalVisible: activeTerm)
            if !willLock && !lock.isLocked {
                let shouldReplayHandoff = pendingNetworkHandoff
                if shouldReplayHandoff { pendingNetworkHandoff = false }
                Task { @MainActor [weak self] in
                    guard let self, !self.lock.isLocked else { return }
                    if shouldReplayHandoff {
                        let _: Bool? = try? await self.core.callEmpty("restartWatchSyncInbox")
                    }
                    await self.sync.refreshSyncInboxQuietly()
                }
            }
        @unknown default:
            break
        }
    }
}

// MARK: - Environment injection

struct StoreInjection: ViewModifier {
    let app: AppCoordinator
    @ObservedObject private var settingsStore: SettingsStore

    init(app: AppCoordinator) {
        self.app = app
        self._settingsStore = ObservedObject(wrappedValue: app.settings)
    }

    func body(content: Content) -> some View {
        content
            .id(settingsStore.activeSkin)
            .preferredColorScheme(settingsStore.activeSkin.isLight ? .light : .dark)
            .environmentObject(app)
            .environmentObject(app.toast)
            .environmentObject(app.router)
            .environmentObject(app.lock)
            .environmentObject(app.hosts)
            .environmentObject(app.keys)
            .environmentObject(app.settings)
            .environmentObject(app.terminal)
            .environmentObject(app.sftp)
            .environmentObject(app.tools)
            .environmentObject(app.sync)
            .environmentObject(app.diagnostics)
            .environmentObject(app.tunnels)
            .environmentObject(app.ops)
            .environmentObject(app.batch)
            .environmentObject(app.snapshots)
    }
}

extension View {
    /// Re-injects every slice store; use on `.sheet` / `.fullScreenCover` content.
    func injectStores(_ app: AppCoordinator) -> some View {
        modifier(StoreInjection(app: app))
    }
}
