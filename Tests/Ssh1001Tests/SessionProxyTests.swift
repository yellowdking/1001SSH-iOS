import Foundation
import SwiftUI
import XCTest
@testable import Ssh1001

final class SessionProxyTests: XCTestCase {

    @MainActor
    private func makeCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-proxy-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: rootDir) }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-proxy-\(tag)",
            appVersion: "2.8.2",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
        let app = AppCoordinator()
        app.lock.lockState = state
        return app
    }

    @MainActor
    func testAppSettingsProxyPersistenceLegacyCompatibilityAndTestAppProxy() async throws {
        let app = try await makeCoordinator(tag: "proxy", keyByte: "f3")

        // 1. Legacy AppSettings JSON without appProxy* fields decodes with clean defaults
        let legacyJSON = #"{"autocompleteEnabled":true,"terminalFontSize":15}"#
        let legacyDecoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(legacyDecoded.terminalFontSize, 15)
        XCTAssertFalse(legacyDecoded.appProxyEnabled)
        XCTAssertEqual(legacyDecoded.appProxyType, "http")
        XCTAssertEqual(legacyDecoded.appProxyHost, "")
        XCTAssertEqual(legacyDecoded.appProxyPort, 0)
        XCTAssertEqual(legacyDecoded.appProxyUsername, "")
        XCTAssertEqual(legacyDecoded.appProxyPassword, "")

        // 2. Unconfigured testAppProxy returns ok == false with concise message
        let unconfRes = await app.settings.testAppProxy(AppProxyTestPayload())
        XCTAssertFalse(unconfRes.ok)
        XCTAssertFalse(unconfRes.message.isEmpty)

        // 3. Persist SOCKS5 App Proxy configuration via SettingsStore -> saveSettings / getSettings
        var cfg = app.settings.settings
        cfg.appProxyEnabled = true
        cfg.appProxyType = "socks5"
        cfg.appProxyHost = "127.0.0.1"
        cfg.appProxyPort = 10808
        cfg.appProxyUsername = "ops_user"
        cfg.appProxyPassword = "ops_secret_password"
        await app.settings.updateSettings(cfg)

        XCTAssertTrue(app.settings.settings.appProxyEnabled)
        XCTAssertEqual(app.settings.settings.appProxyType, "socks5")
        XCTAssertEqual(app.settings.settings.appProxyHost, "127.0.0.1")
        XCTAssertEqual(app.settings.settings.appProxyPort, 10808)
        XCTAssertEqual(app.settings.settings.appProxyUsername, "ops_user")
        XCTAssertEqual(app.settings.settings.appProxyPassword, "ops_secret_password")

        await app.settings.refresh()
        XCTAssertTrue(app.settings.settings.appProxyEnabled)
        XCTAssertEqual(app.settings.settings.appProxyType, "socks5")
        XCTAssertEqual(app.settings.settings.appProxyHost, "127.0.0.1")
        XCTAssertEqual(app.settings.settings.appProxyPort, 10808)
        XCTAssertEqual(app.settings.settings.appProxyUsername, "ops_user")
        XCTAssertEqual(app.settings.settings.appProxyPassword, "ops_secret_password")
    }

    func testRemoteProxyAndProxyDownloadCodableRoundTripAndDefaults() throws {
        // 1. Minimal empty JSON decoding defaults cleanly
        let emptyStatus = try JSONDecoder().decode(RemoteProxyStatus.self, from: Data("{}".utf8))
        XCTAssertEqual(emptyStatus.sessionId, "")
        XCTAssertFalse(emptyStatus.enabled)
        XCTAssertEqual(emptyStatus.listenPort, 0)
        XCTAssertEqual(emptyStatus.httpProxyUrl, "")
        XCTAssertEqual(emptyStatus.socksProxyUrl, "")
        XCTAssertFalse(emptyStatus.viaAppProxy)
        XCTAssertEqual(emptyStatus.transport, "")
        XCTAssertEqual(emptyStatus.activeConns, 0)
        XCTAssertEqual(emptyStatus.bytesTransferred, 0)

        // 2. Full RemoteProxyStatus round-trip
        let fullStatus = RemoteProxyStatus(
            sessionId: "sess-proxy-1",
            enabled: true,
            listenPort: 43210,
            httpProxyUrl: "http://127.0.0.1:43210",
            socksProxyUrl: "socks5h://127.0.0.1:43210",
            viaAppProxy: true,
            transport: "ssh-reverse",
            activeConns: 3,
            bytesTransferred: 65_536
        )
        let statusData = try JSONEncoder().encode(fullStatus)
        let decodedStatus = try JSONDecoder().decode(RemoteProxyStatus.self, from: statusData)
        XCTAssertEqual(decodedStatus, fullStatus)

        // 3. ProxyDownloadRequest, ProxyDownloadResult, ProxyDownloadProgressEvent round-trip
        let req = ProxyDownloadRequest(
            sessionId: "sess-dl-1",
            url: "https://raw.githubusercontent.com/yellowdking/setip/main/setip.sh",
            destPath: "/tmp/setip.sh",
            executeInTerminal: true,
            scriptArgs: "--status"
        )
        let reqData = try JSONEncoder().encode(req)
        let decodedReq = try JSONDecoder().decode(ProxyDownloadRequest.self, from: reqData)
        XCTAssertEqual(decodedReq, req)

        let res = ProxyDownloadResult(
            sessionId: "sess-dl-1",
            url: req.url,
            savedPath: "/tmp/setip.sh",
            bytesWritten: 18_432,
            executed: true
        )
        let resData = try JSONEncoder().encode(res)
        let decodedRes = try JSONDecoder().decode(ProxyDownloadResult.self, from: resData)
        XCTAssertEqual(decodedRes, res)

        let prog = ProxyDownloadProgressEvent(
            sessionId: "sess-dl-1",
            url: req.url,
            destPath: "/tmp/setip.sh",
            bytesRead: 9_216,
            totalBytes: 18_432,
            percent: 50,
            message: "正在拉取...",
            done: false,
            error: ""
        )
        let progData = try JSONEncoder().encode(prog)
        let decodedProg = try JSONDecoder().decode(ProxyDownloadProgressEvent.self, from: progData)
        XCTAssertEqual(decodedProg, prog)
    }

    @MainActor
    func testCoreEventEnvelopeProxyEventsAndSetipScriptUpgradeRouting() throws {
        let app = AppCoordinator()
        app.lock.lockState = VaultLockState(locked: false, hasPassword: false)
        app.terminal.sessions = [
            SessionInfo(sessionId: "s-proxy", serverId: "srv-1", serverName: "SG", host: "203.0.113.10", status: "connected")
        ]
        app.terminal.activeSessionId = "s-proxy"

        // 1. "proxy:session-status" event updates terminal.remoteProxyBySession[sid]
        let proxyStatusJSON = """
        {
          "type": "proxy:session-status",
          "sessionId": "s-proxy",
          "remoteProxy": {
            "sessionId": "s-proxy",
            "enabled": true,
            "listenPort": 39123,
            "httpProxyUrl": "http://127.0.0.1:39123",
            "socksProxyUrl": "socks5h://127.0.0.1:39123",
            "viaAppProxy": true,
            "transport": "ssh-reverse",
            "activeConns": 2,
            "bytesTransferred": 4096
          }
        }
        """
        let proxyEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(proxyStatusJSON.utf8))
        app.handleCoreEvent(proxyEnv)

        let trackedProxy = try XCTUnwrap(app.terminal.remoteProxyBySession["s-proxy"])
        XCTAssertTrue(trackedProxy.enabled)
        XCTAssertEqual(trackedProxy.listenPort, 39123)
        XCTAssertTrue(trackedProxy.viaAppProxy)
        XCTAssertEqual(trackedProxy.transport, "ssh-reverse")

        // 2. "proxy:download-progress" running & done events update TerminalStore & OpsStore
        let dlRunJSON = """
        {
          "type": "proxy:download-progress",
          "sessionId": "s-proxy",
          "path": "/tmp/install.sh",
          "proxyDownload": {
            "sessionId": "s-proxy",
            "url": "https://example.com/install.sh",
            "destPath": "/tmp/install.sh",
            "bytesRead": 2048,
            "totalBytes": 4096,
            "percent": 50,
            "message": "正在传输至服务器...",
            "done": false
          }
        }
        """
        let dlRunEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(dlRunJSON.utf8))
        app.handleCoreEvent(dlRunEnv)
        XCTAssertEqual(app.terminal.proxyDownloadProgressBySession["s-proxy"]?.percent, 50)
        XCTAssertEqual(app.ops.proxyDownloadProgressBySession["s-proxy"]?.percent, 50)

        let dlDoneJSON = """
        {
          "type": "proxy:download-progress",
          "sessionId": "s-proxy",
          "path": "/tmp/install.sh",
          "proxyDownload": {
            "sessionId": "s-proxy",
            "url": "https://example.com/install.sh",
            "destPath": "/tmp/install.sh",
            "bytesRead": 4096,
            "totalBytes": 4096,
            "percent": 100,
            "message": "完成",
            "done": true
          }
        }
        """
        let dlDoneEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(dlDoneJSON.utf8))
        app.handleCoreEvent(dlDoneEnv)
        XCTAssertNil(app.terminal.proxyDownloadProgressBySession["s-proxy"])
        XCTAssertNil(app.ops.proxyDownloadProgressBySession["s-proxy"])

        // 3. "setip:sync-prompt" with needsScriptUpgrade == true activates prompt banner with concise copy
        let setipUpgradeJSON = """
        {
          "type": "setip:sync-prompt",
          "sessionId": "s-proxy",
          "setipPrompt": {
            "sessionId": "s-proxy",
            "serverId": "srv-1",
            "serverName": "SG",
            "serverScriptVersion": "2.0.4",
            "localScriptVersion": "2.1.0",
            "needsScriptUpgrade": true,
            "needsListRefresh": true
          }
        }
        """
        let setipEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(setipUpgradeJSON.utf8))
        app.handleCoreEvent(setipEnv)

        let activePrompt = try XCTUnwrap(app.terminal.activeSetipPrompt)
        XCTAssertEqual(activePrompt.serverScriptVersion, "2.0.4")
        XCTAssertEqual(activePrompt.localScriptVersion, "2.1.0")
        XCTAssertEqual(activePrompt.needsScriptUpgrade, true)

        let bar = SetipSyncPromptBarView(prompt: activePrompt, isPushing: false, onPush: {}, onDismiss: {})
        XCTAssertEqual(bar.statusText, "区域限制可更新 v2.1.0")

        let listOnlyPrompt = SetipSyncPromptEvent(
            sessionId: "s-proxy",
            serverId: "srv-1",
            serverName: "SG",
            needsScriptUpgrade: false,
            needsListRefresh: true
        )
        let listBar = SetipSyncPromptBarView(prompt: listOnlyPrompt, isPushing: false, onPush: {}, onDismiss: {})
        XCTAssertEqual(listBar.statusText, "区域列表可更新")

        // 4. Vault lock cleanup clears remoteProxyBySession and proxyDownloadProgressBySession
        app.ops.proxyDownloadProgressBySession["s-proxy"] = ProxyDownloadProgressEvent(sessionId: "s-proxy", percent: 20, done: false)
        app.lock.applyLockedUICleanup()
        XCTAssertTrue(app.terminal.remoteProxyBySession.isEmpty)
        XCTAssertTrue(app.terminal.proxyDownloadProgressBySession.isEmpty)
        XCTAssertTrue(app.ops.proxyDownloadProgressBySession.isEmpty)
    }

    @MainActor
    func testSessionProxyRPCWrappersAndAppProxyReflection() async throws {
        let app = try await makeCoordinator(tag: "rpcs", keyByte: "d5")

        // 1. Initial sessionProxyGetStatus reflects AppProxy disabled -> viaAppProxy == false
        let initialStatus = try await app.sessionProxyGetStatus(sessionId: "sess-rpc-1")
        XCTAssertEqual(initialStatus.sessionId, "sess-rpc-1")
        XCTAssertFalse(initialStatus.enabled)
        XCTAssertFalse(initialStatus.viaAppProxy)
        XCTAssertEqual(app.terminal.remoteProxyBySession["sess-rpc-1"], initialStatus)

        // 2. Enable global App Proxy -> sessionProxyGetStatus & sessionProxySetEnabled(false) reflect viaAppProxy == true
        var cfg = app.settings.settings
        cfg.appProxyEnabled = true
        cfg.appProxyType = "socks5"
        cfg.appProxyHost = "127.0.0.1"
        cfg.appProxyPort = 7890
        await app.settings.updateSettings(cfg)

        let statusWithAppProxy = try await app.sessionProxyGetStatus(sessionId: "sess-rpc-1")
        XCTAssertFalse(statusWithAppProxy.enabled)
        XCTAssertTrue(statusWithAppProxy.viaAppProxy)

        let disabledStatus = try await app.sessionProxySetEnabled(sessionId: "sess-rpc-1", enabled: false, injectEnv: true)
        XCTAssertFalse(disabledStatus.enabled)
        XCTAssertTrue(disabledStatus.viaAppProxy)

        // 3. Enabling proxy / system update / download on non-existent SSH session throws clean error
        do {
            _ = try await app.sessionProxySetEnabled(sessionId: "missing-session", enabled: true, injectEnv: true)
            XCTFail("Expected enabling proxy on missing session to fail")
        } catch {
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }

        do {
            _ = try await app.sessionProxySystemUpdate(sessionId: "missing-session", mode: "upgrade")
            XCTFail("Expected system update on missing session to fail")
        } catch {
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }

        do {
            let dlReq = ProxyDownloadRequest(
                sessionId: "missing-session",
                url: "https://example.com/script.sh",
                destPath: "/tmp/script.sh",
                executeInTerminal: true,
                scriptArgs: ""
            )
            _ = try await app.sessionProxyDownload(dlReq)
            XCTFail("Expected download on missing session to fail")
        } catch {
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }

        // 4. Persist SetipServerConfig with lastPushedScriptVersion field via Go Core / Stub RPC
        let srvSaved = await app.hosts.saveServer(
            ServerSaveRequest(name: "ProxyNode", host: "127.0.0.1", port: 22, username: "root", authType: .password, password: "pw")
        )
        XCTAssertTrue(srvSaved)
        let hostId = try XCTUnwrap(app.hosts.servers.first?.id)

        let setipCfg = SetipServerConfig(
            serverId: hostId,
            mode: "local",
            rules: [SetipRuleSpec(ports: "443", regions: "china", enabled: true)],
            lastPushedListAt: "2026-12-08T03:00:00Z",
            lastPushedScriptVersion: "2.1.0"
        )
        let savedCfgOpt = await app.ops.saveSetipServerConfig(setipCfg)
        let savedCfg = try XCTUnwrap(savedCfgOpt)
        XCTAssertEqual(savedCfg.lastPushedScriptVersion, "2.1.0")

        let fetchedCfg: SetipServerConfig = try await app.core.call("setipGetServerConfig", ["serverId": hostId])
        XCTAssertEqual(fetchedCfg.lastPushedScriptVersion, "2.1.0")
    }
}
