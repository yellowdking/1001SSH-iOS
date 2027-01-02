import SwiftUI
import UIKit

private struct PendingHealthConfirm: Identifiable {
    let id = UUID()
    let actionId: String
    let title: String
    let message: String
    let confirmLabel: String
    let dangerous: Bool
}

struct OpsHealthTabView: View {
    @EnvironmentObject private var ops: OpsStore
    @EnvironmentObject private var toast: ToastCenter

    let session: SessionInfo
    let onOpenContainers: () -> Void

    @State private var selectedCleanupIds: Set<String> = []
    @State private var showOkItems: Bool = false
    @State private var previewExpanded: Bool = false
    @State private var previewFilter: String = "all"
    @State private var expandedResultActionId: String? = nil
    @State private var pendingConfirm: PendingHealthConfirm? = nil

    private var report: ServerHealthReport? {
        ops.healthReportsBySession[session.sessionId]
    }

    private var isLoading: Bool {
        ops.healthLoadingSessions.contains(session.sessionId)
    }

    private var isRefreshingIndex: Bool {
        ops.healthRefreshingIndexSessions.contains(session.sessionId)
    }

    private var errorText: String {
        ops.healthErrorBySession[session.sessionId] ?? ""
    }

    private var busyActionId: String? {
        ops.healthBusyActionBySession[session.sessionId]
    }

    private var isBusy: Bool {
        busyActionId != nil
    }

    private var progressList: [HealthActionProgressEvent] {
        ops.healthProgressBySession[session.sessionId] ?? []
    }

    private var lastResults: [HealthActionResult] {
        ops.healthLastResultsBySession[session.sessionId] ?? []
    }

    private var copyingLogItemId: String? {
        ops.healthCopyingLogItemBySession[session.sessionId]
    }

    private var updatePreview: HealthUpdatePreview? {
        ops.healthUpdatePreviewBySession[session.sessionId]
    }

    private var isPreviewLoading: Bool {
        ops.healthPreviewLoadingSessions.contains(session.sessionId)
    }

