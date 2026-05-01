import SwiftUI

// Configuration tab: instance type picker, basic auto-scaling sliders,
// link to advanced ScalabilityConfigurationView, and a danger zone for
// destructive deletion (with name-confirmation).
struct ConfigurationTab: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(AppState.self) private var appState

    @Binding var application: CCApplication
    let organizationId: String?
    let onApplicationUpdated: (CCApplication) -> Void

    // Form state, initialized from current application data
    @State private var tempMinInstances: Double = 1
    @State private var tempMaxInstances: Double = 1

    // Flavor picker
    @State private var availableFlavors: [CCFlavor] = []
    @State private var selectedFlavor: CCFlavor?
    @State private var isLoadingFlavors = false
    @State private var showingInstanceTypePicker = false

    // Apply
    @State private var isApplyingConfiguration = false
    @State private var configurationMessage: String?

    // Destroy
    @State private var showingDestroyConfirmation = false
    @State private var isDestroying = false
    @State private var destroyConfirmationText = ""

    // Advanced sheet
    @State private var showingAdvancedScalability = false

    private var currentFlavor: CCFlavor {
        application.instance.minFlavor
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Configuration")
                    .font(.title2)
                    .fontWeight(.bold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)

                instanceTypeSection
                advancedAutoscalingSection
                basicScalingSection
                deploymentSettingsSection
                dangerZoneSection

                if let configurationMessage {
                    Text(configurationMessage)
                        .font(.caption)
                        .foregroundStyle(.blue)
                        .padding()
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(8)
                        .padding(.horizontal)
                }
            }
            .padding(.top, 16)
        }
        .task(id: application.id) {
            tempMinInstances = Double(application.instance.minInstances)
            tempMaxInstances = Double(application.instance.maxInstances)
        }
        .sheet(isPresented: $showingInstanceTypePicker) {
            instanceTypePickerSheet
        }
        .sheet(isPresented: $showingAdvancedScalability) {
            NavigationStack {
                ScalabilityConfigurationView(
                    application: application,
                    organizationId: organizationId,
                    onApplied: { updated in
                        application = updated
                        onApplicationUpdated(updated)
                    }
                )
                .frame(minWidth: 700, minHeight: 600)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showingAdvancedScalability = false }
                    }
                }
            }
        }
    }

    // MARK: - Sections

    private var instanceTypeSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Instance Type").font(.headline)
                Spacer()
                if isLoadingFlavors {
                    ProgressView().scaleEffect(0.8)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Runtime:").fontWeight(.medium)
                    Text(application.instance.type.capitalized)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Size:").fontWeight(.medium)
                    Text("\(currentFlavor.name.uppercased()) (\(instanceSpecs))")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Price:").fontWeight(.medium)
                    Text("€\(String(format: "%.3f", currentFlavor.price))/hour")
                        .foregroundStyle(.green)
                }
            }
            .padding(.vertical, 8)

            Button {
                Task { await loadAvailableFlavors() }
                showingInstanceTypePicker = true
            } label: {
                HStack {
                    Image(systemName: "gear")
                    Text("Change Instance Type")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(isLoadingFlavors)
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    private var advancedAutoscalingSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("🚀 Revolutionary Autoscaling")
                    .font(.headline)
                    .fontWeight(.bold)
                Spacer()
                Button {
                    showingAdvancedScalability = true
                } label: {
                    HStack {
                        Image(systemName: "wand.and.stars")
                        Text("Open Autoscaling")
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        LinearGradient(
                            gradient: Gradient(colors: [.blue, .purple]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(20)
                }
                .buttonStyle(.plain)
            }

            Text("Complete autoscaling management with clever-tools compatibility")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                FeatureBadge(icon: "gear.badge.checkmark", text: "4 Scaling Strategies")
                FeatureBadge(icon: "rectangle.stack", text: "Preset Management")
                FeatureBadge(icon: "chart.line.uptrend.xyaxis", text: "Real-time Validation")
                FeatureBadge(icon: "eurosign.circle", text: "Cost Estimation")
            }
        }
        .padding()
        .background(
            LinearGradient(
                gradient: Gradient(colors: [.blue.opacity(0.1), .purple.opacity(0.1)]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(12)
        .padding(.horizontal)
    }

    private var basicScalingSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Basic Auto-scaling (Legacy)").font(.headline)
            Text("Simple instance scaling configuration")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Min Instances:").fontWeight(.medium)
                        Spacer()
                        Text("\(Int(tempMinInstances))")
                            .foregroundStyle(.blue)
                            .fontWeight(.semibold)
                    }
                    Slider(
                        value: $tempMinInstances,
                        in: 1...Double(application.instance.maxAllowedInstances),
                        step: 1
                    )
                    .onChange(of: tempMinInstances) { _, newValue in
                        if newValue > tempMaxInstances { tempMaxInstances = newValue }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Max Instances:").fontWeight(.medium)
                        Spacer()
                        Text("\(Int(tempMaxInstances))")
                            .foregroundStyle(.orange)
                            .fontWeight(.semibold)
                    }
                    Slider(
                        value: $tempMaxInstances,
                        in: tempMinInstances...Double(application.instance.maxAllowedInstances),
                        step: 1
                    )
                    .onChange(of: tempMaxInstances) { _, newValue in
                        if newValue < tempMinInstances { tempMinInstances = newValue }
                    }
                }

                HStack {
                    VStack(alignment: .leading) {
                        Text("Current: \(application.instance.minInstances)-\(application.instance.maxInstances)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text("New: \(Int(tempMinInstances))-\(Int(tempMaxInstances))")
                            .font(.caption)
                            .foregroundStyle(.blue)
                    }
                }

                if tempMinInstances != Double(application.instance.minInstances)
                    || tempMaxInstances != Double(application.instance.maxInstances) {
                    Button {
                        Task { await applyScalingConfiguration() }
                    } label: {
                        HStack {
                            if isApplyingConfiguration {
                                ProgressView().scaleEffect(0.8)
                            } else {
                                Image(systemName: "checkmark.circle")
                            }
                            Text(isApplyingConfiguration ? "Applying..." : "Apply Scaling Changes")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isApplyingConfiguration)
                }
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    private var deploymentSettingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Deployment Settings").font(.headline)
            Text("Advanced deployment configuration coming soon")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .italic()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    private var dangerZoneSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("⚠️ Danger Zone")
                .font(.headline)
                .foregroundStyle(.red)
            Text("Permanently delete this application and all its data. This action cannot be undone.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button {
                showingDestroyConfirmation = true
            } label: {
                HStack {
                    Image(systemName: "trash.fill")
                    Text(isDestroying ? "Destroying..." : "Destroy Application")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(isDestroying)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.red.opacity(0.1))
        .cornerRadius(12)
        .padding(.horizontal)
        .alert("Destroy Application", isPresented: $showingDestroyConfirmation) {
            TextField("Type application name to confirm", text: $destroyConfirmationText)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) { destroyConfirmationText = "" }
            Button("Destroy", role: .destructive) {
                Task { await destroyApplication() }
            }
            .disabled(destroyConfirmationText != application.name)
        } message: {
            Text("This will permanently delete '\(application.name)' and all its data.\n\nType the application name '\(application.name)' to confirm.")
        }
    }

    // MARK: - Instance type picker sheet

    private var instanceTypePickerSheet: some View {
        VStack(spacing: 0) {
            VStack(spacing: 16) {
                Text("Choose Instance Type")
                    .font(.title2)
                    .fontWeight(.bold)
                Text("Select the size and performance level for your application")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding()

            if isLoadingFlavors {
                VStack(spacing: 16) {
                    ProgressView()
                    Text("Loading available instance types...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if availableFlavors.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 50))
                        .foregroundStyle(.orange)
                    Text("No Flavors Available").font(.title2).fontWeight(.medium)
                    Text("Unable to load instance types. Please try again.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(availableFlavors, id: \.name) { flavor in
                    FlavorRow(
                        flavor: flavor,
                        isSelected: selectedFlavor?.name == flavor.name,
                        isCurrentFlavor: flavor.name.lowercased() == currentFlavor.name.lowercased()
                    ) {
                        selectedFlavor = flavor
                    }
                }
                .listStyle(.plain)
            }

            VStack(spacing: 12) {
                if let selected = selectedFlavor,
                   selected.name.lowercased() != currentFlavor.name.lowercased() {
                    VStack(spacing: 8) {
                        HStack {
                            Text("Change from:")
                            Text("\(currentFlavor.name.uppercased()) (€\(String(format: "%.3f", currentFlavor.price))/hour)")
                                .fontWeight(.medium)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        HStack {
                            Text("Change to:")
                            Text("\(selected.name.uppercased()) (€\(String(format: "%.3f", selected.price))/hour)")
                                .fontWeight(.medium)
                                .foregroundStyle(.blue)
                        }
                        .font(.caption)
                    }
                    .padding(.vertical, 8)

                    Button {
                        Task { await applyInstanceTypeChange(to: selected) }
                    } label: {
                        HStack {
                            if isApplyingConfiguration {
                                ProgressView().scaleEffect(0.8)
                            } else {
                                Image(systemName: "checkmark.circle")
                            }
                            Text(isApplyingConfiguration ? "Applying..." : "Apply Instance Type")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isApplyingConfiguration)
                }

                Button("Cancel") {
                    showingInstanceTypePicker = false
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.bordered)
            }
            .padding()
        }
        .frame(minWidth: 540, minHeight: 600)
    }

    // MARK: - Computed

    private var instanceSpecs: String {
        let flavor = currentFlavor
        if let memory = flavor.memory, !memory.formatted.isEmpty {
            return "\(flavor.cpus) vCPU, \(memory.formatted)"
        }
        if flavor.mem >= 1024 {
            return "\(flavor.cpus) vCPU, \(flavor.mem / 1024) GB"
        }
        return "\(flavor.cpus) vCPU, \(flavor.mem) MB"
    }

    // MARK: - SDK calls

    private func loadAvailableFlavors() async {
        isLoadingFlavors = true
        configurationMessage = "Loading available flavors..."
        defer { isLoadingFlavors = false }
        do {
            let flavors = try await coordinator.cleverCloudSDK.applications.getAvailableFlavors()
            availableFlavors = flavors.filter(\.available)
            selectedFlavor = availableFlavors.first {
                $0.name.lowercased() == currentFlavor.name.lowercased()
            }
            configurationMessage = nil
        } catch {
            configurationMessage = "❌ Failed to load flavors: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            configurationMessage = nil
        }
    }

    private func applyScalingConfiguration() async {
        isApplyingConfiguration = true
        configurationMessage = "Applying scaling configuration..."
        defer { isApplyingConfiguration = false }

        let target = CCAppInstanceConfiguration(
            minInstances: Int(tempMinInstances),
            maxInstances: Int(tempMaxInstances),
            flavor: currentFlavor.name
        )
        do {
            let response = try await coordinator.cleverCloudSDK.environment.updateInstanceConfiguration(
                for: application.id,
                instanceConfig: target,
                organizationId: organizationId
            )
            if response.success {
                configurationMessage = "✅ Scaling configuration applied"
                await refreshApplication()
            } else {
                configurationMessage = "⚠️ \(response.message)"
            }
            try? await Task.sleep(for: .seconds(5))
            configurationMessage = nil
        } catch {
            configurationMessage = "❌ Failed to apply scaling: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            configurationMessage = nil
        }
    }

    private func applyInstanceTypeChange(to flavor: CCFlavor) async {
        isApplyingConfiguration = true
        configurationMessage = "Changing instance type to \(flavor.name.uppercased())..."
        defer { isApplyingConfiguration = false }

        let target = CCAppInstanceConfiguration(
            minInstances: Int(tempMinInstances),
            maxInstances: Int(tempMaxInstances),
            flavor: flavor.name
        )
        do {
            let response = try await coordinator.cleverCloudSDK.environment.updateInstanceConfiguration(
                for: application.id,
                instanceConfig: target,
                organizationId: organizationId
            )
            if response.success {
                configurationMessage = "✅ Instance type changed to \(flavor.name.uppercased())"
                showingInstanceTypePicker = false
                await refreshApplication()
            } else {
                configurationMessage = "⚠️ \(response.message)"
            }
            try? await Task.sleep(for: .seconds(5))
            configurationMessage = nil
        } catch {
            configurationMessage = "❌ Failed to change instance type: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            configurationMessage = nil
        }
    }

    private func destroyApplication() async {
        guard destroyConfirmationText == application.name else { return }
        isDestroying = true
        configurationMessage = "🗑️ Destroying application '\(application.name)'..."
        defer {
            isDestroying = false
            destroyConfirmationText = ""
        }
        do {
            try await coordinator.cleverCloudSDK.applications.deleteApplication(
                applicationId: application.id,
                organizationId: organizationId
            )
            configurationMessage = "✅ Application destroyed"
            // Trigger a list refresh in AppState so the row disappears.
            await appState.refreshOrganizationData()
        } catch {
            configurationMessage = "❌ Failed to destroy application: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            configurationMessage = nil
        }
    }

    private func refreshApplication() async {
        do {
            let updated = try await coordinator.cleverCloudSDK.applications.getApplication(applicationId: application.id)
            application = updated
            onApplicationUpdated(updated)
        } catch {
            // Best-effort; the parent task will retry.
        }
    }
}
