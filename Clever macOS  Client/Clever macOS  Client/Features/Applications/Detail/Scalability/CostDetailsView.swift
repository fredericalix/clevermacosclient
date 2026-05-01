import SwiftUI

// Sheet showing detailed monthly cost breakdown + comparison + tips.
struct CostDetailsView: View {
    let costEstimate: CCCostEstimate?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Cost Details").font(.title2).fontWeight(.bold)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()

            ScrollView {
                VStack(spacing: 24) {
                    if let cost = costEstimate {
                        costHeaderSection(cost)
                        monthlyBreakdownSection(cost)
                        costBreakdownSection(cost)
                        costComparisonSection(cost)
                        tipsSection
                    } else {
                        noCostDataSection
                    }
                }
                .padding()
            }
        }
        .frame(minWidth: 520, minHeight: 600)
    }

    private func costHeaderSection(_ cost: CCCostEstimate) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "eurosign.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)
            VStack(spacing: 8) {
                Text("Estimated Monthly Cost").font(.headline).fontWeight(.semibold)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("€\(String(format: "%.2f", cost.monthlyMin))")
                        .font(.title)
                        .fontWeight(.bold)
                        .foregroundStyle(.green)
                    Text("-").font(.title2).foregroundStyle(.secondary)
                    Text("€\(String(format: "%.2f", cost.monthlyMax))")
                        .font(.title)
                        .fontWeight(.bold)
                        .foregroundStyle(.orange)
                    Text("/month").font(.subheadline).foregroundStyle(.secondary)
                }
                Text("Actual cost depends on usage and scaling activity")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
        .background(Color.green.opacity(0.08))
        .cornerRadius(12)
    }

    private func monthlyBreakdownSection(_ cost: CCCostEstimate) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Monthly Breakdown").font(.headline).fontWeight(.semibold)
            VStack(spacing: 12) {
                CostBreakdownRow(
                    title: "Minimum Cost",
                    subtitle: "When running at minimum scale",
                    amount: cost.monthlyMin,
                    color: .green
                )
                CostBreakdownRow(
                    title: "Maximum Cost",
                    subtitle: "When running at maximum scale",
                    amount: cost.monthlyMax,
                    color: .orange
                )
                CostBreakdownRow(
                    title: "Average Cost (estimated)",
                    subtitle: "Typical usage between min and max",
                    amount: (cost.monthlyMin + cost.monthlyMax) / 2.0,
                    color: .blue
                )
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
    }

    private func costBreakdownSection(_ cost: CCCostEstimate) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Cost Breakdown").font(.headline).fontWeight(.semibold)
            VStack(spacing: 8) {
                if let minInstances = cost.breakdown["min_instances"],
                   let maxInstances = cost.breakdown["max_instances"] {
                    HStack {
                        Text("Instance Count:").font(.subheadline)
                        Spacer()
                        Text("\(Int(minInstances)) - \(Int(maxInstances))")
                            .font(.subheadline)
                            .fontWeight(.medium)
                    }
                }
                HStack {
                    Text("Billing Model:").font(.subheadline)
                    Spacer()
                    Text("Pay-per-hour").font(.subheadline).fontWeight(.medium)
                }
                HStack {
                    Text("Currency:").font(.subheadline)
                    Spacer()
                    Text(cost.currency).font(.subheadline).fontWeight(.medium)
                }
                HStack {
                    Text("Hours per month:").font(.subheadline)
                    Spacer()
                    Text("720").font(.subheadline).fontWeight(.medium)
                }
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
    }

    private func costComparisonSection(_ cost: CCCostEstimate) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Cost Comparison").font(.headline).fontWeight(.semibold)
            VStack(spacing: 12) {
                ComparisonRow(
                    title: "Fixed S Instance",
                    subtitle: "1 instance, always running",
                    amount: 0.6 * 24 * 30,
                    isRecommended: false
                )
                ComparisonRow(
                    title: "Your Configuration",
                    subtitle: "Optimized scaling",
                    amount: (cost.monthlyMin + cost.monthlyMax) / 2.0,
                    isRecommended: true
                )
                ComparisonRow(
                    title: "Fixed L Instance",
                    subtitle: "1 large instance, always running",
                    amount: 3.4 * 24 * 30,
                    isRecommended: false
                )
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
    }

    private var tipsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "lightbulb.fill").foregroundStyle(.yellow)
                Text("Cost Optimization Tips").font(.headline).fontWeight(.semibold)
            }
            VStack(alignment: .leading, spacing: 12) {
                TipRow(icon: "arrow.down.circle.fill", title: "Start Small",
                       description: "Begin with minimum configuration and scale up as needed")
                TipRow(icon: "chart.line.uptrend.xyaxis", title: "Monitor Usage",
                       description: "Review metrics regularly to optimize your scaling configuration")
                TipRow(icon: "clock.fill", title: "Development Hours",
                       description: "Scale down during non-business hours for development environments")
                TipRow(icon: "cpu.fill", title: "Right-size Flavors",
                       description: "Choose the smallest flavor that meets your performance requirements")
            }
        }
        .padding()
        .background(Color.yellow.opacity(0.08))
        .cornerRadius(12)
    }

    private var noCostDataSection: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.orange)
            Text("No Cost Data Available").font(.headline).fontWeight(.semibold)
            Text("Cost estimation is not available for the current configuration. Please ensure your scaling parameters are properly configured.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}

struct CostBreakdownRow: View {
    let title: String
    let subtitle: String
    let amount: Double
    let color: Color

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline).fontWeight(.medium)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("€\(String(format: "%.2f", amount))")
                .font(.subheadline)
                .fontWeight(.bold)
                .foregroundStyle(color)
        }
        .padding()
        .background(Color(nsColor: .windowBackgroundColor))
        .cornerRadius(8)
    }
}

struct ComparisonRow: View {
    let title: String
    let subtitle: String
    let amount: Double
    let isRecommended: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(title).font(.subheadline).fontWeight(.medium)
                    if isRecommended {
                        Text("RECOMMENDED")
                            .font(.caption2)
                            .fontWeight(.bold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.green)
                            .cornerRadius(4)
                    }
                }
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("€\(String(format: "%.2f", amount))")
                .font(.subheadline)
                .fontWeight(.bold)
                .foregroundStyle(isRecommended ? Color.green : Color.primary)
        }
        .padding()
        .background(isRecommended ? Color.green.opacity(0.1) : Color(nsColor: .windowBackgroundColor))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isRecommended ? Color.green : Color.clear, lineWidth: 2)
        )
        .cornerRadius(8)
    }
}

struct TipRow: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.blue)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline).fontWeight(.medium)
                Text(description).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
