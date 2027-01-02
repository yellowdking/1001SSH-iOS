import Foundation
#if canImport(Ssh1001Core)
@_implementationOnly import Ssh1001Core
#endif

struct EmptyPayload: Codable, Sendable {
    init() {}
}

enum Ssh1001CoreError: LocalizedError {
    case notInitialized
    case bridgeFailure(String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .notInitialized:
            return "核心尚未初始化"
        case .bridgeFailure(let msg):
            return msg
        case .invalidResponse:
            return "核心返回格式异常"
        }
    }
}

struct CoreRPCEnvelope<T: Decodable>: Decodable {
    let ok: Bool
    let data: T?
    let error: String?
    let errorCode: String?
}

struct HostOSEvent: Codable, Equatable, Sendable {
    let serverId: String
    let osId: String
}

struct CoreEventEnvelope: Decodable, Sendable {
    let type: String
    let sessionId: String?
    let dataB64: String?
    let path: String?
    let cwd: String?
    let dir: String?
    let session: SessionInfo?
    let progress: TransferProgress?
    let items: [SyncInboxItem]?
    let status: SyncFlowStatus?
    let serverId: String?
    let tunnel: TunnelView?
    let setipPrompt: SetipSyncPromptEvent?
    let composePrompt: ComposeUpdatePrompt?
    let composeProgress: ComposeUpdateProgressEvent?
    let dockerUpdate: DockerUpdateSummary?
    let remoteProxy: RemoteProxyStatus?
    let proxyDownload: ProxyDownloadProgressEvent?
    let webdav: WebDAVSyncView?
    let hostOs: HostOSEvent?
    let healthReport: ServerHealthReport?
    let healthProgress: HealthActionProgressEvent?

    enum CodingKeys: String, CodingKey {
        case type, sessionId, dataB64, path, cwd, dir, session, progress, items, status, serverId
        case tunnel, setipPrompt, composePrompt, composeProgress, dockerUpdate, remoteProxy
        case proxyDownload, webdav, hostOs, data
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = (try? c.decode(String.self, forKey: .type)) ?? ""
        sessionId = try? c.decodeIfPresent(String.self, forKey: .sessionId)
        dataB64 = try? c.decodeIfPresent(String.self, forKey: .dataB64)
        path = try? c.decodeIfPresent(String.self, forKey: .path)
        cwd = try? c.decodeIfPresent(String.self, forKey: .cwd)
        dir = try? c.decodeIfPresent(String.self, forKey: .dir)
        session = try? c.decodeIfPresent(SessionInfo.self, forKey: .session)
        progress = try? c.decodeIfPresent(TransferProgress.self, forKey: .progress)
        items = try? c.decodeIfPresent([SyncInboxItem].self, forKey: .items)
        status = try? c.decodeIfPresent(SyncFlowStatus.self, forKey: .status)
        serverId = try? c.decodeIfPresent(String.self, forKey: .serverId)
        tunnel = try? c.decodeIfPresent(TunnelView.self, forKey: .tunnel)
        setipPrompt = try? c.decodeIfPresent(SetipSyncPromptEvent.self, forKey: .setipPrompt)
        composePrompt = try? c.decodeIfPresent(ComposeUpdatePrompt.self, forKey: .composePrompt)
        composeProgress = try? c.decodeIfPresent(ComposeUpdateProgressEvent.self, forKey: .composeProgress)
        dockerUpdate = try? c.decodeIfPresent(DockerUpdateSummary.self, forKey: .dockerUpdate)
        remoteProxy = try? c.decodeIfPresent(RemoteProxyStatus.self, forKey: .remoteProxy)
        proxyDownload = try? c.decodeIfPresent(ProxyDownloadProgressEvent.self, forKey: .proxyDownload)
        webdav = try? c.decodeIfPresent(WebDAVSyncView.self, forKey: .webdav)
        hostOs = try? c.decodeIfPresent(HostOSEvent.self, forKey: .hostOs)
        if type == "ops:health-report" {
            healthReport = try? c.decodeIfPresent(ServerHealthReport.self, forKey: .data)
            healthProgress = nil
        } else if type == "ops:health-progress" {
            healthReport = nil
            healthProgress = try? c.decodeIfPresent(HealthActionProgressEvent.self, forKey: .data)
        } else {
            healthReport = nil
            healthProgress = nil
        }
    }
}

final class Ssh1001CoreBridge: @unchecked Sendable {
    static let shared = Ssh1001CoreBridge()

    static var isNativeCoreLinked: Bool {
        #if canImport(Ssh1001Core)
        return true
        #else
        return false
        #endif
    }

