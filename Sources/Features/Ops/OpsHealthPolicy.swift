import Foundation

enum HealthPillTone: Equatable, Sendable {
    case danger
    case warning
    case info
}

struct HealthPillUi: Equatable, Sendable {
    let label: String
    let tone: HealthPillTone
}

/// Mobile health scope policy:
/// - Batchable safe L1 disk firefighting cleanup: clean_journal, clean_pkg_cache, clean_docker_dangling.
/// - Standalone confirmed L2/L3 ops: upgrade_security, upgrade_kernel, upgrade_all, reboot_server.
/// - Desktop-only (blocked on mobile): create_swap, disable_ssh_password.
enum OpsHealthPolicy {
    static let safeCleanupActionIds: Set<String> = [
        "clean_journal",
        "clean_pkg_cache",
        "clean_docker_dangling"
    ]

    static let standaloneActionIds: Set<String> = [
        "upgrade_security",
        "upgrade_kernel",
        "upgrade_all",
        "reboot_server"
    ]

    static let issueLogSupportedItemIds: Set<String> = [
        "failed_units",
        "oom_kills",
        "disk_usage",
        "inode_usage",
        "docker_unhealthy",
        "reboot_required",
        "ssh_auth"
    ]

    static func filterSafeCleanupActions(_ actionIds: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in actionIds {
            let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if safeCleanupActionIds.contains(clean), seen.insert(clean).inserted {
                result.append(clean)
            }
        }
        return result
    }

    static func isStandaloneActionAllowed(_ actionId: String) -> Bool {
        standaloneActionIds.contains(actionId.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func isUpgradeAction(_ actionId: String?) -> Bool {
        guard let id = actionId else { return false }
        return id == "upgrade_security" || id == "upgrade_kernel" || id == "upgrade_all"
    }

    static func actionTitle(_ actionId: String) -> String {
        switch actionId {
        case "upgrade_security": return "安全更新"
        case "upgrade_kernel": return "内核更新"
        case "upgrade_all": return "全部更新"
        case "reboot_server": return "重启服务器"
        case "clean_journal": return "清理系统日志"
        case "clean_pkg_cache": return "清理软件包缓存"
        case "clean_docker_dangling": return "清理 Docker 缓存"
        default: return "执行操作"
        }
    }

    static func selectSafeCleanupItems(from report: ServerHealthReport) -> [HealthCheckItem] {
        report.items.filter { $0.actionable && safeCleanupActionIds.contains($0.actionId) }
    }

    static func defaultCleanupSelection(from report: ServerHealthReport) -> Set<String> {
        Set(selectSafeCleanupItems(from: report).filter(\.defaultChecked).map(\.actionId))
    }

    static func selectAlertItems(from report: ServerHealthReport) -> [HealthCheckItem] {
        report.items.filter { item in
            item.severity != "ok" &&
                item.category != "updates" &&
                !safeCleanupActionIds.contains(item.actionId)
        }
    }

    static func selectOkItems(from report: ServerHealthReport) -> [HealthCheckItem] {
        report.items.filter { $0.severity == "ok" }
    }

    static func supportsIssueLogCopy(_ item: HealthCheckItem) -> Bool {
        item.severity != "ok" && issueLogSupportedItemIds.contains(item.id)
    }

    static func formatMonitorPill(for report: ServerHealthReport?, busyActionId: String? = nil) -> HealthPillUi? {
        if let busy = busyActionId, !busy.isEmpty {
            if busy == "reboot_server" {
                return HealthPillUi(label: "重启中", tone: .warning)
            }
            if isUpgradeAction(busy) {
                return HealthPillUi(label: "更新中", tone: .info)
            }
            return HealthPillUi(label: "清理中", tone: .info)
        }
        guard let rep = report, rep.supported else { return nil }
        let safeCleanupCount = selectSafeCleanupItems(from: rep).count
        if rep.hasCritical || rep.issueCount > 0 {
            return HealthPillUi(
                label: "异常 \(max(1, rep.issueCount))",
                tone: rep.hasCritical ? .danger : .warning
            )
        }
        if rep.securityUpdates > 0 {
            return HealthPillUi(label: "安全更新 \(rep.securityUpdates)", tone: .warning)
        }
        if rep.rebootRequired {
            return HealthPillUi(label: "需重启", tone: .warning)
        }
        if safeCleanupCount > 0 {
            return HealthPillUi(label: "可清理 \(safeCleanupCount)", tone: .info)
        }
        if rep.totalUpdates > 0 {
            return HealthPillUi(label: "可更新 \(rep.totalUpdates)", tone: .info)
        }
        return nil
    }

    static func formatBytes(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "" }
        let value = Double(bytes)
        let kb = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0
        if value >= gb {
            return String(format: "%.1f GB", value / gb)
        }
        if value >= mb {
            return String(format: "%.0f MB", value / mb)
        }
        if value >= kb {
            return String(format: "%.0f KB", value / kb)
        }
        return "\(bytes) B"
    }
}
