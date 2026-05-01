import SwiftUI

// Deployments tab: list of deployments fetched on appear.
struct DeploymentsTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    let application: CCApplication
    let organizationId: String?

    @State private var deployments: [CCDeployment] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Deployments")
                    .font(.title2)
                    .fontWeight(.bold)
                Spacer()
                Button {
                    Task { await loadDeployments() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(isLoading)
            }
            .padding()

            content
        }
        .task(id: application.id) {
            await loadDeployments()
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            VStack(spacing: 8) {
                ProgressView()
                Text("Loading deployments...")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundStyle(.orange)
                Text("Failed to load deployments")
                    .font(.headline)
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Retry") { Task { await loadDeployments() } }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        } else if deployments.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "tray")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("No deployments yet")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(deployments) { deployment in
                        DeploymentRow(deployment: deployment)
                    }
                }
                .padding()
            }
        }
    }

    private func loadDeployments() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            deployments = try await coordinator.cleverCloudSDK.deployments.getDeployments(
                applicationId: application.id,
                organizationId: organizationId,
                filter: nil
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Deployment Row

struct DeploymentRow: View {
    let deployment: CCDeployment

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack {
                statusIcon
                    .font(.title2)
            }
            .frame(width: 40)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(deployment.displayAction).font(.headline)
                    Spacer()
                    Text(deployment.displayState)
                        .font(.caption)
                        .fontWeight(.semibold)
                }

                if let commit = deployment.shortCommit, let branch = deployment.branch {
                    HStack {
                        Label(commit, systemImage: "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("•").foregroundStyle(.secondary)
                        Label(branch, systemImage: "arrow.branch")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if let branch = deployment.branch {
                    Label(branch, systemImage: "arrow.branch")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Label(deployment.createdAt.formatted(date: .abbreviated, time: .shortened), systemImage: "clock")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if let duration = deployment.humanDuration {
                        Text("•").foregroundStyle(.secondary)
                        Text("Duration: \(duration)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if let triggeredBy = deployment.triggeredBy {
                    Label("Triggered by \(triggeredBy)", systemImage: "person.circle")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(10)
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch deployment.state.uppercased() {
        case "WIP", "QUEUED":
            ProgressView().scaleEffect(0.8)
        case "SUCCESS":
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case "FAIL", "FAILED":
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
        case "CANCELLED":
            Image(systemName: "stop.circle.fill")
                .foregroundStyle(.gray)
        default:
            Image(systemName: "circle.fill")
                .foregroundStyle(.blue)
        }
    }
}
