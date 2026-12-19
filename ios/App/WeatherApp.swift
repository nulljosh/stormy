import SwiftUI

@main
struct WeatherApp: App {
    @State private var store = Store()
    var body: some Scene {
        WindowGroup { RootView().environment(store) }
        #if os(macOS)
        .defaultSize(width: 980, height: 720)
        #endif
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ObservedObject private var pro = ProStore.shared
    // `-openList YES` starts on the list of cities, for tests.
    @State private var column: NavigationSplitViewColumn = UserDefaults.standard.bool(forKey: "openList") ? .sidebar : .detail

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $column) {
            Sidebar(column: $column)
        } detail: {
            ForecastView()
        }
        .proPlans($pro.showingPlans)
        .task(id: store.selectedID) { await store.load() }
        .onChange(of: phase) { _, p in if p == .active { Task { await store.refreshIfStale() } } }
        .onChange(of: column) { _, c in
            // Back to the list on iPhone: clear the pick so tapping the same city again navigates.
            if c == .sidebar, sizeClass == .compact { store.selectedID = nil }
        }
        #if os(macOS)
        .frame(minWidth: 720, minHeight: 520)
        #endif
    }
}
