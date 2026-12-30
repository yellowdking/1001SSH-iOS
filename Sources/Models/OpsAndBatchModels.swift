import Foundation

struct ListeningPortItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String { "\(proto):\(localAddr):\(port):\(pid)" }
    var proto: String
    var localAddr: String
    var port: Int
    var pid: Int
    var process: String

    init(proto: String = "tcp", localAddr: String = "", port: Int = 0, pid: Int = 0, process: String = "") {
        self.proto = proto; self.localAddr = localAddr; self.port = port
        self.pid = pid; self.process = process
    }

    enum CodingKeys: String, CodingKey { case proto, localAddr, port, pid, process }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        proto = c.decodeString(.proto); localAddr = c.decodeString(.localAddr)
        port = c.decodeInt(.port); pid = c.decodeInt(.pid); process = c.decodeString(.process)
    }
}

struct ProcessItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: Int { pid }
    var pid: Int
    var user: String
    var cpuPercent: Double
    var memPercent: Double
    var command: String

    init(pid: Int = 0, user: String = "", cpuPercent: Double = 0, memPercent: Double = 0, command: String = "") {
        self.pid = pid; self.user = user; self.cpuPercent = cpuPercent
        self.memPercent = memPercent; self.command = command
    }

    enum CodingKeys: String, CodingKey { case pid, user, cpuPercent, memPercent, command }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pid = c.decodeInt(.pid); user = c.decodeString(.user)
        cpuPercent = c.decodeDouble(.cpuPercent); memPercent = c.decodeDouble(.memPercent)
        command = c.decodeString(.command)
    }
}

struct DockerContainerItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String
    var name: String
    var image: String
    var state: String
    var status: String
    var ports: String
    var imageId: String
    var imageCreated: String
    var repoDigests: [String]
    var composeDir: String
    var composeService: String
    var imageStale: Bool

    var isRunning: Bool { state.lowercased() == "running" || status.lowercased().hasPrefix("up") }

    init(
        id: String = "", name: String = "", image: String = "", state: String = "",
        status: String = "", ports: String = "", imageId: String = "", imageCreated: String = "",
        repoDigests: [String] = [], composeDir: String = "", composeService: String = "", imageStale: Bool = false
    ) {
        self.id = id; self.name = name; self.image = image
        self.state = state; self.status = status; self.ports = ports
        self.imageId = imageId; self.imageCreated = imageCreated
        self.repoDigests = repoDigests; self.composeDir = composeDir
        self.composeService = composeService; self.imageStale = imageStale
    }

    enum CodingKeys: String, CodingKey {
        case id, name, image, state, status, ports
        case imageId, imageCreated, repoDigests, composeDir, composeService, imageStale
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.decodeString(.id); name = c.decodeString(.name); image = c.decodeString(.image)
        state = c.decodeString(.state); status = c.decodeString(.status); ports = c.decodeString(.ports)
        imageId = c.decodeString(.imageId); imageCreated = c.decodeString(.imageCreated)
        repoDigests = c.decodeArray(.repoDigests)
        composeDir = c.decodeString(.composeDir); composeService = c.decodeString(.composeService)
        imageStale = c.decodeBool(.imageStale)
    }
}

struct DockerContainerUpdateStatus: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String { containerId.isEmpty ? "\(containerName)-\(image)" : containerId }
    var containerId: String
    var containerName: String
    var image: String
    var composeDir: String
    var composeService: String
    var localImageId: String
    var localCreated: String
    var remoteDigest: String
    var remoteCreated: String
    var hasUpdate: Bool
    var localTagNewer: Bool
    var checkError: String

    init(
        containerId: String = "", containerName: String = "", image: String = "",
        composeDir: String = "", composeService: String = "", localImageId: String = "",
        localCreated: String = "", remoteDigest: String = "", remoteCreated: String = "",
        hasUpdate: Bool = false, localTagNewer: Bool = false, checkError: String = ""
    ) {
        self.containerId = containerId; self.containerName = containerName; self.image = image
        self.composeDir = composeDir; self.composeService = composeService; self.localImageId = localImageId
        self.localCreated = localCreated; self.remoteDigest = remoteDigest; self.remoteCreated = remoteCreated
        self.hasUpdate = hasUpdate; self.localTagNewer = localTagNewer; self.checkError = checkError
    }

    enum CodingKeys: String, CodingKey {
        case containerId, containerName, image, composeDir, composeService
        case localImageId, localCreated, remoteDigest, remoteCreated, hasUpdate, localTagNewer, checkError
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        containerId = c.decodeString(.containerId); containerName = c.decodeString(.containerName)
        image = c.decodeString(.image); composeDir = c.decodeString(.composeDir)
        composeService = c.decodeString(.composeService); localImageId = c.decodeString(.localImageId)
        localCreated = c.decodeString(.localCreated); remoteDigest = c.decodeString(.remoteDigest)
        remoteCreated = c.decodeString(.remoteCreated); hasUpdate = c.decodeBool(.hasUpdate)
        localTagNewer = c.decodeBool(.localTagNewer); checkError = c.decodeString(.checkError)
    }
}

