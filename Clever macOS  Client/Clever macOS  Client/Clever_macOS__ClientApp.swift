import SwiftUI

@main
struct Clever_macOS__ClientApp: App {

    // App owns the singletons so the WindowGroup and the Settings scene
    // share the same AppCoordinator + AppState. They must exist before the
    // first body evaluation because the window toolbar reads
    // @Environment(AppState.self) immediately on launch.
    @State private var coordinator: AppCoordinator
    @State private var appState: AppState

    init() {
        let coordinator = AppCoordinator()
        _coordinator = State(initialValue: coordinator)
        _appState = State(initialValue: AppState(cleverCloudSDK: coordinator.cleverCloudSDK))
        debugLog("ℹ️ App launching")
    }

    // Clever Cloud brand pink (#A51050). Used by toolbar buttons, progress
    // views, links and selection highlights — system accent still wins for
    // users who override it in System Settings.
    static let brandTint = Color(red: 165 / 255, green: 16 / 255, blue: 80 / 255)

    var body: some Scene {
        // Stable id so window position/size persists across launches.
        WindowGroup(id: "main") {
            coordinator.rootView()
                .environment(coordinator)
                .environment(appState)
                .tint(Self.brandTint)
        }
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
            SidebarCommands()
        }

        Settings {
            SettingsView()
                .environment(coordinator)
                .tint(Self.brandTint)
        }
    }
}
