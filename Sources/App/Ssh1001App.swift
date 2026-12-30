import SwiftUI

@main
struct Ssh1001App: App {
    private static let isRunningUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    @StateObject private var app = AppCoordinator()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if !Self.isRunningUnitTests {
            AgPalette.configureGlobalAppearance()
        }
    }

    var body: some Scene {
        WindowGroup {
            if Self.isRunningUnitTests {
                AgPalette.bg.ignoresSafeArea()
            } else {
                AppContent(app: app, lock: app.lock, settingsStore: app.settings)
                    .task { app.bootstrap() }
                    .onChange(of: scenePhase) { nextPhase in
                        app.handleScenePhase(nextPhase)
                    }
            }
        }
    }
}

private struct AppContent: View {
    let app: AppCoordinator
    @ObservedObject var lock: LockStore
    @ObservedObject var settingsStore: SettingsStore

    var body: some View {
        ZStack {
            Ssh1001RootView()
                .injectStores(app)

            if lock.showPrivacyShield {
                PrivacyShieldOverlay(skin: settingsStore.activeSkin)
                    .environmentObject(app)
                    .transition(.opacity)
                    .zIndex(999)
            }
        }
        .preferredColorScheme(settingsStore.activeSkin.isLight ? .light : .dark)
        .animation(.easeOut(duration: 0.15), value: lock.showPrivacyShield)
    }
}

private struct PrivacyShieldOverlay: View {
    let skin: AgSkin

    var body: some View {
        ZStack {
            AgWorkspaceBackgroundView(skin: skin)

            VStack(spacing: 14) {
                AgBrandIcon(size: 58)
                Text("1001SSH")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(AgPalette.textPrimary)
            }
        }
    }
}
