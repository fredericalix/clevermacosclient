import SwiftUI

// Root of the add-on detail screen. Owns the live `addon` value plus an
// optional fully-loaded `provider` object (the SDK list endpoint returns a
// stub provider — we fetch the full one on appear so the Configuration tab
// can show plan features).
//
// Mirrors the iOS structure with 4 tabs: Environment, Logs, Configuration,
// Metrics. Each subordinate tab owns its own state (env vars, logs buffer,
// metrics, etc.) and is given the addon + organizationId it needs.
//
// The header is small on macOS — provider icon + name + status pill + plan
// info cards + Refresh action — re-using `InfoCard` and `ActionButton` from
// the application detail helpers.
struct AddonDetailView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(AppState.self) private var appState

    @State var addon: CCAddon
    @State private var fullProvider: CCAddonProvider?
    @State private var isRefreshing = false
    @State private var headerError: String?
    @State private var selectedTab: Int = 0

    init(addon: CCAddon) {
        self._addon = State(initialValue: addon)
    }

    private var organizationId: String? {
        // Personal-space orgs in this client carry an id like "user_xxx" — that
        // is NOT a real organization in the API. Pass nil for personal space
        // so the SDK falls back to /self/...
        guard let id = appState.selectedOrganization?.id, id.hasPrefix("orga_") else {
            return nil
        }
        return id
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            TabView(selection: $selectedTab) {
                AddonEnvironmentVariablesTab(addon: addon, organizationId: organizationId)
                    .tabItem { Label("Environment", systemImage: "lock.fill") }
                    .tag(0)

                AddonLogsTab(addon: addon, organizationId: organizationId)
                    .tabItem { Label("Logs", systemImage: "doc.text.magnifyingglass") }
                    .tag(1)

                AddonConfigurationTab(
                    addon: $addon,
                    fullProvider: fullProvider,
                    organizationId: organizationId,
                    onAddonDestroyed: { id in
                        Task { await appState.refreshOrganizationData() }
                        // Selection is owned by ContentView; the next refresh
                        // will drop the row and the detail will fall back to
                        // the empty state automatically.
                        _ = id
                    }
                )
                .tabItem { Label("Configuration", systemImage: "gear") }
                .tag(2)

                AddonMetricsTab(addon: addon, organizationId: organizationId)
                    .tabItem { Label("Metrics", systemImage: "chart.bar") }
                    .tag(3)
            }
            .tabViewStyle(.automatic)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(addon.displayName)
        .task(id: addon.id) {
            await refreshAll()
        }
    }

    // MARK: - Header

    @ViewBuilder
    private var header: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                Text(providerIcon)
                    .font(.system(size: 38))
                VStack(alignment: .leading, spacing: 4) {
                    Text(addon.displayName)
                        .font(.title2)
                        .fontWeight(.bold)
                    Text(addon.provider.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                statusBadge
                ActionButton(
                    title: isRefreshing ? "Refreshing..." : "Refresh",
                    icon: isRefreshing ? "hourglass" : "arrow.clockwise",
                    color: .blue,
                    isLoading: isRefreshing
                ) {
                    Task { await refreshAll() }
                }
            }

            HStack(spacing: 12) {
                InfoCard(
                    icon: "server.rack",
                    title: "Type",
                    value: addon.provider.name,
                    subtitle: addon.plan.name
                )
                InfoCard(
                    icon: "location",
                    title: "Region",
                    value: addon.region.uppercased(),
                    subtitle: "Zone"
                )
                InfoCard(
                    icon: "eurosign.circle",
                    title: "Plan",
                    value: addon.plan.name,
                    subtitle: formatPrice(addon.plan.price)
                )
            }

            if let headerError {
                Text(headerError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
    }

    @ViewBuilder
    private var statusBadge: some View {
        if let status = addon.status {
            HStack(spacing: 6) {
                Circle()
                    .fill(colorForAddonStatus(status))
                    .frame(width: 8, height: 8)
                Text(status.capitalized)
                    .font(.caption)
                    .fontWeight(.medium)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(colorForAddonStatus(status).opacity(0.15), in: Capsule())
        }
    }

    private var providerIcon: String {
        switch addon.provider.id.lowercased() {
        case "postgresql-addon", "postgres":
            return "🐘"
        case "mysql-addon":
            return "🐬"
        case "redis-addon":
            return "🔴"
        case "mongodb-addon", "mongo":
            return "🍃"
        case "elasticsearch-addon":
            return "🔍"
        case "jenkins-addon":
            return "⚙️"
        case "pulsar-addon":
            return "📡"
        case "materia-addon":
            return "🔧"
        default:
            return "📦"
        }
    }

    // MARK: - Refresh

    private func refreshAll() async {
        isRefreshing = true
        defer { isRefreshing = false }
        await refreshAddon()
        await loadProvider()
    }

    private func refreshAddon() async {
        do {
            let updated = try await coordinator.cleverCloudSDK.addons.getAddon(
                addonId: addon.id,
                organizationId: organizationId
            )
            addon = updated
            headerError = nil
        } catch {
            // The list version is stale-friendly; surface the error in the header.
            headerError = "Failed to refresh add-on: \(error.localizedDescription)"
        }
    }

    private func loadProvider() async {
        // The provider on the addon list response is a stub; fetch the full
        // record so the Configuration tab can show plans and features.
        do {
            fullProvider = try await coordinator.cleverCloudSDK.addons.getAddonProvider(
                providerId: addon.provider.id
            )
        } catch {
            fullProvider = nil
        }
    }

    private func formatPrice(_ price: Double) -> String {
        if price == 0 { return "Free" }
        return String(format: "€%.2f/mo", price)
    }
}

// MARK: - Status color helper

func colorForAddonStatus(_ status: String) -> Color {
    switch status.lowercased() {
    case "running", "up":
        return .green
    case "creating", "starting":
        return .orange
    case "stopped", "down":
        return .gray
    case "error", "failed":
        return .red
    default:
        return .blue
    }
}
