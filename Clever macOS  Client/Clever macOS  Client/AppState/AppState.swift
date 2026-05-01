import Foundation
import SwiftUI
import Observation

// Single source of truth for shared app data. Owns:
//   - the org/app/addon lists the sidebar reads from,
//   - the per-app status map the rows render,
//   - the polling system (apps lists every 10 s, statuses every 15 s).
//
// Lives in the SwiftUI environment as `@Environment(AppState.self)` so it
// survives view recreations during NavigationSplitView layout (an iPad bug
// also worth respecting on Mac because the same effect happens when the
// sidebar collapses or the window restores).
//
// All long-running work is owned by Tasks stored on the instance. stopPolling
// cancels them; the deinit cancels them again as a safety net so a forgotten
// view never leaks a polling loop or an SSE stream.
@MainActor
@Observable
final class AppState {

    // MARK: - Shared data

    var organizations: [CCOrganization] = []
    var selectedOrganization: CCOrganization?
    var applications: [CCApplication] = []
    var addons: [CCAddon] = []
    var addonProviders: [CCAddonProvider] = []
    var applicationStatuses: [String: String] = [:]

    // MARK: - UI state

    var isLoading = false
    var errorMessage: String?
    var organizationError: String?
    var addonError: String?

    // MARK: - Polling diagnostics

    var isPollingActive = false
    var lastEventReceived: String = "None"
    var eventSystemMode: String = "Disconnected"
    let pollingInterval: TimeInterval = 15
    let dataRefreshInterval: TimeInterval = 10

    // MARK: - SDK

    let cleverCloudSDK: CleverCloudSDK

    // MARK: - Polling task handles

    private var statusPollingTask: Task<Void, Never>?
    private var dataRefreshTask: Task<Void, Never>?
    private var eventsTask: Task<Void, Never>?
    private var connectionStateTask: Task<Void, Never>?

    // Closures owned by the calling view so AppState doesn't have to track
    // every transient piece of UI state.
    private var applicationsProvider: (@MainActor () -> [CCApplication])?
    private var organizationIdProvider: (@MainActor () -> String?)?
    private var dataRefreshTick: (@MainActor () -> Void)?

    init(cleverCloudSDK: CleverCloudSDK) {
        self.cleverCloudSDK = cleverCloudSDK
    }

    // MARK: - Data loading

    func loadOrganizations() async {
        organizationError = nil
        isLoading = true
        defer { isLoading = false }
        do {
            let orgs = try await cleverCloudSDK.organizations.getAllOrganizations()
            organizations = orgs
            if selectedOrganization == nil, let first = orgs.first {
                selectedOrganization = first
            }
        } catch {
            organizationError = error.localizedDescription
        }
    }

    func loadApplications() async {
        guard let org = selectedOrganization else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let apps: [CCApplication]
            if org.id.hasPrefix("orga_") {
                apps = try await cleverCloudSDK.applications.getApplications(forOrganization: org.id)
            } else {
                apps = try await cleverCloudSDK.applications.getApplications()
            }
            applications = apps
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadAddons() async {
        guard let org = selectedOrganization else { return }
        addonError = nil
        do {
            let result: [CCAddon]
            if org.id.hasPrefix("orga_") {
                result = try await cleverCloudSDK.addons.getAddons(forOrganization: org.id)
            } else {
                result = try await cleverCloudSDK.addons.getUserAddons()
            }
            addons = result
        } catch {
            addonError = error.localizedDescription
        }
    }

    func refreshOrganizationData() async {
        await loadApplications()
        await loadAddons()
    }

    // MARK: - Polling

    func startPolling(
        applicationsProvider: @escaping @MainActor () -> [CCApplication],
        organizationIdProvider: @escaping @MainActor () -> String?,
        dataRefreshTick: @escaping @MainActor () -> Void
    ) {
        // Always refresh closures so they point at the latest backing state
        // (view identity changes can otherwise pin us to stale captures).
        self.applicationsProvider = applicationsProvider
        self.organizationIdProvider = organizationIdProvider
        self.dataRefreshTick = dataRefreshTick

        guard statusPollingTask == nil else { return }

        debugLog("🔄 Starting polling system")
        cleverCloudSDK.events.connect()

        let events = cleverCloudSDK.events.events
        eventsTask = Task { [weak self] in
            for await event in events {
                guard let self else { return }
                self.handlePlatformEvent(event)
            }
        }

        let connectionStates = cleverCloudSDK.events.connectionStates
        connectionStateTask = Task { [weak self] in
            for await state in connectionStates {
                guard let self else { return }
                self.handleConnectionStateChange(state)
            }
        }

        Task { [weak self] in
            await self?.refreshApplicationStatuses()
        }

        let statusStream = AsyncTimer(every: .seconds(pollingInterval)).stream
        statusPollingTask = Task { [weak self] in
            for await _ in statusStream {
                guard let self else { return }
                if Task.isCancelled { return }
                await self.refreshApplicationStatuses()
            }
        }

        let refreshStream = AsyncTimer(every: .seconds(dataRefreshInterval)).stream
        dataRefreshTask = Task { [weak self] in
            for await _ in refreshStream {
                guard let self else { return }
                if Task.isCancelled { return }
                self.dataRefreshTick?()
            }
        }
    }

    func stopPolling() {
        guard statusPollingTask != nil || dataRefreshTask != nil else { return }
        debugLog("🛑 Stopping polling system")
        cleverCloudSDK.events.disconnect()
        statusPollingTask?.cancel(); statusPollingTask = nil
        dataRefreshTask?.cancel(); dataRefreshTask = nil
        eventsTask?.cancel(); eventsTask = nil
        connectionStateTask?.cancel(); connectionStateTask = nil
        isPollingActive = false
        eventSystemMode = "Disconnected"
    }

    func refreshApplicationStatuses() async {
        let apps = applicationsProvider?() ?? applications
        guard !apps.isEmpty else { return }
        let orgId = organizationIdProvider?() ?? selectedOrganization?.id
        let sdk = cleverCloudSDK

        for app in apps where applicationStatuses[app.id] == nil {
            applicationStatuses[app.id] = "Loading..."
        }

        // Fetch all status calls in parallel — the previous 200ms-per-app
        // stagger turned an 8-app refresh into a ~1.6s wait before the last
        // task even dispatched. URLSession + the Clever Cloud API handle 8
        // concurrent GETs without trouble.
        await withTaskGroup(of: (String, String).self) { group in
            for app in apps {
                let appId = app.id
                group.addTask {
                    do {
                        let instances: [CCApplicationInstance]
                        if let orgId, orgId.hasPrefix("orga_") {
                            instances = try await sdk.applications.getApplicationInstances(applicationId: appId, organizationId: orgId)
                        } else {
                            instances = try await sdk.applications.getApplicationInstances(applicationId: appId)
                        }
                        return (appId, ApplicationStatus.compute(from: instances).description)
                    } catch {
                        return (appId, "Error")
                    }
                }
            }
            for await (appId, status) in group {
                applicationStatuses[appId] = status
            }
        }
    }

    private func handleConnectionStateChange(_ state: CCConnectionState) {
        switch state {
        case .disconnected:
            isPollingActive = false
            eventSystemMode = "Disconnected"
        case .polling:
            isPollingActive = true
            eventSystemMode = "Polling Active"
        case .failed:
            isPollingActive = false
            eventSystemMode = "Error"
        }
    }

    private func handlePlatformEvent(_ event: CCPlatformEvent) {
        lastEventReceived = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
    }
}
