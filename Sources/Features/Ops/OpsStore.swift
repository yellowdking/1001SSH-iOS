import Combine
import Foundation

private struct OpsInspectPayload: Codable, Sendable {
    let sessionId: String
    let section: String
}

private struct OpsKillPayload: Codable, Sendable {
    let sessionId: String
    let pid: Int
    let force: Bool
}

private struct OpsDockerActionPayload: Codable, Sendable {
    let sessionId: String
    let containerId: String
    let action: String
}

private struct OpsDockerLogsPayload: Codable, Sendable {
    let sessionId: String
    let containerId: String
    let tail: Int
}

private struct OpsDockerPullPayload: Codable, Sendable {
    let sessionId: String
    let image: String
}

private struct OpsComposeRunPayload: Codable, Sendable {
    let sessionId: String
    let dir: String
    let mode: String
    let images: [String]
}

private struct SetipInspectPayload: Codable, Sendable {
    let sessionId: String
    let serverId: String
}

private struct SetipApplyPayload: Codable, Sendable {
    let sessionId: String
    let config: SetipServerConfig
}

private struct SetipPushPayload: Codable, Sendable {
    let sessionId: String
    let serverId: String
}

private struct SetipTogglePausePayload: Codable, Sendable {
    let sessionId: String
    let pause: Bool
}

@MainActor
final class OpsStore: ObservableObject {
    @Published var snapshotsBySession: [String: OpsSnapshot] = [:]
    @Published var loadingSessions: Set<String> = []
    @Published var busyContainerIds: Set<String> = []
    @Published var lastErrorBySession: [String: String] = [:]
    @Published var proxyPullingKeys: Set<String> = []
    @Published var proxyPullProgressBySession: [String: ComposeUpdateProgressEvent] = [:]
    @Published var dockerUpdatesBySession: [String: DockerUpdateSummary] = [:]
    @Published var checkingDockerUpdatesSessions: Set<String> = []
    @Published var dockerPostUpdateWarningBySession: [String: String] = [:]

    private var lastPullDoneMessageBySession: [String: String] = [:]
    private var lastPullWarningsBySession: [String: [String]] = [:]
    private var opsCompletedNoWarnSessions: Set<String> = []

    @Published var setipCacheStatus: SetipListCacheStatus = SetipListCacheStatus()
    @Published var setipInspectBySession: [String: SetipInspectResult] = [:]
    @Published var setipConfigByServer: [String: SetipServerConfig] = [:]
    @Published var setipLoadingSessions: Set<String> = []
    @Published var isRefreshingSetipLists: Bool = false
    @Published var pushingSetipSessions: Set<String> = []
    @Published var applyingSetipSessions: Set<String> = []
    @Published var togglingSetipPauseSessions: Set<String> = []
    @Published var proxyDownloadProgressBySession: [String: ProxyDownloadProgressEvent] = [:]
    @Published var healthReportsBySession: [String: ServerHealthReport] = [:]
    @Published var healthLoadingSessions: Set<String> = []
    @Published var healthRefreshingIndexSessions: Set<String> = []
    @Published var healthErrorBySession: [String: String] = [:]
    @Published var healthBusyActionBySession: [String: String] = [:]
    @Published var healthProgressBySession: [String: [HealthActionProgressEvent]] = [:]
    @Published var healthLastResultsBySession: [String: [HealthActionResult]] = [:]
    @Published var healthCopyingLogItemBySession: [String: String] = [:]
    @Published var healthUpdatePreviewBySession: [String: HealthUpdatePreview] = [:]
    @Published var healthPreviewLoadingSessions: Set<String> = []

    var hasActiveHealthWork: Bool { !healthBusyActionBySession.isEmpty }

    nonisolated let core: Ssh1001CoreBridge
    let lock: LockStore
    let toast: ToastCenter

    init(core: Ssh1001CoreBridge = .shared, lock: LockStore, toast: ToastCenter) {
        self.core = core
        self.lock = lock
        self.toast = toast
    }

    func snapshot(for sessionId: String) -> OpsSnapshot {
        snapshotsBySession[sessionId] ?? OpsSnapshot()
    }

