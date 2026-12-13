import SwiftUI

struct DockerUpdatePopupView: View {
    let summary: DockerUpdateSummary
    let updatingImage: String?
    let onUpdateDirect: (DockerContainerUpdateStatus) -> Void
    let onUpdateProxy: (DockerContainerUpdateStatus) -> Void
    let onOpenContainers: () -> Void
    let onDismiss: () -> Void

    private var outdatedItems: [DockerContainerUpdateStatus] {
        summary.items.filter { $0.hasUpdate || $0.localTagNewer }
    }

    private var isBusy: Bool {
        updatingImage != nil
    }

    var body: some View {
        let hasUpdates = summary.updatableCount > 0 && !outdatedItems.isEmpty
        let accent = hasUpdates ? AgPalette.amber : AgPalette.green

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
                .font(.caption.weight(.semibold))
                .foregroundColor(AgPalette.textPrimary)
                .lineLimit(1)

                Spacer(minLength: 4)

                Button(action: onOpenContainers) {
                    Text("容器")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(AgPalette.cyan)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(AgPalette.cyan.opacity(0.14))
                                .overlay(Capsule(style: .continuous).stroke(AgPalette.cyan.opacity(0.35), lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(AgPalette.textMuted)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭")
            }

            if hasUpdates {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(outdatedItems.prefix(8)) { item in
                            let diff = DockerFormat.formatDockerVersionDiff(
                                imageStale: item.localTagNewer,
                                localCreated: item.localCreated,
                                remoteCreated: item.remoteCreated,
                                hasUpdate: item.hasUpdate,
                                localTagNewer: item.localTagNewer,
                                checkError: item.checkError,
                                checked: true
                            )
                            let targetKey = item.image.isEmpty ? item.composeDir : item.image
                            let isThisBusy = !targetKey.isEmpty && updatingImage == targetKey

                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.containerName.isEmpty ? String(item.containerId.prefix(12)) : item.containerName)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(AgPalette.textPrimary)
                                        .lineLimit(1)

                                    Text(DockerFormat.formatDockerImageName(item.image))
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundColor(AgPalette.textSecondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)

                                    if !diff.detail.isEmpty {
                                        Text(diff.detail)
                                            .font(.caption2)
                                            .foregroundColor(AgPalette.amber)
                                            .lineLimit(1)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                HStack(spacing: 6) {
                                    if isThisBusy {
                                        ProgressView()
                                            .controlSize(.mini)
                                            .tint(AgPalette.cyan)
                                    } else {
                                        Button {
                                            onUpdateDirect(item)
                                        } label: {
                                            Text("直接")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundColor(AgPalette.textPrimary)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 5)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                        .fill(AgPalette.cardElevated)
                                                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(AgPalette.border, lineWidth: 1))
                                                )
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(isBusy)

                                        Button {
                                            onUpdateProxy(item)
                                        } label: {
                                            Text("代理")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundColor(AgPalette.cyan)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 5)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                        .fill(AgPalette.cyan.opacity(0.14))
                                                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(AgPalette.cyan.opacity(0.4), lineWidth: 1))
                                                )
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(isBusy)
                                    }
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AgPalette.cardElevated.opacity(0.82))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AgPalette.border.opacity(0.75), lineWidth: 1))
                            )
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: 420)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AgPalette.card.opacity(0.96))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(accent.opacity(0.45), lineWidth: 1)
                )
        )
        .shadow(color: .black.opacity(0.14), radius: 12, y: 4)
    }
}
