import SwiftUI

// Root of the application detail screen. Owns:
//   - the live `application` value (refreshed from /v2 after configuration changes)
//   - the live `applicationStatus` polled from /instances
//   - the action-button busy flags consumed by `ApplicationHeader`
//   - a transient action message
//
// Subordinate tabs are passed bindings/values they need; they own their
// own state for their domain (env vars, deployments, logs, etc.).
struct ApplicationDetailView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(AppState.self) private var appState

    @State var application: CCApplication

    // Status / actions
    @State private var applicationStatus: String = "Loading..."
    @State private var isStarting = false
    @State private var isStopping = false
    @State private var isRestarting = false
    @State private var isRedeploying = false
    @State private var isRefreshing = false
    @State private var actionMessage: String?

    @State private var selectedTab: Int = 0

    init(application: CCApplication) {
        self._application = State(initialValue: application)
    }

    private var organizationId: String? {
        // Personal-space orgs in this client carry an id like "user_xxx" — that
        // is NOT a real organization in the API and the SDK keys those calls
        // off the `orga_` prefix. Pass nil for personal space so the SDK falls
        // back to /self/...
        guard let id = appState.selectedOrganization?.id, id.hasPrefix("orga_") else {
            return nil
        }
        return id
    }

    var body: some View {
        VStack(spacing: 0) {
            ApplicationHeader(
                application: application,
                applicationStatus: applicationStatus,
                isStarting: isStarting,
                isStopping: isStopping,
                isRestarting: isRestarting,
                isRedeploying: isRedeploying,
                isRefreshing: isRefreshing,
                actionMessage: actionMessage,
                onStart: { Task { await startApplication() } },
                onStop: { Task { await stopApplication() } },
                onRestart: { Task { await restartApplication() } },
                onRedeploy: { Task { await redeployApplication() } },
                onRefresh: { Task { await refreshAll() } }
            )

            TabView(selection: $selectedTab) {
                EnvironmentVariablesTab(application: application, organizationId: organizationId)
                    .tabItem {
                        Label("Environment", systemImage: "lock.fill")
                    }
                    .tag(0)

                ConfigurationTab(
                    application: $application,
                    organizationId: organizationId,
                    onApplicationUpdated: { updated in
                        application = updated
                    }
                )
                .tabItem {
                    Label("Configuration", systemImage: "gear")
                }
                .tag(1)

                MetricsTab(application: application, organizationId: organizationId)
                    .tabItem {
                        Label("Metrics", systemImage: "chart.bar")
                    }
                    .tag(2)

                DeploymentsTab(application: application, organizationId: organizationId)
                    .tabItem {
                        Label("Deployments", systemImage: "arrow.up.circle")
                    }
                    .tag(3)

                LogsTab(application: application, organizationId: organizationId)
                    .tabItem {
                        Label("Logs", systemImage: "doc.text.magnifyingglass")
                    }
                    .tag(4)

                DomainsTab(application: application, organizationId: organizationId)
                    .tabItem {
                        Label("Domains", systemImage: "globe")
                    }
                    .tag(5)

                AdvancedTab(application: application, organizationId: organizationId)
                    .tabItem {
                        Label("Advanced", systemImage: "slider.horizontal.3")
                    }
                    .tag(6)
            }
            .tabViewStyle(.automatic)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(application.name)
        .task(id: application.id) {
            await refreshAll()
        }
    }

    // MARK: - Actions

    private func startApplication() async {
        isStarting = true
        actionMessage = "Starting application..."
        defer { isStarting = false }
        do {
            try await coordinator.cleverCloudSDK.applications.startApplication(
                applicationId: application.id,
                organizationId: organizationId
            )
            actionMessage = "✅ Start request sent"
            try? await Task.sleep(for: .seconds(2))
            await refreshStatus()
            try? await Task.sleep(for: .seconds(3))
            actionMessage = nil
        } catch {
            actionMessage = "❌ Failed to start: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            actionMessage = nil
        }
    }

    private func stopApplication() async {
        isStopping = true
        actionMessage = "Stopping application..."
        defer { isStopping = false }
        do {
            try await coordinator.cleverCloudSDK.applications.stopApplication(
                applicationId: application.id,
                organizationId: organizationId
            )
            actionMessage = "✅ Stop request sent"
            try? await Task.sleep(for: .seconds(2))
            await refreshStatus()
            try? await Task.sleep(for: .seconds(3))
            actionMessage = nil
        } catch {
            actionMessage = "❌ Failed to stop: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            actionMessage = nil
        }
    }

    private func restartApplication() async {
        isRestarting = true
        actionMessage = "Restarting application..."
        defer { isRestarting = false }
        do {
            try await coordinator.cleverCloudSDK.applications.restartApplication(
                applicationId: application.id,
                organizationId: organizationId
            )
            actionMessage = "✅ Restart request sent"
            try? await Task.sleep(for: .seconds(2))
            await refreshStatus()
            try? await Task.sleep(for: .seconds(3))
            actionMessage = nil
        } catch {
            actionMessage = "❌ Failed to restart: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            actionMessage = nil
        }
    }

    private func redeployApplication() async {
        isRedeploying = true
        actionMessage = "Redeploying application..."
        defer { isRedeploying = false }
        do {
            _ = try await coordinator.cleverCloudSDK.deployments.redeployApplication(
                applicationId: application.id,
                organizationId: organizationId
            )
            actionMessage = "✅ Redeploy request sent"
            try? await Task.sleep(for: .seconds(2))
            await refreshStatus()
            try? await Task.sleep(for: .seconds(3))
            actionMessage = nil
        } catch {
            actionMessage = "❌ Failed to redeploy: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            actionMessage = nil
        }
    }

    private func refreshAll() async {
        isRefreshing = true
        defer { isRefreshing = false }
        await refreshApplication()
        await refreshStatus()
    }

    private func refreshApplication() async {
        do {
            let updated = try await coordinator.cleverCloudSDK.applications.getApplication(
                applicationId: application.id
            )
            application = updated
        } catch {
            // Stale data is fine; the row tile in the sidebar will surface errors.
        }
    }

    private func refreshStatus() async {
        do {
            let instances: [CCApplicationInstance]
            if let orgId = organizationId {
                instances = try await coordinator.cleverCloudSDK.applications.getApplicationInstances(
                    applicationId: application.id,
                    organizationId: orgId
                )
            } else {
                instances = try await coordinator.cleverCloudSDK.applications.getApplicationInstances(
                    applicationId: application.id
                )
            }
            applicationStatus = ApplicationStatus.compute(from: instances).description
        } catch {
            applicationStatus = "Unknown"
        }
    }
}
