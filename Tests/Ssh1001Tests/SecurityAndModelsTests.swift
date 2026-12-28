import CryptoKit
import Foundation
import UIKit
import XCTest
@testable import Ssh1001

final class SecurityAndModelsTests: XCTestCase {

    func testSsh1001CoreInitAndVaultCRUD() async throws {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-xctest-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer {
            try? fm.removeItem(at: rootDir)
        }

        let deviceKeyHex = String(repeating: "a5", count: 32)
        let initState = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path, tempDir: tempDir.path,
            deviceName: "XCTest-iPhone", appVersion: "2.8.2", deviceKeyHex: deviceKeyHex
        )
        XCTAssertFalse(initState.locked)
        XCTAssertFalse(initState.hasPassword)

        // 1. Server CRUD
        let saveReq = ServerSaveRequest(
            name: "Prod-HK", group: "香港", color: "#38BDF8", host: "10.20.30.40",
            port: 2222, username: "ubuntu", authType: .password, password: "S3cretServerPassword!"
        )
        let savedServer: ServerView = try await Ssh1001CoreBridge.shared.call("saveServer", saveReq)
        XCTAssertFalse(savedServer.id.isEmpty)
        XCTAssertEqual(savedServer.name, "Prod-HK")
        XCTAssertEqual(savedServer.port, 2222)
        XCTAssertTrue(savedServer.hasPassword)

        let listedServers: [ServerView] = try await Ssh1001CoreBridge.shared.callEmpty("listServers")
        XCTAssertTrue(listedServers.contains(where: { $0.id == savedServer.id && $0.host == "10.20.30.40" }))

        // 2. Settings persistence
        var customSettings = AppSettings()
        customSettings.terminalFontSize = 18
        customSettings.pasteGuardEnabled = false
        let updatedSettings: AppSettings = try await Ssh1001CoreBridge.shared.call("saveSettings", customSettings)
        XCTAssertEqual(updatedSettings.terminalFontSize, 18)
        XCTAssertFalse(updatedSettings.pasteGuardEnabled)

        let fetchedSettings: AppSettings = try await Ssh1001CoreBridge.shared.callEmpty("getSettings")
        XCTAssertEqual(fetchedSettings.terminalFontSize, 18)
        XCTAssertFalse(fetchedSettings.pasteGuardEnabled)

        // 3. Ed25519 Key generation & Sync Overview when linked against Go Ssh1001Core
        XCTAssertTrue(Ssh1001CoreBridge.isNativeCoreLinked, "Ssh1001Core static XCFramework must be linked")
        if Ssh1001CoreBridge.isNativeCoreLinked {
            struct GenKeyReq: Codable, Sendable {
                let name: String
                let algorithm: String
                let passphrase: String
                let comment: String
            }
            let generatedKey: SSHKeyMeta = try await Ssh1001CoreBridge.shared.call(
                "generateSSHKey",
                GenKeyReq(name: "CI-Ed25519", algorithm: "ed25519", passphrase: "", comment: "xctest")
            )
            XCTAssertFalse(generatedKey.id.isEmpty)
            XCTAssertTrue(generatedKey.publicKey.hasPrefix("ssh-ed25519 "))
            XCTAssertTrue(generatedKey.fingerprint.hasPrefix("SHA256:"))

            let syncOv: SyncOverview = try await Ssh1001CoreBridge.shared.callEmpty("getSyncOverview")
            XCTAssertEqual(syncOv.relay.mode, "disabled")
            XCTAssertFalse(syncOv.relay.officialUnlocked)
            XCTAssertFalse(syncOv.localDeviceId.isEmpty)

            do {
                let _: SyncRelayStatus = try await Ssh1001CoreBridge.shared.call(
                    "unlockOfficialSyncRelay",
                    ["code": "wrong-code"]
                )
                XCTFail("Expected wrong official relay unlock code to fail")
            } catch {
                XCTAssertEqual(error.localizedDescription, "口令错误")
            }

            let unlockedRelay: SyncRelayStatus = try await Ssh1001CoreBridge.shared.call(
                "unlockOfficialSyncRelay",
                ["code": "1001xxbox"]
            )
            XCTAssertEqual(unlockedRelay.mode, "default")
            XCTAssertTrue(unlockedRelay.officialUnlocked)

            let _: Bool = try await Ssh1001CoreBridge.shared.call("deleteSSHKey", ["id": generatedKey.id])
        }