struct DockerUpdateSummary: Codable, Equatable, Hashable, Sendable {
    var sessionId: String
    var serverId: String
    var dockerAvailable: Bool
    var totalChecked: Int
    var updatableCount: Int
    var checkedAt: String
    var items: [DockerContainerUpdateStatus]

    init(
        sessionId: String = "", serverId: String = "", dockerAvailable: Bool = false,
        totalChecked: Int = 0, updatableCount: Int = 0, checkedAt: String = "",
        items: [DockerContainerUpdateStatus] = []
    ) {
        self.sessionId = sessionId; self.serverId = serverId; self.dockerAvailable = dockerAvailable
        self.totalChecked = totalChecked; self.updatableCount = updatableCount
        self.checkedAt = checkedAt; self.items = items
    }

    enum CodingKeys: String, CodingKey {
        case sessionId, serverId, dockerAvailable, totalChecked, updatableCount, checkedAt, items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = c.decodeString(.sessionId); serverId = c.decodeString(.serverId)
        dockerAvailable = c.decodeBool(.dockerAvailable)
        totalChecked = c.decodeInt(.totalChecked); updatableCount = c.decodeInt(.updatableCount)
        checkedAt = c.decodeString(.checkedAt); items = c.decodeArray(.items)
    }
}

struct OpsSnapshot: Codable, Equatable, Hashable, Sendable {
    var ports: [ListeningPortItem]
    var processes: [ProcessItem]
    var containers: [DockerContainerItem]
    var dockerAvailable: Bool
    var collectedAt: String

    init(
        ports: [ListeningPortItem] = [], processes: [ProcessItem] = [],
        containers: [DockerContainerItem] = [], dockerAvailable: Bool = false, collectedAt: String = ""
    ) {
        self.ports = ports; self.processes = processes; self.containers = containers
        self.dockerAvailable = dockerAvailable; self.collectedAt = collectedAt
    }

    enum CodingKeys: String, CodingKey { case ports, processes, containers, dockerAvailable, collectedAt }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ports = c.decodeArray(.ports); processes = c.decodeArray(.processes)
        containers = c.decodeArray(.containers)
        dockerAvailable = c.decodeBool(.dockerAvailable)
        collectedAt = c.decodeString(.collectedAt)
    }
}

struct BatchExecRequest: Codable, Equatable, Hashable, Sendable {
    var serverIds: [String]
    var group: String
    var command: String
    var timeoutSec: Int

    init(serverIds: [String] = [], group: String = "", command: String = "", timeoutSec: Int = 30) {
        self.serverIds = serverIds; self.group = group; self.command = command; self.timeoutSec = timeoutSec
    }

    enum CodingKeys: String, CodingKey { case serverIds, group, command, timeoutSec }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        serverIds = c.decodeArray(.serverIds); group = c.decodeString(.group)
        command = c.decodeString(.command); timeoutSec = c.decodeInt(.timeoutSec, default: 30)
    }
}

struct BatchExecResult: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String { serverId }
    var serverId: String
    var serverName: String
    var host: String
    var ok: Bool
    var exitCode: Int
    var durationMs: Int64
    var output: String
    var error: String

    init(
        serverId: String = "", serverName: String = "", host: String = "",
        ok: Bool = false, exitCode: Int = 0, durationMs: Int64 = 0, output: String = "", error: String = ""
    ) {
        self.serverId = serverId; self.serverName = serverName; self.host = host
        self.ok = ok; self.exitCode = exitCode; self.durationMs = durationMs
        self.output = output; self.error = error
    }

    enum CodingKeys: String, CodingKey {
        case serverId, serverName, host, ok, exitCode, durationMs, output, error
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        serverId = c.decodeString(.serverId); serverName = c.decodeString(.serverName)
        host = c.decodeString(.host); ok = c.decodeBool(.ok)
        exitCode = c.decodeInt(.exitCode); durationMs = c.decodeInt64(.durationMs)
        output = c.decodeString(.output); error = c.decodeString(.error)
    }
}

