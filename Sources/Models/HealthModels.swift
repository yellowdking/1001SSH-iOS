import Foundation

struct HealthCheckItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String
    var category: String
    var title: String
    var statusText: String
    var severity: String
    var actionable: Bool
    var actionId: String
    var actionLabel: String
    var riskTier: String
    var defaultChecked: Bool
    var reclaimBytes: Int64
    var commandPreview: String
    var detail: String

    init(
        id: String = "",
        category: String = "",
        title: String = "",
        statusText: String = "",
        severity: String = "ok",
        actionable: Bool = false,
        actionId: String = "",
        actionLabel: String = "",
        riskTier: String = "",
        defaultChecked: Bool = false,
        reclaimBytes: Int64 = 0,
        commandPreview: String = "",
        detail: String = ""
    ) {
        self.id = id
        self.category = category
        self.title = title
        self.statusText = statusText
        self.severity = severity
        self.actionable = actionable
        self.actionId = actionId
        self.actionLabel = actionLabel
        self.riskTier = riskTier
        self.defaultChecked = defaultChecked
        self.reclaimBytes = reclaimBytes
        self.commandPreview = commandPreview
        self.detail = detail
    }

    enum CodingKeys: String, CodingKey {
        case id, category, title, statusText, severity, actionable
        case actionId, actionLabel, riskTier, defaultChecked, reclaimBytes
        case commandPreview, detail
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.decodeString(.id)
        category = c.decodeString(.category)
        title = c.decodeString(.title)
        statusText = c.decodeString(.statusText)
        severity = c.decodeString(.severity, default: "ok")
        actionable = c.decodeBool(.actionable)
        actionId = c.decodeString(.actionId)
        actionLabel = c.decodeString(.actionLabel)
        riskTier = c.decodeString(.riskTier)
        defaultChecked = c.decodeBool(.defaultChecked)
        reclaimBytes = c.decodeInt64(.reclaimBytes)
        commandPreview = c.decodeString(.commandPreview)
        detail = c.decodeString(.detail)
    }
}

struct ServerHealthReport: Codable, Equatable, Hashable, Sendable {
    var sessionId: String
    var serverId: String
    var supported: Bool
    var osName: String
    var osFamily: String
    var kernel: String
    var arch: String
    var virt: String
    var isContainer: Bool
    var isRoot: Bool
    var hasSudoNoPass: Bool
    var hasSystemd: Bool
    var memTotalMb: Int64
    var swapTotalMb: Int64
    var pkgIndexStale: Bool
    var pkgIndexAgeDays: Int
    var securityUpdates: Int
    var totalUpdates: Int
    var hasKernelUpdate: Bool
    var kernelUpdatePkg: String
    var hasAuthorizedKeys: Bool
    var rebootRequired: Bool
    var issueCount: Int
    var actionableCount: Int
    var hasCritical: Bool
    var deepScanned: Bool
    var checkedAt: String
    var durationMs: Int64
    var items: [HealthCheckItem]

    init(
        sessionId: String = "",
        serverId: String = "",
        supported: Bool = false,
        osName: String = "",
        osFamily: String = "",
        kernel: String = "",
        arch: String = "",
        virt: String = "",
        isContainer: Bool = false,
        isRoot: Bool = false,
        hasSudoNoPass: Bool = false,
        hasSystemd: Bool = false,
        memTotalMb: Int64 = 0,
        swapTotalMb: Int64 = 0,
        pkgIndexStale: Bool = false,
        pkgIndexAgeDays: Int = 0,
        securityUpdates: Int = 0,
        totalUpdates: Int = 0,
        hasKernelUpdate: Bool = false,
        kernelUpdatePkg: String = "",
        hasAuthorizedKeys: Bool = false,
        rebootRequired: Bool = false,
        issueCount: Int = 0,
        actionableCount: Int = 0,
        hasCritical: Bool = false,
        deepScanned: Bool = false,
        checkedAt: String = "",
        durationMs: Int64 = 0,
        items: [HealthCheckItem] = []
    ) {
        self.sessionId = sessionId
        self.serverId = serverId
        self.supported = supported
        self.osName = osName
        self.osFamily = osFamily
        self.kernel = kernel
        self.arch = arch
        self.virt = virt
        self.isContainer = isContainer
        self.isRoot = isRoot
        self.hasSudoNoPass = hasSudoNoPass
        self.hasSystemd = hasSystemd
        self.memTotalMb = memTotalMb
        self.swapTotalMb = swapTotalMb
        self.pkgIndexStale = pkgIndexStale
        self.pkgIndexAgeDays = pkgIndexAgeDays
        self.securityUpdates = securityUpdates
        self.totalUpdates = totalUpdates
        self.hasKernelUpdate = hasKernelUpdate
        self.kernelUpdatePkg = kernelUpdatePkg
        self.hasAuthorizedKeys = hasAuthorizedKeys
        self.rebootRequired = rebootRequired
        self.issueCount = issueCount
        self.actionableCount = actionableCount
        self.hasCritical = hasCritical
        self.deepScanned = deepScanned
        self.checkedAt = checkedAt
        self.durationMs = durationMs
        self.items = items
    }

