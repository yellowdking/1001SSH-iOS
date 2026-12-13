import SwiftUI
import UIKit

extension Notification.Name {
    static let agSkinDidChange = Notification.Name("com.ssh1001.ios.skinDidChange")
}

enum AgSkin: String, CaseIterable, Codable, Sendable {
    case jadeIce = "jade_ice"

    var label: String { "如玉似冰" }
    var isLight: Bool { true }

    var swatchColors: (bg: Color, primary: Color, accent: Color) {
        let p = AgPalette.tokens(for: self)
        return (p.bg, p.indigo, p.cyan)
    }

    static func from(_ raw: String?) -> AgSkin {
        .jadeIce
    }

    init(from decoder: Decoder) throws {
        self = .jadeIce
    }
}

struct AgSkinTokens: Sendable {
    let bg: Color
    let surface: Color
    let card: Color
    let cardElevated: Color
    let border: Color
    let borderStrong: Color
    let cyan: Color
    let indigo: Color
    let green: Color
    let amber: Color
    let red: Color
    let violet: Color
    let indigoLight: Color
    let textPrimary: Color
    let textSecondary: Color
    let textMuted: Color

    let uiBg: UIColor
    let uiSurface: UIColor
    let uiCard: UIColor
    let uiCardElevated: UIColor
    let uiCyan: UIColor
    let uiIndigo: UIColor
    let uiIndigoLight: UIColor
    let uiAmber: UIColor
    let uiTextPrimary: UIColor
    let uiTextSecondary: UIColor
    let uiTextMuted: UIColor
    let uiBarShadow: UIColor
}

enum AgPalette {
    private static let skinLock = NSLock()
    private static var _currentSkin: AgSkin = .jadeIce

    static var currentSkin: AgSkin {
        skinLock.lock()
        defer { skinLock.unlock() }
        return _currentSkin
    }

    static func setCurrentSkinValue(_ skin: AgSkin) {
        skinLock.lock()
        _currentSkin = skin
        skinLock.unlock()
    }

    @MainActor
    static func applySkin(_ skin: AgSkin) {
        let changed: Bool = {
            skinLock.lock()
            defer { skinLock.unlock() }
            if _currentSkin == skin { return false }
            _currentSkin = skin
            return true
        }()
        let isRunningUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if !isRunningUnitTests {
            configureGlobalAppearance()
            refreshOpenWindowBars()
        }
        if changed {
            NotificationCenter.default.post(name: .agSkinDidChange, object: skin)
        }
    }

