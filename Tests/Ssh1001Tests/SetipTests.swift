import Foundation
import XCTest
@testable import Ssh1001

final class SetipTests: XCTestCase {

    @MainActor
    private func makeCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-setip-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: rootDir) }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-setip-\(tag)",
            appVersion: "2.8.2",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
        let app = AppCoordinator()
        app.lock.lockState = state
        return app
    }

    @MainActor
    func testSetipSyncPromptEventAndDismissal() throws {
        let app = AppCoordinator()
        app.lock.lockState = VaultLockState(locked: false, hasPassword: false)
        app.terminal.sessions = [
            SessionInfo(sessionId: "s-hk", serverId: "srv-hk", serverName: "HK", host: "198.51.100.1", status: "connected")
        ]
        app.terminal.activeSessionId = "s-hk"

        let promptJSON = """
        {
          "type": "setip:sync-prompt",
          "sessionId": "s-hk",
          "setipPrompt": {
            "sessionId": "s-hk",
            "serverId": "srv-hk",
            "serverName": "HK",
            "serverListAt": "2026-12-01T00:00:00Z",
            "localListAt": "2026-12-08T00:00:00Z",
            "needsListRefresh": true
          }
        }
        """
        let env = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(promptJSON.utf8))
        app.handleCoreEvent(env)
        XCTAssertEqual(app.terminal.activeSetipPrompt?.serverId, "srv-hk")
        XCTAssertEqual(app.terminal.activeSetipPrompt?.needsListRefresh, true)

        app.terminal.dismissSetipPrompt(sessionId: "s-hk")
        XCTAssertNil(app.terminal.activeSetipPrompt)

        // Non-refresh prompt does not occupy the prompt bar
        let freshJSON = """
        {
          "type": "setip:sync-prompt",
          "sessionId": "s-hk-2",
          "setipPrompt": {
            "sessionId": "s-hk-2",
            "serverId": "srv-hk",
            "serverName": "HK",
            "needsListRefresh": false
          }
        }
        """
        let freshEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(freshJSON.utf8))
        app.handleCoreEvent(freshEnv)
        XCTAssertNil(app.terminal.activeSetipPrompt(for: "s-hk-2"))
    }

    @MainActor
    func testSetipModelsEncodingDecodingAndVaultComboConfigRPCs() async throws {
        let app = try await makeCoordinator(tag: "setip", keyByte: "f2")

        // 1. JSON Codable round-trip for SetipComboPreset & SetipServerConfig
        let combo = SetipComboPreset(
            id: "c-1",
            name: "两广",
            regions: ["gd", "gx"],
            comboKey: "gd_gx",
            updatedAt: "2026-12-08T01:00:00Z"
        )
        let comboData = try JSONEncoder().encode(combo)
        let decodedCombo = try JSONDecoder().decode(SetipComboPreset.self, from: comboData)
        XCTAssertEqual(decodedCombo, combo)

        let serverCfg = SetipServerConfig(
            serverId: "srv-edge",
            mode: "local",
            rules: [
                SetipRuleSpec(ports: "80,443", regions: "gd,gx", enabled: true, label: "Web"),
                SetipRuleSpec(ports: "50000-50010", regions: "china", enabled: false, label: "")
            ],
            forwards: [
                SetipPortForwardSpec(listenPort: "8443", targetHost: "10.0.0.2", targetPort: "443", proto: "tcp", geoip: "china", label: "pf_8443", enabled: true)
            ],
            whitelistV4: "1.1.1.1 8.8.8.0/24",
            whitelistV6: "2606:4700::/32",
            enableNpm: true,
            npmGroups: ["gd_gx|gd,gx"],
            npmCfRealIp: true,
            lastPushedListAt: "2026-12-08T01:10:00Z",
            lastAppliedAt: "2026-12-08T01:10:00Z"
        )
        let cfgData = try JSONEncoder().encode(serverCfg)
        let decodedCfg = try JSONDecoder().decode(SetipServerConfig.self, from: cfgData)
        XCTAssertEqual(decodedCfg, serverCfg)
        XCTAssertEqual(SetipProvinceInfo.defaultCatalog.count, 31)
        XCTAssertEqual(SetipProvinceInfo.displayRegions("gd,gx"), "广东、广西")
        XCTAssertEqual(SetipProvinceInfo.displayRegions("china"), "全国")
        XCTAssertEqual(SetipProvinceInfo.displayRegions("cn"), "全国")

        // 2. Live Go Core / Stub RPC persistence for setipGetCacheStatus, setipSaveCombo, setipDeleteCombo, setipSaveServerConfig
        let initialCache: SetipListCacheStatus = try await app.core.callEmpty("setipGetCacheStatus")
        XCTAssertEqual(initialCache.provinces.count, 31)

        let savedComboOpt = await app.ops.saveSetipCombo(name: "华南组合", regions: ["广西", "440000"])
        let savedCombo = try XCTUnwrap(savedComboOpt)
        XCTAssertFalse(savedCombo.id.isEmpty)
        XCTAssertEqual(savedCombo.comboKey, "gd_gx")
        XCTAssertEqual(Set(savedCombo.regions), Set(["gd", "gx"]))
        XCTAssertTrue(app.ops.setipCacheStatus.combos.contains(where: { $0.id == savedCombo.id }))

        let srvSaved = await app.hosts.saveServer(
            ServerSaveRequest(name: "SetipHost", host: "127.0.0.1", port: 22, username: "root", authType: .password, password: "pw")
        )
        XCTAssertTrue(srvSaved)
        let hostId = try XCTUnwrap(app.hosts.servers.first?.id)

        var hostSetipCfg = SetipServerConfig(
            serverId: hostId,
            mode: "local",
            rules: [SetipRuleSpec(ports: "80,443", regions: "gd,gx", enabled: true)],
            whitelistV4: "203.0.113.5",
            enableNpm: true,
            npmCfRealIp: true
        )
        let persistedCfgOpt = await app.ops.saveSetipServerConfig(hostSetipCfg)
        let persistedCfg = try XCTUnwrap(persistedCfgOpt)
        XCTAssertEqual(persistedCfg.serverId, hostId)
        XCTAssertEqual(persistedCfg.mode, "local")
        XCTAssertEqual(persistedCfg.rules.count, 1)
        XCTAssertTrue(persistedCfg.enableNpm)
        XCTAssertTrue(persistedCfg.npmCfRealIp)

        let fetchedCfg: SetipServerConfig = try await app.core.call("setipGetServerConfig", ["serverId": hostId])
        XCTAssertEqual(fetchedCfg.rules.first?.ports, "80,443")
        XCTAssertEqual(fetchedCfg.whitelistV4, "203.0.113.5")

        hostSetipCfg.mode = "server"
        let serverModeCfgOpt = await app.ops.saveSetipServerConfig(hostSetipCfg)
        let serverModeCfg = try XCTUnwrap(serverModeCfgOpt)
        XCTAssertEqual(serverModeCfg.mode, "server")

        let deletedCombo = await app.ops.deleteSetipCombo(id: savedCombo.id)
        XCTAssertTrue(deletedCombo)
        XCTAssertFalse(app.ops.setipCacheStatus.combos.contains(where: { $0.id == savedCombo.id }))
    }

    func testSetipBackwardCompatibleCodableExtensions() throws {
        // 1. Legacy JSON without scriptVersion / needsScriptUpgrade fields decodes cleanly with nil optionals
        let legacyCfgJSON = #"{"serverId":"srv-1","mode":"local","rules":[{"ports":"443","regions":"china","enabled":true}]}"#
        let legacyCfg = try JSONDecoder().decode(SetipServerConfig.self, from: Data(legacyCfgJSON.utf8))
        XCTAssertEqual(legacyCfg.serverId, "srv-1")
        XCTAssertNil(legacyCfg.lastPushedScriptVersion)

        let legacyCacheJSON = #"{"ready":true,"updatedAt":"2026-12-08T00:00:00Z","fileCount":38,"comboCount":1,"totalBytes":4096,"combos":[]}"#
        let legacyCache = try JSONDecoder().decode(SetipListCacheStatus.self, from: Data(legacyCacheJSON.utf8))
        XCTAssertTrue(legacyCache.ready)
        XCTAssertNil(legacyCache.scriptVersion)
        XCTAssertNil(legacyCache.scriptSha256)
        XCTAssertEqual(legacyCache.provinces.count, 31)

        let legacyInspectJSON = #"{"serverId":"srv-1","installed":true,"version":"2.0.4","mode":"local","needsListPush":false}"#
        let legacyInspect = try JSONDecoder().decode(SetipInspectResult.self, from: Data(legacyInspectJSON.utf8))
        XCTAssertEqual(legacyInspect.version, "2.0.4")
        XCTAssertFalse(legacyInspect.legacyDetected)
        XCTAssertNil(legacyInspect.localScriptVersion)
        XCTAssertNil(legacyInspect.needsScriptUpgrade)

        let v3LegacyInspectJSON = #"{"serverId":"srv-1","installed":false,"legacyDetected":true,"hasResiduals":true,"version":""}"#
        let v3LegacyInspect = try JSONDecoder().decode(SetipInspectResult.self, from: Data(v3LegacyInspectJSON.utf8))
        XCTAssertTrue(v3LegacyInspect.legacyDetected)
        XCTAssertTrue(v3LegacyInspect.hasResiduals)

        let legacyPromptJSON = #"{"sessionId":"s-1","serverId":"srv-1","serverName":"HK","needsListRefresh":true}"#
        let legacyPrompt = try JSONDecoder().decode(SetipSyncPromptEvent.self, from: Data(legacyPromptJSON.utf8))
        XCTAssertTrue(legacyPrompt.needsListRefresh)
        XCTAssertNil(legacyPrompt.serverScriptVersion)
        XCTAssertNil(legacyPrompt.localScriptVersion)
        XCTAssertNil(legacyPrompt.needsScriptUpgrade)

        // 2. Full JSON with scriptVersion / needsScriptUpgrade fields decodes and encodes accurately
        let extendedCfgJSON = """
        {
          "serverId": "srv-setip",
          "mode": "local",
          "rules": [{"ports": "80,443", "regions": "gd,gx", "enabled": true}],
          "lastPushedListAt": "2026-12-08T02:00:00Z",
          "lastPushedScriptVersion": "2.1.0"
        }
        """
        let extendedCfg = try JSONDecoder().decode(SetipServerConfig.self, from: Data(extendedCfgJSON.utf8))
        XCTAssertEqual(extendedCfg.lastPushedScriptVersion, "2.1.0")
        let encodedCfg = try JSONEncoder().encode(extendedCfg)
        let roundTripCfg = try JSONDecoder().decode(SetipServerConfig.self, from: encodedCfg)
        XCTAssertEqual(roundTripCfg.lastPushedScriptVersion, "2.1.0")

        let extendedCacheJSON = """
        {
          "ready": true,
          "updatedAt": "2026-12-08T02:00:00Z",
          "scriptVersion": "2.1.0",
          "scriptSha256": "abc123def456",
          "fileCount": 38,
          "comboCount": 0,
          "totalBytes": 102400,
          "combos": []
        }
        """
        let extendedCache = try JSONDecoder().decode(SetipListCacheStatus.self, from: Data(extendedCacheJSON.utf8))
        XCTAssertEqual(extendedCache.scriptVersion, "2.1.0")
        XCTAssertEqual(extendedCache.scriptSha256, "abc123def456")

        let extendedInspectJSON = """
        {
          "serverId": "srv-setip",
          "installed": true,
          "version": "2.0.4",
          "localScriptVersion": "2.1.0",
          "needsScriptUpgrade": true,
          "mode": "local",
          "needsListPush": true
        }
        """
        let extendedInspect = try JSONDecoder().decode(SetipInspectResult.self, from: Data(extendedInspectJSON.utf8))
        XCTAssertEqual(extendedInspect.version, "2.0.4")
        XCTAssertEqual(extendedInspect.localScriptVersion, "2.1.0")
        XCTAssertEqual(extendedInspect.needsScriptUpgrade, true)
        XCTAssertTrue(extendedInspect.needsListPush)
    }
}
