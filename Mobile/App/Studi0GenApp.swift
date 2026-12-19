import SwiftUI

@main
struct Studi0GenApp: App {
    @StateObject private var store = WorkspaceStore()
    var body: some Scene {
        WindowGroup {
            WorkspaceView().environmentObject(store).preferredColorScheme(.dark).tint(StudioTheme.yellow)
        }
    }
}

struct WorkspaceView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showConnection = false
    init() {
        let appearance = UITabBarAppearance(); appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(StudioTheme.background)
        appearance.stackedLayoutAppearance.normal.iconColor = UIColor(StudioTheme.muted)
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor(StudioTheme.muted)]
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
    var body: some View {
        TabView(selection: $store.selectedTab) {
            shell { StudioView(showConnection: $showConnection) }.tabItem { Label("Studio", systemImage: "sparkles") }.tag(0)
            shell { QueueView() }.tabItem { Label("Queue", systemImage: "square.3.layers.3d") }.tag(1)
                .badge(store.activeJobs.isEmpty ? nil : String(store.activeJobs.count))
            shell { LibraryView() }.tabItem { Label("Library", systemImage: "photo.on.rectangle") }.tag(2)
                .badge(store.unreadResultCount == 0 ? nil : String(store.unreadResultCount))
        }
        .background(StudioTheme.background.ignoresSafeArea(.container))
        .font(StudioTheme.font(14)).foregroundStyle(StudioTheme.ink)
        .sheet(isPresented: $showConnection) { ConnectionView() }
        .onChange(of: store.peer.requiresApproval) { _, required in if required { showConnection = true } }
        .alert("Something needs attention", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: { Text(store.error ?? "") }
        .task { store.activate() }
        .onChange(of: phase) { _, phase in
            if phase == .active { store.activate() }
            else if phase == .background { store.background() }
        }
    }
    private func shell<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles.rectangle.stack").font(.system(size: 22, weight: .light)).foregroundStyle(StudioTheme.yellow)
                    Text("Studi0Gen").font(StudioTheme.font(21, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 6)
                    Button { showConnection = true } label: {
                        HStack(spacing: 7) {
                            Image(systemName: store.connected ? "desktopcomputer" : "desktopcomputer.trianglebadge.exclamationmark")
                            if !typeSize.isAccessibilitySize { Text(store.connected ? "Mac connected" : "Connect Mac").font(StudioTheme.font(10, weight: .medium)).lineLimit(1) }
                        }.padding(.horizontal, 11).padding(.vertical, 10)
                            .foregroundStyle(StudioTheme.yellow)
                            .background(StudioTheme.yellow.opacity(0.09), in: Capsule())
                    }.frame(minWidth: 44, minHeight: 44).accessibilityIdentifier("connection-button")
                        .accessibilityLabel("\(store.stateText). Connection settings")
                }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 18)
                if store.connected && !store.authorized {
                    Button { showConnection = true } label: {
                        Label("Approve Studi0Gen access in Reach on your Mac", systemImage: "lock.shield")
                            .font(StudioTheme.font(11)).padding(12).frame(maxWidth: .infinity)
                            .background(StudioTheme.yellow.opacity(0.08))
                    }
                }
                content()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StudioTheme.background.ignoresSafeArea(.container))
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