        // 4. Master Password set -> lock -> reject wrong password -> unlock -> remove password
        let setPwOK: Bool = try await Ssh1001CoreBridge.shared.call(
            "setVaultPassword",
            ["currentPassword": "", "newPassword": "Master#Password2026"]
        )
        XCTAssertTrue(setPwOK)

        let afterSetState: VaultLockState = try await Ssh1001CoreBridge.shared.callEmpty("getVaultLockState")
        XCTAssertTrue(afterSetState.hasPassword)
        XCTAssertFalse(afterSetState.locked)

        let lockOK: Bool = try await Ssh1001CoreBridge.shared.callEmpty("lockVault")
        XCTAssertTrue(lockOK)

        let lockedState: VaultLockState = try await Ssh1001CoreBridge.shared.callEmpty("getVaultLockState")
        XCTAssertTrue(lockedState.locked)

        do {
            let _: Bool = try await Ssh1001CoreBridge.shared.call("unlockVault", ["password": "WrongPassword"])
            XCTFail("Expected wrong master password to fail")
        } catch {
            // Expected failure on invalid password
        }

        let unlockOK: Bool = try await Ssh1001CoreBridge.shared.call("unlockVault", ["password": "Master#Password2026"])
        XCTAssertTrue(unlockOK)

        let serversAfterUnlock: [ServerView] = try await Ssh1001CoreBridge.shared.callEmpty("listServers")
        XCTAssertTrue(serversAfterUnlock.contains(where: { $0.id == savedServer.id }))

        let clearPwOK: Bool = try await Ssh1001CoreBridge.shared.call(
            "setVaultPassword",
            ["currentPassword": "Master#Password2026", "newPassword": ""]
        )
        XCTAssertTrue(clearPwOK)

