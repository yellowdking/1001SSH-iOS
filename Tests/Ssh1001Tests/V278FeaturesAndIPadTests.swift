import Foundation
import UIKit
import XCTest
@testable import Ssh1001

final class V278FeaturesAndIPadTests: XCTestCase {

    @MainActor
    private func makeCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-v278-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: rootDir) }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-v278-\(tag)",
            appVersion: "2.7.12",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
        let app = AppCoordinator()
        app.lock.lockState = state
        return app
    }

    func testDockerFormatHelpersAndVersionDiffStates() {
        XCTAssertEqual(DockerFormat.formatDockerDate("2026-12-08T10:20:30Z"), "2026-12-08")
        XCTAssertEqual(DockerFormat.formatDockerDate("2026-12-09T01:02:03.456Z"), "2026-12-09")
        XCTAssertEqual(DockerFormat.formatDockerDate("0001-01-01T00:00:00Z"), "")
        XCTAssertEqual(DockerFormat.formatDockerDate(nil), "")

        XCTAssertTrue(DockerFormat.isRawDockerImageId("sha256:6b906b29aee05da90feb85cd2bb1e4473df2d6b4498fd8a234567890abcdef12"))
        XCTAssertTrue(DockerFormat.isRawDockerImageId("6b906b29aee05da90feb85cd2bb1e4473df2d6b4498fd8a23"))
        XCTAssertFalse(DockerFormat.isRawDockerImageId("ghcr.io/metatube-community/metatube-server:latest"))

        XCTAssertEqual(
            DockerFormat.pickPreferredDockerImage(
                itemImage: "sha256:6b906b29aee05da90feb85cd2bb1e4473df2d6b4498fd8a23",
                updateImage: "jc21/nginx-proxy-manager:latest"
            ),
            "jc21/nginx-proxy-manager:latest"
        )
        XCTAssertEqual(
            DockerFormat.pickPreferredDockerImage(
                itemImage: "nginx:alpine",
                updateImage: "sha256:abcdef1234567890abcdef1234567890"
            ),
            "nginx:alpine"
        )

        XCTAssertEqual(
            DockerFormat.formatDockerImageName("sha256:6b906b29aee05da90feb85cd2bb1e4473df2d6b"),
            "sha256:6b906b29aee0"
        )
        XCTAssertEqual(
            DockerFormat.formatDockerImageName("postgres:15-alpine@sha256:abcdef0123456789abcdef0123456789"),
            "postgres:15-alpine"
        )
        XCTAssertEqual(
            DockerFormat.formatDockerImageName("ghcr.io/org/app@sha256:abcdef0123456789abcdef0123456789"),
            "ghcr.io/org/app@sha256:abcdef012345"
        )

        let updDiff = DockerFormat.formatDockerVersionDiff(
            localCreated: "2026-03-23T00:00:00Z",
            remoteCreated: "2026-11-29T00:00:00Z",
            hasUpdate: true,
            checked: true
        )
        XCTAssertEqual(updDiff.label, "可更新")
        XCTAssertEqual(updDiff.detail, "当前 2026-03-23 → 最新 2026-11-29")
        XCTAssertEqual(updDiff.tone, .amber)

        let staleDiff = DockerFormat.formatDockerVersionDiff(
            imageStale: true,
            localCreated: "2026-11-01T00:00:00Z",
            remoteCreated: "2026-12-01T00:00:00Z",
            checked: true
        )
        XCTAssertEqual(staleDiff.label, "待重建")
        XCTAssertEqual(staleDiff.detail, "当前 2026-11-01 → 本地 2026-12-01")
        XCTAssertEqual(staleDiff.tone, .cyan)

        let errDiff = DockerFormat.formatDockerVersionDiff(
            localCreated: "2026-11-01T00:00:00Z",
            checkError: "timeout",
            checked: true
        )
        XCTAssertEqual(errDiff.label, "未检查")
        XCTAssertEqual(errDiff.tone, .neutral)

        let okDiff = DockerFormat.formatDockerVersionDiff(
            localCreated: "2026-11-29T00:00:00Z",
            remoteCreated: "2026-12-08T00:00:00Z",
            checked: true
        )
        XCTAssertEqual(okDiff.label, "最新")
        XCTAssertEqual(okDiff.detail, "最新 2026-12-08")
        XCTAssertEqual(okDiff.tone, .emerald)
    }

    @MainActor
    func testDockerUpdateEventRoutingTerminalPopupAndPostUpdateWarnings() async throws {
        let app = try await makeCoordinator(tag: "docker", keyByte: "f7")
        app.terminal.sessions = [
            SessionInfo(sessionId: "sess-dk-1", serverId: "srv-dk", serverName: "Seoul", host: "43.155.231.14", status: "connected")
        ]
        app.terminal.activeSessionId = "sess-dk-1"

        // 1. "docker:update-summary" event routes to both TerminalStore and OpsStore
        let summaryJSON = """
        {
          "type": "docker:update-summary",
          "sessionId": "sess-dk-1",
          "dockerUpdate": {
            "sessionId": "sess-dk-1",
            "serverId": "srv-dk",
            "dockerAvailable": true,
            "totalChecked": 2,
            "updatableCount": 1,
            "checkedAt": "2026-12-13T10:00:00Z",
            "items": [
              {
                "containerId": "cid-1",
                "containerName": "metatube",
                "image": "ghcr.io/metatube-community/metatube-server:latest",
                "composeDir": "/opt/metatube",
                "composeService": "metatube",
                "localCreated": "2026-03-23T00:00:00Z",
                "remoteCreated": "2026-11-29T00:00:00Z",
                "hasUpdate": true
              },
              {
                "containerId": "cid-2",
                "containerName": "metatube-postgres",
                "image": "postgres:15-alpine",
                "composeDir": "/opt/metatube",
                "composeService": "postgres",
                "localCreated": "2026-12-08T00:00:00Z",
                "remoteCreated": "2026-12-08T00:00:00Z",
                "hasUpdate": false
              }
            ]
          }
        }
        """
        let summaryEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(summaryJSON.utf8))
        app.handleCoreEvent(summaryEnv)

        XCTAssertEqual(app.terminal.dockerUpdatesBySession["sess-dk-1"]?.updatableCount, 1)
        XCTAssertEqual(app.ops.dockerUpdatesBySession["sess-dk-1"]?.totalChecked, 2)

        app.terminal.dismissDockerUpdate(sessionId: "sess-dk-1")
        XCTAssertNil(app.terminal.dockerUpdatesBySession["sess-dk-1"])

        // Unavailable docker summary is ignored by TerminalStore popup
        app.terminal.handleDockerUpdateSummary(
            DockerUpdateSummary(sessionId: "sess-dk-1", dockerAvailable: false, totalChecked: 0, updatableCount: 0)
        )
        XCTAssertNil(app.terminal.dockerUpdatesBySession["sess-dk-1"])

        // 2. Late post-update warning event populates OpsStore banner and amber warning toast
        let warningText = "metatube-postgres 出现排序规则版本不匹配告警"
        let warnProg = ComposeUpdateProgressEvent(
            sessionId: "sess-dk-1",
            dir: "/opt/metatube",
            mode: "proxy",
            stage: "done",
            percent: 100,
            message: "更新完成",
            done: true,
            error: "",
            warning: warningText
        )
        app.ops.handleComposeUpdateProgress(warnProg)
        XCTAssertEqual(app.ops.dockerPostUpdateWarningBySession["sess-dk-1"], warningText)

        app.ops.dismissDockerWarning(sessionId: "sess-dk-1")
        XCTAssertNil(app.ops.dockerPostUpdateWarningBySession["sess-dk-1"])

        // 3. Direct & proxy pull RPC contracts fail cleanly on missing session without leaving stuck busy flags
        let directOK = await app.ops.directPullImage(sessionId: "sess-dk-1", image: "nginx:alpine")
        XCTAssertFalse(directOK)
        XCTAssertFalse(app.ops.isPullBusy(for: "sess-dk-1"))

        await app.terminal.updateDockerImage(sessionId: "sess-dk-1", image: "nginx:alpine", mode: "direct", composeDir: "")
        XCTAssertNil(app.terminal.dockerUpdatingImageBySession["sess-dk-1"])

        // 4. KeysStore.unlockSSHKeyToPassword contract on missing key/server fails gracefully
        let unlockResults = await app.keys.unlockSSHKeyToPassword(keyId: "missing-key", serverIds: ["missing-srv"], password: "SecretPassword")
        XCTAssertTrue(unlockResults.isEmpty)

        // 5. resizeTerminal tracks lastKnownTerminalGrid
        app.terminal.resizeTerminal(sessionId: "sess-dk-1", cols: 132, rows: 40)
        XCTAssertEqual(app.terminal.lastKnownTerminalGrid?.cols, 132)
        XCTAssertEqual(app.terminal.lastKnownTerminalGrid?.rows, 40)
    }

    @MainActor
    func testIPadKeyboardOverlapAndHardwareKeyCommands() {
        // 1. Floating / undocked iPad keyboard (small width compared to window bounds) reports 0 overlap
        let screenBounds = CGRect(x: 0, y: 0, width: 1024, height: 768)
        let floatingEndFrame = CGRect(x: 320, y: 420, width: 320, height: 240)
        XCTAssertEqual(AgKeyboard.dockedOverlapHeight(localKeyboardFrame: floatingEndFrame, containerBounds: screenBounds), 0)

        let dockedEndFrame = CGRect(x: 0, y: 468, width: 1024, height: 300)
        XCTAssertEqual(AgKeyboard.dockedOverlapHeight(localKeyboardFrame: dockedEndFrame, containerBounds: screenBounds), 300)

        // 2. TerminalKeyResponderView uses light keyboardAppearance, Option/Alt, F1-F12, and iPad Cmd HUD commands
        let responder = TerminalKeyResponderView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        XCTAssertEqual(responder.keyboardAppearance, .light)

        var sentSequences: [String] = []
        var zoomedDeltas: [Int] = []
        var openedOps = false
        var openedSftp = false
        var closedTab = false
        var selectedTabs: [Int] = []

        responder.onSendRawSequence = { sentSequences.append($0) }
        responder.onZoomFontShortcut = { zoomedDeltas.append($0) }
        responder.onOpenOpsShortcut = { openedOps = true }
        responder.onOpenSftpShortcut = { openedSftp = true }
        responder.onCloseTabShortcut = { closedTab = true }
        responder.onSelectTabIndexShortcut = { selectedTabs.append($0) }

        let cmds = responder.keyCommands ?? []
        XCTAssertTrue(cmds.contains(where: { $0.input == UIKeyCommand.f1 }))
        XCTAssertTrue(cmds.contains(where: { $0.input == UIKeyCommand.f12 }))
        XCTAssertTrue(cmds.contains(where: { $0.input == "b" && $0.modifierFlags == [.alternate] }))
        XCTAssertTrue(cmds.contains(where: { $0.input == "o" && $0.modifierFlags == [.command] && $0.discoverabilityTitle == "运维" }))
        XCTAssertTrue(cmds.contains(where: { $0.input == "e" && $0.modifierFlags == [.command] && $0.discoverabilityTitle == "文件" }))
        XCTAssertTrue(cmds.contains(where: { $0.input == "w" && $0.modifierFlags == [.command] && $0.discoverabilityTitle == "关闭会话" }))

        if let f5 = cmds.first(where: { $0.input == UIKeyCommand.f5 }), let action = f5.action {
            _ = responder.perform(action, with: f5)
        }
        if let altB = cmds.first(where: { $0.input == "b" && $0.modifierFlags == [.alternate] }), let action = altB.action {
            _ = responder.perform(action, with: altB)
        }
        if let cmdPlus = cmds.first(where: { $0.input == "=" && $0.modifierFlags == [.command] }), let action = cmdPlus.action {
            _ = responder.perform(action, with: cmdPlus)
        }
        if let cmdOps = cmds.first(where: { $0.input == "o" && $0.modifierFlags == [.command] }), let action = cmdOps.action {
            _ = responder.perform(action, with: cmdOps)
        }
        if let cmdSftp = cmds.first(where: { $0.input == "e" && $0.modifierFlags == [.command] }), let action = cmdSftp.action {
            _ = responder.perform(action, with: cmdSftp)
        }
        if let cmdClose = cmds.first(where: { $0.input == "w" && $0.modifierFlags == [.command] }), let action = cmdClose.action {
            _ = responder.perform(action, with: cmdClose)
        }
        if let cmdTab3 = cmds.first(where: { $0.input == "3" && $0.modifierFlags == [.command] }), let action = cmdTab3.action {
            _ = responder.perform(action, with: cmdTab3)
        }

        XCTAssertEqual(sentSequences, ["\u{1B}[15~", "\u{1B}b"])
        XCTAssertEqual(zoomedDeltas, [1])
        XCTAssertTrue(openedOps)
        XCTAssertTrue(openedSftp)
        XCTAssertTrue(closedTab)
        XCTAssertEqual(selectedTabs, [2])
    }

    func testAppBundleIncludesCompiledAppIconMetadata() throws {
        let hostBundle = Bundle(for: AppCoordinator.self)
        guard hostBundle.bundlePath.hasSuffix(".app") else { return }
        let plistURL = hostBundle.bundleURL.appendingPathComponent("Info.plist")
        let plistData = try Data(contentsOf: plistURL)
        let rawPlist = try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        let info = rawPlist ?? hostBundle.infoDictionary ?? [:]
        for key in ["CFBundleIcons", "CFBundleIcons~ipad"] {
            let icons = info[key] as? [String: Any]
            let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
            XCTAssertEqual(primary?["CFBundleIconName"] as? String, "AppIcon", "Missing \(key) AppIcon in \(plistURL.path)")
        }
        XCTAssertNotNil(hostBundle.path(forResource: "Assets", ofType: "car"))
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
