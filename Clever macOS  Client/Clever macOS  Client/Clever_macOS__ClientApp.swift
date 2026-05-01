import SwiftUI

@main
struct Clever_macOS__ClientApp: App {

    init() {
        debugLog("ℹ️ App launching")
    }

    var body: some Scene {
        WindowGroup {
            AppRootView()
        }
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
            SidebarCommands()
        }
    }
}

struct AppRootView: View {
    // Both must exist before the first body evaluation: the window's toolbar
    // is built immediately and reads @Environment(AppState.self) from inside
    // ContentView. A lazy `appState = nil + create in onAppear` lookup
    // assertion-fails in SwiftUICore on launch.
    @State private var coordinator: AppCoordinator
    @State private var appState: AppState

    init() {
        let coordinator = AppCoordinator()
        _coordinator = State(initialValue: coordinator)
        _appState = State(initialValue: AppState(cleverCloudSDK: coordinator.cleverCloudSDK))
    }

    var body: some View {
        coordinator.rootView()
            .environment(coordinator)
            .environment(appState)
    }
}
