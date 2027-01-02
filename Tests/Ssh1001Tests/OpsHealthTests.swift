import Foundation
import XCTest
@testable import Ssh1001

final class OpsHealthTests: XCTestCase {

    func testMobileSafeCleanupAllowlistRejectsAllNonCleanupActions() {
        let mixed = [
            "clean_journal",
            "upgrade_security",
            "upgrade_all",
            "upgrade_kernel",
            "create_swap",
            "reboot_server",
            "disable_ssh_password",
            "clean_pkg_cache",
            "clean_docker_dangling",
            "clean_journal"
        ]
        XCTAssertEqual(
            OpsHealthPolicy.filterSafeCleanupActions(mixed),
            ["clean_journal", "clean_pkg_cache", "clean_docker_dangling"]
        )
        XCTAssertTrue(
            OpsHealthPolicy.filterSafeCleanupActions(["upgrade_security", "reboot_server", "create_swap"]).isEmpty
        )
    }

    func testPolicyPartitionsItemsAndFormatsQuietMonitorPill() {
        let report = ServerHealthReport(
            sessionId: "sess-1",
            supported: true,
            securityUpdates: 3,
            totalUpdates: 7,
            hasKernelUpdate: true,
            issueCount: 2,
            hasCritical: true,
            items: [
                HealthCheckItem(id: "failed_units", category: "system", title: "异常服务", severity: "critical", detail: "nginx.service"),
                HealthCheckItem(id: "clean_journal", category: "cleanup", title: "日志清理", severity: "warn", actionable: true, actionId: "clean_journal", defaultChecked: true),
                HealthCheckItem(id: "swap", category: "tuning", title: "Swap", severity: "info", actionable: true, actionId: "create_swap", defaultChecked: false),
                HealthCheckItem(id: "updates", category: "updates", title: "系统更新", severity: "warn", actionable: true, actionId: "upgrade_security"),
                HealthCheckItem(id: "disk_usage", category: "system", title: "磁盘", severity: "ok")
            ]
        )

        XCTAssertEqual(OpsHealthPolicy.selectSafeCleanupItems(from: report).map(\.actionId), ["clean_journal"])
        XCTAssertEqual(OpsHealthPolicy.defaultCleanupSelection(from: report), Set(["clean_journal"]))

        let alerts = OpsHealthPolicy.selectAlertItems(from: report)
        XCTAssertEqual(alerts.map(\.id), ["failed_units", "swap"])
        XCTAssertTrue(OpsHealthPolicy.supportsIssueLogCopy(alerts[0]))
        XCTAssertFalse(OpsHealthPolicy.supportsIssueLogCopy(alerts[1]))
        XCTAssertEqual(OpsHealthPolicy.selectOkItems(from: report).map(\.id), ["disk_usage"])

        XCTAssertEqual(OpsHealthPolicy.formatMonitorPill(for: report), HealthPillUi(label: "异常 2", tone: .danger))

        var secOnly = report
        secOnly.issueCount = 0
        secOnly.hasCritical = false
        XCTAssertEqual(OpsHealthPolicy.formatMonitorPill(for: secOnly), HealthPillUi(label: "安全更新 3", tone: .warning))

        var rebootOnly = secOnly
        rebootOnly.securityUpdates = 0
        rebootOnly.rebootRequired = true
        XCTAssertEqual(OpsHealthPolicy.formatMonitorPill(for: rebootOnly), HealthPillUi(label: "需重启", tone: .warning))

        var cleanupOnly = rebootOnly
        cleanupOnly.rebootRequired = false
        XCTAssertEqual(OpsHealthPolicy.formatMonitorPill(for: cleanupOnly), HealthPillUi(label: "可清理 1", tone: .info))

        var updatesOnly = cleanupOnly
        updatesOnly.items = []
        XCTAssertEqual(OpsHealthPolicy.formatMonitorPill(for: updatesOnly), HealthPillUi(label: "可更新 7", tone: .info))

        var healthy = updatesOnly
        healthy.totalUpdates = 0
        XCTAssertNil(OpsHealthPolicy.formatMonitorPill(for: healthy))

        var unsupported = report
        unsupported.supported = false
        XCTAssertNil(OpsHealthPolicy.formatMonitorPill(for: unsupported))
    }

    @MainActor
    func testCoreEventEnvelopeHealthDecodingRoutingAndCleanupGuard() async throws {
        let app = try await makeCoordinator(tag: "health", keyByte: "a5")

        let reportJSON = """
        {
          "type":"ops:health-report",
          "data":{
            "sessionId":"sess-h1",
            "serverId":"srv-h1",
            "supported":true,
            "osName":"Debian GNU/Linux 12",
            "osFamily":"debian",
            "kernel":"6.1.0-32-amd64",
            "isRoot":true,
            "securityUpdates":2,
            "totalUpdates":5,
            "hasKernelUpdate":true,
            "issueCount":1,
            "items":[
              {
                "id":"clean_journal",
                "category":"cleanup",
                "title":"系统日志占用",
                "statusText":"420 MB",
                "severity":"warn",
                "actionable":true,
                "actionId":"clean_journal",
                "riskTier":"L1",
                "defaultChecked":true,
                "reclaimBytes":440401920
              }
            ]
          }
        }
        """
        let repEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(reportJSON.utf8))
        XCTAssertEqual(repEnv.type, "ops:health-report")
        XCTAssertEqual(repEnv.healthReport?.sessionId, "sess-h1")
        XCTAssertEqual(repEnv.healthReport?.securityUpdates, 2)
        XCTAssertEqual(repEnv.healthReport?.hasKernelUpdate, true)
        app.handleCoreEvent(repEnv)
        XCTAssertEqual(app.ops.healthReportsBySession["sess-h1"]?.osName, "Debian GNU/Linux 12")

        let progJSON = """
        {
          "type":"ops:health-progress",
          "data":{
            "sessionId":"sess-h1",
            "actionId":"clean_journal",
            "title":"清理系统日志",
            "status":"running",
            "message":"正在清理...",
            "done":false
          }
        }
        """
        let progEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(progJSON.utf8))
        app.handleCoreEvent(progEnv)
        XCTAssertEqual(app.ops.healthProgressBySession["sess-h1"]?.count, 1)
        XCTAssertEqual(app.ops.healthProgressBySession["sess-h1"]?.first?.status, "running")

        // Forbidden-only actions return false immediately without mutating state
        let forbiddenOK = await app.ops.runSafeHealthCleanup(
            sessionId: "sess-h1",
            actionIds: ["upgrade_security", "reboot_server", "create_swap"]
        )
        XCTAssertFalse(forbiddenOK)

        // Pruning closed sessions removes health caches cleanly
        app.ops.pruneClosedSessions(activeSessionIds: Set(["other-session"]))
        XCTAssertNil(app.ops.healthReportsBySession["sess-h1"])
        XCTAssertNil(app.ops.healthProgressBySession["sess-h1"])

        // AppSettings autoHealthCheck defaults to true and decodes false cleanly
        XCTAssertTrue(AppSettings().autoHealthCheck)
        let decodedSettings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"autoHealthCheck":false}"#.utf8))
        XCTAssertFalse(decodedSettings.autoHealthCheck)
    }
}
