import Combine
import Foundation

struct WebdavStatusFeedback: Equatable, Sendable {
    let ok: Bool
    let text: String
}

enum WebdavSyncResultStatus: Equatable, Sendable {
    case success
    case remoteExistsGuard
    case failure
}

@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: AppSettings = AppSettings() {
        didSet {
            syncActiveSkin(from: settings.theme)
            if !suppressSettingsCallback {
                onSettingsChanged?(settings)
            }
        }
    }
    @Published var activeSkin: AgSkin = AgPalette.currentSkin
    @Published var sshCache: SSHCacheInfo = SSHCacheInfo()
    @Published var updateResult: UpdateCheckResult? = nil
    @Published var isCheckingUpdate: Bool = false
    @Published var proxyTestResult: ProxyTestResult? = nil
    @Published var isTestingProxy: Bool = false
    @Published var webdavView: WebDAVSyncView = WebDAVSyncView()
    @Published var webdavBusyAction: String = ""
    @Published var webdavFeedback: WebdavStatusFeedback? = nil
    @Published var touchMode: TouchCursorMode
    @Published var touchSensitivity: TouchSensitivity
    @Published var touchInertiaEnabled: Bool
    @Published var appVersion: String

    nonisolated let core: Ssh1001CoreBridge
    let lock: LockStore
    let toast: ToastCenter
    var onSettingsChanged: ((AppSettings) -> Void)?
    var onWebdavRestored: (() async -> Void)?

    private let defaults: UserDefaults
    private let kTouchMode = "ssh1001.touchMode"
    private let kTouchSensitivity = "ssh1001.touchSensitivity"
    private let kTouchInertia = "ssh1001.touchInertiaEnabled"
    private var suppressSettingsCallback = false
    static let fallbackVersion = "2.8.1"
    static let buildNumber = 20801
    static let webdavRemoteExistsPrefix = "ERR_WEBDAV_REMOTE_EXISTS:"

    init(core: Ssh1001CoreBridge = .shared, lock: LockStore, toast: ToastCenter, defaults: UserDefaults = .standard) {
        self.core = core
        self.lock = lock
        self.toast = toast
        self.defaults = defaults
        self.touchMode = TouchCursorMode(rawValue: defaults.string(forKey: kTouchMode) ?? "auto") ?? .auto
        self.touchSensitivity = TouchSensitivity(rawValue: defaults.string(forKey: kTouchSensitivity) ?? "standard") ?? .standard
        self.touchInertiaEnabled = (defaults.object(forKey: kTouchInertia) as? Bool) ?? true
        let bundleVer = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        self.appVersion = (bundleVer?.isEmpty == false) ? bundleVer! : Self.fallbackVersion
        let initialSkin = AgSkin.jadeIce
        self.activeSkin = initialSkin
        AgPalette.applySkin(initialSkin)
    }

    private func syncActiveSkin(from rawTheme: String) {
        let resolved = AgSkin.from(rawTheme)
        if activeSkin != resolved {
            activeSkin = resolved
        }
        AgPalette.applySkin(resolved)
    }

    func selectSkin(_ skin: AgSkin) {
        var next = settings
        next.theme = skin.rawValue
        syncActiveSkin(from: skin.rawValue)
        Task { await updateSettings(next) }
    }

    func refresh() async {
        let epoch = lock.loadEpoch
        guard !lock.isLocked else { return }
        async let cfgTask: AppSettings? = try? core.callEmpty("getSettings")
        async let cacheTask: SSHCacheInfo? = try? core.callEmpty("getSSHCacheInfo")
        async let webdavTask: WebDAVSyncView? = try? core.callEmpty("getWebDAVConfig")
        let (cfg, cache, wd) = await (cfgTask, cacheTask, webdavTask)
        guard !lock.isLocked, lock.loadEpoch == epoch else { return }
        if let cfg { settings = cfg }
        if let cache { sshCache = cache }
        if let wd { webdavView = wd }
    }

    func reset() {
        settings = AppSettings()
        updateResult = nil
        proxyTestResult = nil
        isTestingProxy = false
        webdavView = WebDAVSyncView()
        webdavBusyAction = ""
        webdavFeedback = nil
        sshCache = SSHCacheInfo()
    }

    func updateSettings(_ next: AppSettings) async {
        var clamped = next
        clamped.theme = AgSkin.from(clamped.theme).rawValue
        clamped.terminalFontSize = max(10, min(26, clamped.terminalFontSize))
        suppressSettingsCallback = true
        settings = clamped
        suppressSettingsCallback = false
        do {
            let saved: AppSettings = try await core.call("saveSettings", clamped)
            suppressSettingsCallback = true
            settings = saved
            suppressSettingsCallback = false
            onSettingsChanged?(settings)
        } catch {
            onSettingsChanged?(settings)
            toast.show(error.localizedDescription, isError: true)
        }
    }

    func refreshSSHCache() async {
        let epoch = lock.loadEpoch
        if let info: SSHCacheInfo = try? await core.callEmpty("getSSHCacheInfo"), !lock.isLocked, lock.loadEpoch == epoch {
            sshCache = info
        }
    }

    func deleteTrustedHost(host: String, port: Int) async {
        struct Payload: Codable, Sendable { let host: String; let port: Int }
        do {
            let _: SSHCacheClearResult = try await core.call("clearSSHHostCache", Payload(host: host, port: port))
            await refreshSSHCache()
            toast.show("已清除主机指纹")
        } catch { toast.show(error.localizedDescription, isError: true) }
    }

    func clearAllTrustedHosts() async {
        do {
            let _: SSHCacheClearResult = try await core.callEmpty("clearAllSSHCache")
            await refreshSSHCache()
            toast.show("已清空全部主机指纹")
        } catch { toast.show(error.localizedDescription, isError: true) }
    }

    func setTouchMode(_ mode: TouchCursorMode) { touchMode = mode; persistTouchPreferences() }
    func setTouchSensitivity(_ sens: TouchSensitivity) { touchSensitivity = sens; persistTouchPreferences() }
    func setTouchInertia(_ enabled: Bool) { touchInertiaEnabled = enabled; persistTouchPreferences() }

    func persistTouchPreferences() {
        defaults.set(touchMode.rawValue, forKey: kTouchMode)
        defaults.set(touchSensitivity.rawValue, forKey: kTouchSensitivity)
        defaults.set(touchInertiaEnabled, forKey: kTouchInertia)
    }

    // MARK: - WebDAV Encrypted Sync

    func handleWebdavStatus(_ view: WebDAVSyncView) {
        webdavView = view
        if !view.syncing && view.lastError.isEmpty && !view.lastSyncAt.isEmpty {
            webdavFeedback = nil
        }
    }

    func refreshWebdavConfig() async {
        let epoch = lock.loadEpoch
        guard !lock.isLocked else { return }
        if let view: WebDAVSyncView = try? await core.callEmpty("getWebDAVConfig"),
           !lock.isLocked, lock.loadEpoch == epoch {
            webdavView = view
        }
    }

    func clearWebdavFeedback() {
        webdavFeedback = nil
    }

    static func buildWebdavSaveRequest(
        view: WebDAVSyncView,
        enabled: Bool,
        urlInput: String,
        usernameInput: String,
        passwordInput: String,
        syncPasswordInput: String,
        insecureSkipVerify: Bool
    ) -> WebDAVSyncSaveRequest {
        let cleanUrl = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanUser = usernameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return WebDAVSyncSaveRequest(
            enabled: enabled,
            url: cleanUrl,
            keepExistingUrl: view.hasUrl && cleanUrl.isEmpty,
            username: cleanUser,
            keepExistingUsername: view.hasUsername && cleanUser.isEmpty,
            password: passwordInput,
            keepExistingPassword: view.hasPassword && passwordInput.isEmpty,
            syncPassword: syncPasswordInput,
            keepExistingSyncPassword: view.hasSyncPassword && syncPasswordInput.isEmpty,
            insecureSkipVerify: insecureSkipVerify
        )
    }

    @discardableResult
    func saveWebdavConfig(_ req: WebDAVSyncSaveRequest, showToast: Bool = true) async -> Bool {
        guard webdavBusyAction.isEmpty else { return false }
        webdavBusyAction = "save"
        webdavFeedback = nil
        defer { webdavBusyAction = "" }
        do {
            let saved: WebDAVSyncView = try await core.call("saveWebDAVConfig", req)
            webdavView = saved
            if showToast { toast.show("已保存") }
            return true
        } catch {
            let msg = error.localizedDescription
            webdavFeedback = WebdavStatusFeedback(ok: false, text: msg)
            toast.show(msg, isError: true)
            return false
        }
    }

    func testWebdavConnection(_ req: WebDAVSyncSaveRequest) async {
        guard webdavBusyAction.isEmpty else { return }
        if req.url.isEmpty && !req.keepExistingUrl {
            webdavFeedback = WebdavStatusFeedback(ok: false, text: "请输入地址")
            return
        }
        webdavBusyAction = "test"
        webdavFeedback = nil
        defer { webdavBusyAction = "" }
        do {
            let res: WebDAVTestResult = try await core.call("testWebDAVConnection", req)
            if res.ok {
                webdavFeedback = WebdavStatusFeedback(ok: true, text: "已连通 \(max(1, res.latencyMs))ms")
            } else {
                webdavFeedback = WebdavStatusFeedback(ok: false, text: res.message.isEmpty ? "连接失败" : res.message)
            }
        } catch {
            webdavFeedback = WebdavStatusFeedback(ok: false, text: error.localizedDescription)
        }
    }

    @discardableResult
    func syncWebdavNow(_ req: WebDAVSyncSaveRequest, forceOverwriteEmpty: Bool = false) async -> WebdavSyncResultStatus {
        guard webdavBusyAction.isEmpty else { return .failure }
        if req.url.isEmpty && !req.keepExistingUrl {
            webdavFeedback = WebdavStatusFeedback(ok: false, text: "请输入地址")
            return .failure
        }
        if req.syncPassword.isEmpty && !req.keepExistingSyncPassword {
            webdavFeedback = WebdavStatusFeedback(ok: false, text: "请设置同步密码")
            return .failure
        }
        struct SyncPayload: Encodable, Sendable {
            let config: WebDAVSyncSaveRequest
            let forceOverwriteEmpty: Bool
        }
        webdavBusyAction = "sync"
        webdavFeedback = nil
        defer { webdavBusyAction = "" }
        do {
            let saved: WebDAVSyncView = try await core.call(
                "syncWebDAVNow",
                SyncPayload(config: req, forceOverwriteEmpty: forceOverwriteEmpty)
            )
            webdavView = saved
            toast.show("已同步")
            return .success
        } catch {
            let raw = error.localizedDescription
            if raw.contains(Self.webdavRemoteExistsPrefix) && !forceOverwriteEmpty {
                return .remoteExistsGuard
            }
            let clean = raw.replacingOccurrences(of: Self.webdavRemoteExistsPrefix, with: "")
            webdavFeedback = WebdavStatusFeedback(ok: false, text: clean)
            toast.show(clean, isError: true)
            return .failure
        }
    }

    @discardableResult
    func restoreWebdavSync(_ req: WebDAVSyncSaveRequest) async -> Bool {
        guard webdavBusyAction.isEmpty else { return false }
        if req.url.isEmpty && !req.keepExistingUrl {
            webdavFeedback = WebdavStatusFeedback(ok: false, text: "请输入地址")
            return false
        }
        if req.syncPassword.isEmpty && !req.keepExistingSyncPassword {
            webdavFeedback = WebdavStatusFeedback(ok: false, text: "请输入同步密码")
            return false
        }
        webdavBusyAction = "restore"
        webdavFeedback = nil
        defer { webdavBusyAction = "" }
        do {
            let _: WebDAVRestoreResult = try await core.call("restoreWebDAVSync", req)
            if let latest: WebDAVSyncView = try? await core.callEmpty("getWebDAVConfig") {
                webdavView = latest
            }
            toast.show("已恢复")
            await onWebdavRestored?()
            return true
        } catch {
            let msg = error.localizedDescription
            webdavFeedback = WebdavStatusFeedback(ok: false, text: msg)
            toast.show(msg, isError: true)
            return false
        }
    }

    @discardableResult
    func clearWebdavConfig() async -> Bool {
        guard webdavBusyAction.isEmpty else { return false }
        webdavBusyAction = "clear"
        webdavFeedback = nil
        defer { webdavBusyAction = "" }
        do {
            let cleared: WebDAVSyncView = try await core.callEmpty("clearWebDAVConfig")
            webdavView = cleared
            toast.show("已清除")
            return true
        } catch {
            let msg = error.localizedDescription
            webdavFeedback = WebdavStatusFeedback(ok: false, text: msg)
            toast.show(msg, isError: true)
            return false
        }
    }

    func checkUpdates() async {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        defer { isCheckingUpdate = false }
        do {
            let res: UpdateCheckResult = try await core.callEmpty("checkForUpdates")
            updateResult = res
            toast.show(res.hasUpdate ? "发现新版本 v\(res.latestVersion)" : "已是最新版本")
        } catch {
            toast.show(error.localizedDescription, isError: true)
        }
    }

    func checkUpdatesQuietly() async {
        if let res: UpdateCheckResult = try? await core.callEmpty("checkForUpdates") { updateResult = res }
    }

    @discardableResult
    func testAppProxy(_ payload: AppProxyTestPayload? = nil) async -> ProxyTestResult {
        guard !isTestingProxy else {
            return proxyTestResult ?? ProxyTestResult(ok: false, latencyMs: 0, message: "测试中")
        }
        isTestingProxy = true
        defer { isTestingProxy = false }
        let req = payload ?? AppProxyTestPayload(
            type: settings.appProxyType,
            host: settings.appProxyHost,
            port: settings.appProxyPort,
            username: settings.appProxyUsername,
            password: settings.appProxyPassword
        )
        do {
            let res: ProxyTestResult = try await core.call("testAppProxy", req)
            proxyTestResult = res
            return res
        } catch {
            let fallback = ProxyTestResult(ok: false, latencyMs: 0, message: error.localizedDescription)
            proxyTestResult = fallback
            return fallback
        }
    }
}
