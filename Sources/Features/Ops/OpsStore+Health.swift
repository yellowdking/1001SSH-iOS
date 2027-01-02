import Foundation

extension OpsStore {
    func handleHealthReport(_ report: ServerHealthReport) {
        let sid = report.sessionId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sid.isEmpty else { return }
        healthReportsBySession[sid] = report
        healthErrorBySession.removeValue(forKey: sid)
    }

    func handleHealthProgress(_ progress: HealthActionProgressEvent) {
        let sid = progress.sessionId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sid.isEmpty else { return }
        var list = healthProgressBySession[sid] ?? []
        if let idx = list.firstIndex(where: { $0.actionId == progress.actionId }) {
            list[idx] = progress
        } else {
            list.append(progress)
        }
        healthProgressBySession[sid] = list
    }

    func loadHealthReport(sessionId: String, deep: Bool = true, refreshIndex: Bool = false) async {
        let epoch = lock.loadEpoch
        guard !sessionId.isEmpty, !lock.isLocked else { return }
        healthLoadingSessions.insert(sessionId)
        healthErrorBySession.removeValue(forKey: sessionId)
        defer { healthLoadingSessions.remove(sessionId) }
        do {
            var report = try await core.opsHealthCheck(sessionId: sessionId, deep: deep, refreshIndex: refreshIndex)
            guard !lock.isLocked, lock.loadEpoch == epoch else { return }
            if report.sessionId.isEmpty {
                report.sessionId = sessionId
            }
            healthReportsBySession[sessionId] = report
            healthErrorBySession.removeValue(forKey: sessionId)
        } catch {
            guard !lock.isLocked, lock.loadEpoch == epoch else { return }
            let msg = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            let display = msg.isEmpty ? "自检失败" : msg
            healthErrorBySession[sessionId] = display
            toast.show("自检失败: \(display)", isError: true)
        }
    }

    func inspectHealthIssueLogs(sessionId: String, itemId: String, detail: String = "") async -> String? {
        let epoch = lock.loadEpoch
        guard !sessionId.isEmpty, !itemId.isEmpty, !lock.isLocked else { return nil }
        healthCopyingLogItemBySession[sessionId] = itemId
        defer {
            if healthCopyingLogItemBySession[sessionId] == itemId {
                healthCopyingLogItemBySession.removeValue(forKey: sessionId)
            }
        }
        do {
            let raw = try await core.opsHealthInspectIssueLogs(sessionId: sessionId, itemId: itemId, detail: detail)
            guard !lock.isLocked, lock.loadEpoch == epoch else { return nil }
            let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty {
                toast.show("未采集到相关日志")
                return nil
            }
            return clean
        } catch {
            toast.show("采集日志失败: \(error.localizedDescription)", isError: true)
            return nil
        }
    }

    @discardableResult
    func runSafeHealthCleanup(sessionId: String, actionIds: [String]) async -> Bool {
        let epoch = lock.loadEpoch
        let safeIds = OpsHealthPolicy.filterSafeCleanupActions(actionIds)
        guard !sessionId.isEmpty, !safeIds.isEmpty, !lock.isLocked else { return false }
        guard !healthCleaningSessions.contains(sessionId) else { return false }
        healthCleaningSessions.insert(sessionId)
        healthProgressBySession[sessionId] = []
        healthLastResultsBySession.removeValue(forKey: sessionId)
        defer { healthCleaningSessions.remove(sessionId) }
        do {
            let opt = try await core.opsHealthOptimize(sessionId: sessionId, actionIds: safeIds)
            guard !lock.isLocked, lock.loadEpoch == epoch else { return false }
            if opt.report.supported {
                var rep = opt.report
                if rep.sessionId.isEmpty {
                    rep.sessionId = sessionId
                }
                healthReportsBySession[sessionId] = rep
            }
            healthLastResultsBySession[sessionId] = opt.results
            let okCount = opt.results.filter(\.ok).count
            let failCount = opt.results.count - okCount
            if failCount == 0 {
                toast.show("清理完成（\(okCount) 项）")
            } else {
                toast.show("清理结束：成功 \(okCount) 项，失败 \(failCount) 项", isError: true)
            }
            return failCount == 0
        } catch {
            toast.show("清理失败: \(error.localizedDescription)", isError: true)
            return false
        }
    }
}