    enum CodingKeys: String, CodingKey {
        case sessionId, serverId, supported, osName, osFamily, kernel, arch, virt
        case isContainer, isRoot, hasSudoNoPass, hasSystemd, memTotalMb, swapTotalMb
        case pkgIndexStale, pkgIndexAgeDays, securityUpdates, totalUpdates
        case hasKernelUpdate, kernelUpdatePkg, hasAuthorizedKeys, rebootRequired
        case issueCount, actionableCount, hasCritical, deepScanned, checkedAt, durationMs, items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = c.decodeString(.sessionId)
        serverId = c.decodeString(.serverId)
        supported = c.decodeBool(.supported)
        osName = c.decodeString(.osName)
        osFamily = c.decodeString(.osFamily)
        kernel = c.decodeString(.kernel)
        arch = c.decodeString(.arch)
        virt = c.decodeString(.virt)
        isContainer = c.decodeBool(.isContainer)
        isRoot = c.decodeBool(.isRoot)
        hasSudoNoPass = c.decodeBool(.hasSudoNoPass)
        hasSystemd = c.decodeBool(.hasSystemd)
        memTotalMb = c.decodeInt64(.memTotalMb)
        swapTotalMb = c.decodeInt64(.swapTotalMb)
        pkgIndexStale = c.decodeBool(.pkgIndexStale)
        pkgIndexAgeDays = c.decodeInt(.pkgIndexAgeDays)
        securityUpdates = c.decodeInt(.securityUpdates)
        totalUpdates = c.decodeInt(.totalUpdates)
        hasKernelUpdate = c.decodeBool(.hasKernelUpdate)
        kernelUpdatePkg = c.decodeString(.kernelUpdatePkg)
        hasAuthorizedKeys = c.decodeBool(.hasAuthorizedKeys)
        rebootRequired = c.decodeBool(.rebootRequired)
        issueCount = c.decodeInt(.issueCount)
        actionableCount = c.decodeInt(.actionableCount)
        hasCritical = c.decodeBool(.hasCritical)
        deepScanned = c.decodeBool(.deepScanned)
        checkedAt = c.decodeString(.checkedAt)
        durationMs = c.decodeInt64(.durationMs)
        items = c.decodeArray(.items)
    }
}

struct HealthUpdatePreviewItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String { name }
    var name: String
    var security: Bool
    var kernel: Bool
    var highImpact: Bool
    var detail: String

    init(
        name: String = "",
        security: Bool = false,
        kernel: Bool = false,
        highImpact: Bool = false,
        detail: String = ""
    ) {
        self.name = name
        self.security = security
        self.kernel = kernel
        self.highImpact = highImpact
        self.detail = detail
    }

    enum CodingKeys: String, CodingKey {
        case name, security, kernel, highImpact, detail
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.decodeString(.name)
        security = c.decodeBool(.security)
        kernel = c.decodeBool(.kernel)
        highImpact = c.decodeBool(.highImpact)
        detail = c.decodeString(.detail)
    }
}