    func isLoading(_ sessionId: String) -> Bool {
        loadingSessions.contains(sessionId)
    }

    func reset() {
        snapshotsBySession.removeAll()
        loadingSessions.removeAll()
        busyContainerIds.removeAll()
        lastErrorBySession.removeAll()
        proxyPullingKeys.removeAll()
        proxyPullProgressBySession.removeAll()
        dockerUpdatesBySession.removeAll()
        checkingDockerUpdatesSessions.removeAll()
        dockerPostUpdateWarningBySession.removeAll()
        lastPullDoneMessageBySession.removeAll()
        lastPullWarningsBySession.removeAll()
        opsCompletedNoWarnSessions.removeAll()
        setipCacheStatus = SetipListCacheStatus()
        setipInspectBySession.removeAll()
        setipConfigByServer.removeAll()
        setipLoadingSessions.removeAll()
        isRefreshingSetipLists = false
        pushingSetipSessions.removeAll()
        applyingSetipSessions.removeAll()
        togglingSetipPauseSessions.removeAll()
        proxyDownloadProgressBySession.removeAll()
        healthReportsBySession.removeAll()
        healthLoadingSessions.removeAll()
        healthRefreshingIndexSessions.removeAll()
        healthErrorBySession.removeAll()
        healthBusyActionBySession.removeAll()
        healthProgressBySession.removeAll()
        healthLastResultsBySession.removeAll()
        healthCopyingLogItemBySession.removeAll()
        healthUpdatePreviewBySession.removeAll()
        healthPreviewLoadingSessions.removeAll()
    }

    func pruneClosedSessions(activeSessionIds: Set<String>) {
        snapshotsBySession = snapshotsBySession.filter { activeSessionIds.contains($0.key) }
        loadingSessions = loadingSessions.filter { activeSessionIds.contains($0) }
        lastErrorBySession = lastErrorBySession.filter { activeSessionIds.contains($0.key) }
        proxyPullProgressBySession = proxyPullProgressBySession.filter { activeSessionIds.contains($0.key) }
        dockerUpdatesBySession = dockerUpdatesBySession.filter { activeSessionIds.contains($0.key) }
        checkingDockerUpdatesSessions = checkingDockerUpdatesSessions.intersection(activeSessionIds)
        dockerPostUpdateWarningBySession = dockerPostUpdateWarningBySession.filter { activeSessionIds.contains($0.key) }
        lastPullDoneMessageBySession = lastPullDoneMessageBySession.filter { activeSessionIds.contains($0.key) }
        lastPullWarningsBySession = lastPullWarningsBySession.filter { activeSessionIds.contains($0.key) }
        opsCompletedNoWarnSessions = opsCompletedNoWarnSessions.intersection(activeSessionIds)
        setipInspectBySession = setipInspectBySession.filter { activeSessionIds.contains($0.key) }
        setipLoadingSessions = setipLoadingSessions.filter { activeSessionIds.contains($0) }
        pushingSetipSessions = pushingSetipSessions.filter { activeSessionIds.contains($0) }
        applyingSetipSessions = applyingSetipSessions.filter { activeSessionIds.contains($0) }
        togglingSetipPauseSessions = togglingSetipPauseSessions.filter { activeSessionIds.contains($0) }
        proxyDownloadProgressBySession = proxyDownloadProgressBySession.filter { activeSessionIds.contains($0.key) }
        healthReportsBySession = healthReportsBySession.filter { activeSessionIds.contains($0.key) }
        healthLoadingSessions = healthLoadingSessions.intersection(activeSessionIds)
        healthRefreshingIndexSessions = healthRefreshingIndexSessions.intersection(activeSessionIds)
        healthErrorBySession = healthErrorBySession.filter { activeSessionIds.contains($0.key) }
        healthBusyActionBySession = healthBusyActionBySession.filter { activeSessionIds.contains($0.key) }
        healthProgressBySession = healthProgressBySession.filter { activeSessionIds.contains($0.key) }
        healthLastResultsBySession = healthLastResultsBySession.filter { activeSessionIds.contains($0.key) }
        healthCopyingLogItemBySession = healthCopyingLogItemBySession.filter { activeSessionIds.contains($0.key) }
        healthUpdatePreviewBySession = healthUpdatePreviewBySession.filter { activeSessionIds.contains($0.key) }
        healthPreviewLoadingSessions = healthPreviewLoadingSessions.intersection(activeSessionIds)
    }

