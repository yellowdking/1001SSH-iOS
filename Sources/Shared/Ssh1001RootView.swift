import Combine
import SwiftUI
import UIKit

private enum SidebarDestination: Hashable {
    case servers
    case terminal
    case keys
    case tunnels
    case sync
    case settings
}

struct Ssh1001RootView: View {
    @EnvironmentObject private var app: AppCoordinator
    @EnvironmentObject private var lock: LockStore
    @EnvironmentObject private var terminal: TerminalStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var toastCenter: ToastCenter
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var keyboardVisible = false
    @State private var sidebarSelection: SidebarDestination? = .servers
    @State private var detailNavPath = NavigationPath()
    private let idleAutoLockTimer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    private var activeSessionBadgeCount: Int {
        terminal.sessions.filter { session in
            let s = session.status.lowercased()
            return s == "connected" || s == "connecting"
        }.count
    }

    var body: some View {
        let activeSkin = settingsStore.activeSkin
        ZStack(alignment: .top) {
            AgWorkspaceBackgroundView(skin: activeSkin)

            Group {
                if app.isInitializing {
                    SplashLoadingView(skin: activeSkin)
                } else if lock.lockState.locked {
                    VaultLockView()
                } else if horizontalSizeClass == .regular {
                    iPadSplitScaffold
                } else {
                    mainTabScaffold
                }
            }
            .id(activeSkin)

            if let toast = toastCenter.toast {
                FloatingToastBanner(toast: toast) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        toastCenter.dismiss(toast.id)
                    }
                }
                .frame(maxWidth: 460)
                .padding(.top, 8)
                .padding(.horizontal, 16)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(100)
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: toastCenter.toast)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard horizontalSizeClass != .regular else { return }
            let nextVisible = AgKeyboard.overlapHeight(for: note) > 60
            if keyboardVisible != nextVisible {
                keyboardVisible = nextVisible
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            guard horizontalSizeClass != .regular else { return }
            if keyboardVisible {
                keyboardVisible = false
            }
        }
        .background(
            PassiveWindowActivityObserver {
                lock.touchInteraction()
            }
        )
        .onReceive(idleAutoLockTimer) { now in
            guard router.isSceneActive, lock.shouldAutoLock(since: lock.lastInteractionAt, now: now) else { return }
            Task { await lock.lockNow() }
        }
    }

    private var iPadSplitScaffold: some View {
        NavigationSplitView {
            List(selection: $sidebarSelection) {
                Section("导航") {
                    Label("主机", systemImage: "server.rack")
                        .tag(SidebarDestination.servers)
                    HStack {
                        Label("终端", systemImage: "terminal")
                        Spacer()
                        if activeSessionBadgeCount > 0 {
                            Text("\(activeSessionBadgeCount)")
                                .font(AgFont.mono(11, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(AgPalette.indigo))
                        }
                    }
                    .tag(SidebarDestination.terminal)
                    Label("密钥", systemImage: "key.fill")
                        .tag(SidebarDestination.keys)
                    Label("隧道", systemImage: "point.3.connected.trianglepath.dotted")
                        .tag(SidebarDestination.tunnels)
                    Label("多端同步", systemImage: "arrow.triangle.2.circlepath")
                        .tag(SidebarDestination.sync)
                    Label("设置", systemImage: "gearshape")
                        .tag(SidebarDestination.settings)
                }

                if !terminal.sessions.isEmpty {
                    Section("活动会话") {
                        ForEach(terminal.sessions) { session in
                            let isActive = terminal.activeSessionId == session.sessionId && router.selectedTab == .terminal
                            let isOnline = session.isConnected
                            Button {
                                terminal.selectSession(session.sessionId)
                                router.selectedTab = .terminal
                                sidebarSelection = .terminal
                            } label: {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(isOnline ? AgPalette.green : AgPalette.amber)
                                        .frame(width: 7, height: 7)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(session.serverName.isEmpty ? session.host : session.serverName)
                                            .font(.system(size: 13.5, weight: isActive ? .semibold : .medium))
                                            .foregroundColor(AgPalette.textPrimary)
                                            .lineLimit(1)
                                        Text("\(session.username)@\(session.host)")
                                            .font(AgFont.mono(11))
                                            .foregroundColor(AgPalette.textMuted)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(AgPalette.surface)
            .navigationTitle("1001SSH")
        } detail: {
            NavigationStack(path: $detailNavPath) {
                switch sidebarSelection ?? .servers {
                case .servers:
                    ServersView(embedInNavigationStack: false)
                case .terminal:
                    TerminalWorkspaceView()
                        .navigationBarTitleDisplayMode(.inline)
                case .keys:
                    KeyVaultView()
                case .tunnels:
                    TunnelsView()
                case .sync:
                    SyncScreenView()
                case .settings:
                    SettingsView(embedInNavigationStack: false)
                }
            }
        }
        .tint(AgPalette.indigo)
        .onAppear {
            syncSidebarFromRouter(router.selectedTab)
        }
        .onChange(of: router.selectedTab) { tab in
            syncSidebarFromRouter(tab)
        }
        .onChange(of: sidebarSelection) { dest in
            if !detailNavPath.isEmpty {
                detailNavPath = NavigationPath()
            }
            guard let dest else { return }
            switch dest {
            case .servers:
                if router.selectedTab != .servers { router.selectedTab = .servers }
            case .terminal:
                if router.selectedTab != .terminal { router.selectedTab = .terminal }
            case .settings:
                if router.selectedTab != .settings { router.selectedTab = .settings }
            case .keys, .tunnels, .sync:
                break
            }
        }
    }

    private func syncSidebarFromRouter(_ tab: AppTab) {
        let target: SidebarDestination
        switch tab {
        case .servers: target = .servers
        case .terminal: target = .terminal
        case .settings: target = .settings
        }
        if sidebarSelection != target {
            if tab == .servers, let current = sidebarSelection,
               current == .keys || current == .tunnels || current == .sync {
                return
            }
            sidebarSelection = target
        }
    }

    private var mainTabScaffold: some View {
        TabView(selection: $router.selectedTab) {
            ServersView()
                .toolbar(keyboardVisible ? .hidden : .visible, for: .tabBar)
                .tabItem {
                    Label("主机", systemImage: "server.rack")
                }
                .tag(AppTab.servers)

            TerminalWorkspaceView()
                .toolbar(keyboardVisible ? .hidden : .visible, for: .tabBar)
                .tabItem {
                    Label("终端", systemImage: "terminal")
                }
                .badge(activeSessionBadgeCount > 0 ? activeSessionBadgeCount : 0)
                .tag(AppTab.terminal)

            SettingsView()
                .toolbar(keyboardVisible ? .hidden : .visible, for: .tabBar)
                .tabItem {
                    Label("设置", systemImage: "gearshape")
                }
                .tag(AppTab.settings)
        }
        .tint(AgPalette.indigo)
    }
}

private struct SplashLoadingView: View {
    let skin: AgSkin

    var body: some View {
        VStack(spacing: 14) {
            AgBrandIcon(size: 56)
            Text("1001SSH")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(AgPalette.textPrimary)
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: AgPalette.cyan))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AgWorkspaceBackgroundView(skin: skin))
    }
}

private struct FloatingToastBanner: View {
    let toast: ToastMessage
    let onDismiss: () -> Void

    private var accentColor: Color {
        switch toast.level {
        case .error: return AgPalette.red
        case .warning: return AgPalette.amber
        case .info: return AgPalette.cyan
        }
    }

    private var iconName: String {
        switch toast.level {
        case .error: return "xmark.octagon.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .info: return "checkmark.circle.fill"
        }
    }

    var body: some View {
        Button(action: onDismiss) {
            HStack(spacing: 9) {
                Image(systemName: iconName)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundColor(accentColor)

                Text(toast.text)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(AgPalette.textPrimary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AgPalette.cardElevated.opacity(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(accentColor.opacity(0.55), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
    }
}

private final class PassiveActivityGestureRecognizer: UIGestureRecognizer {
    var onActivity: (() -> Void)?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onActivity?()
        state = .failed
    }
}

private struct PassiveWindowActivityObserver: UIViewRepresentable {
    let onActivity: () -> Void

    final class ObserverView: UIView {
        var onActivity: (() -> Void)?
        private weak var attachedWindow: UIWindow?
        private var recognizer: PassiveActivityGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let prev = attachedWindow, let rec = recognizer {
                prev.removeGestureRecognizer(rec)
            }
            attachedWindow = window
            guard let window else {
                recognizer = nil
                return
            }
            let rec = PassiveActivityGestureRecognizer()
            rec.onActivity = { [weak self] in self?.onActivity?() }
            rec.cancelsTouchesInView = false
            rec.delaysTouchesBegan = false
            rec.delaysTouchesEnded = false
            window.addGestureRecognizer(rec)
            recognizer = rec
        }

        deinit {
            if let prev = attachedWindow, let rec = recognizer {
                prev.removeGestureRecognizer(rec)
            }
        }
    }

    func makeUIView(context: Context) -> ObserverView {
        let view = ObserverView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.onActivity = onActivity
        return view
    }

    func updateUIView(_ uiView: ObserverView, context: Context) {
        uiView.onActivity = onActivity
    }
}
