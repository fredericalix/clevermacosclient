import SwiftUI

// Preset picker sheet — categories along the top, preset list below.
struct PresetSelectorView: View {
    let application: CCApplication
    @Binding var selectedPreset: CCScalabilityPreset?
    @Binding var tempConfig: CCScalabilityConfig
    @Binding var scalingStrategy: ScalingStrategy

    @Environment(\.dismiss) private var dismiss
    @State private var selectedCategory: PresetCategory?
    @State private var presets: [CCScalabilityPreset] = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Scaling Presets").font(.title2).fontWeight(.bold)
                Spacer()
                Button("Clear") {
                    selectedPreset = nil
                    dismiss()
                }
                .disabled(selectedPreset == nil)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()

            categoryFilterSection
            presetsListSection
        }
        .onAppear { presets = CCScalabilityService.getDefaultPresets() }
        .frame(minWidth: 600, minHeight: 480)
    }

    private var categoryFilterSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                CategoryChip(title: "All", isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(PresetCategory.allCases, id: \.self) { category in
                    CategoryChip(title: category.rawValue, isSelected: selectedCategory == category) {
                        selectedCategory = category
                    }
                }
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 12)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var presetsListSection: some View {
        List {
            ForEach(filteredPresets, id: \.id) { preset in
                PresetRow(
                    preset: preset,
                    isSelected: selectedPreset?.id == preset.id,
                    isApplicable: isPresetApplicable(preset)
                ) {
                    selectPreset(preset)
                }
            }
        }
        .listStyle(.plain)
    }

    private var filteredPresets: [CCScalabilityPreset] {
        if let category = selectedCategory {
            return presets.filter { $0.category == category }
        }
        return presets
    }

    private func isPresetApplicable(_ preset: CCScalabilityPreset) -> Bool {
        let appType = application.instance.type.lowercased()
        return preset.applicableTypes.contains(appType) || preset.applicableTypes.isEmpty
    }

    private func selectPreset(_ preset: CCScalabilityPreset) {
        selectedPreset = preset
        tempConfig = preset.configuration
        scalingStrategy = preset.configuration.strategy
        dismiss()
    }
}

struct CategoryChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(isSelected ? Color.white : Color.blue)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(isSelected ? Color.blue : Color.blue.opacity(0.1))
                .cornerRadius(20)
        }
        .buttonStyle(.plain)
    }
}

struct PresetRow: View {
    let preset: CCScalabilityPreset
    let isSelected: Bool
    let isApplicable: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(preset.name)
                            .font(.headline)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                        Text(preset.description)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                    VStack(spacing: 4) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.blue)
                                .font(.title2)
                        }
                        if !isApplicable {
                            Text("N/A")
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.1))
                                .cornerRadius(4)
                        }
                    }
                }

                PresetConfigurationPreview(configuration: preset.configuration)

                if !preset.tags.isEmpty {
                    HStack {
                        ForEach(preset.tags.prefix(3), id: \.self) { tag in
                            Text(tag)
                                .font(.caption)
                                .foregroundStyle(.blue)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.blue.opacity(0.1))
                                .cornerRadius(4)
                        }
                        if preset.tags.count > 3 {
                            Text("+\(preset.tags.count - 3)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(preset.category.rawValue)
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(categoryColor(preset.category))
                            .cornerRadius(4)
                    }
                }
            }
            .padding()
            .background(isSelected ? Color.blue.opacity(0.1) : Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 2)
            )
            .cornerRadius(8)
            .opacity(isApplicable ? 1.0 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!isApplicable)
    }

    private func categoryColor(_ category: PresetCategory) -> Color {
        switch category {
        case .development: return .green
        case .staging: return .orange
        case .production: return .red
        case .highTraffic: return .purple
        case .costOptimized: return .blue
        }
    }
}

struct PresetConfigurationPreview: View {
    let configuration: CCScalabilityConfig

    var body: some View {
        HStack(spacing: 16) {
            HStack(spacing: 4) {
                Image(systemName: configuration.strategy.icon)
                    .font(.caption)
                    .foregroundStyle(.blue)
                Text(configuration.strategy.displayName)
                    .font(.caption)
                    .fontWeight(.medium)
            }
            Spacer()
            if configuration.flavorScaling.enabled {
                HStack(spacing: 2) {
                    Text("Flavor:").font(.caption).foregroundStyle(.secondary)
                    Text("\(configuration.flavorScaling.minFlavor ?? "S")-\(configuration.flavorScaling.maxFlavor ?? "S")")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.green)
                }
            }
            if configuration.instanceScaling.enabled {
                HStack(spacing: 2) {
                    Text("Instances:").font(.caption).foregroundStyle(.secondary)
                    Text("\(configuration.instanceScaling.minInstances ?? 1)-\(configuration.instanceScaling.maxInstances ?? 1)")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(6)
    }
}

// MARK: - ScalingStrategy presentation helpers

extension ScalingStrategy {
    var displayName: String {
        switch self {
        case .fixed: return "Fixed"
        case .horizontal: return "Horizontal"
        case .vertical: return "Vertical"
        case .fullAuto: return "Full Auto"
        }
    }

    var description: String {
        switch self {
        case .fixed: return "Fixed configuration, no scaling"
        case .horizontal: return "Scale instances only"
        case .vertical: return "Scale flavor only"
        case .fullAuto: return "Scale both instances and flavor"
        }
    }

    var icon: String {
        switch self {
        case .fixed: return "pin.fill"
        case .horizontal: return "arrow.left.and.right"
        case .vertical: return "arrow.up.and.down"
        case .fullAuto: return "arrow.up.and.down.and.arrow.left.and.right"
        }
    }
}
