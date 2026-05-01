import SwiftUI

// Full-screen scalability configuration view: lets the user pick a strategy
// (fixed/horizontal/vertical/full-auto), drives the flavor/instance scaling
// sub-sections, validates and prices the configuration, and applies it via
// the environment service. Auto-redeploys after a successful change.
struct ScalabilityConfigurationView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    let application: CCApplication
    let organizationId: String?
    let onApplied: (CCApplication) -> Void

    @State private var scalingStrategy: ScalingStrategy = .fixed
    @State private var selectedPreset: CCScalabilityPreset?
    @State private var validationResult: CCValidationResult?
    @State private var costEstimate: CCCostEstimate?
    @State private var currentConfig: CCScalabilityConfig
    @State private var tempConfig: CCScalabilityConfig

    @State private var showingPresets = false
    @State private var isApplying = false
    @State private var applyMessage: String?
    @State private var showingCostDetails = false
    @State private var showingRestartConfirmation = false

    init(application: CCApplication, organizationId: String?, onApplied: @escaping (CCApplication) -> Void) {
        self.application = application
        self.organizationId = organizationId
        self.onApplied = onApplied
        let config = CCScalabilityConfig(
            strategy: .fixed,
            flavorScaling: CCFlavorScaling(
                minFlavor: application.instance.minFlavor.name,
                maxFlavor: application.instance.maxFlavor.name,
                enabled: false
            ),
            instanceScaling: CCInstanceScaling(
                minInstances: application.instance.minInstances,
                maxInstances: application.instance.maxInstances,
                enabled: application.instance.minInstances != application.instance.maxInstances
            )
        )
        self._currentConfig = State(initialValue: config)
        self._tempConfig = State(initialValue: config)
        self._scalingStrategy = State(initialValue: CCScalabilityService.detectScalingStrategy(config))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                headerSection
                presetSection
                strategySection
                configurationSections
                validationSection
                actionsSection
                Spacer(minLength: 40)
            }
            .padding()
        }
        .navigationTitle("Scalability Configuration")
        .onAppear { validateAndEstimate() }
        .sheet(isPresented: $showingPresets) {
            PresetSelectorView(
                application: application,
                selectedPreset: $selectedPreset,
                tempConfig: $tempConfig,
                scalingStrategy: $scalingStrategy
            )
        }
        .sheet(isPresented: $showingCostDetails) {
            CostDetailsView(costEstimate: costEstimate)
        }
        .alert("Application Restart Required", isPresented: $showingRestartConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Restart & Apply", role: .destructive) {
                Task { await applyConfiguration() }
            }
        } message: {
            Text("Changing the flavor/instances requires restarting the application to take effect.\n\nThe application will be unavailable for a few minutes during restart.\n\nProceed?")
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "speedometer")
                    .font(.title)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading) {
                    Text("Autoscaling Configuration")
                        .font(.title2)
                        .fontWeight(.bold)
                    Text("Configure intelligent scaling for \(application.name)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            HStack {
                VStack(alignment: .leading) {
                    Text("Current").font(.caption).foregroundStyle(.secondary)
                    Text(currentStatusText).font(.subheadline).fontWeight(.medium)
                }
                Spacer()
                Image(systemName: "arrow.right").foregroundStyle(.blue)
                Spacer()
                VStack(alignment: .trailing) {
                    Text("New").font(.caption).foregroundStyle(.secondary)
                    Text(newStatusText)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(.blue)
                }
            }
            .padding(.vertical, 8)
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
    }

    // MARK: - Preset section

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Scaling Presets").font(.headline).fontWeight(.semibold)
                Spacer()
                Button("Browse Presets") { showingPresets = true }
                    .buttonStyle(.borderedProminent)
            }
            if let preset = selectedPreset {
                PresetCardView(preset: preset) {
                    selectedPreset = nil
                    resetToCurrentConfig()
                }
            } else {
                VStack(spacing: 8) {
                    Text("No preset selected").font(.subheadline).foregroundStyle(.secondary)
                    Text("Choose a preset for quick configuration or configure manually below")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .background(Color(nsColor: .windowBackgroundColor))
                .cornerRadius(8)
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
    }

    // MARK: - Strategy section

    private var strategySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Scaling Strategy").font(.headline).fontWeight(.semibold)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 2), spacing: 12) {
                ForEach(ScalingStrategy.allCases, id: \.self) { strategy in
                    StrategyCard(strategy: strategy, isSelected: scalingStrategy == strategy) {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            scalingStrategy = strategy
                            updateConfigurationForStrategy(strategy)
                        }
                    }
                }
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
    }

    // MARK: - Configuration sections

    private var configurationSections: some View {
        VStack(spacing: 16) {
            if tempConfig.flavorScaling.enabled {
                FlavorScalingSection(flavorScaling: $tempConfig.flavorScaling, application: application)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if tempConfig.instanceScaling.enabled {
                InstanceScalingSection(instanceScaling: $tempConfig.instanceScaling, application: application)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: tempConfig.flavorScaling.enabled)
        .animation(.easeInOut(duration: 0.3), value: tempConfig.instanceScaling.enabled)
    }

    // MARK: - Validation section

    private var validationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Validation & Cost").font(.headline).fontWeight(.semibold)
                Spacer()
                if let cost = costEstimate {
                    Button {
                        showingCostDetails = true
                    } label: {
                        HStack {
                            Text("€\(String(format: "%.2f", cost.monthlyMin))-€\(String(format: "%.2f", cost.monthlyMax))/month")
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .foregroundStyle(.green)
                            Image(systemName: "info.circle")
                                .font(.caption)
                                .foregroundStyle(.blue)
                        }
                    }
                    .buttonStyle(.borderless)
                }
            }
            if let validation = validationResult {
                ValidationResultView(result: validation)
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .onChange(of: tempConfig) { _, _ in validateAndEstimate() }
    }

    // MARK: - Actions section

    private var actionsSection: some View {
        VStack(spacing: 12) {
            if hasChanges {
                Button {
                    showingRestartConfirmation = true
                } label: {
                    HStack {
                        if isApplying {
                            ProgressView().scaleEffect(0.8).tint(.white)
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                        }
                        Text(isApplying ? "Applying Configuration..." : "Apply Configuration")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isApplying || validationResult?.isValid == false)
            }
            if let message = applyMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(message.hasPrefix("✅") ? Color.green : Color.red)
                    .padding(.horizontal)
            }
        }
    }

    // MARK: - Computed

    private var currentStatusText: String {
        rangeText(currentConfig)
    }
    private var newStatusText: String {
        rangeText(tempConfig)
    }
    private func rangeText(_ config: CCScalabilityConfig) -> String {
        let flavorRange = (config.flavorScaling.minFlavor == config.flavorScaling.maxFlavor)
            ? (config.flavorScaling.minFlavor ?? "S")
            : "\(config.flavorScaling.minFlavor ?? "S")-\(config.flavorScaling.maxFlavor ?? "S")"
        let instanceRange: String
        if let mn = config.instanceScaling.minInstances, let mx = config.instanceScaling.maxInstances {
            instanceRange = mn == mx ? "\(mn)" : "\(mn)-\(mx)"
        } else {
            instanceRange = "1"
        }
        return "\(flavorRange) × \(instanceRange)"
    }

    private var hasChanges: Bool {
        tempConfig.flavorScaling.minFlavor != currentConfig.flavorScaling.minFlavor ||
            tempConfig.flavorScaling.maxFlavor != currentConfig.flavorScaling.maxFlavor ||
            tempConfig.instanceScaling.minInstances != currentConfig.instanceScaling.minInstances ||
            tempConfig.instanceScaling.maxInstances != currentConfig.instanceScaling.maxInstances
    }

    private func updateConfigurationForStrategy(_ strategy: ScalingStrategy) {
        tempConfig.strategy = strategy
        switch strategy {
        case .fixed:
            tempConfig.flavorScaling.enabled = false
            tempConfig.instanceScaling.enabled = false
        case .horizontal:
            tempConfig.flavorScaling.enabled = false
            tempConfig.instanceScaling.enabled = true
        case .vertical:
            tempConfig.flavorScaling.enabled = true
            tempConfig.instanceScaling.enabled = false
        case .fullAuto:
            tempConfig.flavorScaling.enabled = true
            tempConfig.instanceScaling.enabled = true
        }
        validateAndEstimate()
    }

    private func validateAndEstimate() {
        validationResult = CCScalabilityService.validateScalabilityConfig(tempConfig)
        costEstimate = CCScalabilityService.calculateScalingCost(tempConfig)
    }

    private func resetToCurrentConfig() {
        tempConfig = currentConfig
        scalingStrategy = CCScalabilityService.detectScalingStrategy(currentConfig)
        validateAndEstimate()
    }

    private func applyConfiguration() async {
        isApplying = true
        applyMessage = nil
        defer { isApplying = false }

        let params = CCScalabilityParams(
            minFlavor: tempConfig.flavorScaling.minFlavor,
            maxFlavor: tempConfig.flavorScaling.maxFlavor,
            minInstances: tempConfig.instanceScaling.minInstances,
            maxInstances: tempConfig.instanceScaling.maxInstances
        )
        let sourceInstanceConfig = CCInstanceConfig(
            minFlavor: tempConfig.flavorScaling.minFlavor ?? application.instance.minFlavor.name,
            maxFlavor: tempConfig.flavorScaling.maxFlavor ?? application.instance.maxFlavor.name,
            minInstances: tempConfig.instanceScaling.minInstances ?? application.instance.minInstances,
            maxInstances: tempConfig.instanceScaling.maxInstances ?? application.instance.maxInstances
        )
        let merged = CCScalabilityService.mergeScalabilityParameters(params, instance: sourceInstanceConfig)

        let target = CCAppInstanceConfiguration(
            minInstances: merged.minInstances,
            maxInstances: merged.maxInstances,
            flavor: merged.minFlavor
        )

        do {
            let response = try await coordinator.cleverCloudSDK.environment.updateInstanceConfiguration(
                for: application.id,
                instanceConfig: target,
                organizationId: organizationId
            )
            if !response.success {
                applyMessage = "⚠️ \(response.message)"
            } else {
                applyMessage = "🚀 Configuration applied. Redeploying..."
            }

            do {
                _ = try await coordinator.cleverCloudSDK.deployments.redeployApplication(
                    applicationId: application.id,
                    organizationId: organizationId
                )
                applyMessage = "✅ Configuration applied and redeploy triggered."
            } catch {
                applyMessage = "⚠️ Configuration applied but redeploy failed: \(error.localizedDescription)"
            }

            // Refresh the application object so the parent gets the new flavor/instances.
            try? await Task.sleep(for: .seconds(1))
            do {
                let updated = try await coordinator.cleverCloudSDK.applications.getApplication(applicationId: application.id)
                onApplied(updated)
                currentConfig = tempConfig
            } catch {
                // Best-effort; the parent will re-fetch on its own task.
            }
        } catch {
            applyMessage = "❌ Failed to apply configuration: \(error.localizedDescription)"
        }
    }
}