struct ServerLatencyResult: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String { serverId }
    var serverId: String
    var reachable: Bool
    var latencyMs: Int64
    var checkedAt: String
    var error: String

    init(serverId: String = "", reachable: Bool = false, latencyMs: Int64 = 0, checkedAt: String = "", error: String = "") {
        self.serverId = serverId; self.reachable = reachable; self.latencyMs = latencyMs
        self.checkedAt = checkedAt; self.error = error
    }

    enum CodingKeys: String, CodingKey { case serverId, reachable, latencyMs, checkedAt, error }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        serverId = c.decodeString(.serverId); reachable = c.decodeBool(.reachable)
        latencyMs = c.decodeInt64(.latencyMs); checkedAt = c.decodeString(.checkedAt)
        error = c.decodeString(.error)
    }
}

struct SFTPPeerTransferRequest: Codable, Equatable, Hashable, Sendable {
    var srcSessionId: String
    var srcServerId: String
    var srcPaths: [String]
    var dstSessionId: String
    var dstServerId: String
    var dstDir: String
    var deleteSource: Bool

    init(
        srcSessionId: String = "",
        srcServerId: String = "",
        srcPaths: [String] = [],
        dstSessionId: String = "",
        dstServerId: String = "",
        dstDir: String = "/tmp",
        deleteSource: Bool = false
    ) {
        self.srcSessionId = srcSessionId; self.srcServerId = srcServerId; self.srcPaths = srcPaths
        self.dstSessionId = dstSessionId; self.dstServerId = dstServerId
        self.dstDir = dstDir; self.deleteSource = deleteSource
    }

    enum CodingKeys: String, CodingKey {
        case srcSessionId, srcServerId, srcPaths, dstSessionId, dstServerId, dstDir, deleteSource
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        srcSessionId = c.decodeString(.srcSessionId)
        srcServerId = c.decodeString(.srcServerId)
        srcPaths = c.decodeArray(.srcPaths)
        dstSessionId = c.decodeString(.dstSessionId)
        dstServerId = c.decodeString(.dstServerId)
        dstDir = c.decodeString(.dstDir, default: "/tmp")
        deleteSource = c.decodeBool(.deleteSource)
    }
}

struct SFTPPeerTransferResult: Codable, Equatable, Hashable, Sendable {
    var filesTransferred: Int
    var bytesTransferred: Int64
    var dstDir: String
    var moved: Bool
    var sourceDeleteWarn: String
    var transferMode: String

    init(
        filesTransferred: Int = 0,
        bytesTransferred: Int64 = 0,
        dstDir: String = "",
        moved: Bool = false,
        sourceDeleteWarn: String = "",
        transferMode: String = ""
    ) {
        self.filesTransferred = filesTransferred; self.bytesTransferred = bytesTransferred; self.dstDir = dstDir
        self.moved = moved; self.sourceDeleteWarn = sourceDeleteWarn; self.transferMode = transferMode
    }

    enum CodingKeys: String, CodingKey {
        case filesTransferred, bytesTransferred, dstDir, moved, sourceDeleteWarn, transferMode
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        filesTransferred = c.decodeInt(.filesTransferred)
        bytesTransferred = c.decodeInt64(.bytesTransferred)
        dstDir = c.decodeString(.dstDir)
        moved = c.decodeBool(.moved)
        sourceDeleteWarn = c.decodeString(.sourceDeleteWarn)
        transferMode = c.decodeString(.transferMode)
    }
}

