import SwiftUI

// Header shown above the tab view. Displays the app name, ID, status pill,
// resource summary cards, and quick action buttons (start/stop/restart/redeploy/refresh).
//
// Action handlers are passed in as closures so the root view owns the SDK
// calls; this struct stays a thin presentation layer.
struct ApplicationHeader: View {

    let application: CCApplication
    let applicationStatus: String

    let isStarting: Bool
    let isStopping: Bool
    let isRestarting: Bool
    let isRedeploying: Bool
    let isRefreshing: Bool
    let actionMessage: String?

    let onStart: () -> Void
    let onStop: () -> Void
    let onRestart: () -> Void
    let onRedeploy: () -> Void
    let onRefresh: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                Image(systemName: "app.badge.fill")
                    .foregroundStyle(.purple)
                    .font(.title)

                VStack(alignment: .leading, spacing: 2) {
                    Text(application.name)
                        .font(.title2)
                        .fontWeight(.bold)
                    Text("ID: \(application.id)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                Spacer()

                statusBadge
            }

            HStack(spacing: 20) {
                InfoCard(
                    icon: "cpu",
                    title: "Instance",
                    value: instanceDisplayName,
                    subtitle: instanceSpecs
                )

                InfoCard(
                    icon: "location",
                    title: "Zone",
                    value: application.zone.uppercased(),
                    subtitle: "Region"
                )

                InfoCard(
                    icon: "number",
                    title: "Scale",
                    value: "\(application.instance.minInstances)-\(application.instance.maxInstances)",
                    subtitle: "Instances"
                )
            }

            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    ActionButton(
                        title: isStarting ? "Starting..." : "Start",
                        icon: isStarting ? "hourglass" : "play.fill",
                        color: .green,
                        isLoading: isStarting,
                        action: onStart
                    )
                    ActionButton(
                        title: isStopping ? "Stopping..." : "Stop",
                        icon: isStopping ? "hourglass" : "stop.fill",
                        color: .red,
                        isLoading: isStopping,
                        action: onStop
                    )
                    ActionButton(
                        title: isRestarting ? "Restarting..." : "Restart",
                        icon: isRestarting ? "hourglass" : "arrow.clockwise",
                        color: .orange,
                        isLoading: isRestarting,
                        action: onRestart
                    )
                    Spacer()
                }

                HStack(spacing: 12) {
                    ActionButton(
                        title: isRedeploying ? "Redeploying..." : "Redeploy",
                        icon: isRedeploying ? "hourglass" : "arrow.up.doc",
                        color: .purple,
                        isLoading: isRedeploying,
                        action: onRedeploy
                    )
                    ActionButton(
                        title: isRefreshing ? "Refreshing..." : "Refresh",
                        icon: isRefreshing ? "hourglass" : "arrow.clockwise",
                        color: .blue,
                        isLoading: isRefreshing,
                        action: onRefresh
                    )
                    Spacer()
                }
            }

            if let actionMessage {
                Text(actionMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
    }

    // MARK: - Computed views

    private var statusBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(colorForApplicationStatus(applicationStatus))
                .frame(width: 8, height: 8)
            Text(applicationStatus)
                .font(.caption)
                .fontWeight(.medium)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(colorForApplicationStatus(applicationStatus).opacity(0.15))
        .cornerRadius(12)
    }

    private var instanceSpecs: String {
        let flavor = application.instance.minFlavor
        if let memory = flavor.memory, !memory.formatted.isEmpty {
            return "\(flavor.cpus) vCPU, \(memory.formatted)"
        }
        let memMB = flavor.mem
        if memMB >= 1024 {
            return "\(flavor.cpus) vCPU, \(memMB / 1024) GB"
        }
        return "\(flavor.cpus) vCPU, \(memMB) MB"
    }

    private var instanceDisplayName: String {
        let runtime = application.instance.type.capitalized
        let flavor = application.instance.minFlavor.name.uppercased()
        return "\(runtime) \(flavor)"
    }
}
