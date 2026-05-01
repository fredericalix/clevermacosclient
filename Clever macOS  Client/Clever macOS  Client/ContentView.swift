import SwiftUI

// Top-level shell. Three-column NavigationSplitView for Mac:
//   sidebar  → list of organisations (personal space first, then orgs)
//   content  → apps + addons of the selected organisation
//   detail   → placeholder until Phase 5 ports ApplicationDetailView
//
// Loads orgs once on first appear, then triggers a data refresh whenever the
// selected org changes. Polling is owned by AppState (status every 15 s,
// data lists every 10 s); the closures we hand to startPolling(_:_:_:) read
// the current values so AppState doesn't have to keep its own copies in sync.
struct ContentView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(AppState.self) private var appState

    @State private var selectedAppId: String?
    @State private var selectedAddonId: String?
    @State private var sidebarSelection: SidebarItem? = .organizations

    enum SidebarItem: Hashable {
        case organizations
        case organization(String)
    }

    enum DetailItem: Hashable {
        case application(String)
        case addon(String)
    }

    var body: some View {
        @Bindable var appState = appState

        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
        } content: {
            content
                .navigationSplitViewColumnWidth(min: 280, ideal: 360)
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await refreshAll() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(appState.isLoading)
            }
        }
        .task {
            if appState.organizations.isEmpty {
                await appState.loadOrganizations()
            }
            await refreshSelectedOrgData()
            startPolling()
        }
        .onChange(of: appState.selectedOrganization?.id) { _, _ in
            Task {
                selectedAppId = nil
                selectedAddonId = nil
                await refreshSelectedOrgData()
            }
        }
        .onDisappear {
            appState.stopPolling()
        }
    }

    // MARK: - Sidebar

    @ViewBuilder
    private var sidebar: some View {
        @Bindable var appState = appState

        List(selection: $appState.selectedOrganization) {
            Section("Organizations") {
                ForEach(appState.organizations) { org in
                    Label(org.name, systemImage: org.isPersonalSpace ? "person.circle" : "building.2")
                        .tag(Optional(org))
                }
            }
            if let error = appState.organizationError {
                Section {
                    Text(error)
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }
            Section {
                Button(role: .destructive) {
                    coordinator.logout()
                } label: {
                    Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .buttonStyle(.borderless)
            }
        }
        .listStyle(.sidebar)
    }

    // MARK: - Content (apps + addons)

    @ViewBuilder
    private var content: some View {
        if appState.selectedOrganization == nil {
            ContentUnavailableView(
                "Select an organization",
                systemImage: "building.2",
                description: Text("Pick an org or your personal space in the sidebar.")
            )
        } else {
            List(selection: $selectedAppId) {
                Section("Applications") {
                    if appState.applications.isEmpty && !appState.isLoading {
                        Text("No applications").foregroundStyle(.secondary)
                    }
                    ForEach(appState.applications) { app in
                        ApplicationRow(
                            app: app,
                            status: appState.applicationStatuses[app.id]
                        )
                        .tag(Optional(app.id))
                    }
                }
                Section("Add-ons") {
                    if appState.addons.isEmpty && !appState.isLoading {
                        Text("No add-ons").foregroundStyle(.secondary)
                    }
                    ForEach(appState.addons) { addon in
                        Button {
                            selectedAddonId = addon.id
                            selectedAppId = nil
                        } label: {
                            AddonRow(addon: addon)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if let error = appState.errorMessage ?? appState.addonError {
                    Section {
                        Text(error).foregroundStyle(.red).font(.caption)
                    }
                }
            }
        }
    }

    // MARK: - Detail

    @ViewBuilder
    private var detail: some View {
        if let appId = selectedAppId, let app = appState.applications.first(where: { $0.id == appId }) {
            ApplicationDetailPlaceholder(app: app, status: appState.applicationStatuses[app.id])
        } else if let addonId = selectedAddonId, let addon = appState.addons.first(where: { $0.id == addonId }) {
            AddonDetailPlaceholder(addon: addon)
        } else {
            ContentUnavailableView(
                "No selection",
                systemImage: "square.dashed",
                description: Text("Select an application or add-on to see details.")
            )
        }
    }

    // MARK: - Helpers

    private func startPolling() {
        appState.startPolling(
            applicationsProvider: { appState.applications },
            organizationIdProvider: { appState.selectedOrganization?.id },
            dataRefreshTick: {
                Task {
                    await appState.refreshOrganizationData()
                }
            }
        )
    }

    private func refreshSelectedOrgData() async {
        guard appState.selectedOrganization != nil else { return }
        await appState.refreshOrganizationData()
    }

    private func refreshAll() async {
        await appState.loadOrganizations()
        await refreshSelectedOrgData()
        await appState.refreshApplicationStatuses()
    }
}

// MARK: - Rows

private struct ApplicationRow: View {
    let app: CCApplication
    let status: String?

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.displayName).font(.body)
                if !app.zone.isEmpty {
                    Text(app.zone).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let status, status != "Loading..." {
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var statusColor: Color {
        switch status {
        case "Running": return .green
        case "Deploying": return .orange
        case "Failed", "Error": return .red
        case "Stopped": return .gray
        default: return .secondary
        }
    }
}

private struct AddonRow: View {
    let addon: CCAddon

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "cylinder.split.1x2")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(addon.displayName).font(.body)
                Text(addon.providerDisplayName).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

// MARK: - Detail placeholders (replaced in Phases 5/7)

private struct ApplicationDetailPlaceholder: View {
    let app: CCApplication
    let status: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(app.displayName).font(.largeTitle).bold()
            if let description = app.description, !description.isEmpty {
                Text(description).foregroundStyle(.secondary)
            }
            if let status {
                Label(status, systemImage: "circle.fill")
                    .foregroundStyle(.tint)
            }
            Divider()
            Text("Application detail will arrive in Phase 5.")
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
    }
}

private struct AddonDetailPlaceholder: View {
    let addon: CCAddon

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(addon.displayName).font(.largeTitle).bold()
            Text(addon.providerDisplayName).foregroundStyle(.secondary)
            Divider()
            Text("Add-on detail will arrive in Phase 7.")
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
    }
}

#Preview {
    let coordinator = AppCoordinator()
    let state = AppState(cleverCloudSDK: coordinator.cleverCloudSDK)
    return ContentView()
        .environment(coordinator)
        .environment(state)
}
