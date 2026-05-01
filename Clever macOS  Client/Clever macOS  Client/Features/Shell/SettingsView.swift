import SwiftUI

// Settings scene reachable via Cmd-,. Two sections:
//   - About: app version + bundle id + Clever Cloud SDK version.
//   - Account: shows the current OAuth state and a Sign out action.
struct SettingsView: View {
    @Environment(AppCoordinator.self) private var coordinator

    var body: some View {
        TabView {
            aboutTab
                .tabItem { Label("General", systemImage: "info.circle") }
                .padding(20)
                .frame(width: 460, height: 280)

            accountTab
                .tabItem { Label("Account", systemImage: "person.crop.circle") }
                .padding(20)
                .frame(width: 460, height: 280)
        }
    }

    private var aboutTab: some View {
        Form {
            LabeledContent("App", value: "Clever macOS Client")
            LabeledContent("Version", value: appVersion)
            LabeledContent("Build", value: buildNumber)
            LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "—")
            LabeledContent("SDK", value: "Clever Cloud SDK v\(CleverCloudSDK.version)")
        }
        .formStyle(.grouped)
    }

    private var accountTab: some View {
        Form {
            Section {
                LabeledContent(
                    "Status",
                    value: coordinator.isAuthenticated ? "Signed in" : "Signed out"
                )
                if coordinator.isAuthenticated {
                    LabeledContent(
                        "Token",
                        value: coordinator.configuration.accessToken.isEmpty
                            ? "—"
                            : "\(coordinator.configuration.accessToken.prefix(10))…"
                    )
                }
            }
            if coordinator.isAuthenticated {
                Section {
                    Button(role: .destructive) {
                        coordinator.logout()
                    } label: {
                        Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
    }
}