    func handleDockerUpdateSummary(_ summary: DockerUpdateSummary) {
        let sid = summary.sessionId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sid.isEmpty else { return }
        dockerUpdatesBySession[sid] = summary
    }

    func dismissDockerWarning(sessionId: String) {
        let sid = sessionId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sid.isEmpty else { return }
        opsCompletedNoWarnSessions.remove(sid)
        dockerPostUpdateWarningBySession.removeValue(forKey: sid)
    }

    private func mergePostUpdateWarning(existing: String?, incoming: String) -> String {
        let clean = incoming.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return existing ?? "" }
        let prev = (existing ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prev.isEmpty else { return clean }
        let parts = prev.components(separatedBy: "；")
        if parts.contains(clean) { return prev }
        return "\(prev)；\(clean)"
    }

    func isPullBusy(for sessionId: String) -> Bool {
        proxyPullProgressBySession[sessionId] != nil ||
            proxyPullingKeys.contains { $0.hasPrefix("\(sessionId)|") || $0.hasPrefix("\(sessionId):") || $0 == sessionId }
    }

    func handleComposeUpdateProgress(_ prog: ComposeUpdateProgressEvent) {
        let sid = prog.sessionId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sid.isEmpty else { return }
        let hasWarning = prog.done &&
            prog.error.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !prog.warning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let busy = isPullBusy(for: sid)
        guard hasWarning || prog.dir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy else {
            return
        }
        if prog.done {
            proxyPullProgressBySession.removeValue(forKey: sid)
            if prog.error.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let cleanMsg = prog.message.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanMsg.isEmpty, busy {
                    lastPullDoneMessageBySession[sid] = cleanMsg
                }
                let warn = prog.warning.trimmingCharacters(in: .whitespacesAndNewlines)
                if !warn.isEmpty {
                    if busy {
                        var list = lastPullWarningsBySession[sid] ?? []
                        if !list.contains(warn) {
                            list.append(warn)
                        }
                        lastPullWarningsBySession[sid] = list
                    } else {
                        dockerPostUpdateWarningBySession[sid] = mergePostUpdateWarning(
                            existing: dockerPostUpdateWarningBySession[sid],
                            incoming: warn
                        )
                        if opsCompletedNoWarnSessions.remove(sid) != nil {
                            toast.showWarning(warn)
                        }
                    }
                }
            }
        } else {
            proxyPullProgressBySession[sid] = prog
        }
    }

    func handleProxyDownloadProgress(_ prog: ProxyDownloadProgressEvent) {
        let sid = prog.sessionId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sid.isEmpty else { return }
        if prog.done {
            proxyDownloadProgressBySession.removeValue(forKey: sid)
        } else {
            proxyDownloadProgressBySession[sid] = prog
        }
    }

    func inspect(sessionId: String, section: String = "all") async {
        let epoch = lock.loadEpoch
        guard !sessionId.isEmpty, !lock.isLocked else { return }
        loadingSessions.insert(sessionId)
        defer { loadingSessions.remove(sessionId) }
        do {
            let snap: OpsSnapshot = try await core.call(
                "opsInspect",
                OpsInspectPayload(sessionId: sessionId, section: section)
            )
            guard !lock.isLocked, lock.loadEpoch == epoch else { return }
            lastErrorBySession.removeValue(forKey: sessionId)
            if section == "all" || snapshotsBySession[sessionId] == nil {
                snapshotsBySession[sessionId] = snap
            } else if var cur = snapshotsBySession[sessionId] {
                switch section {
                case "ports": cur.ports = snap.ports
                case "processes": cur.processes = snap.processes
                case "docker":
                    cur.containers = snap.containers
                    cur.dockerAvailable = snap.dockerAvailable
                default: cur = snap
                }
                cur.collectedAt = snap.collectedAt
                snapshotsBySession[sessionId] = cur
            }
        } catch {
            lastErrorBySession[sessionId] = error.localizedDescription
        }
    }

    @discardableResult
    func killProcess(sessionId: String, pid: Int, force: Bool = false) async -> Bool {
        do {
            let _: Bool = try await core.call(
                "opsKillProcess",
                OpsKillPayload(sessionId: sessionId, pid: pid, force: force)
            )
            toast.show("已结束进程")
            await inspect(sessionId: sessionId, section: "all")
            return true
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return false
        }
    }

    @discardableResult
    func dockerAction(sessionId: String, containerId: String, action: String) async -> Bool {
        guard !busyContainerIds.contains(containerId) else { return false }
        busyContainerIds.insert(containerId)
        defer { busyContainerIds.remove(containerId) }
        do {
            let _: Bool = try await core.call(
                "opsDockerAction",
                OpsDockerActionPayload(sessionId: sessionId, containerId: containerId, action: action)
            )
            let msg: String
            switch action {
            case "start": msg = "已启动"
            case "stop": msg = "已停止"
            default: msg = "已重启"
            }
            toast.show(msg)
            await inspect(sessionId: sessionId, section: "docker")
            return true
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return false
        }
    }

    func fetchDockerLogs(sessionId: String, containerId: String, tail: Int = 120) async -> String? {
        do {
            let logs: String = try await core.call(
                "opsDockerLogs",
                OpsDockerLogsPayload(sessionId: sessionId, containerId: containerId, tail: tail)
            )
            return logs
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return nil
        }
    }

    func checkDockerUpdates(sessionId: String, force: Bool = false) async {
        let sid = sessionId.trimmingCharacters(in: .whitespacesAndNewlines)
        let epoch = lock.loadEpoch
        guard !sid.isEmpty, !lock.isLocked else { return }
        if !force, checkingDockerUpdatesSessions.contains(sid) { return }
        checkingDockerUpdatesSessions.insert(sid)
        defer { checkingDockerUpdatesSessions.remove(sid) }
        do {
            let summary = try await core.checkDockerUpdates(sessionId: sid)
            guard !lock.isLocked, lock.loadEpoch == epoch else { return }
            dockerUpdatesBySession[sid] = summary
        } catch {
            if force {
                toast.show(error.localizedDescription, isError: true)
            }
        }
    }

    @discardableResult
    func proxyPullImage(
        sessionId: String,
        image: String,
        composeDir: String = "",
        key: String? = nil
    ) async -> Bool {
        await pullImage(mode: "proxy", sessionId: sessionId, image: image, composeDir: composeDir, key: key)
    }

    @discardableResult
    func directPullImage(
        sessionId: String,
        image: String,
        composeDir: String = "",
        key: String? = nil
    ) async -> Bool {
        await pullImage(mode: "direct", sessionId: sessionId, image: image, composeDir: composeDir, key: key)
    }

    @discardableResult
    private func pullImage(
        mode: String,
        sessionId: String,
        image: String,
        composeDir: String = "",
        key: String? = nil
    ) async -> Bool {
        let cleanImage = image.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDir = composeDir.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sessionId.isEmpty, (!cleanImage.isEmpty || !cleanDir.isEmpty) else {
            toast.show("请输入镜像名称", isError: true)
            return false
        }
        let pullKey = key ?? "\(sessionId)|\(cleanDir.isEmpty ? cleanImage : cleanDir)"
        guard !isPullBusy(for: sessionId) else { return false }

        let isDirect = mode == "direct"
        let epoch = lock.loadEpoch
        proxyPullingKeys.insert(pullKey)
        lastPullDoneMessageBySession.removeValue(forKey: sessionId)
        lastPullWarningsBySession.removeValue(forKey: sessionId)
        opsCompletedNoWarnSessions.remove(sessionId)
        dockerPostUpdateWarningBySession.removeValue(forKey: sessionId)
        proxyPullProgressBySession[sessionId] = ComposeUpdateProgressEvent(
            sessionId: sessionId,
            dir: cleanDir,
            mode: isDirect ? "direct" : "proxy",
            stage: "prepare",
            percent: 0,
            message: cleanDir.isEmpty
                ? (isDirect ? "直接拉取镜像..." : "代理拉取镜像...")
                : (isDirect ? "直接更新..." : "代理更新..."),
            done: false
        )

        defer {
            proxyPullingKeys.remove(pullKey)
            proxyPullProgressBySession.removeValue(forKey: sessionId)
        }

        do {
            if !cleanDir.isEmpty {
                let _: Bool = try await core.call(
                    "composeRunUpdate",
                    OpsComposeRunPayload(
                        sessionId: sessionId,
                        dir: cleanDir,
                        mode: isDirect ? "direct" : "proxy",
                        images: []
                    )
                )
            } else {
                let method = isDirect ? "dockerDirectPullImage" : "dockerProxyPullImage"
                let _: Bool = try await core.call(
                    method,
                    OpsDockerPullPayload(sessionId: sessionId, image: cleanImage)
                )
            }
            guard !lock.isLocked, lock.loadEpoch == epoch else { return false }

            let warnList = lastPullWarningsBySession.removeValue(forKey: sessionId) ?? []
            let warnText = warnList.joined(separator: "；")
            if !warnText.isEmpty {
                dockerPostUpdateWarningBySession[sessionId] = mergePostUpdateWarning(
                    existing: dockerPostUpdateWarningBySession[sessionId],
                    incoming: warnText
                )
                toast.showWarning(warnText)
            } else {
                opsCompletedNoWarnSessions.insert(sessionId)
                let fallback = cleanDir.isEmpty ? "镜像已更新" : "更新完成"
                let doneMsg = lastPullDoneMessageBySession.removeValue(forKey: sessionId)
                let msg = (doneMsg?.isEmpty == false) ? doneMsg! : fallback
                toast.show(msg)
            }
            lastPullDoneMessageBySession.removeValue(forKey: sessionId)
            await inspect(sessionId: sessionId, section: "docker")
            await checkDockerUpdates(sessionId: sessionId, force: false)
            return true
        } catch {
            lastPullDoneMessageBySession.removeValue(forKey: sessionId)
            lastPullWarningsBySession.removeValue(forKey: sessionId)
            toast.show(error.localizedDescription, isError: true)
            return false
        }
    }

    @discardableResult
    func updateAllDockerImages(sessionId: String, mode: String = "proxy") async -> Bool {
        let sid = sessionId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sid.isEmpty, !isPullBusy(for: sid) else { return false }
        guard let summary = dockerUpdatesBySession[sid] else { return false }

        let outdated = summary.items.filter { $0.hasUpdate || $0.localTagNewer }
        var seenDirs = Set<String>()
        var composeDirs: [String] = []
        for item in outdated {
            let d = item.composeDir.trimmingCharacters(in: .whitespacesAndNewlines)
            if !d.isEmpty, seenDirs.insert(d).inserted {
                composeDirs.append(d)
            }
        }
        var seenImages = Set<String>()
        var standaloneImages: [String] = []
        for item in outdated where item.composeDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let img = item.image.trimmingCharacters(in: .whitespacesAndNewlines)
            if !img.isEmpty, seenImages.insert(img).inserted {
                standaloneImages.append(img)
            }
        }

        let totalTargets = composeDirs.count + standaloneImages.count
        guard totalTargets > 0 else { return false }

        let isDirect = mode == "direct"
        let rpcMode = isDirect ? "direct" : "proxy"
        let rpcMethod = isDirect ? "dockerDirectPullImage" : "dockerProxyPullImage"
        let pullKey = "\(sid)|batch"
        let epoch = lock.loadEpoch

        proxyPullingKeys.insert(pullKey)
        lastPullDoneMessageBySession.removeValue(forKey: sid)
        lastPullWarningsBySession.removeValue(forKey: sid)
        opsCompletedNoWarnSessions.remove(sid)
        dockerPostUpdateWarningBySession.removeValue(forKey: sid)
        proxyPullProgressBySession[sid] = ComposeUpdateProgressEvent(
            sessionId: sid,
            mode: rpcMode,
            stage: "prepare",
            percent: 0,
            message: isDirect ? "直接批量更新中..." : "代理批量更新中...",
            done: false
        )

        defer {
            proxyPullingKeys.remove(pullKey)
            proxyPullProgressBySession.removeValue(forKey: sid)
        }

        do {
            for dir in composeDirs {
                guard !lock.isLocked, lock.loadEpoch == epoch else { return false }
                let _: Bool = try await core.call(
                    "composeRunUpdate",
                    OpsComposeRunPayload(sessionId: sid, dir: dir, mode: rpcMode, images: [])
                )
            }
            for img in standaloneImages {
                guard !lock.isLocked, lock.loadEpoch == epoch else { return false }
                let _: Bool = try await core.call(
                    rpcMethod,
                    OpsDockerPullPayload(sessionId: sid, image: img)
                )
            }
            guard !lock.isLocked, lock.loadEpoch == epoch else { return false }
            lastPullDoneMessageBySession.removeValue(forKey: sid)
            let warnList = lastPullWarningsBySession.removeValue(forKey: sid) ?? []
            let warnText = warnList.joined(separator: "；")
            if !warnText.isEmpty {
                dockerPostUpdateWarningBySession[sid] = mergePostUpdateWarning(
                    existing: dockerPostUpdateWarningBySession[sid],
                    incoming: warnText
                )
                toast.showWarning(warnText)
            } else {
                opsCompletedNoWarnSessions.insert(sid)
                let doneMsg = (!composeDirs.isEmpty && standaloneImages.isEmpty) ? "更新完成" : "已更新 \(totalTargets) 项"
                toast.show(doneMsg)
            }
            await inspect(sessionId: sid, section: "docker")
            await checkDockerUpdates(sessionId: sid, force: false)
            return true
        } catch {
            lastPullDoneMessageBySession.removeValue(forKey: sid)
            lastPullWarningsBySession.removeValue(forKey: sid)
            toast.show(error.localizedDescription, isError: true)
            return false
        }
    }

    // MARK: - setip Regional Access Control

    func loadSetipState(sessionId: String, serverId: String) async {
        let epoch = lock.loadEpoch
        guard !lock.isLocked else { return }
        setipLoadingSessions.insert(sessionId)
        defer { setipLoadingSessions.remove(sessionId) }

        if let cache: SetipListCacheStatus = try? await core.callEmpty("setipGetCacheStatus"),
           !lock.isLocked, lock.loadEpoch == epoch {
            setipCacheStatus = cache
        }
        if !serverId.isEmpty,
           let savedCfg: SetipServerConfig = try? await core.call("setipGetServerConfig", ["serverId": serverId]),
           !lock.isLocked, lock.loadEpoch == epoch {
            setipConfigByServer[serverId] = savedCfg
        }
        if !sessionId.isEmpty {
            do {
                let inspected: SetipInspectResult = try await core.call(
                    "setipInspect",
                    SetipInspectPayload(sessionId: sessionId, serverId: serverId)
                )
                guard !lock.isLocked, lock.loadEpoch == epoch else { return }
                setipInspectBySession[sessionId] = inspected
                if !serverId.isEmpty {
                    var merged = setipConfigByServer[serverId] ?? SetipServerConfig(serverId: serverId)
                    merged.serverId = serverId
                    merged.mode = inspected.mode
                    merged.mirror = inspected.mirror
                    merged.rules = inspected.rules
                    merged.forwards = inspected.forwards
                    merged.whitelistV4 = inspected.whitelistV4
                    merged.whitelistV6 = inspected.whitelistV6
                    merged.enableNpm = inspected.enableNpm
                    merged.npmGroups = inspected.npmGroups
                    merged.npmCfRealIp = inspected.npmCfRealIp
                    setipConfigByServer[serverId] = merged
                }
            } catch {
                // Keep cached/saved config available even if SSH inspect encounters transient error
            }
        }
    }

    @discardableResult
    func refreshSetipLists() async -> Bool {
        guard !isRefreshingSetipLists else { return false }
        isRefreshingSetipLists = true
        defer { isRefreshingSetipLists = false }
        do {
            let status: SetipListCacheStatus = try await core.callEmpty("setipRefreshLists")
            setipCacheStatus = status
            toast.show("列表已更新")
            return true
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return false
        }
    }

    @discardableResult
    func pushSetipLists(sessionId: String, serverId: String) async -> Bool {
        guard !sessionId.isEmpty, !pushingSetipSessions.contains(sessionId) else { return false }
        pushingSetipSessions.insert(sessionId)
        defer { pushingSetipSessions.remove(sessionId) }
        do {
            let updated: SetipServerConfig = try await core.call(
                "setipPushLists",
                SetipPushPayload(sessionId: sessionId, serverId: serverId)
            )
            if !updated.serverId.isEmpty {
                setipConfigByServer[updated.serverId] = updated
            }
            toast.show("已推送列表")
            await loadSetipState(sessionId: sessionId, serverId: serverId)
            return true
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return false
        }
    }

    @discardableResult
    func saveSetipCombo(name: String, regions: [String]) async -> SetipComboPreset? {
        guard !regions.isEmpty else {
            toast.show("请选择区域", isError: true)
            return nil
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let saved: SetipComboPreset = try await core.call(
                "setipSaveCombo",
                SetipComboPreset(name: cleanName, regions: regions)
            )
            if let cache: SetipListCacheStatus = try? await core.callEmpty("setipGetCacheStatus") {
                setipCacheStatus = cache
            }
            toast.show("已保存组合")
            return saved
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return nil
        }
    }

    @discardableResult
    func deleteSetipCombo(id: String) async -> Bool {
        guard !id.isEmpty else { return false }
        do {
            let _: Bool = try await core.call("setipDeleteCombo", ["id": id])
            if let cache: SetipListCacheStatus = try? await core.callEmpty("setipGetCacheStatus") {
                setipCacheStatus = cache
            }
            toast.show("已删除组合")
            return true
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return false
        }
    }

    @discardableResult
    func saveSetipServerConfig(_ config: SetipServerConfig) async -> SetipServerConfig? {
        do {
            let saved: SetipServerConfig = try await core.call("setipSaveServerConfig", config)
            if !saved.serverId.isEmpty {
                setipConfigByServer[saved.serverId] = saved
            }
            return saved
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return nil
        }
    }

    @discardableResult
    func applySetipConfig(sessionId: String, config: SetipServerConfig) async -> Bool {
        guard !sessionId.isEmpty, !applyingSetipSessions.contains(sessionId) else { return false }
        applyingSetipSessions.insert(sessionId)
        defer { applyingSetipSessions.remove(sessionId) }
        do {
            let updated: SetipServerConfig = try await core.call(
                "setipApply",
                SetipApplyPayload(sessionId: sessionId, config: config)
            )
            if !updated.serverId.isEmpty {
                setipConfigByServer[updated.serverId] = updated
            }
            toast.show("配置已应用")
            await loadSetipState(sessionId: sessionId, serverId: updated.serverId.isEmpty ? config.serverId : updated.serverId)
            return true
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return false
        }
    }

    @discardableResult
    func toggleSetipPause(sessionId: String, serverId: String, pause: Bool) async -> Bool {
        guard !sessionId.isEmpty, !togglingSetipPauseSessions.contains(sessionId) else { return false }
        togglingSetipPauseSessions.insert(sessionId)
        defer { togglingSetipPauseSessions.remove(sessionId) }
        do {
            let _: Bool = try await core.call(
                "setipTogglePause",
                SetipTogglePausePayload(sessionId: sessionId, pause: pause)
            )
            toast.show(pause ? "已暂停" : "已恢复")
            await loadSetipState(sessionId: sessionId, serverId: serverId)
            return true
        } catch {
            toast.show(error.localizedDescription, isError: true)
            return false
        }
    }
}
