import SwiftUI

// Horizontal-scaling section: min/max instance count sliders with auto-clamp
// (min <= max). Surfaces a small range card with cost estimate.
struct InstanceScalingSection: View {
    @Binding var instanceScaling: CCInstanceScaling
    let application: CCApplication

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "arrow.left.and.right")
                    .font(.title2)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading) {
                    Text("Horizontal Scaling")
                        .font(.headline)
                        .fontWeight(.semibold)
                    Text("Scale number of instances")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: $instanceScaling.enabled)
                    .labelsHidden()
            }

            if instanceScaling.enabled {
                VStack(spacing: 16) {
                    minSlider
                    maxSlider
                    if let minInstances = instanceScaling.minInstances,
                       let maxInstances = instanceScaling.maxInstances {
                        InstanceRangeView(minInstances: minInstances, maxInstances: maxInstances)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
        .animation(.easeInOut(duration: 0.3), value: instanceScaling.enabled)
    }

    private var minSlider: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Minimum Instances")
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                Text("\(instanceScaling.minInstances ?? 1)")
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundStyle(.green)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.1))
                    .cornerRadius(8)
            }
            Slider(
                value: Binding(
                    get: { Double(instanceScaling.minInstances ?? 1) },
                    set: { newValue in
                        let intValue = Int(newValue)
                        instanceScaling.minInstances = intValue
                        if let maxInstances = instanceScaling.maxInstances, intValue > maxInstances {
                            instanceScaling.maxInstances = intValue
                        }
                    }
                ),
                in: 1...Double(application.instance.maxAllowedInstances),
                step: 1
            )
            .tint(.green)
        }
        .padding()
        .background(Color(nsColor: .windowBackgroundColor))
        .cornerRadius(8)
    }

    private var maxSlider: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Maximum Instances")
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                Text("\(instanceScaling.maxInstances ?? 1)")
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Color.orange.opacity(0.1))
                    .cornerRadius(8)
            }
            Slider(
                value: Binding(
                    get: { Double(instanceScaling.maxInstances ?? 1) },
                    set: { newValue in
                        let intValue = Int(newValue)
                        instanceScaling.maxInstances = intValue
                        if let minInstances = instanceScaling.minInstances, intValue < minInstances {
                            instanceScaling.minInstances = intValue
                        }
                    }
                ),
                in: Double(instanceScaling.minInstances ?? 1)...Double(application.instance.maxAllowedInstances),
                step: 1
            )
            .tint(.orange)
        }
        .padding()
        .background(Color(nsColor: .windowBackgroundColor))
        .cornerRadius(8)
    }
}

struct InstanceRangeView: View {
    let minInstances: Int
    let maxInstances: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Scaling Range")
                .font(.subheadline)
                .fontWeight(.medium)
            HStack {
                VStack(spacing: 4) {
                    Text("\(minInstances)")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundStyle(.green)
                    Text("MIN")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                Image(systemName: "arrow.right")
                    .foregroundStyle(.blue)
                VStack(spacing: 4) {
                    Text("\(maxInstances)")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundStyle(.orange)
                    Text("MAX")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 16)
            .background(Color.blue.opacity(0.1))
            .cornerRadius(8)

            HStack {
                Text("Estimated Cost:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("€\(String(format: "%.2f", calculateEstimatedCost()))/month")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.green)
            }
        }
    }

    private func calculateEstimatedCost() -> Double {
        let avgHourlyCost = 0.6
        let avgInstances = Double(minInstances + maxInstances) / 2.0
        return avgHourlyCost * avgInstances * 24 * 30
    }
}
