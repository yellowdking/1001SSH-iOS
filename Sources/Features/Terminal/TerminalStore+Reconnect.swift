import Foundation

extension TerminalStore {
    func reconnect(sessionId: String) async {
        guard !reconnectingSessionIds.contains(sessionId) else { return }
        guard let existingIdx = sessions.firstIndex(where: { $0.sessionId == sessionId }) else { return }
        reconnectingSessionIds.insert(sessionId)
        defer { reconnectingSessionIds.remove(sessionId) }

        let oldSession = sessions[existingIdx]
        let existingController = terminalControllers[sessionId]
        let (rows, cols) = existingController?.screenSize() ?? (24, 80)
        sessions[existingIdx].status = "reconnecting"
        resizeTasks.removeValue(forKey: sessionId)?.cancel()

        do {
            closedSessionIds.insert(sessionId)
            let _: Bool? = try? await core.call("disconnectSession", ["sessionId": sessionId])
            let info: SessionInfo = try await core.call(
                "connectServer",
                ConnectPayload(serverId: oldSession.serverId, cols: max(10, cols), rows: max(5, rows))
            )
            guard !lock.isLocked, sessions.contains(where: { $0.sessionId == sessionId }) else {
                closedSessionIds.insert(info.sessionId)
                sessions.removeAll { $0.sessionId == info.sessionId }
                let _: Bool? = try? await core.call("disconnectSession", ["sessionId": info.sessionId])
                return
            }
            let coreBridge = self.core
            let bcast = self.broadcastBox
            let newSid = info.sessionId
            closedSessionIds.remove(newSid)
            let tmuxAuto = hosts.servers.first(where: { $0.id == oldSession.serverId })?.tmuxAutoAttach ?? false
            let ctrl = existingController ?? makeTerminalController(sessionId: newSid, cols: cols, rows: rows, tmuxAutoAttach: tmuxAuto)
            if existingController != nil {
                ctrl.resetForReconnect(notice: "\r\n--- 已重新连接 ---\r\n")
            }
            ctrl.rebindSession(
                newSessionId: newSid,
                tmuxAutoAttach: tmuxAuto,
                onSendData: { data in coreBridge.writeInput(sessionId: newSid, data: data) },
                onCwdDetected: { [weak self] path in
                    Task { @MainActor [weak self] in self?.handleOsc7CwdDetected(sessionId: newSid, path: path) }
                },
                onInputLineChanged: { [weak self] line in
                    Task { @MainActor [weak self] in self?.handleInputLine(line, sessionId: newSid) }
                },
                onUserInput: { data in bcast.dispatch(fromSessionId: newSid, data: data, core: coreBridge) }
            )

            let oldSlotIdx = sessions.firstIndex(where: { $0.sessionId == sessionId })
            let stillFocusedOnOld = (activeSessionId == sessionId)
            let earlyNewLive = (newSid != sessionId) ? sessions.first(where: { $0.sessionId == newSid }) : nil
            if newSid != sessionId {
                controllerRegistry.remove(for: sessionId)
                terminalControllers.removeValue(forKey: sessionId)
                sessionMetrics.removeValue(forKey: sessionId)
                sessionCwds.removeValue(forKey: sessionId)
                composePromptsBySession.removeValue(forKey: sessionId)
                composeProgressBySession.removeValue(forKey: sessionId)
                setipPromptsBySession.removeValue(forKey: sessionId)
                dismissedSetipSessions.remove(sessionId)
                pushingSetipSessions.remove(sessionId)
                remoteProxyBySession.removeValue(forKey: sessionId)
                togglingProxySessions.remove(sessionId)
                systemUpdatingSessions.remove(sessionId)
                proxyDownloadProgressBySession.removeValue(forKey: sessionId)
                proxyDownloadingSessions.remove(sessionId)
                dismissedComposeDirs = dismissedComposeDirs.filter { !$0.hasPrefix("\(sessionId)|") }
                sessions.removeAll { $0.sessionId == newSid }
            }
            controllerRegistry.set(ctrl, for: newSid)
            terminalControllers[newSid] = ctrl

            let existingLive: SessionInfo? = {
                if newSid != sessionId { return earlyNewLive }
                if let idx = sessions.firstIndex(where: { $0.sessionId == newSid }), sessions[idx].status != "reconnecting" {
                    return sessions[idx]
                }
                return nil
            }()
            let (mergedInfo, resolvedCwd) = Self.mergeReturnedSessionInfo(
                rpcInfo: info,
                existingLive: existingLive,
                preferredInitialDir: info.homeDir,
                recordedCwd: sessionCwds[newSid]
            )
            sessionCwds[newSid] = resolvedCwd
            if let replaceIdx = sessions.firstIndex(where: { $0.sessionId == sessionId }) {
                sessions[replaceIdx] = mergedInfo
            } else if let slot = oldSlotIdx, slot <= sessions.count {
                sessions.insert(mergedInfo, at: slot)
            } else {
                sessions.append(mergedInfo)
            }
            if stillFocusedOnOld {
                activeSessionId = newSid
            }
            if settings.autoOpenSftp && stillFocusedOnOld { pendingAutoOpenSftpSessionId = newSid }
            Task { _ = try? await sessionProxyGetStatus(sessionId: newSid) }
            await settingsStore.refreshSSHCache()
            await hosts.refresh()
            toast.show("已重新连接")
        } catch {
            if let idx = sessions.firstIndex(where: { $0.sessionId == sessionId }) {
                sessions[idx].status = "disconnected"
                sessions[idx].error = error.localizedDescription
            }
            toast.show(error.localizedDescription, isError: true)
        }
    }
}
