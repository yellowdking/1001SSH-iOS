import SwiftUI
import UIKit

enum OpsTab: Int, Hashable {
    case health = 0
    case ports = 1
    case processes = 2
    case containers = 3
    case setip = 4
    case proxy = 5
}

private struct ContainerLogsItem: Identifiable {
    let id = UUID()
    let title: String
    let text: String
}

struct OpsDrawerSheet: View {
    @EnvironmentObject private var app: AppCoordinator
    @EnvironmentObject private var ops: OpsStore
    @EnvironmentObject private var toast: ToastCenter
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let session: SessionInfo
    let initialTab: OpsTab

    @State private var selectedTab: OpsTab
    @State private var searchText: String = ""
    @State private var proxyPullImageDraft: String = ""
    @State private var killingProcess: ProcessItem?
    @State private var logsItem: ContainerLogsItem?
    @State private var loadingLogsId: String?

    init(session: SessionInfo, initialTab: OpsTab = .health) {
        self.session = session
        self.initialTab = initialTab
        self._selectedTab = State(initialValue: initialTab)
    }

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private var twoColumnGrid: [GridItem] {
        [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    }

    private var snap: OpsSnapshot {
        ops.snapshot(for: session.sessionId)
    }

    private var isLoading: Bool {
        switch selectedTab {
        case .health:
            return ops.healthLoadingSessions.contains(session.sessionId)
        case .setip:
            return ops.setipLoadingSessions.contains(session.sessionId)
        default:
            return ops.isLoading(session.sessionId)
        }
    }

    private var healthIssueCount: Int {
        ops.healthReportsBySession[session.sessionId]?.issueCount ?? 0
    }

    private var tabOptions: [(OpsTab, String)] {
        [
            (.health, healthIssueCount > 0 ? "自检 \(healthIssueCount)" : "自检"),
            (.ports, "端口 \(snap.ports.count)"),
            (.processes, "进程 \(snap.processes.count)"),
            (.containers, "容器 \(snap.containers.count)"),
            (.setip, "区域限制"),
            (.proxy, "代理加速")
        ]
    }

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var filteredPorts: [ListeningPortItem] {
        guard !query.isEmpty else { return snap.ports }
        return snap.ports.filter { p in
            p.proto.lowercased().contains(query)
                || p.localAddr.lowercased().contains(query)
                || String(p.port).contains(query)
                || String(p.pid).contains(query)
                || p.process.lowercased().contains(query)
        }
    }

    private var filteredProcesses: [ProcessItem] {
        guard !query.isEmpty else { return snap.processes }
        return snap.processes.filter { p in
            String(p.pid).contains(query)
                || p.user.lowercased().contains(query)
                || p.command.lowercased().contains(query)
        }
    }

    private var filteredContainers: [DockerContainerItem] {
        guard !query.isEmpty else { return snap.containers }
        return snap.containers.filter { c in
            c.name.lowercased().contains(query)
                || c.image.lowercased().contains(query)
                || c.ports.lowercased().contains(query)
                || c.id.lowercased().contains(query)
        }
    }

    private var customImagePullKey: String {
        "\(session.sessionId)|__custom__"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    if isRegularWidth {
                        AgSegmentedPicker(selection: $selectedTab, options: tabOptions)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                ForEach(Array(tabOptions.enumerated()), id: \.offset) { _, pair in
                                    let isSelected = selectedTab == pair.0
                                    Button {
                                        guard selectedTab != pair.0 else { return }
                                        AgHaptics.selectionTick()
                                        withAnimation(.easeInOut(duration: 0.16)) {
                                            selectedTab = pair.0
                                        }
                                    } label: {
                                        Text(pair.1)
                                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                            .foregroundColor(isSelected ? .white : AgPalette.textSecondary)
                                            .lineLimit(1)
                                            .padding(.horizontal, 10)
                                            .frame(height: 32)
                                            .background(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .fill(isSelected ? AgPalette.indigo : Color.clear)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(3)
                        }
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(AgPalette.bg))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(AgPalette.border, lineWidth: 1))
                    }

                    if selectedTab == .ports || selectedTab == .processes || selectedTab == .containers {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 13))
                                .foregroundColor(AgPalette.textMuted)
                            TextField("搜索", text: $searchText)
                                .font(.system(size: 13.5))
                                .foregroundColor(AgPalette.textPrimary)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                            if !searchText.isEmpty {
                                Button {
                                    searchText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 13.5))
                                        .foregroundColor(AgPalette.textMuted)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(AgPalette.bg))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(AgPalette.border, lineWidth: 1))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(AgPalette.surface)

                if (selectedTab == .ports || selectedTab == .processes || selectedTab == .containers),
                   let err = ops.lastErrorBySession[session.sessionId], !err.isEmpty {
                    AgBanner(text: err, color: AgPalette.red)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                }

                Divider().overlay(AgPalette.border)

                tabContent
            }
            .background(AgPalette.bg.ignoresSafeArea())
            .navigationTitle("运维")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                        .foregroundColor(AgPalette.textSecondary)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task {
                            if selectedTab == .health {
                                await ops.loadHealthReport(sessionId: session.sessionId)
                            } else if selectedTab == .setip {
                                await ops.loadSetipState(sessionId: session.sessionId, serverId: session.serverId)
                            } else if selectedTab == .proxy {
                                _ = try? await app.terminal.sessionProxyGetStatus(sessionId: session.sessionId)
                            } else {
                                await ops.inspect(sessionId: session.sessionId, section: "all")
                                await ops.checkDockerUpdates(sessionId: session.sessionId, force: selectedTab == .containers)
                            }
                        }
                    } label: {
                        if isLoading {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
                                .scaleEffect(0.8)
                        } else {
                            Text("刷新")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundColor(AgPalette.cyan)
                        }
                    }
                    .disabled(isLoading || (selectedTab == .health && ops.healthBusyActionBySession[session.sessionId] != nil))
                }
            }
            .task(id: session.sessionId) {
                if selectedTab == .health && ops.healthReportsBySession[session.sessionId] == nil {
                    await ops.loadHealthReport(sessionId: session.sessionId)
                }
                await ops.inspect(sessionId: session.sessionId, section: "all")
                await ops.checkDockerUpdates(sessionId: session.sessionId, force: false)
            }
            .onChange(of: selectedTab) { newTab in
                if newTab == .health && ops.healthReportsBySession[session.sessionId] == nil && !ops.healthLoadingSessions.contains(session.sessionId) {
                    Task { await ops.loadHealthReport(sessionId: session.sessionId) }
                } else if newTab == .containers {
                    Task { await ops.checkDockerUpdates(sessionId: session.sessionId, force: false) }
                }
            }
            .alert(
                "结束进程",
                isPresented: Binding(
                    get: { killingProcess != nil },
                    set: { if !$0 { killingProcess = nil } }
                ),
                presenting: killingProcess
            ) { proc in
                Button("取消", role: .cancel) { killingProcess = nil }
                Button("结束", role: .destructive) {
                    let pid = proc.pid
                    killingProcess = nil
                    Task { await ops.killProcess(sessionId: session.sessionId, pid: pid, force: false) }
                }
                Button("强制结束", role: .destructive) {
                    let pid = proc.pid
                    killingProcess = nil
                    Task { await ops.killProcess(sessionId: session.sessionId, pid: pid, force: true) }
                }
            } message: { proc in
                Text("确定结束 PID \(proc.pid)？")
            }
            .sheet(item: $logsItem) { item in
                DockerLogsSheet(title: item.title, text: item.text) {
                    UIPasteboard.general.string = item.text
                    toast.show("已复制")
                }
                .injectStores(app)
                .agAdaptiveSheet(wide: true)
            }
        }
        .agAdaptiveSheet(wide: true)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .health:
            AgReadableContainer(maxWidth: 820) {
                OpsHealthTabView(session: session, onOpenContainers: { selectedTab = .containers })
            }
        case .ports:
            if isLoading && snap.ports.isEmpty {
                loadingPlaceholder
            } else if filteredPorts.isEmpty {
                AgEmptyState(icon: "network", title: snap.ports.isEmpty ? "暂无端口" : "无匹配项")
            } else {
                scrollCards(items: filteredPorts, row: portRow)
            }
        case .processes:
            if isLoading && snap.processes.isEmpty {
                loadingPlaceholder
            } else if filteredProcesses.isEmpty {
                AgEmptyState(icon: "cpu", title: snap.processes.isEmpty ? "暂无进程" : "无匹配项")
            } else {
                scrollCards(items: filteredProcesses, row: processRow)
            }
        case .containers:
            containersTabContent
        case .setip:
            AgReadableContainer(maxWidth: 820) {
                OpsSetipTabView(session: session)
            }
        case .proxy:
            AgReadableContainer(maxWidth: 820) {
                OpsProxyTabView(session: session, onDismissSheet: { dismiss() })
            }
        }
    }

    private var containersTabContent: some View {
        let summary = ops.dockerUpdatesBySession[session.sessionId]
        let checkingUpdates = ops.checkingDockerUpdatesSessions.contains(session.sessionId)
        let postWarning = (ops.dockerPostUpdateWarningBySession[session.sessionId] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return ScrollView {
            AgReadableContainer(maxWidth: 960) {
                VStack(spacing: 10) {
                    imagePullBarCard

                    if let summary, summary.dockerAvailable, summary.totalChecked > 0 {
                        dockerUpdateSummaryCard(summary: summary, isChecking: checkingUpdates)
                    }

                    if !postWarning.isEmpty {
                        dockerPostUpdateWarningCard(warning: postWarning)
                    }

                    if let prog = ops.proxyPullProgressBySession[session.sessionId], !prog.done {
                        HStack(spacing: 8) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
                                .scaleEffect(0.75)
                            Text(prog.message.isEmpty ? "拉取镜像 \(prog.percent)%" : prog.message)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(AgPalette.cyan)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AgPalette.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(AgPalette.cyan.opacity(0.35), lineWidth: 1)
                        )
                    }

                    if isLoading && snap.containers.isEmpty {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
                            .padding(.top, 36)
                    } else if filteredContainers.isEmpty {
                        AgEmptyState(
                            icon: "shippingbox",
                            title: snap.containers.isEmpty ? (snap.dockerAvailable ? "暂无容器" : "未检测到容器") : "无匹配项"
                        )
                    } else if isRegularWidth {
                        LazyVGrid(columns: twoColumnGrid, spacing: 10) {
                            ForEach(filteredContainers) { item in
                                containerRow(item)
                            }
                        }
                    } else {
                        LazyVStack(spacing: 9) {
                            ForEach(filteredContainers) { item in
                                containerRow(item)
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
        }
        .refreshable {
            await ops.inspect(sessionId: session.sessionId, section: "all")
            await ops.checkDockerUpdates(sessionId: session.sessionId, force: false)
        }
    }

    private var imagePullBarCard: some View {
        let isPullBusy = ops.isPullBusy(for: session.sessionId)
        let targetImage = proxyPullImageDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        return AgCard(padding: 10) {
            HStack(spacing: 8) {
                AgTextField(
                    label: "",
                    placeholder: "输入镜像名",
                    text: $proxyPullImageDraft,
                    monospaced: true,
                    keyboard: .asciiCapable
                )

                AgSecondaryButton(
                    title: "直接拉取",
                    tint: AgPalette.textPrimary
                ) {
                    Task {
                        if await ops.directPullImage(
                            sessionId: session.sessionId,
                            image: targetImage,
                            key: customImagePullKey
                        ) {
                            proxyPullImageDraft = ""
                        }
                    }
                }
                .frame(width: 84)
                .disabled(isPullBusy || targetImage.isEmpty)

                AgSecondaryButton(
                    title: "代理拉取",
                    tint: AgPalette.cyan
                ) {
                    Task {
                        if await ops.proxyPullImage(
                            sessionId: session.sessionId,
                            image: targetImage,
                            key: customImagePullKey
                        ) {
                            proxyPullImageDraft = ""
                        }
                    }
                }
                .frame(width: 84)
                .disabled(isPullBusy || targetImage.isEmpty)
            }
        }
    }

    private func dockerUpdateSummaryCard(summary: DockerUpdateSummary, isChecking: Bool) -> some View {
        let isPullBusy = ops.isPullBusy(for: session.sessionId)
        let hasUpdates = summary.updatableCount > 0
        let accent = hasUpdates ? AgPalette.amber : AgPalette.green

        return AgCard(borderColor: accent.opacity(0.45), padding: 11) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(accent)
                        .frame(width: 8, height: 8)
                    Text(
                        hasUpdates
                            ? "发现 \(summary.updatableCount) 个镜像可更新"
                            : "全部 \(summary.totalChecked) 个容器均为最新镜像"
                    )
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(AgPalette.textPrimary)

                    Spacer()

                    Button {
                        Task { await ops.checkDockerUpdates(sessionId: session.sessionId, force: true) }
                    } label: {
                        if isChecking {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
                                .scaleEffect(0.75)
                        } else {
                            Text("重新检查")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(AgPalette.cyan)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(isChecking || isPullBusy)
                }

                if hasUpdates {
                    HStack(spacing: 8) {
                        AgSecondaryButton(
                            title: "直接全部更新",
                            tint: AgPalette.textPrimary
                        ) {
                            Task { await ops.updateAllDockerImages(sessionId: session.sessionId, mode: "direct") }
                        }
                        .disabled(isPullBusy)

                        AgSecondaryButton(
                            title: "代理全部更新",
                            tint: AgPalette.cyan
                        ) {
                            Task { await ops.updateAllDockerImages(sessionId: session.sessionId, mode: "proxy") }
                        }
                        .disabled(isPullBusy)
                    }
                }
            }
        }
    }

    private func dockerPostUpdateWarningCard(warning: String) -> some View {
        AgCard(borderColor: AgPalette.amber.opacity(0.6), padding: 11) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(AgPalette.amber)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text("升级后巡检提醒")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(AgPalette.amber)
                    Text(warning)
                        .font(.system(size: 12))
                        .foregroundColor(AgPalette.textPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Button {
                    ops.dismissDockerWarning(sessionId: session.sessionId)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(AgPalette.textMuted)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var loadingPlaceholder: some View {
        VStack {
            Spacer()
            ProgressView().progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
            Spacer()
        }
    }

    private func scrollCards<Item: Identifiable, Row: View>(
        items: [Item],
        @ViewBuilder row: @escaping (Item) -> Row
    ) -> some View {
        ScrollView {
            AgReadableContainer(maxWidth: 960) {
                Group {
                    if isRegularWidth {
                        LazyVGrid(columns: twoColumnGrid, spacing: 10) {
                            ForEach(items) { row($0) }
                        }
                    } else {
                        LazyVStack(spacing: 9) {
                            ForEach(items) { row($0) }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
        }
        .refreshable {
            await ops.inspect(sessionId: session.sessionId, section: "all")
        }
    }

    private func portRow(_ item: ListeningPortItem) -> some View {
        AgCard(padding: 12) {
            HStack(spacing: 10) {
                AgBadge(text: item.proto.uppercased(), color: AgPalette.cyan)
                Text("\(item.localAddr.isEmpty ? "0.0.0.0" : item.localAddr):\(item.port)")
                    .font(AgFont.mono(13.5, weight: .semibold))
                    .foregroundColor(AgPalette.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if !item.process.isEmpty || item.pid > 0 {
                    Text(item.process.isEmpty ? "PID \(item.pid)" : (item.pid > 0 ? "\(item.process) (\(item.pid))" : item.process))
                        .font(AgFont.mono(11.5))
                        .foregroundColor(AgPalette.textMuted)
                        .lineLimit(1)
                }
            }
        }
    }

    private func processRow(_ proc: ProcessItem) -> some View {
        AgCard(padding: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    AgBadge(text: "PID \(proc.pid)", color: AgPalette.indigoLight)
                    if !proc.user.isEmpty {
                        Text(proc.user)
                            .font(AgFont.mono(11.5))
                            .foregroundColor(AgPalette.textSecondary)
                    }
                    AgBadge(text: String(format: "CPU %.1f%%", proc.cpuPercent), color: AgPalette.cyan)
                    AgBadge(text: String(format: "MEM %.1f%%", proc.memPercent), color: AgPalette.violet)
                    Spacer(minLength: 4)
                    if proc.pid > 1 {
                        HStack(spacing: 10) {
                            Button("结束") {
                                killingProcess = proc
                            }
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(AgPalette.amber)

                            Button("强制结束") {
                                Task { await ops.killProcess(sessionId: session.sessionId, pid: proc.pid, force: true) }
                            }
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(AgPalette.red)
                        }
                    }
                }
                Text(proc.command)
                    .font(AgFont.mono(12))
                    .foregroundColor(AgPalette.textPrimary)
                    .lineLimit(2)
            }
        }
    }

    private func diffToneColor(_ tone: DockerDiffTone) -> Color {
        switch tone {
        case .amber: return AgPalette.amber
        case .cyan: return AgPalette.cyan
        case .emerald: return AgPalette.green
        case .neutral: return AgPalette.textMuted
        }
    }

    private func containerRow(_ item: DockerContainerItem) -> some View {
        let pullKey = "\(session.sessionId)|\(item.id)"
        let pullBusy = ops.isPullBusy(for: session.sessionId)
        let busy = ops.busyContainerIds.contains(item.id) || pullBusy
        let running = item.isRunning
        let upd = ops.dockerUpdatesBySession[session.sessionId]?.items.first { status in
            (!item.id.isEmpty && status.containerId == item.id) ||
                (!item.name.isEmpty && status.containerName == item.name)
        }
        let preferredImage = DockerFormat.pickPreferredDockerImage(itemImage: item.image, updateImage: upd?.image)
        let displayImage = DockerFormat.formatDockerImageName(preferredImage)
        let effectiveComposeDir = item.composeDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (upd?.composeDir ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            : item.composeDir.trimmingCharacters(in: .whitespacesAndNewlines)
        let localCreated = (upd?.localCreated ?? "").isEmpty ? item.imageCreated : (upd?.localCreated ?? "")
        let diff = DockerFormat.formatDockerVersionDiff(
            imageStale: item.imageStale,
            localCreated: localCreated,
            remoteCreated: upd?.remoteCreated,
            hasUpdate: upd?.hasUpdate ?? false,
            localTagNewer: upd?.localTagNewer ?? false,
            checkError: upd?.checkError,
            checked: upd != nil
        )

        return AgCard(padding: 12) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Text(item.name.isEmpty ? item.id : item.name)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(AgPalette.textPrimary)
                        .lineLimit(1)
                    AgBadge(
                        text: running ? "运行中" : "已停止",
                        color: running ? AgPalette.green : AgPalette.textMuted
                    )
                    if !diff.label.isEmpty {
                        AgBadge(text: diff.label, color: diffToneColor(diff.tone))
                    }
                    Spacer(minLength: 4)
                    if busy {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
                            .scaleEffect(0.75)
                    }
                }

                if !displayImage.isEmpty {
                    Text(displayImage)
                        .font(AgFont.mono(12))
                        .foregroundColor(AgPalette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if !diff.detail.isEmpty {
                    Text(diff.detail)
                        .font(.system(size: 11.5))
                        .foregroundColor(diffToneColor(diff.tone))
                        .lineLimit(1)
                }
                if !item.ports.isEmpty {
                    Text(item.ports)
                        .font(AgFont.mono(11.5))
                        .foregroundColor(AgPalette.textMuted)
                        .lineLimit(1)
                }

                HStack(spacing: 12) {
                    Button {
                        openLogs(item)
                    } label: {
                        Text(loadingLogsId == item.id ? "加载中" : "日志")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(AgPalette.cyan)
                    }
                    .buttonStyle(.plain)
                    .disabled(loadingLogsId == item.id)

                    Button {
                        Task { await ops.dockerAction(sessionId: session.sessionId, containerId: item.id, action: "restart") }
                    } label: {
                        Text("重启")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(AgPalette.amber)
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)

                    Button {
                        let act = running ? "stop" : "start"
                        Task { await ops.dockerAction(sessionId: session.sessionId, containerId: item.id, action: act) }
                    } label: {
                        Text(running ? "停止" : "启动")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(running ? AgPalette.red : AgPalette.green)
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)

                    if !preferredImage.isEmpty || !effectiveComposeDir.isEmpty {
                        Button {
                            Task {
                                await ops.directPullImage(
                                    sessionId: session.sessionId,
                                    image: preferredImage,
                                    composeDir: effectiveComposeDir,
                                    key: pullKey
                                )
                            }
                        } label: {
                            Text("直接更新")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(AgPalette.textPrimary)
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)

                        Button {
                            Task {
                                await ops.proxyPullImage(
                                    sessionId: session.sessionId,
                                    image: preferredImage,
                                    composeDir: effectiveComposeDir,
                                    key: pullKey
                                )
                            }
                        } label: {
                            Text("代理更新")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(AgPalette.indigoLight)
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                    }

                    Spacer()
                }
                .padding(.top, 2)
            }
        }
    }

    private func openLogs(_ item: DockerContainerItem) {
        loadingLogsId = item.id
        Task {
            let logs = await ops.fetchDockerLogs(sessionId: session.sessionId, containerId: item.id, tail: 120)
            loadingLogsId = nil
            if let logs {
                logsItem = ContainerLogsItem(
                    title: item.name.isEmpty ? item.id : item.name,
                    text: logs.isEmpty ? "无日志" : logs
                )
            }
        }
    }
}

private struct DockerLogsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let text: String
    let onCopy: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .font(AgFont.mono(12))
                    .foregroundColor(AgPalette.textPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
            .background(AgPalette.bg.ignoresSafeArea())
            .navigationTitle("日志 · \(title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                        .foregroundColor(AgPalette.textSecondary)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("复制", action: onCopy)
                        .foregroundColor(AgPalette.cyan)
                }
            }
        }
    }
}
