import SwiftUI

// Advanced tab: dangerous operations. For now this hosts a duplicate of the
// "Delete Application" button that lives on the Configuration tab — kept as a
// separate place because the iOS app surfaces both. Restart action is here too
// for parity with the iOS Advanced tab content.
struct AdvancedTab: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(AppState.self) private var appState

    let application: CCApplication
    let organizationId: String?

    @State private var showingDeleteConfirmation = false
    @State private var isDeleting = false
    @State private var actionMessage: String?

    @State private var isRestarting = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Advanced Settings")
                    .font(.title2)
                    .fontWeight(.bold)
                Text("Dangerous operations")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                restartSection
                dangerSection

                if let actionMessage {
                    Text(actionMessage)
                        .font(.caption)
                        .foregroundStyle(.blue)
                        .padding(.horizontal)
                }

                Spacer(minLength: 40)
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
        .alert("Delete Application", isPresented: $showingDeleteConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                Task { await deleteApplication() }
            }
        } message: {
            Text("Are you sure you want to delete \"\(application.name)\"? This action cannot be undone.")
        }
    }

    private var restartSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "arrow.clockwise.circle.fill").foregroundStyle(.orange)
                Text("Restart Application").font(.headline)
            }
            Text("Triggers a redeploy that recreates the runtime instances.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                Task { await restartApplication() }
            } label: {
                HStack {
                    if isRestarting { ProgressView().scaleEffect(0.7) }
                    Image(systemName: "arrow.clockwise")
                    Text(isRestarting ? "Restarting..." : "Restart Now")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .disabled(isRestarting)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(12)
    }

    private var dangerSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                Text("Danger Zone")
                    .font(.headline)
                    .foregroundStyle(.red)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Delete Application")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text("Once you delete an application, there is no going back. Please be certain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    showingDeleteConfirmation = true
                } label: {
                    HStack {
                        if isDeleting { ProgressView().scaleEffect(0.7) }
                        Image(systemName: "trash")
                        Text(isDeleting ? "Deleting..." : "Delete Application")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(isDeleting)
            }
            .padding()
            .background(Color(nsColor: .windowBackgroundColor))
            .cornerRadius(12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.red.opacity(0.08))
        .cornerRadius(12)
    }

    private func restartApplication() async {
        isRestarting = true
        defer { isRestarting = false }
        do {
            try await coordinator.cleverCloudSDK.applications.restartApplication(
                applicationId: application.id,
                organizationId: organizationId
            )
            actionMessage = "✅ Restart request sent"
        } catch {
            actionMessage = "❌ Failed to restart: \(error.localizedDescription)"
        }
        try? await Task.sleep(for: .seconds(4))
        actionMessage = nil
    }

    private func deleteApplication() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await coordinator.cleverCloudSDK.applications.deleteApplication(
                applicationId: application.id,
                organizationId: organizationId
            )
            actionMessage = "✅ Application deleted"
            await appState.refreshOrganizationData()
        } catch {
            actionMessage = "❌ Failed to delete: \(error.localizedDescription)"
            try? await Task.sleep(for: .seconds(5))
            actionMessage = nil
        }
    }
}
