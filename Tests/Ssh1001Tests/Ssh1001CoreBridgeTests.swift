import Foundation
import SwiftUI
import XCTest
@testable import Ssh1001

final class Ssh1001CoreBridgeTests: XCTestCase {

    func testDeployKeyPayloadEncodingAndDeploySSHKeyNewPortContract() async throws {
        let payload = DeployKeyPayload(keyId: "key-01", serverIds: ["srv-a", "srv-b"], newPort: 22222)
        let encoded = try JSONEncoder().encode(payload)
        let jsonObj = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(jsonObj["keyId"] as? String, "key-01")
        XCTAssertEqual(jsonObj["serverIds"] as? [String], ["srv-a", "srv-b"])
        XCTAssertEqual(jsonObj["newPort"] as? Int, 22222)
        XCTAssertEqual(jsonObj["clearOldKeys"] as? Bool, false)
        XCTAssertNil(jsonObj["bindAsAuth"])

        let clearPayload = DeployKeyPayload(keyId: "key-01", serverIds: ["srv-a"], newPort: 0, clearOldKeys: true)
        let clearEncoded = try JSONEncoder().encode(clearPayload)
        let clearObj = try XCTUnwrap(JSONSerialization.jsonObject(with: clearEncoded) as? [String: Any])
        XCTAssertEqual(clearObj["clearOldKeys"] as? Bool, true)

        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-deploytest-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: rootDir) }

        let deviceKeyHex = String(repeating: "b6", count: 32)
        _ = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-iPad",
            appVersion: "2.8.2",
            deviceKeyHex: deviceKeyHex
        )

        if Ssh1001CoreBridge.isNativeCoreLinked {
            struct GenKeyReq: Codable, Sendable {
                let name: String
                let algorithm: String
                let passphrase: String
                let comment: String
            }
            let key: SSHKeyMeta = try await Ssh1001CoreBridge.shared.call(
                "generateSSHKey",
                GenKeyReq(name: "Deploy-Test-Key", algorithm: "ed25519", passphrase: "", comment: "xctest")
            )
            do {
                // Valid newPort (0 and 22222) against missing server returns structured KeyDeployResult(ok: false)
                let resDefaultPort: [KeyDeployResult] = try await Ssh1001CoreBridge.shared.call(
                    "deploySSHKey",
                    DeployKeyPayload(keyId: key.id, serverIds: ["missing-srv"], newPort: 0)
                )
                XCTAssertEqual(resDefaultPort.count, 1)
                XCTAssertEqual(resDefaultPort.first?.serverId, "missing-srv")
                XCTAssertEqual(resDefaultPort.first?.ok, false)

                let resCustomPort: [KeyDeployResult] = try await Ssh1001CoreBridge.shared.call(
                    "deploySSHKey",
                    DeployKeyPayload(keyId: key.id, serverIds: ["missing-srv"], newPort: 22222)
                )
                XCTAssertEqual(resCustomPort.count, 1)
                XCTAssertEqual(resCustomPort.first?.serverId, "missing-srv")
                XCTAssertEqual(resCustomPort.first?.ok, false)

                let resClearOld: [KeyDeployResult] = try await Ssh1001CoreBridge.shared.call(
                    "deploySSHKey",
                    DeployKeyPayload(keyId: key.id, serverIds: ["missing-srv"], newPort: 0, clearOldKeys: true)
                )
                XCTAssertEqual(resClearOld.count, 1)
                XCTAssertEqual(resClearOld.first?.ok, false)

                // Empty serverIds must be rejected by Go RPC validation
                do {
                    let _: [KeyDeployResult] = try await Ssh1001CoreBridge.shared.call(
                        "deploySSHKey",
                        DeployKeyPayload(keyId: key.id, serverIds: [], newPort: 0)
                    )
                    XCTFail("Expected empty serverIds to throw an error")
                } catch {
                    XCTAssertFalse(error.localizedDescription.isEmpty)
                }

                // Out-of-range newPort must be rejected by Go RPC validation
                do {
                    let _: [KeyDeployResult] = try await Ssh1001CoreBridge.shared.call(
                        "deploySSHKey",
                        DeployKeyPayload(keyId: key.id, serverIds: ["missing-srv"], newPort: 70000)
                    )
                    XCTFail("Expected invalid SSH port 70000 to throw an error")
                } catch {
                    XCTAssertFalse(error.localizedDescription.isEmpty)
                }

                let _: Bool = try await Ssh1001CoreBridge.shared.call("deleteSSHKey", ["id": key.id])
            } catch {
                let _: Bool? = try? await Ssh1001CoreBridge.shared.call("deleteSSHKey", ["id": key.id])
                throw error
            }
        }
    }

    func testCoreEventEnvelopeSessionCwdDecoding() throws {
        let rawJSON = """
        [{"type":"session:cwd","sessionId":"sess-42","path":"/var/www/html"}]
        """
        let envelopes = try JSONDecoder().decode([CoreEventEnvelope].self, from: Data(rawJSON.utf8))
        XCTAssertEqual(envelopes.count, 1)
        XCTAssertEqual(envelopes[0].type, "session:cwd")
        XCTAssertEqual(envelopes[0].sessionId, "sess-42")
        XCTAssertEqual(envelopes[0].path, "/var/www/html")
    }

    func testControllerRegistryEarlyChunkBufferingAndCap() {
        let registry = ControllerRegistry()
        registry.feedOrBuffer(sessionId: "early-1", data: Data("● 正在连接...\r\n".utf8))
        registry.feedOrBuffer(sessionId: "early-1", data: Data("✓ SSH 已连接\r\n".utf8))

        let ctrl = TerminalSessionController(
            sessionId: "early-1",
            initialCols: 60,
            initialRows: 10,
            keywordHighlightEnabled: { false }
        )
        registry.set(ctrl, for: "early-1")
        let rendered = ctrl.extractPlainText()
        XCTAssertTrue(rendered.contains("正在连接"))
        XCTAssertTrue(rendered.contains("SSH 已连接"))

        // Exceed 64 KiB cap and ensure latest tail is preserved
        let oversized = Data(repeating: UInt8(ascii: "A"), count: 70 * 1024)
        registry.feedOrBuffer(sessionId: "early-cap", data: oversized)
        registry.feedOrBuffer(sessionId: "early-cap", data: Data("\r\nTAIL-OK".utf8))
        let ctrlCap = TerminalSessionController(
            sessionId: "early-cap",
            initialCols: 60,
            initialRows: 10,
            keywordHighlightEnabled: { false }
        )
        registry.set(ctrlCap, for: "early-cap")
        XCTAssertTrue(ctrlCap.extractPlainText().contains("TAIL-OK"))
    }

    @MainActor
    func testSessionStatusReplacesSlashPlaceholderWithHomeDirAndPreservesCwd() throws {
        let app = AppCoordinator()
        app.terminal.sessionCwds["s-home"] = "/"
        app.terminal.sessions = [SessionInfo(sessionId: "s-home", host: "10.0.0.8", status: "connecting", homeDir: "/")]

        let statusJSON1 = """
        {"type":"session:status","session":{"sessionId":"s-home","host":"10.0.0.8","status":"connected","sftpReady":true,"homeDir":"/home/ubuntu","currentDir":"/home/ubuntu"}}
        """
        let statusEnv1 = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(statusJSON1.utf8))
        app.handleCoreEvent(statusEnv1)
        XCTAssertEqual(app.terminal.currentRemoteDir(for: "s-home"), "/home/ubuntu")
        XCTAssertEqual(app.terminal.sessions.first?.currentDir, "/home/ubuntu")

        let cwdJSON = """
        {"type":"session:cwd","sessionId":"s-home","path":"/etc/nginx"}
        """
        let cwdEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(cwdJSON.utf8))
        app.handleCoreEvent(cwdEnv)
        XCTAssertEqual(app.terminal.currentRemoteDir(for: "s-home"), "/etc/nginx")
        XCTAssertEqual(app.terminal.sessions.first?.currentDir, "/etc/nginx")

        // Subsequent session:status must preserve explicit CWD (/etc/nginx)
        let statusEnv2 = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(statusJSON1.utf8))
        app.handleCoreEvent(statusEnv2)
        XCTAssertEqual(app.terminal.currentRemoteDir(for: "s-home"), "/etc/nginx")
        XCTAssertEqual(app.terminal.sessions.first?.currentDir, "/etc/nginx")
    }

    @MainActor
    func testSyncPreviewFailurePreservesPendingStateAndInboxSeqUpdates() async throws {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-syncprev-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: rootDir) }

        _ = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-Sync",
            appVersion: "2.8.2",
            deviceKeyHex: String(repeating: "d8", count: 32)
        )

        let app = AppCoordinator()
        let preview = SyncReceivePreview(previewId: "missing-preview-id", serverCount: 1)
        app.sync.pendingSyncPreview = preview
        let previewOK = await app.sync.applyPreview(previewId: preview.previewId, mode: "merge")
        XCTAssertFalse(previewOK)
        XCTAssertEqual(app.sync.pendingSyncPreview?.previewId, "missing-preview-id")

        // Offline fast-fail via empty itemId & locked vault (never dials external default relay in CI)
        let emptyItem = SyncInboxItem(itemId: "   ", msgId: "m-empty")
        app.sync.pendingInboxItemForPreview = emptyItem
        let emptyInboxOK = await app.sync.applyInboxItem(itemId: emptyItem.itemId, mode: "merge")
        XCTAssertFalse(emptyInboxOK)
        XCTAssertEqual(app.sync.pendingInboxItemForPreview?.itemId, "   ")

        let _: Bool? = try? await Ssh1001CoreBridge.shared.callEmpty("lockVault")
        let inboxItem = SyncInboxItem(itemId: "missing-inbox-id", msgId: "m-1")
        app.sync.pendingInboxItemForPreview = inboxItem
        let inboxOK = await app.sync.applyInboxItem(itemId: inboxItem.itemId, mode: "merge")
        XCTAssertFalse(inboxOK)
        XCTAssertEqual(app.sync.pendingInboxItemForPreview?.itemId, "missing-inbox-id")
        let _: Bool? = try? await Ssh1001CoreBridge.shared.call("unlockVault", ["password": ""])

        let seqBefore = app.sync.syncInboxSeq
        let inboxJSON = """
        {"type":"sync:inbox","items":[{"itemId":"item-9","msgId":"msg-9"}]}
        """
        let inboxEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(inboxJSON.utf8))
        app.handleCoreEvent(inboxEnv)
        XCTAssertEqual(app.sync.syncInboxSeq, seqBefore &+ 1)
        XCTAssertEqual(app.sync.syncInbox.map(\.itemId), ["item-9"])
    }

    @MainActor
    func testRenameSSHKeySequentialNamingAndFilenameExtensionStripping() async throws {
        XCTAssertEqual(suggestedKeyNameFromFilename("aws-prod.pem"), "aws-prod")
        XCTAssertEqual(suggestedKeyNameFromFilename("my_vps.KEY"), "my_vps")
        XCTAssertEqual(suggestedKeyNameFromFilename("id_ed25519_vps2"), "id_ed25519_vps2")
        XCTAssertEqual(suggestedKeyNameFromFilename(".pem"), ".pem")

        let renamePayload = RenameKeyPayload(id: "k-1", name: "香港节点")
        let renameData = try JSONEncoder().encode(renamePayload)
        let renameObj = try XCTUnwrap(JSONSerialization.jsonObject(with: renameData) as? [String: Any])
        XCTAssertEqual(renameObj["id"] as? String, "k-1")
        XCTAssertEqual(renameObj["name"] as? String, "香港节点")

        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-keyrename-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: rootDir) }

        _ = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-iPhone",
            appVersion: "2.8.2",
            deviceKeyHex: String(repeating: "c7", count: 32)
        )

        let app = AppCoordinator()
        let gen1 = await app.keys.generateKey(name: "", algorithm: "ed25519", passphrase: "", comment: "")
        let gen2 = await app.keys.generateKey(name: "   ", algorithm: "ed25519", passphrase: "", comment: "")
        XCTAssertTrue(gen1)
        XCTAssertTrue(gen2)
        XCTAssertEqual(app.keys.sshKeys.map(\.name), ["ed25519", "ed25519-2"])

        let targetId = try XCTUnwrap(app.keys.sshKeys.last?.id)
        let emptyOK = await app.keys.renameKey(id: targetId, name: " \r\n ")
        XCTAssertFalse(emptyOK)

        let renameOK = await app.keys.renameKey(id: targetId, name: "主力服务器")
        XCTAssertTrue(renameOK)
        XCTAssertEqual(app.toast.toast?.text, "已重命名")
        XCTAssertEqual(app.keys.sshKeys.first(where: { $0.id == targetId })?.name, "主力服务器")

        for k in app.keys.sshKeys {
            await app.keys.deleteKey(k.id)
        }
    }

    @MainActor
    func testLockedVaultDropsStaleEventsAndControllerRebindThreadSafety() throws {
        let app = AppCoordinator()
        XCTAssertEqual(app.settings.appVersion, "2.8.2")
        let epochBefore = app.lock.loadEpoch
        app.sftp.activeTransfers["t-1"] = TransferProgress(transferId: "t-1", sessionId: "s-1", status: "running")

        let lockEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data("{\"type\":\"vault:locked\"}".utf8))
        app.handleCoreEvent(lockEnv)
        XCTAssertTrue(app.lock.lockState.locked)
        XCTAssertEqual(app.lock.loadEpoch, epochBefore &+ 1)
        XCTAssertTrue(app.sftp.activeTransfers.isEmpty)

        // While locked, sync:inbox and sftp:progress events must be ignored
        let staleInbox = try JSONDecoder().decode(
            CoreEventEnvelope.self,
            from: Data("{\"type\":\"sync:inbox\",\"items\":[{\"itemId\":\"stale-1\",\"msgId\":\"m-1\"}]}".utf8)
        )
        app.handleCoreEvent(staleInbox)
        XCTAssertTrue(app.sync.syncInbox.isEmpty)

        let staleProg = try JSONDecoder().decode(
            CoreEventEnvelope.self,
            from: Data("{\"type\":\"sftp:progress\",\"progress\":{\"transferId\":\"t-2\",\"sessionId\":\"s-1\",\"status\":\"running\"}}".utf8)
        )
        app.handleCoreEvent(staleProg)
        XCTAssertTrue(app.sftp.activeTransfers.isEmpty)

        // Rebind session handlers safely and verify OSC 7 + DSR/DA replies + re-entrant callbacks never deadlock ioLock
        var reboundSent: [String] = []
        var reboundCwd: [String] = []
        var observedSessionIds: [String] = []
        let ctrl = TerminalSessionController(sessionId: "old-s", initialCols: 40, initialRows: 10, keywordHighlightEnabled: { true })
        ctrl.rebindSession(
            newSessionId: "new-s",
            onSendData: { [weak ctrl] data in
                if let sid = ctrl?.sessionId { observedSessionIds.append(sid) }
                reboundSent.append(String(decoding: data, as: UTF8.self))
            },
            onCwdDetected: { [weak ctrl] path in
                if let sid = ctrl?.sessionId { observedSessionIds.append(sid) }
                reboundCwd.append(path)
            }
        )
        XCTAssertEqual(ctrl.sessionId, "new-s")
        ctrl.sendText("ls")
        ctrl.onRemoteOutput("\u{1B}]7;file://host/srv/app\u{07}\u{1B}[3;5H\u{1B}[6n")
        ctrl.feedRemoteData(Data("\u{1B}]7;file://host/var/log\u{07}\u{1B}[5n\u{1B}[c".utf8))
        ctrl.resetForReconnect(notice: "\u{1B}]7;file://host/home/ops\u{07}")
        XCTAssertEqual(reboundSent, ["ls", "\u{1B}[3;5R", "\u{1B}[0n", "\u{1B}[?62;c"])
        XCTAssertEqual(reboundCwd, ["/srv/app", "/var/log", "/home/ops"])
        XCTAssertTrue(observedSessionIds.allSatisfy { $0 == "new-s" })
    }

    func testCoreRPCEnvelopeDecodesOptionalErrorCode() throws {
        let withCode = #"{"ok":false,"error":"locked","errorCode":"vault_locked"}"#
        let env = try JSONDecoder().decode(CoreRPCEnvelope<Bool>.self, from: Data(withCode.utf8))
        XCTAssertFalse(env.ok)
        XCTAssertEqual(env.errorCode, "vault_locked")

        let plain = #"{"ok":true,"data":true}"#
        let okEnv = try JSONDecoder().decode(CoreRPCEnvelope<Bool>.self, from: Data(plain.utf8))
        XCTAssertNil(okEnv.errorCode)
        XCTAssertEqual(okEnv.data, true)
    }

    func testDiagnosticSummaryDecodingAndRPCRoundTrip() async throws {
        let raw = #"{"totalRecorded":3,"errorCount":1,"entries":[{"seq":2,"timestamp":"t","level":"error","domain":"ssh","stage":"dial","code":"timeout","durationMs":12,"source":"core","detail":"x"}]}"#
        let summary = try JSONDecoder().decode(DiagnosticSummary.self, from: Data(raw.utf8))
        XCTAssertEqual(summary.totalRecorded, 3)
        XCTAssertEqual(summary.errorCount, 1)
        XCTAssertEqual(summary.entries.first?.code, "timeout")
        XCTAssertEqual(summary.entries.first?.isError, true)

        try await initCore(tag: "diag", keyByte: "e9")
        let live: DiagnosticSummary = try await Ssh1001CoreBridge.shared.call("getDiagnostics", ["limit": 20])
        XCTAssertGreaterThanOrEqual(live.totalRecorded, 0)
        let text: String = try await Ssh1001CoreBridge.shared.call("exportDiagnostics", ["limit": 20])
        XCTAssertNotNil(text)
        let cleared: Bool = try await Ssh1001CoreBridge.shared.callEmpty("clearDiagnostics")
        XCTAssertTrue(cleared)
        let after: DiagnosticSummary = try await Ssh1001CoreBridge.shared.call("getDiagnostics", ["limit": 20])
        XCTAssertEqual(after.errorCount, 0)
    }

    func testSchemasRPCReturnsList() async throws {
        try await initCore(tag: "schemas", keyByte: "f1")
        struct AnyJSON: Decodable, Sendable {}
        let schemas: [AnyJSON] = try await Ssh1001CoreBridge.shared.callEmpty("getSchemas")
        if Ssh1001CoreBridge.isNativeCoreLinked { XCTAssertFalse(schemas.isEmpty) }
    }

    private func initCore(tag: String, keyByte: String) async throws {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: rootDir) }
        _ = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path, tempDir: tempDir.path,
            deviceName: "XCTest-\(tag)", appVersion: "2.8.2",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
    }

    @MainActor
    private func makeCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-bridge-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: rootDir) }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-bridge-\(tag)",
            appVersion: "2.8.2",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
        let app = AppCoordinator()
        app.lock.lockState = state
        return app
    }

    @MainActor
    func testTerminalStatusClobberRaceGuardPreservesConnectedAndOsc7Cwd() {
        let rpcInfo = SessionInfo(
            sessionId: "sess-race-1",
            serverId: "srv-1",
            serverName: "Edge",
            host: "10.0.0.5",
            port: 2222,
            username: "ubuntu",
            status: "connecting",
            sftpReady: false,
            homeDir: "/home/ubuntu",
            currentDir: "/home/ubuntu"
        )
        let liveFromEvent = SessionInfo(
            sessionId: "sess-race-1",
            serverId: "srv-1",
            serverName: "Edge",
            host: "10.0.0.5",
            port: 2222,
            username: "ubuntu",
            status: "connected",
            sftpReady: true,
            homeDir: "/home/ubuntu",
            currentDir: "/var/www/app",
            error: ""
        )

        let (merged, resolvedCwd) = TerminalStore.mergeReturnedSessionInfo(
            rpcInfo: rpcInfo,
            existingLive: liveFromEvent,
            preferredInitialDir: "/home/ubuntu",
            recordedCwd: "/var/www/app"
        )
        XCTAssertEqual(merged.status, "connected")
        XCTAssertTrue(merged.sftpReady)
        XCTAssertEqual(merged.currentDir, "/var/www/app")
        XCTAssertEqual(resolvedCwd, "/var/www/app")

        // When no early session:status arrived yet, rpcInfo defaults cleanly
        let (fresh, freshCwd) = TerminalStore.mergeReturnedSessionInfo(
            rpcInfo: rpcInfo,
            existingLive: nil,
            preferredInitialDir: "/srv/deploy",
            recordedCwd: nil
        )
        XCTAssertEqual(fresh.status, "connecting")
        XCTAssertFalse(fresh.sftpReady)
        XCTAssertEqual(fresh.currentDir, "/srv/deploy")
        XCTAssertEqual(freshCwd, "/srv/deploy")
    }

    @MainActor
    func testSettingsResetOpsSessionPruningPeerSftpDestinationAndEventRouting() async throws {
        let app = try await makeCoordinator(tag: "parity", keyByte: "c4")

        // SettingsStore.reset() restores default AppSettings
        var modified = app.settings.settings
        modified.terminalFontSize = 20
        modified.autoOpenSftp = true
        app.settings.settings = modified
        app.settings.updateResult = UpdateCheckResult(currentVersion: "2.8.2", latestVersion: "2.8.3", hasUpdate: true)
        app.settings.reset()
        XCTAssertEqual(app.settings.settings, AppSettings())
        XCTAssertNil(app.settings.updateResult)

        // OpsStore prunes closed sessions when TerminalStore.sessions changes
        app.terminal.sessions = [
            SessionInfo(sessionId: "s-keep", serverId: "srv-a", host: "10.0.0.1", status: "connected"),
            SessionInfo(sessionId: "s-drop", serverId: "srv-b", host: "10.0.0.2", status: "connected")
        ]
        app.ops.snapshotsBySession["s-keep"] = OpsSnapshot(dockerAvailable: true)
        app.ops.snapshotsBySession["s-drop"] = OpsSnapshot(dockerAvailable: false)
        app.terminal.sessions.removeAll { $0.sessionId == "s-drop" }
        XCTAssertNotNil(app.ops.snapshotsBySession["s-keep"])
        XCTAssertNil(app.ops.snapshotsBySession["s-drop"])

        // Peer SFTP default destination dir prefers connected session CWD, then defaultRemotePath, then /tmp
        let srvB = ServerView(id: "srv-b", name: "B", host: "10.0.0.2", defaultRemotePath: "/data/uploads")
        XCTAssertEqual(
            SftpPeerTransferSheet.defaultDestinationDir(
                for: srvB,
                srcSessionId: "s-keep",
                sessions: app.terminal.sessions,
                sessionCwds: app.terminal.sessionCwds
            ),
            "/data/uploads"
        )
        app.terminal.sessions.append(
            SessionInfo(sessionId: "s-b-live", serverId: "srv-b", host: "10.0.0.2", status: "connected", currentDir: "/var/opt")
        )
        app.terminal.sessionCwds["s-b-live"] = "/srv/live"
        XCTAssertEqual(
            SftpPeerTransferSheet.defaultDestinationDir(
                for: srvB,
                srcSessionId: "s-keep",
                sessions: app.terminal.sessions,
                sessionCwds: app.terminal.sessionCwds
            ),
            "/srv/live"
        )

        // CoreEventEnvelope "session:cwd" with "cwd" field & "sftp:peer-done" routing
        let cwdVerBefore = app.terminal.liveFollowedCwdVersion
        let cwdEvt = try JSONDecoder().decode(
            CoreEventEnvelope.self,
            from: Data(#"{"type":"session:cwd","sessionId":"s-keep","cwd":"/etc/systemd"}"#.utf8)
        )
        app.handleCoreEvent(cwdEvt)
        XCTAssertEqual(app.terminal.currentRemoteDir(for: "s-keep"), "/etc/systemd")
        XCTAssertEqual(app.terminal.liveFollowedCwdVersion, cwdVerBefore &+ 1)

        let peerVerBefore = app.sftp.peerDoneVersion
        let peerEvt = try JSONDecoder().decode(
            CoreEventEnvelope.self,
            from: Data(#"{"type":"sftp:peer-done","sessionId":"s-b-live","path":"/srv/live"}"#.utf8)
        )
        app.handleCoreEvent(peerEvt)
        XCTAssertEqual(app.sftp.peerDoneVersion, peerVerBefore &+ 1)
        XCTAssertEqual(app.sftp.lastPeerDoneSessionId, "s-b-live")
        XCTAssertEqual(app.sftp.lastPeerDoneDir, "/srv/live")

        // Background network handoff queues until scene returns to .active
        app.handleScenePhase(.background)
        await app.handleNetworkHandoff()
        XCTAssertTrue(app.pendingNetworkHandoff)
        app.handleScenePhase(.active)
        XCTAssertFalse(app.pendingNetworkHandoff)

        // Random port (listenPort == 0) tunnel save & latency invalidation on host/port edit
        let srvSaved = await app.hosts.saveServer(
            ServerSaveRequest(name: "Node1", host: "127.0.0.1", port: 22, username: "root", authType: .password, password: "pw")
        )
        XCTAssertTrue(srvSaved)
        let savedHost = try XCTUnwrap(app.hosts.servers.first)
        app.hosts.latencies[savedHost.id] = ServerLatencyResult(serverId: savedHost.id, reachable: true, latencyMs: 15)

        let randRule = TunnelRule(
            serverId: savedHost.id,
            name: "RandLocal",
            mode: "local",
            bindHost: "127.0.0.1",
            listenPort: 0,
            targetHost: "127.0.0.1",
            targetPort: 8080
        )
        let tunnelOK = await app.tunnels.saveTunnel(randRule)
        XCTAssertTrue(tunnelOK)
        XCTAssertEqual(app.tunnels.tunnels.first?.listenPort, 0)

        await app.sync.refreshOverview()
        XCTAssertEqual(app.sync.syncOverview.serverCount, 1)
        XCTAssertEqual(app.sync.syncOverview.tunnelCount, 1)

        var editReq = savedHost.toSaveRequest()
        editReq.port = 2222
        let editOK = await app.hosts.saveServer(editReq)
        XCTAssertTrue(editOK)
        XCTAssertNil(app.hosts.latencies[savedHost.id])

        // Deleting server refreshes tunnels and snapshots automatically
        await app.hosts.deleteServer(savedHost.id)
        XCTAssertTrue(app.tunnels.tunnels.isEmpty)
        XCTAssertFalse(app.snapshots.snapshots.isEmpty)
    }

    @MainActor
    func testDisconnectIgnoresLateSessionStatusAndPreventsZombieTab() async throws {
        let app = try await makeCoordinator(tag: "disconnect", keyByte: "f8")
        app.terminal.sessions = [
            SessionInfo(sessionId: "sess-close-1", serverId: "srv-1", serverName: "jp-nnb", host: "114.28.144.68", status: "connected"),
            SessionInfo(sessionId: "sess-keep-2", serverId: "srv-2", serverName: "local", host: "192.168.5.38", status: "connected")
        ]
        app.terminal.activeSessionId = "sess-close-1"

        await app.terminal.disconnect(sessionId: "sess-close-1")
        XCTAssertEqual(app.terminal.sessions.map(\.sessionId), ["sess-keep-2"])
        XCTAssertEqual(app.terminal.activeSessionId, "sess-keep-2")

        // Late Go Core "session:status" after disconnect must not resurrect the closed tab
        app.terminal.handleSessionStatus(
            SessionInfo(
                sessionId: "sess-close-1",
                serverId: "srv-1",
                serverName: "jp-nnb",
                host: "114.28.144.68",
                status: "disconnected",
                error: "已主动断开连接"
            )
        )
        XCTAssertEqual(app.terminal.sessions.map(\.sessionId), ["sess-keep-2"])

        // Stray disconnected status for unknown session must not append a zombie tab
        app.terminal.handleSessionStatus(
            SessionInfo(
                sessionId: "sess-stray",
                serverId: "srv-9",
                serverName: "stray",
                host: "1.2.3.4",
                status: "disconnected",
                error: "已主动断开连接"
            )
        )
        XCTAssertEqual(app.terminal.sessions.map(\.sessionId), ["sess-keep-2"])

        // Unexpected disconnect on an open session still updates it in-place for reconnect
        app.terminal.handleSessionStatus(
            SessionInfo(
                sessionId: "sess-keep-2",
                serverId: "srv-2",
                serverName: "local",
                host: "192.168.5.38",
                status: "disconnected",
                error: "连接中断"
            )
        )
        XCTAssertEqual(app.terminal.sessions.count, 1)
        XCTAssertEqual(app.terminal.sessions.first?.status, "disconnected")
        XCTAssertEqual(app.terminal.sessions.first?.error, "连接中断")
    }
}
