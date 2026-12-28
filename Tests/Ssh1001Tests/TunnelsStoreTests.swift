import Foundation
import XCTest
@testable import Ssh1001

final class TunnelsStoreTests: XCTestCase {

    @MainActor
    func testTunnelsStoreCRUDAndCoreEventRouting() async throws {
        let app = try await makeCoordinator(tag: "tunnels", keyByte: "b1")
        let srvOK = await app.hosts.saveServer(
            ServerSaveRequest(
                name: "TunnelHost", group: "HK", host: "127.0.0.1", port: 1,
                username: "root", authType: .password, password: "pw",
                tmuxAutoAttach: true, tmuxSessionName: "prod_1"
            )
        )
        XCTAssertTrue(srvOK)
        let srv = try XCTUnwrap(app.hosts.servers.first)
        XCTAssertTrue(srv.tmuxAutoAttach)
        XCTAssertEqual(srv.tmuxSessionName, "prod_1")

        let rule = TunnelRule(
            serverId: srv.id,
            name: "LocalWeb",
            mode: "local",
            bindHost: "127.0.0.1",
            listenPort: 18080,
            targetHost: "127.0.0.1",
            targetPort: 80,
            autoStart: false
        )
        let saveOK = await app.tunnels.saveTunnel(rule)
        XCTAssertTrue(saveOK)
        let savedTunnel = try XCTUnwrap(app.tunnels.tunnels.first(where: { $0.name == "LocalWeb" }))
        XCTAssertEqual(savedTunnel.modeLabel, "本地")
        XCTAssertEqual(savedTunnel.statusLabel, "已停止")
        XCTAssertFalse(savedTunnel.autoStart)

        await app.tunnels.toggleAutoStart(savedTunnel)
        let toggled = try XCTUnwrap(app.tunnels.tunnels.first(where: { $0.id == savedTunnel.id }))
        XCTAssertTrue(toggled.autoStart)

        // Route tunnel:status event envelope through AppCoordinator
        let eventJSON = """
        {"type":"tunnel:status","tunnel":{"id":"\(savedTunnel.id)","serverId":"\(srv.id)","name":"LocalWeb","mode":"local","bindHost":"127.0.0.1","listenPort":18080,"targetHost":"127.0.0.1","targetPort":80,"autoStart":true,"status":"running","listenAddr":"127.0.0.1:18080","targetAddr":"127.0.0.1:80"}}
        """
        let env = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(eventJSON.utf8))
        app.handleCoreEvent(env)
        XCTAssertEqual(app.tunnels.runningCount, 1)
        XCTAssertTrue(app.tunnels.hasRunningTunnels)

        await app.tunnels.deleteTunnel(savedTunnel.id)
        XCTAssertTrue(app.tunnels.tunnels.isEmpty)
    }
}
