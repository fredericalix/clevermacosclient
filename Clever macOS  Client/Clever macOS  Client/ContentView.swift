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
    @State private var showingCreateAddon = false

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
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingCreateAddon = true
                } label: {
                    Label("New Add-on", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(appState.selectedOrganization == nil)
                .help("Create a new add-on")
            }
        }
        .sheet(isPresented: $showingCreateAddon) {
            CreateAddonView { created in
                appState.addons.append(created)
                selectedAppId = nil
                selectedAddonId = created.id
                Task { await appState.refreshOrganizationData() }
            }
        }
        .task {
            if appState.organizations.isEmpty {
                await appState.loadOrganizations()
            }
            await refreshSelectedOrgData()
            startPolling()
        }
        .onChange(of: appState.selectedOrganization?.id) { oldValue, newValue in
            // Skip the initial nil → first-org transition; .task already
            // covers the bootstrap fetch. Only react to genuine org switches.
            guard oldValue != nil, oldValue != newValue else { return }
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
        // List selection is keyed off the org id string (the Mac-native
        // pattern). Selecting a CCOrganization directly works on iPad but
        // doesn't reliably propagate inside NavigationSplitView on macOS —
        // the row highlights but the binding never writes back.
        let selectedOrgId = Binding<String?>(
            get: { appState.selectedOrganization?.id },
            set: { newId in
                appState.selectedOrganization = appState.organizations.first { $0.id == newId }
            }
        )

        List(selection: selectedOrgId) {
            Section {
                // Small Clever Cloud wordmark at the top of the sidebar so the
                // brand is present without taking the whole header space. The
                // SVG fill is dark purple — fine on the light sidebar material;
                // we let SwiftUI render it as-is here.
                Image("CleverCloudLogo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                    .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 8, trailing: 12))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
            Section("Organizations") {
                ForEach(appState.organizations) { org in
                    Label {
                        Text(org.name)
                    } icon: {
                        Image(systemName: org.isPersonalSpace ? "person.crop.circle.fill" : "building.2.fill")
                            .foregroundStyle(.tint)
                    }
                    .tag(org.id as String?)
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
        .scrollContentBackground(.hidden)
        .background(.thinMaterial)
    }

    // MARK: - Content (apps + addons)

    @ViewBuilder
    private var content: some View {
        if appState.selectedOrganization == nil {
            ContentUnavailableView(
                "Pick an organization",
                systemImage: "building.2.fill",
                description: Text("Choose your personal space or one of your orgs in the sidebar to see its applications and add-ons.")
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
            ApplicationDetailView(application: app)
                .id(app.id) // ensure tabs reset when switching apps
        } else if let addonId = selectedAddonId, let addon = appState.addons.first(where: { $0.id == addonId }) {
            AddonDetailView(addon: addon)
                .id(addon.id) // ensure tabs reset when switching add-ons
        } else {
            ContentUnavailableView(
                "Pick something to inspect",
                systemImage: "sidebar.squares.right",
                description: Text("Select an application or add-on in the list to see environment variables, deployments, logs and more.")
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
        HStack(spacing: 10) {
            Image(systemName: "globe.americas.fill")
                .font(.body)
                .foregroundStyle(.tint)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.displayName).font(.body)
                if !app.zone.isEmpty {
                    Text(app.zone)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            StatusPill(status: status)
        }
        .frame(minHeight: 36)
    }
}

private struct AddonRow: View {
    let addon: CCAddon

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "cylinder.split.1x2.fill")
                .font(.body)
                .foregroundStyle(.tint)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(addon.displayName).font(.body)
                Text(addon.providerDisplayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
        }
        .frame(minHeight: 36)
    }
}

private struct StatusPill: View {
    let status: String?

    var body: some View {
        if let status {
            if status == "Loading..." {
                HStack(spacing: 4) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("Loading")
                        .font(.caption2.weight(.medium))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.secondary.opacity(0.12), in: Capsule())
                .foregroundStyle(.secondary)
            } else {
                Text(status)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(color(for: status).opacity(0.15), in: Capsule())
                    .foregroundStyle(color(for: status))
                    .lineLimit(1)
            }
        }
    }

    private func color(for status: String) -> Color {
        switch status {
        case "Running": return .green
        case "Deploying": return .orange
        case "Failed", "Error": return .red
        case "Stopped": return .gray
        default: return .secondary
        }
    }
}

#Preview {
    let coordinator = AppCoordinator()
    let state = AppState(cleverCloudSDK: coordinator.cleverCloudSDK)
    return ContentView()
        .environment(coordinator)
        .environment(state)
}