    private let rpcQueue = DispatchQueue(label: "com.ssh1001.ios.core.rpc", qos: .userInitiated, attributes: .concurrent)
    private let eventQueue = DispatchQueue(label: "com.ssh1001.ios.core.events", qos: .userInteractive)
    private let writeQueue = DispatchQueue(label: "com.ssh1001.ios.core.write", qos: .userInteractive)
    let stateLock = NSLock()
    private var initialized = false
    private var eventLoopActive = false
    private var _onTerminalData: (@Sendable (String, Data) -> Void)?
    private var _onEvent: (@Sendable (CoreEventEnvelope) -> Void)?
    private var _onWriteFailure: (@Sendable (String) -> Void)?

    var onTerminalData: (@Sendable (String, Data) -> Void)? {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _onTerminalData }
        set { stateLock.lock(); _onTerminalData = newValue; stateLock.unlock() }
    }

    var onEvent: (@Sendable (CoreEventEnvelope) -> Void)? {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _onEvent }
        set { stateLock.lock(); _onEvent = newValue; stateLock.unlock() }
    }

    var onWriteFailure: (@Sendable (String) -> Void)? {
        get { stateLock.lock(); defer { stateLock.unlock() }; return _onWriteFailure }
        set { stateLock.lock(); _onWriteFailure = newValue; stateLock.unlock() }
    }

    #if !canImport(Ssh1001Core)
    let stub = Ssh1001CoreStubState()
    #endif

    private init() {}

    func initialize(
        dataDir: String,
        tempDir: String,
        deviceName: String,
        appVersion: String,
        deviceKeyHex: String
    ) async throws -> VaultLockState {
        try await withCheckedThrowingContinuation { continuation in
            rpcQueue.async(flags: .barrier) { [weak self] in
                guard let self else {
                    continuation.resume(throwing: Ssh1001CoreError.notInitialized)
                    return
                }
                do {
                    let result = try self.initializeSync(
                        dataDir: dataDir,
                        tempDir: tempDir,
                        deviceName: deviceName,
                        appVersion: appVersion,
                        deviceKeyHex: deviceKeyHex
                    )
                    self.stateLock.lock()
                    self.initialized = true
                    self.stateLock.unlock()
                    self.startEventLoopIfNeeded()
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func call<Req: Encodable & Sendable, Resp: Decodable & Sendable>(
        _ method: String,
        _ payload: Req
    ) async throws -> Resp {
        let payloadJSON: String
        do {
            let encoded = try JSONEncoder().encode(payload)
            payloadJSON = String(data: encoded, encoding: .utf8) ?? "{}"
        } catch {
            throw Ssh1001CoreError.bridgeFailure("请求编码失败: \(error.localizedDescription)")
        }

        return try await withCheckedThrowingContinuation { continuation in
            rpcQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: Ssh1001CoreError.notInitialized)
                    return
                }
                do {
                    let raw = try self.invokeRawJSON(method: method, payloadJSON: payloadJSON)
                    let decoded: Resp = try Self.decodeEnvelope(raw)
                    continuation.resume(returning: decoded)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func callEmpty<Resp: Decodable & Sendable>(_ method: String) async throws -> Resp {
        try await call(method, EmptyPayload())
    }

    // MARK: - Session Proxy, Proxy Download & Docker Updates

    private struct SessionIdPayload: Codable, Sendable {
        let sessionId: String
    }

    private struct SessionProxySetEnabledPayload: Codable, Sendable {
        let sessionId: String
        let enabled: Bool
        let injectEnv: Bool
    }

    private struct SessionProxySystemUpdatePayload: Codable, Sendable {
        let sessionId: String
        let mode: String
    }

    private struct DockerPullImagePayload: Codable, Sendable {
        let sessionId: String
        let image: String
    }

    func sessionProxyGetStatus(sessionId: String) async throws -> RemoteProxyStatus {
        try await call("sessionProxyGetStatus", SessionIdPayload(sessionId: sessionId))
    }

    func sessionProxySetEnabled(sessionId: String, enabled: Bool, injectEnv: Bool = true) async throws -> RemoteProxyStatus {
        try await call(
            "sessionProxySetEnabled",
            SessionProxySetEnabledPayload(sessionId: sessionId, enabled: enabled, injectEnv: injectEnv)
        )
    }

    func sessionProxySystemUpdate(sessionId: String, mode: String) async throws -> RemoteProxyStatus {
        try await call(
            "sessionProxySystemUpdate",
            SessionProxySystemUpdatePayload(sessionId: sessionId, mode: mode)
        )
    }

    func sessionProxyDownload(_ req: ProxyDownloadRequest) async throws -> ProxyDownloadResult {
        try await call("sessionProxyDownload", req)
    }

    func checkDockerUpdates(sessionId: String) async throws -> DockerUpdateSummary {
        try await call("checkDockerUpdates", SessionIdPayload(sessionId: sessionId))
    }

    func dockerDirectPullImage(sessionId: String, image: String) async throws -> Bool {
        try await call("dockerDirectPullImage", DockerPullImagePayload(sessionId: sessionId, image: image))
    }

    func dockerProxyPullImage(sessionId: String, image: String) async throws -> Bool {
        try await call("dockerProxyPullImage", DockerPullImagePayload(sessionId: sessionId, image: image))
    }

    // MARK: - Server Health Check RPCs

    private struct OpsHealthCheckPayload: Codable, Sendable {
        let sessionId: String
        let deep: Bool
        let refreshIndex: Bool
    }

    private struct OpsHealthPreviewUpdatesPayload: Codable, Sendable {
        let sessionId: String
        let securityOnly: Bool
    }

    private struct OpsHealthInspectLogsPayload: Codable, Sendable {
        let sessionId: String
        let itemId: String
        let detail: String
    }

    private struct OpsHealthOptimizePayload: Codable, Sendable {
        let sessionId: String
        let actionIds: [String]
    }

    func opsHealthCheck(sessionId: String, deep: Bool = true, refreshIndex: Bool = false) async throws -> ServerHealthReport {
        try await call("opsHealthCheck", OpsHealthCheckPayload(sessionId: sessionId, deep: deep, refreshIndex: refreshIndex))
    }

    func opsHealthPreviewUpdates(sessionId: String, securityOnly: Bool = false) async throws -> HealthUpdatePreview {
        try await call("opsHealthPreviewUpdates", OpsHealthPreviewUpdatesPayload(sessionId: sessionId, securityOnly: securityOnly))
    }

    func opsHealthInspectIssueLogs(sessionId: String, itemId: String, detail: String = "") async throws -> String {
        try await call("opsHealthInspectIssueLogs", OpsHealthInspectLogsPayload(sessionId: sessionId, itemId: itemId, detail: detail))
    }

    func opsHealthOptimize(sessionId: String, actionIds: [String]) async throws -> HealthOptimizeResult {
        try await call("opsHealthOptimize", OpsHealthOptimizePayload(sessionId: sessionId, actionIds: actionIds))
    }

    func writeInput(sessionId: String, data: Data) {
        guard !sessionId.isEmpty, !data.isEmpty else { return }
        writeQueue.async {
            #if canImport(Ssh1001Core)
            Self.withCStringPointer(sessionId) { sidPtr in
                let byteLen = Int32(clamping: data.count)
                data.withUnsafeBytes { rawBuf in
                    guard let base = rawBuf.baseAddress else { return }
                    let charPtr = UnsafeMutablePointer(mutating: base.assumingMemoryBound(to: CChar.self))
                    _ = Ssh1001CoreWriteInput(sidPtr, charPtr, byteLen)
                }
            }
            #endif
        }
    }

    func writeBroadcastInput(sessionIds: [String], data: Data) {
        let targets = sessionIds.filter { !$0.isEmpty }
        guard !targets.isEmpty, !data.isEmpty else { return }
        writeQueue.async { [weak self] in
            #if canImport(Ssh1001Core)
            let byteLen = Int32(clamping: data.count)
            var failed = 0
            data.withUnsafeBytes { rawBuf in
                guard let base = rawBuf.baseAddress else { return }
                let charPtr = UnsafeMutablePointer(mutating: base.assumingMemoryBound(to: CChar.self))
                for sid in targets {
                    Self.withCStringPointer(sid) { sidPtr in
                        if Ssh1001CoreWriteInput(sidPtr, charPtr, byteLen) != 0 {
                            failed += 1
                        }
                    }
                }
            }
            if failed > 0 {
                let msg = failed == targets.count ? "广播写入失败" : "部分终端写入失败 (\(failed)/\(targets.count))"
                self?.onWriteFailure?(msg)
            }
            #endif
        }
    }

    func setSuspended(_ suspended: Bool) {
        rpcQueue.async {
            #if canImport(Ssh1001Core)
            Ssh1001CoreSetSuspended(suspended ? 1 : 0)
            #endif
        }
    }

    private func startEventLoopIfNeeded() {
        #if canImport(Ssh1001Core)
        stateLock.lock()
        if eventLoopActive { stateLock.unlock(); return }
        eventLoopActive = true
        stateLock.unlock()

        eventQueue.async { [weak self] in
            let decoder = JSONDecoder()
            while let self {
                self.stateLock.lock()
                let active = self.eventLoopActive
                self.stateLock.unlock()
                if !active { break }

                guard let rawPtr = Ssh1001CoreWaitEvents(250, 64) else {
                    Thread.sleep(forTimeInterval: 0.05)
                    continue
                }
                let jsonData: Data? = {
                    defer { Ssh1001CoreFree(rawPtr) }
                    let b0 = rawPtr[0]
                    if b0 == 0 || (b0 == 0x5B && rawPtr[1] == 0x5D && rawPtr[2] == 0) { return nil }
                    let len = Int(strlen(UnsafePointer(rawPtr)))
                    if len == 4 && b0 == 0x6E && rawPtr[1] == 0x75 && rawPtr[2] == 0x6C && rawPtr[3] == 0x6C { return nil }
                    return Data(bytes: rawPtr, count: len)
                }()
                guard let jsonData,
                      let envelopes = try? decoder.decode([CoreEventEnvelope].self, from: jsonData) else { continue }
                self.stateLock.lock()
                let termHandler = self._onTerminalData
                let eventHandler = self._onEvent
                self.stateLock.unlock()
                for env in envelopes {
                    if env.type == "terminal:data",
                       let sid = env.sessionId,
                       let b64 = env.dataB64,
                       let bytes = Data(base64Encoded: b64) {
                        termHandler?(sid, bytes)
                    } else {
                        eventHandler?(env)
                    }
                }
            }
        }
        #endif
    }

    private func initializeSync(
        dataDir: String,
        tempDir: String,
        deviceName: String,
        appVersion: String,
        deviceKeyHex: String
    ) throws -> VaultLockState {
        #if canImport(Ssh1001Core)
        let rawJSON: String? = Self.withCStringPointer(dataDir) { dataPtr in
            Self.withCStringPointer(tempDir) { tempPtr in
                Self.withCStringPointer(deviceName) { devPtr in
                    Self.withCStringPointer(appVersion) { verPtr in
                        Self.withCStringPointer(deviceKeyHex) { keyPtr in
                            guard let ret = Ssh1001CoreInit(dataPtr, tempPtr, devPtr, verPtr, keyPtr) else { return nil }
                            defer { Ssh1001CoreFree(ret) }
                            return String(cString: ret)
                        }
                    }
                }
            }
        }
        guard let rawJSON else { throw Ssh1001CoreError.invalidResponse }
        return try Self.decodeEnvelope(rawJSON)
        #else
        stateLock.lock()
        stub.resetForInit(dataDir: dataDir)
        let st = stub.lockState
        stateLock.unlock()
        return st
        #endif
    }

    private func invokeRawJSON(method: String, payloadJSON: String) throws -> String {
        #if canImport(Ssh1001Core)
        let rawJSON: String? = Self.withCStringPointer(method) { methodPtr in
            Self.withCStringPointer(payloadJSON) { payloadPtr in
                guard let ret = Ssh1001CoreCallJSON(methodPtr, payloadPtr) else { return nil }
                defer { Ssh1001CoreFree(ret) }
                return String(cString: ret)
            }
        }
        guard let rawJSON else { throw Ssh1001CoreError.invalidResponse }
        return rawJSON
        #else
        return try invokeStubJSON(method: method, payloadJSON: payloadJSON)
        #endif
    }

    private static func decodeEnvelope<T: Decodable>(_ rawJSON: String) throws -> T {
        guard let rawData = rawJSON.data(using: .utf8) else { throw Ssh1001CoreError.invalidResponse }
        let decoder = JSONDecoder()
        let env: CoreRPCEnvelope<T>
        do {
            env = try decoder.decode(CoreRPCEnvelope<T>.self, from: rawData)
        } catch {
            throw Ssh1001CoreError.bridgeFailure("响应解析失败: \(error.localizedDescription)")
        }
        guard env.ok else {
            let msg = env.error?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw Ssh1001CoreError.bridgeFailure(msg.isEmpty ? "操作失败" : msg)
        }
        if let value = env.data { return value }
        for fallback in ["[]", "{}", "\"\"", "false", "0"] {
            if let fallbackData = fallback.data(using: .utf8),
               let value = try? decoder.decode(T.self, from: fallbackData) {
                return value
            }
        }
        throw Ssh1001CoreError.invalidResponse
    }

    private static func withCStringPointer<R>(_ string: String, _ body: (UnsafeMutablePointer<CChar>) -> R) -> R {
        string.withCString { cPtr in body(UnsafeMutablePointer(mutating: cPtr)) }
    }
}
