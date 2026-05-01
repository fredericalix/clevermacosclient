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
    @State private var coordinator = AppCoordinator()
    @State private var appState: AppState?

    var body: some View {
        Group {
            if let appState {
                coordinator.rootView()
                    .environment(coordinator)
                    .environment(appState)
            } else {
                coordinator.rootView()
                    .environment(coordinator)
            }
        }
        .onAppear {
            if appState == nil {
                appState = AppState(cleverCloudSDK: coordinator.cleverCloudSDK)
            }
        }
    }
}