    var body: some View {
        Group {
            if isLoading && report == nil {
                VStack {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let rep = report, rep.supported {
                reportScrollView(rep)
            } else {
                emptyOrErrorView(
                    message: report != nil
                        ? "当前系统暂不支持自检"
                        : (errorText.isEmpty ? "尚未获取自检结果" : errorText)
                )
            }
        }
        .onAppear {
            if let rep = report, rep.supported {
                selectedCleanupIds = OpsHealthPolicy.defaultCleanupSelection(from: rep)
            }
        }
        .onChange(of: report?.checkedAt) { _ in
            if let rep = report, rep.supported {
                selectedCleanupIds = OpsHealthPolicy.defaultCleanupSelection(from: rep)
            }
        }
        .onChange(of: lastResults) { results in
            if let failed = results.first(where: { !$0.ok }) {
                expandedResultActionId = failed.actionId
            }
        }
        .alert(
            pendingConfirm?.title ?? "",
            isPresented: Binding(
                get: { pendingConfirm != nil },
                set: { if !$0 { pendingConfirm = nil } }
            ),
            presenting: pendingConfirm
        ) { confirm in
            Button("取消", role: .cancel) { pendingConfirm = nil }
            Button(confirm.confirmLabel, role: confirm.dangerous ? .destructive : nil) {
                let targetId = confirm.actionId
                pendingConfirm = nil
                Task { await ops.runStandaloneHealthAction(sessionId: session.sessionId, actionId: targetId) }
            }
        } message: { confirm in
            Text(confirm.message)
        }
    }

    private func emptyOrErrorView(message: String) -> some View {
        VStack(spacing: 14) {
            Text(message)
                .font(.system(size: 14))
                .foregroundColor(AgPalette.textSecondary)
                .multilineTextAlignment(.center)
            AgSecondaryButton(
                title: isLoading ? "自检中..." : "重新自检",
                icon: "arrow.clockwise",
                tint: AgPalette.cyan,
                isLoading: isLoading
            ) {
                Task { await ops.loadHealthReport(sessionId: session.sessionId) }
            }
            .frame(maxWidth: 160)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func reportScrollView(_ rep: ServerHealthReport) -> some View {
        let alertItems = OpsHealthPolicy.selectAlertItems(from: rep)
        let cleanupItems = OpsHealthPolicy.selectSafeCleanupItems(from: rep)
        let okItems = OpsHealthPolicy.selectOkItems(from: rep)
        let canMutate = rep.isRoot || rep.hasSudoNoPass
        let hasUpdates = rep.totalUpdates > 0 || rep.securityUpdates > 0 || rep.hasKernelUpdate

        return ScrollView {
            VStack(spacing: 12) {
                hostMetaCard(rep)

                if !errorText.isEmpty {
                    AgBanner(text: errorText, color: AgPalette.red)
                }

                if alertItems.isEmpty && !hasUpdates && cleanupItems.isEmpty {
                    AgCard(padding: 12) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(AgPalette.green)
                                .frame(width: 8, height: 8)
                            Text("运行正常")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(AgPalette.textPrimary)
                            Spacer()
                        }
                    }
                }

                if !alertItems.isEmpty {
                    alertsCard(alertItems, canMutate: canMutate)
                }

                if hasUpdates {
                    updatesCard(rep, canMutate: canMutate)
                }

                if !cleanupItems.isEmpty {
                    diskCleanupCard(items: cleanupItems, canMutate: canMutate)
                }

                if isBusy || !lastResults.isEmpty {
                    executionStatusCard
                }

                if !okItems.isEmpty {
                    okItemsCard(okItems)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 24)
        }
    }

    private func hostMetaCard(_ rep: ServerHealthReport) -> some View {
        let permLabel = rep.isRoot ? "root" : (rep.hasSudoNoPass ? "sudo" : "只读权限")
        let permColor = (rep.isRoot || rep.hasSudoNoPass) ? AgPalette.green : AgPalette.amber

        return AgCard(padding: 12) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(rep.osName.isEmpty ? "Linux" : rep.osName)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(AgPalette.textPrimary)
                        .lineLimit(1)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            if !rep.kernel.isEmpty {
                                AgBadge(text: rep.kernel, color: AgPalette.textSecondary)
                            }
                            AgBadge(text: permLabel, color: permColor)
                        }
                    }
                }
                Spacer(minLength: 4)
                Button {
                    AgHaptics.lightTap()
                    Task { await ops.loadHealthReport(sessionId: session.sessionId) }
                } label: {
                    Text(isLoading ? "自检中" : "重新自检")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(AgPalette.cyan)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(AgPalette.cardElevated))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(AgPalette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(isLoading || isBusy)
            }
        }
    }

    private func alertsCard(_ items: [HealthCheckItem], canMutate: Bool) -> some View {
        AgCard(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text("异常与提醒 (\(items.count))")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(AgPalette.textPrimary)

                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    if idx > 0 {
                        Divider().overlay(AgPalette.border.opacity(0.6))
                    }
                    alertRow(item, canMutate: canMutate)
                }
            }
        }
    }

    private func alertRow(_ item: HealthCheckItem, canMutate: Bool) -> some View {
        let dotColor = severityColor(item.severity)
        let copying = copyingLogItemId == item.id

        return HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(AgPalette.textPrimary)
                if !item.statusText.isEmpty {
                    Text(item.statusText)
                        .font(.system(size: 12.5))
                        .foregroundColor(dotColor)
                }
                if !item.detail.isEmpty {
                    Text(item.detail)
                        .font(AgFont.mono(11.5))
                        .foregroundColor(AgPalette.textMuted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                if item.id == "docker_unhealthy" {
                    Button {
                        AgHaptics.lightTap()
                        onOpenContainers()
                    } label: {
                        Text("容器")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AgPalette.cyan)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(AgPalette.cardElevated))
                    }
                    .buttonStyle(.plain)
                }
                if item.id == "reboot_required" && canMutate {
                    Button {
                        AgHaptics.lightTap()
                        pendingConfirm = PendingHealthConfirm(
                            actionId: "reboot_server",
                            title: "重启服务器",
                            message: "确定立即重启？当前连接将中断",
                            confirmLabel: "重启",
                            dangerous: true
                        )
                    } label: {
                        Text("重启服务器")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(AgPalette.red)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(AgPalette.red.opacity(0.12)))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(AgPalette.red.opacity(0.48), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                } else if OpsHealthPolicy.supportsIssueLogCopy(item) {
                    Button {
                        AgHaptics.lightTap()
                        Task {
                            if let logs = await ops.inspectHealthIssueLogs(
                                sessionId: session.sessionId,
                                itemId: item.id,
                                detail: item.detail
                            ) {
                                UIPasteboard.general.string = logs
                                toast.show("已复制异常日志")
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if copying {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
                                    .scaleEffect(0.7)
                            } else {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 11))
                                Text("复制日志")
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                        }
                        .foregroundColor(AgPalette.textPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(AgPalette.cardElevated))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(AgPalette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(copying)
                }
            }
        }
    }

    private func updatesCard(_ rep: ServerHealthReport, canMutate: Bool) -> some View {
        AgCard(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("系统更新")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AgPalette.textPrimary)
                    Spacer()
                    if rep.pkgIndexStale && canMutate {
                        Button(isRefreshingIndex ? "刷新中" : "刷新索引") {
                            AgHaptics.lightTap()
                            Task { await ops.loadHealthReport(sessionId: session.sessionId, deep: true, refreshIndex: true) }
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(AgPalette.cyan)
                        .buttonStyle(.plain)
                        .disabled(isBusy || isRefreshingIndex)
                    }
                    Button {
                        AgHaptics.selectionTick()
                        withAnimation(.easeInOut(duration: 0.16)) {
                            previewExpanded.toggle()
                        }
                        if previewExpanded && updatePreview == nil && !isPreviewLoading {
                            Task { await ops.loadHealthUpdatePreview(sessionId: session.sessionId) }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text(previewExpanded ? "收起" : "预览")
                                .font(.system(size: 12, weight: .medium))
                            Image(systemName: previewExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundColor(AgPalette.textSecondary)
                    }
                    .buttonStyle(.plain)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        if rep.securityUpdates > 0 {
                            AgBadge(text: "安全更新 \(rep.securityUpdates)", color: AgPalette.amber)
                        }
                        if rep.hasKernelUpdate {
                            AgBadge(text: "含内核更新", color: AgPalette.violet)
                        }
                        if rep.totalUpdates > 0 {
                            AgBadge(text: "可更新 \(rep.totalUpdates)", color: AgPalette.cyan)
                        }
                        if rep.pkgIndexStale {
                            AgBadge(text: "索引已旧", color: AgPalette.textMuted)
                        }
                        if !canMutate {
                            AgBadge(text: "只读权限", color: AgPalette.amber)
                        }
                    }
                }

                if previewExpanded {
                    updatePreviewSection
                }

                if canMutate {
                    if rep.securityUpdates > 0 {
                        AgPrimaryButton(
                            title: busyActionId == "upgrade_security" ? "更新中..." : "安全更新",
                            isLoading: busyActionId == "upgrade_security"
                        ) {
                            pendingConfirm = buildUpgradeConfirm(rep, actionId: "upgrade_security")
                        }
                        .disabled(isBusy)
                        .opacity(isBusy && busyActionId != "upgrade_security" ? 0.5 : 1.0)
                    }

                    if rep.hasKernelUpdate || rep.totalUpdates > 0 {
                        HStack(spacing: 8) {
                            if rep.hasKernelUpdate {
                                AgSecondaryButton(
                                    title: busyActionId == "upgrade_kernel" ? "更新中..." : "内核更新",
                                    tint: AgPalette.violet,
                                    isLoading: busyActionId == "upgrade_kernel"
                                ) {
                                    pendingConfirm = buildUpgradeConfirm(rep, actionId: "upgrade_kernel")
                                }
                                .disabled(isBusy)
                                .opacity(isBusy && busyActionId != "upgrade_kernel" ? 0.5 : 1.0)
                            }
                            if rep.totalUpdates > 0 {
                                AgSecondaryButton(
                                    title: busyActionId == "upgrade_all" ? "更新中..." : "全部更新",
                                    tint: AgPalette.textPrimary,
                                    isLoading: busyActionId == "upgrade_all"
                                ) {
                                    pendingConfirm = buildUpgradeConfirm(rep, actionId: "upgrade_all")
                                }
                                .disabled(isBusy)
                                .opacity(isBusy && busyActionId != "upgrade_all" ? 0.5 : 1.0)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var updatePreviewSection: some View {
        if isPreviewLoading && updatePreview == nil {
            HStack {
                Spacer()
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
                    .scaleEffect(0.85)
                Spacer()
            }
            .padding(.vertical, 8)
        } else {
            let pkgs = updatePreview?.packages ?? []
            if pkgs.isEmpty {
                Text("暂无可预览包列表")
                    .font(.system(size: 12))
                    .foregroundColor(AgPalette.textMuted)
            } else {
                let hasSec = pkgs.contains(where: \.security)
                let hasKern = pkgs.contains(where: \.kernel)
                let filtered: [HealthUpdatePreviewItem] = {
                    switch previewFilter {
                    case "security": return pkgs.filter(\.security)
                    case "kernel": return pkgs.filter(\.kernel)
                    default: return pkgs
                    }
                }()
                VStack(alignment: .leading, spacing: 8) {
                    if hasSec || hasKern {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                AgChip(title: "全部 \(pkgs.count)", selected: previewFilter == "all") {
                                    previewFilter = "all"
                                }
                                if hasSec {
                                    AgChip(title: "安全 \(pkgs.filter(\.security).count)", selected: previewFilter == "security") {
                                        previewFilter = "security"
                                    }
                                }
                                if hasKern {
                                    AgChip(title: "内核 \(pkgs.filter(\.kernel).count)", selected: previewFilter == "kernel") {
                                        previewFilter = "kernel"
                                    }
                                }
                            }
                        }
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(filtered) { pkg in
                                HStack(spacing: 6) {
                                    Text(pkg.name)
                                        .font(AgFont.mono(11.5))
                                        .foregroundColor(AgPalette.textPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    if pkg.kernel { AgBadge(text: "内核", color: AgPalette.violet) }
                                    if pkg.security { AgBadge(text: "安全", color: AgPalette.amber) }
                                    if pkg.highImpact && !pkg.kernel { AgBadge(text: "关键", color: AgPalette.red) }
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 180)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(AgPalette.bg))
                }
            }
        }
    }

    private func buildUpgradeConfirm(_ rep: ServerHealthReport, actionId: String) -> PendingHealthConfirm {
        switch actionId {
        case "upgrade_security":
            return PendingHealthConfirm(
                actionId: actionId,
                title: "安全更新",
                message: "安装 \(rep.securityUpdates) 项安全更新（不含内核）",
                confirmLabel: "更新",
                dangerous: false
            )
        case "upgrade_kernel":
            let kernName = rep.kernelUpdatePkg.isEmpty ? "安装最新内核" : rep.kernelUpdatePkg
            return PendingHealthConfirm(
                actionId: actionId,
                title: "内核更新",
                message: "\(kernName)，更新后需重启生效",
                confirmLabel: "更新",
                dangerous: true
            )
        default:
            let msg = rep.hasKernelUpdate
                ? "更新全部 \(rep.totalUpdates) 项软件包（含内核，更新后需重启）"
                : "更新全部 \(rep.totalUpdates) 项软件包"
            return PendingHealthConfirm(
                actionId: "upgrade_all",
                title: "全部更新",
                message: msg,
                confirmLabel: "更新",
                dangerous: rep.hasKernelUpdate
            )
        }
    }

    private func diskCleanupCard(items: [HealthCheckItem], canMutate: Bool) -> some View {
        let cleaning = busyActionId == "cleanup"
        let validSelected = items.filter { selectedCleanupIds.contains($0.actionId) }.map(\.actionId)

        return AgCard(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("磁盘清理")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AgPalette.textPrimary)
                    Spacer()
                    if !canMutate {
                        AgBadge(text: "只读权限", color: AgPalette.amber)
                    }
                }

                ForEach(items) { item in
                    let checked = selectedCleanupIds.contains(item.actionId)
                    let reclaim = OpsHealthPolicy.formatBytes(item.reclaimBytes)
                    Button {
                        guard canMutate && !isBusy else { return }
                        AgHaptics.selectionTick()
                        if checked {
                            selectedCleanupIds.remove(item.actionId)
                        } else {
                            selectedCleanupIds.insert(item.actionId)
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: checked ? "checkmark.square.fill" : "square")
                                .font(.system(size: 17))
                                .foregroundColor(checked ? AgPalette.indigo : AgPalette.textMuted)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(AgPalette.textPrimary)
                                if !item.statusText.isEmpty {
                                    Text(item.statusText)
                                        .font(.system(size: 12))
                                        .foregroundColor(AgPalette.textMuted)
                                }
                            }
                            Spacer()
                            if !reclaim.isEmpty {
                                AgBadge(text: reclaim, color: AgPalette.cyan)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canMutate || isBusy)
                }

                AgPrimaryButton(
                    title: cleaning ? "清理中..." : "清理所选 (\(validSelected.count))",
                    isLoading: cleaning
                ) {
                    Task {
                        await ops.runSafeHealthCleanup(
                            sessionId: session.sessionId,
                            actionIds: OpsHealthPolicy.filterSafeCleanupActions(validSelected)
                        )
                    }
                }
                .disabled(!canMutate || isBusy || validSelected.isEmpty)
                .opacity((!canMutate || validSelected.isEmpty || (isBusy && !cleaning)) ? 0.5 : 1.0)
            }
        }
    }

    private var executionStatusCard: some View {
        AgCard(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                if let activeId = busyActionId {
                    HStack(spacing: 8) {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
                            .scaleEffect(0.8)
                        Text("\(OpsHealthPolicy.actionTitle(activeId))进行中...")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(AgPalette.cyan)
                    }
                    ForEach(progressList) { ev in
                        let color = ev.status == "done" ? AgPalette.green : (ev.status == "error" ? AgPalette.red : AgPalette.cyan)
                        Text("\(ev.title.isEmpty ? ev.actionId : ev.title) · \(ev.message.isEmpty ? ev.status : ev.message)")
                            .font(.system(size: 12))
                            .foregroundColor(color)
                    }
                } else {
                    ForEach(lastResults) { res in
                        let hasLog = !res.output.isEmpty || !res.error.isEmpty
                        let expanded = expandedResultActionId == res.actionId
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("\(res.title.isEmpty ? res.actionId : res.title) · \(res.ok ? "完成" : "失败")")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(res.ok ? AgPalette.green : AgPalette.red)
                                Spacer()
                                if hasLog {
                                    Button(expanded ? "收起" : "详情") {
                                        expandedResultActionId = expanded ? nil : res.actionId
                                    }
                                    .font(.system(size: 11.5))
                                    .foregroundColor(AgPalette.textMuted)
                                    .buttonStyle(.plain)
                                }
                            }
                            if expanded && hasLog {
                                let combined = [res.error, res.output].filter { !$0.isEmpty }.joined(separator: "\n")
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(combined)
                                        .font(AgFont.mono(11))
                                        .foregroundColor(AgPalette.textPrimary)
                                        .textSelection(.enabled)
                                    Button("复制") {
                                        UIPasteboard.general.string = combined
                                        toast.show("已复制")
                                    }
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(AgPalette.cyan)
                                    .buttonStyle(.plain)
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(AgPalette.bg))
                            }
                        }
                    }
                }
            }
        }
    }

    private func okItemsCard(_ items: [HealthCheckItem]) -> some View {
        AgCard(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        showOkItems.toggle()
                    }
                } label: {
                    HStack {
                        Text("正常项 (\(items.count))")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(AgPalette.textSecondary)
                        Spacer()
                        Image(systemName: showOkItems ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(AgPalette.textMuted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showOkItems {
                    ForEach(items) { item in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(AgPalette.green)
                                .frame(width: 6, height: 6)
                            Text(item.title)
                                .font(.system(size: 13))
                                .foregroundColor(AgPalette.textPrimary)
                            Spacer()
                            Text(item.statusText)
                                .font(AgFont.mono(11.5))
                                .foregroundColor(AgPalette.textMuted)
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
    }

    private func severityColor(_ severity: String) -> Color {
        switch severity {
        case "critical": return AgPalette.red
        case "warn": return AgPalette.amber
        case "info": return AgPalette.cyan
        default: return AgPalette.green
        }
    }
}
