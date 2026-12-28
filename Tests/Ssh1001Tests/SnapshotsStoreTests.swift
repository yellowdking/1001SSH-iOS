import Foundation
import XCTest
@testable import Ssh1001

final class SnapshotsStoreTests: XCTestCase {

    @MainActor
    private func makeCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-snaps-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: rootDir) }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-snaps-\(tag)",
            appVersion: "2.8.2",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
        let app = AppCoordinator()
        app.lock.lockState = state
        return app
    }

    @MainActor
    func testHostsLatencyProbeAndSnapshotsTimeMachineRestore() async throws {
        let app = try await makeCoordinator(tag: "snaps", keyByte: "b2")
        let srvOK = await app.hosts.saveServer(
            ServerSaveRequest(
                name: "SnapNode", group: "SG", host: "127.0.0.1", port: 1,
                username: "ubuntu", authType: .password, password: "pw"
            )
        )
        XCTAssertTrue(srvOK)
        let srv = try XCTUnwrap(app.hosts.servers.first)

        // Probe latency on closed port 127.0.0.1:1 finishes immediately without network hang
        await app.hosts.probeLatency(serverIds: [srv.id])
        let lat = try XCTUnwrap(app.hosts.latencies[srv.id])
        XCTAssertEqual(lat.serverId, srv.id)
        XCTAssertFalse(lat.reachable)

        // Create manual snapshot with 1 server
        let createdOK = await app.snapshots.createSnapshot(reason: "升级前快照")
        XCTAssertTrue(createdOK)
        let snap = try XCTUnwrap(app.snapshots.snapshots.first(where: { $0.reason == "升级前快照" }))
        XCTAssertEqual(snap.serverCount, 1)
        XCTAssertFalse(SnapshotsSectionView.shortTime(snap.createdAt).isEmpty)

        // Delete server, verify hosts is empty, then restore snapshot and verify refreshAll brings it back
        await app.hosts.deleteServer(srv.id)
        XCTAssertTrue(app.hosts.servers.isEmpty)

        let restoredOK = await app.snapshots.restoreSnapshot(snap.id)
        XCTAssertTrue(restoredOK)
        XCTAssertEqual(app.hosts.servers.count, 1)
        XCTAssertEqual(app.hosts.servers.first?.name, "SnapNode")

        for s in app.snapshots.snapshots {
            _ = await app.snapshots.deleteSnapshot(s.id)
        }
        XCTAssertTrue(app.snapshots.snapshots.isEmpty)
    }

    @MainActor
    func testSnapshotDateFormattingUsesLocalTimezoneFullTimestamp() {
        let utcTz = try! XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let shanghaiTz = try! XCTUnwrap(TimeZone(secondsFromGMT: 8 * 3600))

        XCTAssertEqual(
            SnapshotsSectionView.formatLocalTime("2026-12-07T02:15:30Z", timeZone: utcTz),
            "2026-12-07 02:15:30"
        )
        XCTAssertEqual(
            SnapshotsSectionView.formatLocalTime("2026-12-07T02:15:30.456Z", timeZone: shanghaiTz),
            "2026-12-07 10:15:30"
        )
        XCTAssertEqual(SnapshotsSectionView.formatLocalTime("   ", timeZone: utcTz), "--")
    }
}
