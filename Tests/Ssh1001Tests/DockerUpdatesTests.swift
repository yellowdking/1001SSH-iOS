import Foundation
import XCTest
@testable import Ssh1001

final class DockerUpdatesTests: XCTestCase {

    @MainActor
    private func makeCoordinator(tag: String, keyByte: String) async throws -> AppCoordinator {
        let fm = FileManager.default
        let rootDir = fm.temporaryDirectory.appendingPathComponent("ssh1001-docker-\(tag)-\(UUID().uuidString)", isDirectory: true)
        let dataDir = rootDir.appendingPathComponent("data", isDirectory: true)
        let tempDir = rootDir.appendingPathComponent("tmp", isDirectory: true)
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        addTeardownBlock { try? fm.removeItem(at: rootDir) }
        let state = try await Ssh1001CoreBridge.shared.initialize(
            dataDir: dataDir.path,
            tempDir: tempDir.path,
            deviceName: "XCTest-docker-\(tag)",
            appVersion: "2.8.2",
            deviceKeyHex: String(repeating: keyByte, count: 32)
        )
        let app = AppCoordinator()
        app.lock.lockState = state
        return app
    }

    @MainActor
    func testComposeUpdatePromptCwdTransitionDismissalAndProgressEvents() throws {
        let app = AppCoordinator()
        app.lock.lockState = VaultLockState(locked: false, hasPassword: false)
        app.terminal.sessions = [
            SessionInfo(
                sessionId: "s-comp",
                serverId: "srv-1",
                host: "10.0.0.10",
                status: "connected",
                homeDir: "/root",
                currentDir: "/opt/stack"
            )
        ]
        app.terminal.sessionCwds["s-comp"] = "/opt/stack"
        app.terminal.activeSessionId = "s-comp"

        // 1. Receive compose:update-available in /opt/stack -> activeComposePrompt is visible
        let availJSON = """
        {
          "type": "compose:update-available",
          "sessionId": "s-comp",
          "dir": "/opt/stack",
          "composePrompt": {
            "sessionId": "s-comp",
            "serverId": "srv-1",
            "dir": "/opt/stack",
            "composeFile": "docker-compose.yml",
            "images": [
              {
                "service": "web",
                "image": "nginx:1.27-alpine",
                "localDigest": "sha256:111",
                "remoteDigest": "sha256:222",
                "hasUpdate": true
              }
            ],
            "checkedAt": "2026-12-08T02:00:00Z"
          }
        }
        """
        let availEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(availJSON.utf8))
        app.handleCoreEvent(availEnv)
        XCTAssertEqual(app.terminal.activeComposePrompt?.dir, "/opt/stack")
        XCTAssertEqual(app.terminal.activeComposePrompt?.images.first?.image, "nginx:1.27-alpine")

        // 2. Dismissing hides activeComposePrompt for (s-comp, /opt/stack/) even with trailing slash normalization
        app.terminal.dismissComposePrompt(sessionId: "s-comp", dir: "/opt/stack/")
        XCTAssertNil(app.terminal.activeComposePrompt)

        // Re-enable by clearing dismissed set, then verify CWD transition away from /opt/stack clears prompt
        app.terminal.dismissedComposeDirs.removeAll()
        XCTAssertNotNil(app.terminal.activeComposePrompt)

        let cwdAwayJSON = #"{"type":"session:cwd","sessionId":"s-comp","cwd":"/var/log"}"#
        let cwdAwayEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(cwdAwayJSON.utf8))
        app.handleCoreEvent(cwdAwayEnv)
        XCTAssertNil(app.terminal.activeComposePrompt)
        XCTAssertNil(app.terminal.composePromptsBySession["s-comp"])

        // 3. Re-enter /opt/stack, emit prompt again, then verify compose:update-progress & compose:update-cleared
        app.terminal.handleCoreSessionCwdEvent(sessionId: "s-comp", path: "/opt/stack")
        app.handleCoreEvent(availEnv)
        XCTAssertNotNil(app.terminal.activeComposePrompt)

        let progRunJSON = """
        {
          "type": "compose:update-progress",
          "sessionId": "s-comp",
          "dir": "/opt/stack",
          "composeProgress": {
            "sessionId": "s-comp",
            "dir": "/opt/stack",
            "mode": "proxy",
            "stage": "pull",
            "percent": 48,
            "message": "拉取镜像 48%",
            "done": false
          }
        }
        """
        let progRunEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(progRunJSON.utf8))
        app.handleCoreEvent(progRunEnv)
        XCTAssertEqual(app.terminal.activeComposeProgress?.percent, 48)
        XCTAssertEqual(app.terminal.activeComposeProgress?.message, "拉取镜像 48%")
        XCTAssertNil(app.ops.proxyPullProgressBySession["s-comp"])

        app.ops.proxyPullingKeys.insert("s-comp|/opt/stack")
        app.handleCoreEvent(progRunEnv)
        XCTAssertEqual(app.ops.proxyPullProgressBySession["s-comp"]?.percent, 48)
        app.ops.proxyPullingKeys.remove("s-comp|/opt/stack")

        let progDoneJSON = """
        {
          "type": "compose:update-progress",
          "sessionId": "s-comp",
          "dir": "/opt/stack",
          "composeProgress": {
            "sessionId": "s-comp",
            "dir": "/opt/stack",
            "mode": "proxy",
            "stage": "done",
            "percent": 100,
            "message": "已更新",
            "done": true
          }
        }
        """
        let progDoneEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(progDoneJSON.utf8))
        app.handleCoreEvent(progDoneEnv)
        XCTAssertNil(app.terminal.activeComposeProgress)
        XCTAssertNil(app.ops.proxyPullProgressBySession["s-comp"])
        XCTAssertNil(app.terminal.activeComposePrompt)

        // Explicit compose:update-cleared event also clears matching prompt
        app.handleCoreEvent(availEnv)
        XCTAssertNotNil(app.terminal.activeComposePrompt)
        let clearJSON = #"{"type":"compose:update-cleared","sessionId":"s-comp","dir":"/opt/stack"}"#
        let clearEnv = try JSONDecoder().decode(CoreEventEnvelope.self, from: Data(clearJSON.utf8))
        app.handleCoreEvent(clearEnv)
        XCTAssertNil(app.terminal.activeComposePrompt)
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
}