// MARK: - Supporting Views

struct StrategyCard: View {
    let strategy: ScalingStrategy
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: strategy.icon)
                        .font(.title2)
                        .foregroundStyle(isSelected ? Color.white : Color.blue)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.white)
                    }
                }
                Text(strategy.displayName)
                    .font(.headline)
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                Text(strategy.description)
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.white.opacity(0.8) : Color.secondary)
                    .multilineTextAlignment(.leading)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Color.blue : Color(nsColor: .windowBackgroundColor))
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }
}

struct PresetCardView: View {
    let preset: CCScalabilityPreset
    let onRemove: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(preset.name).font(.headline).fontWeight(.semibold)
                Text(preset.description).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text(preset.category.rawValue)
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.2))
                        .cornerRadius(4)
                    Spacer()
                }
            }
            Spacer()
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
        }
        .padding()
        .background(Color.blue.opacity(0.1))
        .cornerRadius(8)
    }
}

struct ValidationResultView: View {
    let result: CCValidationResult

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if result.isValid {
                HStack {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Configuration is valid")
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(.green)
                }
            } else {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    Text("Configuration has errors")
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(.red)
                }
            }
            ForEach(result.errors, id: \.self) { error in
                HStack {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.red).font(.caption)
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }
            ForEach(result.warnings, id: \.self) { warning in
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.caption)
                    Text(warning).font(.caption).foregroundStyle(.orange)
                }
            }
        }
        .padding()
        .background(result.isValid ? Color.green.opacity(0.1) : Color.red.opacity(0.1))
        .cornerRadius(8)
    }
}