struct VaultSnapshotInfo: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String
    var createdAt: String
    var reason: String
    var sizeBytes: Int64
    var serverCount: Int
    var keyCount: Int
    var shortcutCount: Int
    var templateCount: Int
    var tunnelCount: Int

    init(
        id: String = "", createdAt: String = "", reason: String = "", sizeBytes: Int64 = 0,
        serverCount: Int = 0, keyCount: Int = 0, shortcutCount: Int = 0,
        templateCount: Int = 0, tunnelCount: Int = 0
    ) {
        self.id = id; self.createdAt = createdAt; self.reason = reason; self.sizeBytes = sizeBytes
        self.serverCount = serverCount; self.keyCount = keyCount; self.shortcutCount = shortcutCount
        self.templateCount = templateCount; self.tunnelCount = tunnelCount
    }

    enum CodingKeys: String, CodingKey {
        case id, createdAt, reason, sizeBytes, serverCount, keyCount, shortcutCount, templateCount, tunnelCount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.decodeString(.id); createdAt = c.decodeString(.createdAt)
        reason = c.decodeString(.reason); sizeBytes = c.decodeInt64(.sizeBytes)
        serverCount = c.decodeInt(.serverCount); keyCount = c.decodeInt(.keyCount)
        shortcutCount = c.decodeInt(.shortcutCount)
        templateCount = c.decodeInt(.templateCount)
        tunnelCount = c.decodeInt(.tunnelCount)
    }
}

// MARK: - Compose Update Watcher & Docker Proxy Pull Models

struct ComposeImageUpdateItem: Codable, Equatable, Hashable, Sendable {
    var service: String
    var image: String
    var localDigest: String
    var remoteDigest: String
    var localCreated: String
    var remoteCreated: String
    var hasUpdate: Bool

    init(
        service: String = "",
        image: String = "",
        localDigest: String = "",
        remoteDigest: String = "",
        localCreated: String = "",
        remoteCreated: String = "",
        hasUpdate: Bool = false
    ) {
        self.service = service
        self.image = image
        self.localDigest = localDigest
        self.remoteDigest = remoteDigest
        self.localCreated = localCreated
        self.remoteCreated = remoteCreated
        self.hasUpdate = hasUpdate
    }

    enum CodingKeys: String, CodingKey {
        case service, image, localDigest, remoteDigest, localCreated, remoteCreated, hasUpdate
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        service = c.decodeString(.service)
        image = c.decodeString(.image)
        localDigest = c.decodeString(.localDigest)
        remoteDigest = c.decodeString(.remoteDigest)
        localCreated = c.decodeString(.localCreated)
        remoteCreated = c.decodeString(.remoteCreated)
        hasUpdate = c.decodeBool(.hasUpdate)
    }
}

struct ComposeUpdatePrompt: Codable, Equatable, Hashable, Sendable {
    var sessionId: String
    var serverId: String
    var dir: String
    var composeFile: String
    var images: [ComposeImageUpdateItem]
    var checkedAt: String

    init(
        sessionId: String = "",
        serverId: String = "",
        dir: String = "",
        composeFile: String = "",
        images: [ComposeImageUpdateItem] = [],
        checkedAt: String = ""
    ) {
        self.sessionId = sessionId
        self.serverId = serverId
        self.dir = dir
        self.composeFile = composeFile
        self.images = images
        self.checkedAt = checkedAt
    }

    enum CodingKeys: String, CodingKey {
        case sessionId, serverId, dir, composeFile, images, checkedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = c.decodeString(.sessionId)
        serverId = c.decodeString(.serverId)
        dir = c.decodeString(.dir)
        composeFile = c.decodeString(.composeFile)
        images = c.decodeArray(.images)
        checkedAt = c.decodeString(.checkedAt)
    }
}

struct ComposeUpdateProgressEvent: Codable, Equatable, Hashable, Sendable {
    var sessionId: String
    var dir: String
    var mode: String
    var stage: String
    var percent: Int
    var message: String
    var done: Bool
    var error: String
    var warning: String

    init(
        sessionId: String = "",
        dir: String = "",
        mode: String = "direct",
        stage: String = "",
        percent: Int = 0,
        message: String = "",
        done: Bool = false,
        error: String = "",
        warning: String = ""
    ) {
        self.sessionId = sessionId
        self.dir = dir
        self.mode = mode
        self.stage = stage
        self.percent = percent
        self.message = message
        self.done = done
        self.error = error
        self.warning = warning
    }

    enum CodingKeys: String, CodingKey {
        case sessionId, dir, mode, stage, percent, message, done, error, warning
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = c.decodeString(.sessionId)
        dir = c.decodeString(.dir)
        mode = c.decodeString(.mode, default: "direct")
        stage = c.decodeString(.stage)
        percent = c.decodeInt(.percent)
        message = c.decodeString(.message)
        done = c.decodeBool(.done)
        error = c.decodeString(.error)
        warning = c.decodeString(.warning)
    }
}
