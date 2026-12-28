import Foundation
import XCTest
@testable import Ssh1001

final class OpsStoreTests: XCTestCase {

    @MainActor
    private func makeCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-ops-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: rootDir) }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-ops-\(tag)",
            appVersion: "2.8.2",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
        let app = AppCoordinator()
        app.lock.lockState = state
        return app
    }

    @MainActor
    func testOpsStoreBatchStoreValidationAndTerminalBroadcastIsolation() async throws {
        let app = try await makeCoordinator(tag: "opsbatch", keyByte: "b3")

        // OpsStore rejects PID <= 1 via Go Core / stub validation
        let killInitOK = await app.ops.killProcess(sessionId: "no-such-session", pid: 1, force: false)
        XCTAssertFalse(killInitOK)

        // BatchStore input validation & offline fast-fail execution
        let emptyCmdOK = await app.batch.execute(serverIds: ["s1"], command: "   ")
        XCTAssertFalse(emptyCmdOK)
        let emptySrvOK = await app.batch.execute(serverIds: [], command: "whoami")
        XCTAssertFalse(emptySrvOK)

        _ = await app.hosts.saveServer(
            ServerSaveRequest(name: "BatchLocal", host: "127.0.0.1", port: 1, username: "root", authType: .password, password: "pw")
        )
        let srvId = try XCTUnwrap(app.hosts.servers.first?.id)
        let execOK = await app.batch.execute(serverIds: [srvId], command: "echo ok", timeoutSec: 3)
        XCTAssertTrue(execOK)
        XCTAssertEqual(app.batch.results.count, 1)
        XCTAssertEqual(app.batch.results.first?.ok, false)

        let written = await app.batch.broadcastInput(sessionIds: ["missing-1", "missing-2"], data: "pwd\r")
        XCTAssertGreaterThanOrEqual(written, 0)

        // TerminalStore broadcast requires >= 2 sessions and isolates DSR replies from user input
        app.terminal.sessions = [SessionInfo(sessionId: "s-1", host: "h1", status: "connected")]
        app.terminal.toggleBroadcast()
        XCTAssertFalse(app.terminal.broadcastEnabled)

        app.terminal.sessions.append(SessionInfo(sessionId: "s-2", host: "h2", status: "connected"))
        app.terminal.toggleBroadcast()
        XCTAssertTrue(app.terminal.broadcastEnabled)

        var singleSessionReplies: [String] = []
        let ctrl1 = TerminalSessionController(
            sessionId: "s-1",
            initialCols: 40,
            initialRows: 10,
            keywordHighlightEnabled: { false },
            onSendData: { data in singleSessionReplies.append(String(decoding: data, as: UTF8.self)) },
            onUserInput: { [weak app] data in
                guard let app else { return }
                app.terminal.broadcastBox.dispatch(fromSessionId: "s-1", data: data, core: app.core)
            }
        )
        app.terminal.terminalControllers["s-1"] = ctrl1

        // User typing dispatches to broadcastBox across ["s-1", "s-2"], NOT singleSessionReplies
        ctrl1.sendText("uptime\r")
        XCTAssertEqual(app.terminal.broadcastBox.lastBroadcast?.sessionIds, ["s-1", "s-2"])
        XCTAssertEqual(app.terminal.broadcastBox.lastBroadcast?.data, "uptime\r")
        XCTAssertTrue(singleSessionReplies.isEmpty)

        // Remote DSR query (\e[5n) must reply ONLY to s-1 via onSendData, never broadcast!
        ctrl1.feedRemoteData(Data("\u{1B}[5n".utf8))
        XCTAssertEqual(singleSessionReplies, ["\u{1B}[0n"])
        XCTAssertEqual(app.terminal.broadcastBox.lastBroadcast?.data, "uptime\r")

        // Dropping below 2 sessions automatically turns off broadcastEnabled
        app.terminal.sessions.removeLast()
        XCTAssertFalse(app.terminal.broadcastEnabled)
    }
}
