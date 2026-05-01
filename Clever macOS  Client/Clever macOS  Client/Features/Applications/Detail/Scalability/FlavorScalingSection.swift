import SwiftUI

// Vertical-scaling section: lets the user pick min and max flavor names.
struct FlavorScalingSection: View {
    @Binding var flavorScaling: CCFlavorScaling
    let application: CCApplication

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "arrow.up.and.down")
                    .font(.title2)
                    .foregroundStyle(.green)
                VStack(alignment: .leading) {
                    Text("Vertical Scaling")
                        .font(.headline)
                        .fontWeight(.semibold)
                    Text("Scale CPU and memory resources")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: $flavorScaling.enabled)
                    .labelsHidden()
            }

            if flavorScaling.enabled {
                VStack(spacing: 16) {
                    flavorPicker(
                        title: "Minimum Flavor",
                        selection: Binding(
                            get: { flavorScaling.minFlavor ?? "S" },
                            set: { newValue in
                                flavorScaling.minFlavor = newValue
                                if let max = flavorScaling.maxFlavor,
                                   CCFlavor.flavorIndex(newValue) > CCFlavor.flavorIndex(max) {
                                    flavorScaling.maxFlavor = newValue
                                }
                            }
                        ),
                        tint: .green
                    )
                    flavorPicker(
                        title: "Maximum Flavor",
                        selection: Binding(
                            get: { flavorScaling.maxFlavor ?? "S" },
                            set: { newValue in
                                flavorScaling.maxFlavor = newValue
                                if let min = flavorScaling.minFlavor,
                                   CCFlavor.flavorIndex(newValue) < CCFlavor.flavorIndex(min) {
                                    flavorScaling.minFlavor = newValue
                                }
                            }
                        ),
                        tint: .orange
                    )
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .animation(.easeInOut(duration: 0.3), value: flavorScaling.enabled)
    }

    private func flavorPicker(title: String, selection: Binding<String>, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.medium)
            Picker(title, selection: selection) {
                ForEach(CCFlavor.availableFlavorNames, id: \.self) { flavor in
                    Text(flavor).tag(flavor)
                }
            }
            .pickerStyle(.menu)
            .tint(tint)
        }
        .padding()
        .background(Color(nsColor: .windowBackgroundColor))
        .cornerRadius(8)
    }
}
