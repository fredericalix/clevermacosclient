import SwiftUI

// Sheet that creates a new add-on. The form has four fields:
//   - Name (free text)
//   - Provider (loaded once on appear from /products/addonproviders)
//   - Plan (filtered to the selected provider's plans for the selected region)
//   - Region (from provider.regions, defaults to "par")
//
// On Create the sheet calls `createAddon` and hands the resulting `CCAddon`
// to the parent through the `onCreated` callback before dismissing. The
// parent is responsible for inserting it into AppState.addons (or refreshing
// the list).
struct CreateAddonView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let onCreated: (CCAddon) -> Void

    @State private var providers: [CCAddonProvider] = []
    @State private var isLoadingProviders = false
    @State private var providersError: String?

    // Form state. SwiftUI's Picker needs Hashable selections; CCAddonProvider
    // and CCAddonPlan are only Equatable, so we drive the pickers off id
    // strings and resolve the full models when needed.
    @State private var addonName: String = ""
    @State private var selectedProviderId: String = ""
    @State private var selectedPlanId: String = ""
    @State private var selectedRegion: String = "par"

    @State private var isCreating = false
    @State private var createError: String?

    private var organizationId: String? {
        guard let id = appState.selectedOrganization?.id, id.hasPrefix("orga_") else {
            return nil
        }
        return id
    }

    private var selectedProvider: CCAddonProvider? {
        providers.first { $0.id == selectedProviderId }
    }

    private var selectedPlan: CCAddonPlan? {
        availablePlans.first { $0.id == selectedPlanId }
    }

    private var isFormValid: Bool {
        !addonName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && selectedProvider != nil
            && selectedPlan != nil
            && !selectedRegion.isEmpty
    }

    private var availableRegions: [String] {
        selectedProvider?.regions ?? []
    }

    private var availablePlans: [CCAddonPlan] {
        guard let provider = selectedProvider else { return [] }
        return provider.plansForRegion(selectedRegion)
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            Divider()

            content

            Divider()

            footer
        }
        .frame(minWidth: 540, minHeight: 520)
        .task {
            await loadProviders()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Create Add-on")
                    .font(.title2)
                    .fontWeight(.bold)
                if let org = appState.selectedOrganization {
                    Text("In \(org.name)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding()
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if isLoadingProviders && providers.isEmpty {
            VStack(spacing: 12) {
                ProgressView()
                Text("Loading providers...")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let providersError, providers.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundStyle(.orange)
                Text("Failed to load providers")
                    .font(.headline)
                Text(providersError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Retry") {
                    Task { await loadProviders() }
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        } else {
            Form {
                Section("Basic Information") {
                    TextField("Add-on Name", text: $addonName)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                }

                Section("Provider") {
                    Picker("Provider", selection: $selectedProviderId) {
                        Text("Select Provider").tag("")
                        ForEach(providers.filter { $0.comingSoon != true }) { provider in
                            Text(provider.displayNameWithIcon)
                                .tag(provider.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: selectedProviderId) { _, newId in
                        // Reset plan + region whenever the provider changes,
                        // and pre-fill region from the provider's available list.
                        selectedPlanId = ""
                        if let provider = providers.first(where: { $0.id == newId }),
                           let regions = provider.regions, !regions.isEmpty {
                            selectedRegion = regions.contains("par") ? "par" : regions[0]
                        }
                    }

                    if let provider = selectedProvider, let desc = provider.shortDesc, !desc.isEmpty {
                        Text(desc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Configuration") {
                    Picker("Region", selection: $selectedRegion) {
                        if availableRegions.isEmpty {
                            Text("par").tag("par")
                        } else {
                            ForEach(availableRegions, id: \.self) { region in
                                Text(region.uppercased()).tag(region)
                            }
                        }
                    }
                    .pickerStyle(.menu)
                    .disabled(selectedProvider == nil)
                    .onChange(of: selectedRegion) { _, _ in
                        // Reset plan because plan availability can vary by region.
                        selectedPlanId = ""
                    }

                    Picker("Plan", selection: $selectedPlanId) {
                        Text("Select Plan").tag("")
                        ForEach(availablePlans) { plan in
                            Text("\(plan.name) — \(plan.displayPrice)")
                                .tag(plan.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .disabled(selectedProvider == nil)

                    if let plan = selectedPlan, let features = plan.features, !features.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Features")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ForEach(features.prefix(5)) { feature in
                                HStack(alignment: .firstTextBaseline) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                        .font(.caption)
                                    Text(feature.name)
                                        .font(.caption)
                                    if let value = feature.value {
                                        Spacer()
                                        Text(value)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                }

                if let createError {
                    Section {
                        Text(createError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            if isCreating {
                ProgressView().scaleEffect(0.8)
                Text("Creating add-on...")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task { await createAddon() }
            } label: {
                Text(isCreating ? "Creating..." : "Create")
                    .frame(minWidth: 80)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(!isFormValid || isCreating)
        }
        .padding()
    }

    // MARK: - Loading

    private func loadProviders() async {
        isLoadingProviders = true
        defer { isLoadingProviders = false }
        do {
            let result = try await coordinator.cleverCloudSDK.addons.getAddonProviders()
            providers = result
            providersError = nil
        } catch {
            providersError = error.localizedDescription
        }
    }

    // MARK: - Create

    private func createAddon() async {
        guard let provider = selectedProvider, let plan = selectedPlan else { return }

        isCreating = true
        createError = nil
        defer { isCreating = false }

        let request = CCAddonCreationRequest(
            name: addonName.trimmingCharacters(in: .whitespacesAndNewlines),
            plan: plan.id,
            providerId: provider.id,
            region: selectedRegion
        )

        do {
            let created = try await coordinator.cleverCloudSDK.addons.createAddon(
                request: request,
                organizationId: organizationId
            )
            onCreated(created)
            dismiss()
        } catch {
            createError = error.localizedDescription
        }
    }
}