    private static func rgbColor(_ hex: UInt32, alpha: Double = 1.0) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }

    private static func uiRGB(_ hex: UInt32, alpha: CGFloat = 1.0) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: alpha
        )
    }

    // Unified "如玉似冰" frosted light grayscale-jade palette matching Desktop & Android 1001SSH
    private static let jadeIceTokens = AgSkinTokens(
        bg: rgbColor(0xC6D0D2),
        surface: rgbColor(0xBAC5C8),
        card: rgbColor(0xD2DBDD),
        cardElevated: rgbColor(0xDBE3E5),
        border: rgbColor(0xA0B0B4),
        borderStrong: rgbColor(0x86999E),
        cyan: rgbColor(0x1E5C8A),
        indigo: rgbColor(0x1A6E72),
        green: rgbColor(0x166E54),
        amber: rgbColor(0x9E5610),
        red: rgbColor(0xB82334),
        violet: rgbColor(0x4B5E94),
        indigoLight: rgbColor(0x267E86),
        textPrimary: rgbColor(0x132024),
        textSecondary: rgbColor(0x3E5258),
        textMuted: rgbColor(0x5B7076),
        uiBg: uiRGB(0xC6D0D2),
        uiSurface: uiRGB(0xBAC5C8),
        uiCard: uiRGB(0xD2DBDD),
        uiCardElevated: uiRGB(0xDBE3E5),
        uiCyan: uiRGB(0x1E5C8A),
        uiIndigo: uiRGB(0x1A6E72),
        uiIndigoLight: uiRGB(0x267E86),
        uiAmber: uiRGB(0x9E5610),
        uiTextPrimary: uiRGB(0x132024),
        uiTextSecondary: uiRGB(0x3E5258),
        uiTextMuted: uiRGB(0x5B7076),
        uiBarShadow: uiRGB(0x86999E, alpha: 0.45)
    )

    static func tokens(for skin: AgSkin = .jadeIce) -> AgSkinTokens {
        jadeIceTokens
    }

    private static var activeTokens: AgSkinTokens {
        jadeIceTokens
    }

    static var bg: Color { activeTokens.bg }
    static var surface: Color { activeTokens.surface }
    static var card: Color { activeTokens.card }
    static var cardElevated: Color { activeTokens.cardElevated }
    static var border: Color { activeTokens.border }
    static var borderStrong: Color { activeTokens.borderStrong }
    static var cyan: Color { activeTokens.cyan }
    static var indigo: Color { activeTokens.indigo }
    static var green: Color { activeTokens.green }
    static var amber: Color { activeTokens.amber }
    static var red: Color { activeTokens.red }
    static var violet: Color { activeTokens.violet }
    static var indigoLight: Color { activeTokens.indigoLight }
    static var textPrimary: Color { activeTokens.textPrimary }
    static var textSecondary: Color { activeTokens.textSecondary }
    static var textMuted: Color { activeTokens.textMuted }

    static var uiBg: UIColor { activeTokens.uiBg }
    static var uiSurface: UIColor { activeTokens.uiSurface }
    static var uiCard: UIColor { activeTokens.uiCard }
    static var uiCardElevated: UIColor { activeTokens.uiCardElevated }
    static var uiCyan: UIColor { activeTokens.uiCyan }
    static var uiIndigo: UIColor { activeTokens.uiIndigo }
    static var uiIndigoLight: UIColor { activeTokens.uiIndigoLight }
    static var uiAmber: UIColor { activeTokens.uiAmber }
    static var uiTextPrimary: UIColor { activeTokens.uiTextPrimary }
    static var uiTextSecondary: UIColor { activeTokens.uiTextSecondary }
    static var uiTextMuted: UIColor { activeTokens.uiTextMuted }

    static let serverColorSwatches: [String] = [
        "#1A6E72",
        "#1E5C8A",
        "#166E54",
        "#9E5610",
        "#B82334",
        "#9B3874",
        "#4B5E94",
        "#115B69"
    ]

    static func colorFromHex(_ raw: String, fallback: Color = indigo) -> Color {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else {
            return fallback
        }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }

    static func buildBarAppearances(for skin: AgSkin = currentSkin) -> (UINavigationBarAppearance, UITabBarAppearance) {
        let tok = tokens(for: skin)
        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = tok.uiSurface
        navAppearance.shadowColor = tok.uiBarShadow
        navAppearance.titleTextAttributes = [.foregroundColor: tok.uiTextPrimary]
        navAppearance.largeTitleTextAttributes = navAppearance.titleTextAttributes

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = tok.uiSurface
        tabAppearance.shadowColor = tok.uiBarShadow
        let selectedTabColor = tok.uiIndigo
        let layouts = [
            tabAppearance.stackedLayoutAppearance,
            tabAppearance.inlineLayoutAppearance,
            tabAppearance.compactInlineLayoutAppearance
        ]
        for item in layouts {
            item.normal.iconColor = tok.uiTextMuted
            item.normal.titleTextAttributes = [.foregroundColor: tok.uiTextMuted]
            item.selected.iconColor = selectedTabColor
            item.selected.titleTextAttributes = [.foregroundColor: selectedTabColor]
            item.normal.badgeBackgroundColor = tok.uiIndigo
            item.selected.badgeBackgroundColor = tok.uiIndigo
        }
        return (navAppearance, tabAppearance)
    }

    static func configureGlobalAppearance() {
        let skin = currentSkin
        let tok = tokens(for: skin)
        let (navAppearance, tabAppearance) = buildBarAppearances(for: skin)

        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
        UINavigationBar.appearance().tintColor = tok.uiCyan

        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance
        UITabBar.appearance().tintColor = tok.uiIndigo
        UITextView.appearance().backgroundColor = .clear
    }

    @MainActor
    private static func refreshOpenWindowBars() {
        let skin = currentSkin
        let tok = tokens(for: skin)
        let (navAppearance, tabAppearance) = buildBarAppearances(for: skin)

        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = .light
                updateBarsRecursively(
                    in: window,
                    navAppearance: navAppearance,
                    navTint: tok.uiCyan,
                    tabAppearance: tabAppearance,
                    tabTint: tok.uiIndigo
                )
            }
        }
    }

    @MainActor
    private static func updateBarsRecursively(
        in view: UIView,
        navAppearance: UINavigationBarAppearance,
        navTint: UIColor,
        tabAppearance: UITabBarAppearance,
        tabTint: UIColor
    ) {
        if let navBar = view as? UINavigationBar {
            navBar.standardAppearance = navAppearance
            navBar.scrollEdgeAppearance = navAppearance
            navBar.compactAppearance = navAppearance
            navBar.tintColor = navTint
            navBar.setNeedsLayout()
        } else if let tabBar = view as? UITabBar {
            tabBar.standardAppearance = tabAppearance
            tabBar.scrollEdgeAppearance = tabAppearance
            tabBar.tintColor = tabTint
            tabBar.setNeedsLayout()
        }
        for sub in view.subviews {
            updateBarsRecursively(
                in: sub,
                navAppearance: navAppearance,
                navTint: navTint,
                tabAppearance: tabAppearance,
                tabTint: tabTint
            )
        }
    }
}

struct AgWorkspaceBackgroundView: View {
    let skin: AgSkin

    init(skin: AgSkin = AgPalette.currentSkin) {
        self.skin = skin
    }

    var body: some View {
        AgPalette.tokens(for: skin).bg
            .ignoresSafeArea()
    }
}

extension View {
    func agWorkspaceBackground(skin: AgSkin = AgPalette.currentSkin) -> some View {
        background(AgWorkspaceBackgroundView(skin: skin))
    }
}

enum AgFont {
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

enum AgHaptics {
    static func lightTap() {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.impactOccurred()
    }

    static func selectionTick() {
        let gen = UISelectionFeedbackGenerator()
        gen.selectionChanged()
    }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(type)
    }
}

enum AgKeyboard {
    @MainActor
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// Computes bottom keyboard overlap in window coordinates, ignoring floating/undocked iPad keyboards.
    @MainActor
    static func overlapHeight(for notification: Notification) -> CGFloat {
        guard let endFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else {
            return 0
        }
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
        if let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.flatMap(\.windows).first {
            let localEnd = window.convert(endFrame, from: window.screen.coordinateSpace)
            return dockedOverlapHeight(localKeyboardFrame: localEnd, containerBounds: window.bounds)
        }
        if let screen = scenes.first?.screen {
            return dockedOverlapHeight(localKeyboardFrame: endFrame, containerBounds: screen.bounds)
        }
        return 0
    }

    nonisolated static func dockedOverlapHeight(localKeyboardFrame: CGRect, containerBounds: CGRect) -> CGFloat {
        guard localKeyboardFrame.height > 0,
              localKeyboardFrame.width >= containerBounds.width - 24,
              localKeyboardFrame.maxY >= containerBounds.maxY - 24 else {
            return 0
        }
        return max(0, containerBounds.maxY - localKeyboardFrame.minY)
    }
}
