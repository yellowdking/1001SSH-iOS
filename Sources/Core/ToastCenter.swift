import Combine
import Foundation

@MainActor
final class ToastCenter: ObservableObject {
    @Published var toast: ToastMessage? = nil
    private var dismissTask: Task<Void, Never>?

    func show(_ text: String, isError: Bool = false) {
        show(text, level: isError ? .error : .info, durationSeconds: isError ? 4.0 : 2.8)
    }

    func showWarning(_ text: String) {
        show(text, level: .warning, durationSeconds: 6.5)
    }

    func show(_ text: String, level: ToastLevel, durationSeconds: Double = 2.8) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        dismissTask?.cancel()
        let msg = ToastMessage(text: trimmed, level: level)
        toast = msg
        let msgId = msg.id
        let ns = UInt64(max(0.5, durationSeconds) * 1_000_000_000)
        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: ns)
            if !Task.isCancelled, self?.toast?.id == msgId { self?.toast = nil }
        }
    }

    func dismiss(_ id: UUID) {
        if toast?.id == id { toast = nil }
    }
}

@MainActor
final class AppRouter: ObservableObject {
    @Published var selectedTab: AppTab = .servers { didSet { if oldValue != selectedTab { onTabChanged?() } } }
    @Published var isSceneActive: Bool = true
    var onTabChanged: (() -> Void)?
}
