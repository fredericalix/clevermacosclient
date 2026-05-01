import SwiftUI

// Shared helper views used across the application-detail tabs.
// All types are `internal` (default) so the per-tab files can consume them.
// Ported from iOS ApplicationDetailView with iOS-only colors swapped for
// macOS-friendly equivalents (no Color(.systemGray6) etc.).

// MARK: - InfoCard

struct InfoCard: View {
    let icon: String
    let title: String
    let value: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.tint)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .fontWeight(.semibold)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(nsColor: .windowBackgroundColor))
        .cornerRadius(8)
    }
}

// MARK: - ActionButton

struct ActionButton: View {
    let title: String
    let icon: String
    let color: Color
    var isLoading: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .scaleEffect(0.6)
                        .tint(.white)
                } else {
                    Image(systemName: icon)
                        .font(.caption)
                }
                Text(title)
                    .font(.caption)
                    .fontWeight(.medium)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isLoading ? color.opacity(0.7) : color)
            .foregroundStyle(.white)
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
    }
}

// MARK: - EnvironmentVariableRow

struct EnvironmentVariableRow: View {
    let variable: CCEnvironmentVariable
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var showValue = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: isSecret ? "lock.fill" : "textformat")
                            .foregroundStyle(isSecret ? .orange : .blue)
                        Text(variable.name)
                            .font(.headline)
                            .fontWeight(.medium)
                        if isSecret {
                            Text("SECRET")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.2))
                                .foregroundStyle(.orange)
                                .cornerRadius(4)
                        }
                    }
                    HStack {
                        Text(displayValue)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        if isSecret {
                            Button(showValue ? "Hide" : "Show") {
                                showValue.toggle()
                            }
                            .font(.caption)
                            .buttonStyle(.borderless)
                        }
                        Button {
                            Pasteboard.copy(variable.value)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .help("Copy value")
                    }
                }
                Spacer()
                HStack(spacing: 8) {
                    Button("Edit") { onEdit() }
                        .font(.caption)
                        .buttonStyle(.bordered)
                    Button("Delete") { onDelete() }
                        .font(.caption)
                        .buttonStyle(.bordered)
                        .tint(.red)
                }
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(10)
    }

    private var isSecret: Bool {
        let lower = variable.name.lowercased()
        return lower.contains("secret") ||
            lower.contains("key") ||
            lower.contains("password") ||
            lower.contains("token")
    }

    private var displayValue: String {
        if isSecret && !showValue { return "••••••••" }
        return variable.value
    }
}

// MARK: - ToggleRow

struct ToggleRow: View {
    let title: String
    @Binding var value: Bool

    var body: some View {
        HStack {
            Text(title)
                .font(.subheadline)
            Spacer()
            Toggle("", isOn: $value)
                .labelsHidden()
        }
    }
}

// MARK: - FlavorRow

struct FlavorRow: View {
    let flavor: CCFlavor
    let isSelected: Bool
    let isCurrentFlavor: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(flavor.name.uppercased())
                            .font(.headline)
                            .fontWeight(.bold)
                            .foregroundStyle(.primary)
                        if isCurrentFlavor {
                            Text("CURRENT")
                                .font(.caption2)
                                .fontWeight(.bold)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.green.opacity(0.2))
                                .foregroundStyle(.green)
                                .cornerRadius(4)
                        }
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.blue)
                                .font(.title3)
                        }
                    }
                    HStack(spacing: 8) {
                        Label("\(flavor.cpus) vCPU", systemImage: "cpu")
                        Label("\(flavor.mem)MB", systemImage: "memorychip")
                        if flavor.gpus > 0 {
                            Label("\(flavor.gpus) GPU", systemImage: "display")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("€\(String(format: "%.3f", flavor.price))")
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundStyle(.green)
                    Text("per hour")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isCurrentFlavor)
        .opacity(isCurrentFlavor ? 0.6 : 1.0)
    }
}

// MARK: - FeatureBadge

struct FeatureBadge: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.blue)
            Text(text)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(8)
    }
}

// MARK: - Status Color Helper

/// Color used by tabs to render status pills consistently.
func colorForApplicationStatus(_ status: String) -> Color {
    switch status.lowercased() {
    case "running", "up":
        return .green
    case "deploying", "starting", "restarting":
        return .orange
    case "sleeping":
        return .blue
    case "stopped", "down":
        return .gray
    case "failed", "error":
        return .red
    case "loading...", "loading":
        return .blue
    default:
        return .gray
    }
}
