import SwiftUI
import UIKit

enum AgDevice {
    @MainActor
    static var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    @MainActor
    static var defaultDeviceLabel: String {
        isPad ? "iPad" : "iPhone"
    }
}

/// Constrains wide regular-width (iPad) form and settings content to a readable measure while filling compact width cleanly.
struct AgReadableContainer<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    var maxWidth: CGFloat = 860
    private let content: Content

    init(maxWidth: CGFloat = 860, @ViewBuilder content: () -> Content) {
        self.maxWidth = maxWidth
        self.content = content()
    }

    var body: some View {
        if horizontalSizeClass == .regular {
            content
                .frame(maxWidth: maxWidth)
                .frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}

extension View {
    @ViewBuilder
    func agAdaptiveSheet(wide: Bool = true) -> some View {
        if #available(iOS 18.0, *) {
            if wide {
                self.presentationSizing(.page)
            } else {
                self.presentationSizing(.form)
            }
        } else {
            self
        }
    }

    /// Uses medium/large detents that resize cleanly on iPhone while opening at full modal height on iPad.
    @MainActor
    @ViewBuilder
    func agCompactDetents(_ detents: Set<PresentationDetent> = [.medium, .large]) -> some View {
        if AgDevice.isPad {
            self
        } else {
            self
                .presentationDetents(detents)
                .presentationDragIndicator(.visible)
        }
    }
}