struct HealthUpdatePreview: Codable, Equatable, Hashable, Sendable {
    var osFamily: String
    var securityOnly: Bool
    var totalCount: Int
    var securityCount: Int
    var hasKernelUpdate: Bool
    var kernelPackages: [String]
    var highImpactNames: [String]
    var packages: [HealthUpdatePreviewItem]
    var commandPreview: String

    init(
        osFamily: String = "",
        securityOnly: Bool = false,
        totalCount: Int = 0,
        securityCount: Int = 0,
        hasKernelUpdate: Bool = false,
        kernelPackages: [String] = [],
        highImpactNames: [String] = [],
        packages: [HealthUpdatePreviewItem] = [],
        commandPreview: String = ""
    ) {
        self.osFamily = osFamily
        self.securityOnly = securityOnly
        self.totalCount = totalCount
        self.securityCount = securityCount
        self.hasKernelUpdate = hasKernelUpdate
        self.kernelPackages = kernelPackages
        self.highImpactNames = highImpactNames
        self.packages = packages
        self.commandPreview = commandPreview
    }

    enum CodingKeys: String, CodingKey {
        case osFamily, securityOnly, totalCount, securityCount, hasKernelUpdate
        case kernelPackages, highImpactNames, packages, commandPreview
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        osFamily = c.decodeString(.osFamily)
        securityOnly = c.decodeBool(.securityOnly)
        totalCount = c.decodeInt(.totalCount)
        securityCount = c.decodeInt(.securityCount)
        hasKernelUpdate = c.decodeBool(.hasKernelUpdate)
        kernelPackages = c.decodeArray(.kernelPackages)
        highImpactNames = c.decodeArray(.highImpactNames)
        packages = c.decodeArray(.packages)
        commandPreview = c.decodeString(.commandPreview)
    }
}

struct HealthActionProgressEvent: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String { "\(sessionId)-\(actionId)" }
    var sessionId: String
    var actionId: String
    var title: String
    var status: String
    var message: String
    var output: String
    var error: String
    var done: Bool

    init(
        sessionId: String = "",
        actionId: String = "",
        title: String = "",
        status: String = "",
        message: String = "",
        output: String = "",
        error: String = "",
        done: Bool = false
    ) {
        self.sessionId = sessionId
        self.actionId = actionId
        self.title = title
        self.status = status
        self.message = message
        self.output = output
        self.error = error
        self.done = done
    }

    enum CodingKeys: String, CodingKey {
        case sessionId, actionId, title, status, message, output, error, done
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = c.decodeString(.sessionId)
        actionId = c.decodeString(.actionId)
        title = c.decodeString(.title)
        status = c.decodeString(.status)
        message = c.decodeString(.message)
        output = c.decodeString(.output)
        error = c.decodeString(.error)
        done = c.decodeBool(.done)
    }
}

struct HealthActionResult: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id: String { actionId }
    var actionId: String
    var title: String
    var ok: Bool
    var durationMs: Int64
    var output: String
    var error: String

    init(
        actionId: String = "",
        title: String = "",
        ok: Bool = false,
        durationMs: Int64 = 0,
        output: String = "",
        error: String = ""
    ) {
        self.actionId = actionId
        self.title = title
        self.ok = ok
        self.durationMs = durationMs
        self.output = output
        self.error = error
    }

    enum CodingKeys: String, CodingKey {
        case actionId, title, ok, durationMs, output, error
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        actionId = c.decodeString(.actionId)
        title = c.decodeString(.title)
        ok = c.decodeBool(.ok)
        durationMs = c.decodeInt64(.durationMs)
        output = c.decodeString(.output)
        error = c.decodeString(.error)
    }
}

struct HealthOptimizeResult: Codable, Equatable, Hashable, Sendable {
    var sessionId: String
    var results: [HealthActionResult]
    var report: ServerHealthReport

    init(
        sessionId: String = "",
        results: [HealthActionResult] = [],
        report: ServerHealthReport = ServerHealthReport()
    ) {
        self.sessionId = sessionId
        self.results = results
        self.report = report
    }

    enum CodingKeys: String, CodingKey {
        case sessionId, results, report
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = c.decodeString(.sessionId)
        results = c.decodeArray(.results)
        report = (try? c.decodeIfPresent(ServerHealthReport.self, forKey: .report)) ?? ServerHealthReport()
    }
}