        let delOK: Bool = try await Ssh1001CoreBridge.shared.call("deleteServer", ["id": savedServer.id])
        XCTAssertTrue(delOK)
    }

    func testRelayDisplayFormatterRedactsSecretsAndDefault() {
        let disabledRelay = SyncRelayStatus()
        XCTAssertEqual(disabledRelay.mode, "disabled")
        XCTAssertFalse(disabledRelay.officialUnlocked)
        XCTAssertEqual(RelayDisplayFormatter.summary(for: disabledRelay), "未配置中继")

        let defaultRelay = SyncRelayStatus(
            mode: "default",
            officialUnlocked: true,
            endpoint: "https://198.51.100.10:54843#k=SECRET_KEY_MATERIAL",
            redactedUri: "synctool://relay?h=198.51.100.10:54843"
        )
        XCTAssertEqual(RelayDisplayFormatter.summary(for: defaultRelay), "官方默认中继")

        let customURLRelay = SyncRelayStatus(
            mode: "custom",
            endpoint: "https://relay.example.com:54843#k=SUPER_SECRET_TOKEN",
            redactedUri: ""
        )
        let summary1 = RelayDisplayFormatter.summary(for: customURLRelay)
        XCTAssertEqual(summary1, "relay.example.com:54843")
        XCTAssertFalse(summary1.contains("SUPER_SECRET"))
        XCTAssertFalse(summary1.contains("#"))

        let customSynctoolURI = SyncRelayStatus(
            mode: "custom",
            endpoint: "",
            redactedUri: "synctool://relay?h=203.0.113.42:54843&pin=abc#k=NEVER_LEAK"
        )
        let summary2 = RelayDisplayFormatter.summary(for: customSynctoolURI)
        XCTAssertEqual(summary2, "203.0.113.42:54843")
        XCTAssertFalse(summary2.contains("NEVER_LEAK"))

        let emptyCustom = SyncRelayStatus(mode: "custom", endpoint: "", redactedUri: "")
        XCTAssertEqual(RelayDisplayFormatter.summary(for: emptyCustom), "自定义中继")
    }

    func testSyncQRValidationAndAdaptiveCorrectionLevel() {
        let shortPayload = String(repeating: "A", count: 110)
        let longPayload = String(repeating: "A", count: 111)
        XCTAssertEqual(SyncQRCodeView.correctionLevel(for: shortPayload), "M")
        XCTAssertEqual(SyncQRCodeView.correctionLevel(for: longPayload), "L")
        XCTAssertNotNil(SyncQRCodeView.renderQRImage(payload: "synctool://pair?r=ABCD2345#s=xyz"))

        switch SyncQRKind.relay.validate("  synctool://relay?h=1.2.3.4:54843#k=secret  ") {
        case .success(let uri):
            XCTAssertEqual(uri, "synctool://relay?h=1.2.3.4:54843#k=secret")
        case .failure(let err):
            XCTFail("Unexpected relay QR rejection: \(err)")
        }

        if case .success = SyncQRKind.relay.validate("synctool://pair?r=ABCD2345") {
            XCTFail("Relay scanner must reject pair QR")
        }

        if case .success = SyncQRKind.pair.validate("synctool://relay?h=1.2.3.4:54843") {
            XCTFail("Pair scanner must reject relay QR")
        }

        switch SyncQRKind.pair.validate("abcd-2345") {
        case .success(let code):
            XCTAssertEqual(SyncFormatters.roomCode(code), "ABCD-2345")
        case .failure(let err):
            XCTFail("Expected 8-char room code to pass validation: \(err)")
        }

        XCTAssertEqual(
            SyncFormatters.redactFragment("中继连接失败: synctool://relay?h=1.2.3.4#k=topsecret"),
            "中继连接失败: synctool://relay?h=1.2.3.4"
        )

        // Wrapped multi-line synctool:// URIs copied from mobile terminals must strip ASCII whitespace.
        let wrappedRelay = "  SYNCTOOL://relay?v=1&\r\nu=https%3A%2F%2F1.2.3.4%3A54843\t &pin=abc\n #k=secret  "
        switch SyncQRKind.relay.validate(wrappedRelay) {
        case .success(let uri):
            XCTAssertEqual(uri, "SYNCTOOL://relay?v=1&u=https%3A%2F%2F1.2.3.4%3A54843&pin=abc#k=secret")
        case .failure(let err):
            XCTFail("Expected wrapped relay URI to normalize cleanly: \(err)")
        }

        let wrappedPair = "\n  synctool://pair?v=1&r=\r\nABCD2345\t #s=PAIRSECRET \n"
        switch SyncQRKind.pair.validate(wrappedPair) {
        case .success(let uri):
            XCTAssertEqual(uri, "synctool://pair?v=1&r=ABCD2345#s=PAIRSECRET")
        case .failure(let err):
            XCTFail("Expected wrapped pair URI to normalize cleanly: \(err)")
        }

        XCTAssertEqual(SyncInputNormalizer.normalize("  abcd-2345  "), "abcd-2345")
    }

    func testSyncFlowIsActiveFlowAndInboxSchemaErrorDecoding() throws {
        for activeState in ["waiting_peer", "awaiting_sas_input", "awaiting_sas_confirm", "transferring"] {
            XCTAssertTrue(SyncFlowStatus(state: activeState).isActiveFlow, "Expected \(activeState) to be active")
        }
        for terminalState in ["ready_preview", "completed", "error", "cancelled", ""] {
            XCTAssertFalse(SyncFlowStatus(state: terminalState).isActiveFlow, "Expected \(terminalState) to be terminal")
        }

        let rawItem = """
        {"itemId":"i-1","msgId":"m-1","senderDeviceId":"dev-1","pairingBroken":false,"errorMessage":"不支持的数据格式"}
        """
        let decoded = try JSONDecoder().decode(SyncInboxItem.self, from: Data(rawItem.utf8))
        XCTAssertFalse(decoded.pairingBroken)
        XCTAssertEqual(decoded.errorMessage, "不支持的数据格式")
    }

    func testKnownHostsFileParserAndFlexibleJSONDecoding() throws {
        let tmpFile = FileManager.default.temporaryDirectory.appendingPathComponent("kh-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpFile) }

        let fakeKeyB64 = Data("ssh-ed25519-test-public-key-blob".utf8).base64EncodedString()
        let sampleKnownHosts = """
        # comment line
        192.168.1.10 ssh-ed25519 \(fakeKeyB64)
        [10.0.0.8]:2222 ecdsa-sha2-nistp256 \(fakeKeyB64)
        @revoked 10.0.0.99 ssh-ed25519 \(fakeKeyB64)
        |1|hashedsalt|hashedhost ssh-ed25519 \(fakeKeyB64)
        """
        try sampleKnownHosts.write(to: tmpFile, atomically: true, encoding: .utf8)

        let entries = SSHCacheEntry.parseKnownHostsFile(at: tmpFile.path)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].host, "192.168.1.10")
        XCTAssertEqual(entries[0].port, 22)
        XCTAssertEqual(entries[0].hostPort, "192.168.1.10")
        XCTAssertTrue(entries[0].fingerprint.hasPrefix("SHA256:"))

        XCTAssertEqual(entries[1].host, "10.0.0.8")
        XCTAssertEqual(entries[1].port, 2222)
        XCTAssertEqual(entries[1].hostPort, "10.0.0.8:2222")

        let jsonContractShape = """
        {"path":"\(tmpFile.path.replacingOccurrences(of: "\\", with: "\\\\"))","count":4,"entries":[]}
        """
        let decoded = try JSONDecoder().decode(SSHCacheInfo.self, from: Data(jsonContractShape.utf8))
        XCTAssertEqual(decoded.count, 4)
        XCTAssertEqual(decoded.entries.count, 2)
    }

    @MainActor
    func testSyncFormattersCachedDateParsingAndKeyboardOverlapFallback() {
        XCTAssertEqual(SyncFormatters.shortEpoch(0), "--")
        XCTAssertNotEqual(SyncFormatters.shortEpoch(1_735_689_600), "--")
        XCTAssertEqual(
            SyncFormatters.shortEpoch(1_735_689_600),
            SyncFormatters.shortEpoch(1_735_689_600_000)
        )
        XCTAssertNotNil(SyncFormatters.parseISODate("2026-12-06T08:00:00Z"))
        XCTAssertNotNil(SyncFormatters.parseISODate("2026-12-06T08:00:00.125Z"))
        XCTAssertNil(SyncFormatters.parseISODate(""))
        XCTAssertNil(SyncFormatters.parseISODate("not-a-date"))

        let emptyNote = Notification(name: UIResponder.keyboardWillChangeFrameNotification)
        XCTAssertEqual(AgKeyboard.overlapHeight(for: emptyNote), 0)
    }

    func testRelayUnlockTapCounterSevenTapsAndWindowReset() throws {
        var counter = RelayUnlockTapCounter()
        for i in 1...6 {
            XCTAssertFalse(counter.registerTap(now: Double(i) * 0.4), "Tap \(i) should not unlock yet")
            XCTAssertEqual(counter.count, i)
        }
        // 7th tap within 3.0s interval triggers unlock and resets counter
        XCTAssertTrue(counter.registerTap(now: 2.8))
        XCTAssertEqual(counter.count, 0)
        XCTAssertNil(counter.lastTapAt)

        // Timeout (> 3.0s) resets streak back to 1
        for i in 0..<6 {
            XCTAssertFalse(counter.registerTap(now: 10.0 + Double(i) * 0.5))
        }
        XCTAssertEqual(counter.count, 6)
        // Gap of 3.1s (> 3.0s) resets count to 1 instead of triggering 7th tap
        XCTAssertFalse(counter.registerTap(now: 15.6))
        XCTAssertEqual(counter.count, 1)
        for i in 1...5 {
            XCTAssertFalse(counter.registerTap(now: 15.6 + Double(i) * 0.3))
        }
        XCTAssertTrue(counter.registerTap(now: 17.4))

        // Backward-compatible SyncRelayStatus JSON decoding defaults
        let minimalRelay = try JSONDecoder().decode(SyncRelayStatus.self, from: Data("{}".utf8))
        XCTAssertEqual(minimalRelay.mode, "disabled")
        XCTAssertFalse(minimalRelay.officialUnlocked)
    }

    // MARK: - Slice stores

    @MainActor
    private func makeCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-store-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: rootDir) }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path, tempDir: tempDir.path,
            deviceName: "XCTest-\(tag)", appVersion: "2.8.2",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
        let app = AppCoordinator()
        app.lock.lockState = state
        return app
    }

    @MainActor
    func testLockStorePasswordLockUnlockCycle() async throws {
        let app = try await makeCoordinator(tag: "lock", keyByte: "a1")
        XCTAssertFalse(app.lock.isLocked)

        let setOK = await app.lock.setMasterPassword(current: "", newPassword: "master-pw-1")
        XCTAssertTrue(setOK)
        XCTAssertTrue(app.lock.lockState.hasPassword)

        await app.lock.lockNow()
        XCTAssertTrue(app.lock.isLocked)

        let wrong = await app.lock.unlockWithPassword("wrong-pw")
        XCTAssertFalse(wrong)
        XCTAssertTrue(app.lock.isLocked)

        let right = await app.lock.unlockWithPassword("master-pw-1")
        XCTAssertTrue(right)
        XCTAssertFalse(app.lock.isLocked)

        let removed = await app.lock.setMasterPassword(current: "master-pw-1", newPassword: "")
        XCTAssertTrue(removed)
        XCTAssertFalse(app.lock.lockState.hasPassword)

        app.lock.setAutoLockMinutes(7)
        XCTAssertEqual(app.lock.autoLockMinutes, 0)
        app.lock.setAutoLockMinutes(15)
        XCTAssertEqual(app.lock.autoLockMinutes, 15)
        app.lock.setAutoLockMinutes(60)
        XCTAssertEqual(app.lock.autoLockMinutes, 60)
    }

    @MainActor
    func testWebDAVRedactedConfigKeepExistingAndClear() async throws {
        let app = try await makeCoordinator(tag: "webdav", keyByte: "a9")
        let req = WebDAVSyncSaveRequest(
            enabled: false,
            url: "https://192.168.1.10:5006/1001ssh",
            username: "nas",
            password: "dav-password",
            syncPassword: "sync-password",
            insecureSkipVerify: true
        )
        let savedOK = await app.settings.saveWebdavConfig(req)
        XCTAssertTrue(savedOK)
        XCTAssertTrue(app.settings.webdavView.configured)
        XCTAssertTrue(app.settings.webdavView.hasUrl)
        XCTAssertTrue(app.settings.webdavView.hasUsername)
        XCTAssertTrue(app.settings.webdavView.hasPassword)
        XCTAssertTrue(app.settings.webdavView.hasSyncPassword)

        let keepReq = SettingsStore.buildWebdavSaveRequest(
            view: app.settings.webdavView,
            enabled: true,
            urlInput: "",
            usernameInput: "",
            passwordInput: "",
            syncPasswordInput: "",
            insecureSkipVerify: true
        )
        XCTAssertTrue(keepReq.keepExistingUrl)
        XCTAssertTrue(keepReq.keepExistingUsername)
        XCTAssertTrue(keepReq.keepExistingPassword)
        XCTAssertTrue(keepReq.keepExistingSyncPassword)

        let clearedOK = await app.settings.clearWebdavConfig()
        XCTAssertTrue(clearedOK)
        XCTAssertFalse(app.settings.webdavView.configured)
        XCTAssertFalse(app.settings.webdavView.hasUrl)
    }

    @MainActor
    func testHostsStoreSaveListDelete() async throws {
        let app = try await makeCoordinator(tag: "hosts", keyByte: "a2")
        let req = ServerSaveRequest(
            name: "Edge-1", group: "HK", color: "#38BDF8", host: "198.51.100.7",
            port: 2200, username: "ops", authType: .password, password: "pw-edge"
        )
        let ok = await app.hosts.saveServer(req)
        XCTAssertTrue(ok)
        XCTAssertEqual(app.toast.toast?.text, "已保存主机")
        let saved = try XCTUnwrap(app.hosts.servers.first(where: { $0.name == "Edge-1" }))
        XCTAssertEqual(saved.port, 2200)

        await app.hosts.deleteServer(saved.id)
        XCTAssertFalse(app.hosts.servers.contains(where: { $0.id == saved.id }))
    }

    @MainActor
    func testDiagnosticsStoreRefreshExportClear() async throws {
        let app = try await makeCoordinator(tag: "diag", keyByte: "a3")
        await app.diagnostics.refresh()
        XCTAssertGreaterThanOrEqual(app.diagnostics.summary.totalRecorded, 0)
        let text = await app.diagnostics.exportText()
        XCTAssertNotNil(text)
        await app.diagnostics.clear()
        XCTAssertEqual(app.diagnostics.summary.errorCount, 0)
        XCTAssertTrue(app.diagnostics.summary.entries.isEmpty)
    }

    @MainActor
    func testSyncStoreSevenTapUnlockCounterAndFlowEvents() throws {
        let app = AppCoordinator()
        for _ in 0..<6 { XCTAssertFalse(app.sync.registerRelayUnlockTap()) }
        XCTAssertTrue(app.sync.registerRelayUnlockTap())
        XCTAssertFalse(app.sync.registerRelayUnlockTap())
        app.sync.resetRelayUnlockTaps()

        let flowJSON = #"{"type":"sync:flow","status":{"sessionId":"f-1","state":"waiting_peer"}}"#
        let env = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(flowJSON.utf8))
        app.handleCoreEvent(env)
        XCTAssertEqual(app.sync.activeSyncFlow?.sessionId, "f-1")
    }

    @MainActor
    func testLockCleanupClearsEverySliceStore() {
        let app = AppCoordinator()
        app.terminal.sessions = [
            SessionInfo(sessionId: "s-1", host: "h1", status: "connected"),
            SessionInfo(sessionId: "s-2", host: "h2", status: "connected")
        ]
        app.terminal.activeSessionId = "s-1"
        app.terminal.broadcastEnabled = true
        app.hosts.servers = [ServerView(id: "h-1", name: "n", host: "h", username: "u")]
        app.hosts.latencies["h-1"] = ServerLatencyResult(serverId: "h-1", reachable: true, latencyMs: 18)
        app.keys.sshKeys = [SSHKeyMeta(id: "k-1", name: "k")]
        app.sftp.activeTransfers["t-1"] = TransferProgress(transferId: "t-1", sessionId: "s-1", status: "running")
        app.tunnels.tunnels = [TunnelView(id: "tn-1", serverId: "h-1", status: "running")]
        app.ops.snapshotsBySession["s-1"] = OpsSnapshot(dockerAvailable: true)
        app.batch.results = [BatchExecResult(serverId: "h-1", ok: true, durationMs: 12)]
        app.snapshots.snapshots = [VaultSnapshotInfo(id: "sn-1", serverCount: 1)]
        let before = app.lock.loadEpoch

        app.lock.applyLockedUICleanup()

        XCTAssertTrue(app.lock.isLocked)
        XCTAssertEqual(app.lock.loadEpoch, before &+ 1)
        XCTAssertTrue(app.terminal.sessions.isEmpty)
        XCTAssertNil(app.terminal.activeSessionId)
        XCTAssertFalse(app.terminal.broadcastEnabled)
        XCTAssertTrue(app.hosts.servers.isEmpty)
        XCTAssertTrue(app.hosts.latencies.isEmpty)
        XCTAssertTrue(app.keys.sshKeys.isEmpty)
        XCTAssertTrue(app.sftp.activeTransfers.isEmpty)
        XCTAssertTrue(app.tunnels.tunnels.isEmpty)
        XCTAssertTrue(app.ops.snapshotsBySession.isEmpty)
        XCTAssertTrue(app.batch.results.isEmpty)
        XCTAssertTrue(app.snapshots.snapshots.isEmpty)
    }

    @MainActor
    private func makeCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-sec-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: rootDir) }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-sec-\(tag)",
            appVersion: "2.8.2",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
        let app = AppCoordinator()
        app.lock.lockState = state
        return app
    }

    func testLegacyAndExtendedModelDecodingAndDTOContract() throws {
        // Legacy ServerView & ServerSaveRequest JSON without tmux fields must default safely
        let legacyServerJSON = """
        {"id":"srv-1","name":"Legacy","host":"10.0.0.1","port":22,"username":"root","authType":"password","hasPassword":true}
        """
        let legacyView = try JSONDecoder().decode(ServerView.self, from: Data(legacyServerJSON.utf8))
        XCTAssertFalse(legacyView.tmuxAutoAttach)
        XCTAssertEqual(legacyView.tmuxSessionName, "")

        let legacyReqJSON = """
        {"id":"srv-1","name":"Legacy","host":"10.0.0.1","port":22,"username":"root","authType":"password"}
        """
        let legacyReq = try JSONDecoder().decode(ServerSaveRequest.self, from: Data(legacyReqJSON.utf8))
        XCTAssertFalse(legacyReq.tmuxAutoAttach)
        XCTAssertEqual(legacyReq.tmuxSessionName, "")

        // tmux fields round-trip
        var extendedView = legacyView
        extendedView.tmuxAutoAttach = true
        extendedView.tmuxSessionName = "ops_main"
        let convertedReq = extendedView.toSaveRequest()
        XCTAssertTrue(convertedReq.tmuxAutoAttach)
        XCTAssertEqual(convertedReq.tmuxSessionName, "ops_main")

        // OpsSnapshot, PeerTransfer, BatchExecResult, VaultSnapshotInfo JSON decoding
        let opsJSON = """
        {
          "ports":[{"proto":"tcp","localAddr":"0.0.0.0","port":443,"pid":99,"process":"nginx"}],
          "processes":[{"pid":99,"user":"www-data","cpuPercent":12.5,"memPercent":3.2,"command":"nginx: worker"}],
          "containers":[{"id":"a1b2c3d4e5f6","name":"web","image":"nginx:alpine","state":"running","status":"Up 2h","ports":"80/tcp"}],
          "dockerAvailable":true,
          "collectedAt":"2026-12-07T06:00:00Z"
        }
        """
        let opsSnap = try JSONDecoder().decode(OpsSnapshot.self, from: Data(opsJSON.utf8))
        XCTAssertTrue(opsSnap.dockerAvailable)
        XCTAssertEqual(opsSnap.ports.first?.port, 443)
        XCTAssertEqual(opsSnap.processes.first?.pid, 99)
        XCTAssertEqual(opsSnap.containers.first?.isRunning, true)

        let peerReq = SFTPPeerTransferRequest(srcSessionId: "s1", srcPaths: ["/etc/hosts"], dstServerId: "srv2", dstDir: "/tmp")
        let peerData = try JSONEncoder().encode(peerReq)
        let decodedPeerReq = try JSONDecoder().decode(SFTPPeerTransferRequest.self, from: peerData)
        XCTAssertEqual(decodedPeerReq, peerReq)

        let peerRes = try JSONDecoder().decode(
            SFTPPeerTransferResult.self,
            from: Data(#"{"filesTransferred":3,"bytesTransferred":4096,"dstDir":"/tmp"}"#.utf8)
        )
        XCTAssertEqual(peerRes.filesTransferred, 3)
        XCTAssertEqual(peerRes.bytesTransferred, 4096)
    }

    @MainActor
    func testDeleteServerAutoUnbindsSSHKey() async throws {
        let app = try await makeCoordinator(tag: "keyunbind", keyByte: "b4")

        let genOK = await app.keys.generateKey(name: "auto-unbind", algorithm: "ed25519", passphrase: "", comment: "")
        XCTAssertTrue(genOK)
        let key = try XCTUnwrap(app.keys.sshKeys.first(where: { $0.name == "auto-unbind" }))
        XCTAssertEqual(key.usageCount, 0)

        let savedOK = await app.hosts.saveServer(
            ServerSaveRequest(
                name: "KeyBoundHost",
                host: "127.0.0.1",
                port: 22,
                username: "root",
                authType: .key,
                sshKeyId: key.id
            )
        )
        XCTAssertTrue(savedOK)
        let srv = try XCTUnwrap(app.hosts.servers.first(where: { $0.name == "KeyBoundHost" }))
        XCTAssertEqual(app.keys.sshKeys.first(where: { $0.id == key.id })?.usageCount, 1)

        await app.hosts.deleteServer(srv.id)
        XCTAssertTrue(app.hosts.servers.isEmpty)
        XCTAssertEqual(app.keys.sshKeys.first(where: { $0.id == key.id })?.usageCount, 0)

        let renamedOK = await app.keys.renameKey(id: key.id, name: "auto-unbind-renamed")
        XCTAssertTrue(renamedOK)
        await app.keys.deleteKey(key.id)
        XCTAssertFalse(app.keys.sshKeys.contains(where: { $0.id == key.id }))
    }

    @MainActor
    func testSyncSnapshotAndTunnelModelDecoding() throws {
        let overviewJSON = """
        {
          "localDeviceId":"dev-ios",
          "localDeviceLabel":"iPhone 16 Pro",
          "relay":{"mode":"default","officialUnlocked":true},
          "pairedDevices":[],
          "serverCount":4,
          "keyCount":2,
          "shortcutCount":7,
          "templateCount":5,
          "tunnelCount":3
        }
        """
        let ov = try JSONDecoder().decode(SyncOverview.self, from: Data(overviewJSON.utf8))
        XCTAssertEqual(ov.serverCount, 4)
        XCTAssertEqual(ov.keyCount, 2)
        XCTAssertEqual(ov.shortcutCount, 7)
        XCTAssertEqual(ov.templateCount, 5)
        XCTAssertEqual(ov.tunnelCount, 3)

        let previewJSON = """
        {
          "previewId":"pv-1",
          "schemaVersion":1,
          "sourcePlatform":"windows",
          "sourceDevice":"Workstation",
          "serverCount":3,
          "keyCount":1,
          "shortcutCount":6,
          "templateCount":4,
          "tunnelCount":2
        }
        """
        let pv = try JSONDecoder().decode(SyncReceivePreview.self, from: Data(previewJSON.utf8))
        XCTAssertEqual(pv.tunnelCount, 2)

        let inboxJSON = """
        {
          "itemId":"in-1",
          "msgId":"m-1",
          "senderDeviceId":"d-1",
          "serverCount":2,
          "keyCount":1,
          "shortcutCount":5,
          "templateCount":3,
          "tunnelCount":4
        }
        """
        let item = try JSONDecoder().decode(SyncInboxItem.self, from: Data(inboxJSON.utf8))
        XCTAssertEqual(item.tunnelCount, 4)

        let snapJSON = """
        {
          "id":"snap-1",
          "createdAt":"2026-12-07T08:00:00Z",
          "reason":"手动快照",
          "sizeBytes":1024,
          "serverCount":3,
          "keyCount":2,
          "shortcutCount":8,
          "templateCount":5,
          "tunnelCount":2
        }
        """
        let snap = try JSONDecoder().decode(VaultSnapshotInfo.self, from: Data(snapJSON.utf8))
        XCTAssertEqual(snap.shortcutCount, 8)
        XCTAssertEqual(snap.templateCount, 5)
        XCTAssertEqual(snap.tunnelCount, 2)

        // Random-port tunnel endpoint summary (listenPort == 0)
        let randomTunnel = TunnelView(
            id: "t-rand",
            serverId: "s-1",
            mode: "local",
            bindHost: "127.0.0.1",
            listenPort: 0,
            targetHost: "127.0.0.1",
            targetPort: 5432
        )
        XCTAssertEqual(randomTunnel.endpointSummary, "127.0.0.1:随机 → 127.0.0.1:5432")
    }
}
