import SwiftUI
import UIKit

struct OpsHealthTabView: View {
    @EnvironmentObject private var ops: OpsStore
    @EnvironmentObject private var toast: ToastCenter

    let session: SessionInfo
    let onOpenContainers: () -> Void

    @State private var selectedCleanupIds: Set<String> = []
    @State private var showOkItems: Bool = false
    @State private var expandedResultActionId: String? = nil

    private var report: ServerHealthReport? {
        ops.healthReportsBySession[session.sessionId]
    }

    private var isLoading: Bool {
        ops.healthLoadingSessions.contains(session.sessionId)
    }

    private var errorText: String {
        ops.healthErrorBySession[session.sessionId] ?? ""
    }

    private var isCleaning: Bool {
        ops.healthCleaningSessions.contains(session.sessionId)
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
                    alertsCard(alertItems)
                }

                if hasUpdates {
                    updatesReadOnlyCard(rep)
                }

                if !cleanupItems.isEmpty || isCleaning || !lastResults.isEmpty {
                    diskCleanupCard(items: cleanupItems, canMutate: canMutate)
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
                .disabled(isLoading || isCleaning)
            }
        }
    }

    private func alertsCard(_ items: [HealthCheckItem]) -> some View {
        AgCard(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text("异常与提醒 (\(items.count))")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(AgPalette.textPrimary)

                ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                    if idx > 0 {
                        Divider().overlay(AgPalette.border.opacity(0.6))
                    }
                    alertRow(item)
                }
            }
        }
    }

    private func alertRow(_ item: HealthCheckItem) -> some View {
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
                if OpsHealthPolicy.supportsIssueLogCopy(item) {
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

    private func updatesReadOnlyCard(_ rep: ServerHealthReport) -> some View {
        AgCard(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("系统更新")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(AgPalette.textPrimary)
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
                    }
                }
            }
        }
    }

    private func diskCleanupCard(items: [HealthCheckItem], canMutate: Bool) -> some View {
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
                        guard canMutate && !isCleaning else { return }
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
                    .disabled(!canMutate || isCleaning)
                }

                if !items.isEmpty {
                    AgPrimaryButton(
                        title: isCleaning ? "清理中..." : "清理所选 (\(validSelected.count))",
                        isLoading: isCleaning
                    ) {
                        Task {
                            await ops.runSafeHealthCleanup(
                                sessionId: session.sessionId,
                                actionIds: OpsHealthPolicy.filterSafeCleanupActions(validSelected)
                            )
                        }
                    }
                    .disabled(!canMutate || isCleaning || validSelected.isEmpty)
                    .opacity((!canMutate || validSelected.isEmpty) && !isCleaning ? 0.5 : 1.0)
                }

                if isCleaning && !progressList.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(progressList) { ev in
                            let color = ev.status == "done" ? AgPalette.green : (ev.status == "error" ? AgPalette.red : AgPalette.cyan)
                            Text("\(ev.title.isEmpty ? ev.actionId : ev.title) · \(ev.message.isEmpty ? ev.status : ev.message)")
                                .font(.system(size: 12))
                                .foregroundColor(color)
                        }
                    }
                }

                if !isCleaning && !lastResults.isEmpty {
                    Divider().overlay(AgPalette.border.opacity(0.6))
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
