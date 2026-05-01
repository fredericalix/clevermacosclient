import SwiftUI

// Logs tab: one-shot historical fetch via cleverCloudSDK.applications.getApplicationLogs.
// Live tail (AsyncThrowingStream) lands in Phase 6 — see TODO below.
struct LogsTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    let application: CCApplication
    let organizationId: String?

    @State private var logs: [CCLogEntry] = []
    @State private var isLoadingLogs = false
    @State private var logsError: String?
    @State private var searchText: String = ""
    @State private var selectedLogLevel: CCLogLevel?

    private var filteredLogs: [CCLogEntry] {
        logs.filter { entry in
            (selectedLogLevel == nil || entry.level == selectedLogLevel) &&
            (searchText.isEmpty || entry.message.localizedCaseInsensitiveContains(searchText))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Application Logs")
                    .font(.title2)
                    .fontWeight(.bold)
                Spacer()
                Button {
                    Task { await loadLogs() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(isLoadingLogs)
            }
            .padding()

            HStack(spacing: 12) {
                TextField("Search logs", text: $searchText)
                    .textFieldStyle(.roundedBorder)

                Picker("Level", selection: $selectedLogLevel) {
                    Text("All").tag(Optional<CCLogLevel>.none)
                    ForEach(CCLogLevel.allCases, id: \.self) { level in
                        Text(level.rawValue.capitalized).tag(Optional(level))
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 140)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)

            content
        }
        .task(id: application.id) {
            await loadLogs()
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoadingLogs && logs.isEmpty {
            VStack(spacing: 8) {
                ProgressView()
                Text("Loading logs...")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let logsError {
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundStyle(.orange)
                Text("Failed to load logs")
                    .font(.headline)
                Text(logsError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Retry") { Task { await loadLogs() } }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        } else if filteredLogs.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text(logs.isEmpty ? "No logs yet" : "No matching logs")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text("Up to 250 entries are fetched at a time. Live tail arrives in a later phase.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(filteredLogs) { entry in
                        LogRow(entry: entry)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 12)
            }
        }
    }

    private func loadLogs() async {
        isLoadingLogs = true
        logsError = nil
        defer { isLoadingLogs = false }
        do {
            // TODO: Phase 6 — replace this one-shot fetch with an AsyncThrowingStream
            // live-tail driven by a button toggle in the toolbar.
            let entries = try await coordinator.cleverCloudSDK.applications.getApplicationLogs(
                applicationId: application.id,
                organizationId: organizationId,
                limit: 250
            )
            logs = entries
        } catch {
            logsError = error.localizedDescription
        }
    }
}

private struct LogRow: View {
    let entry: CCLogEntry

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: entry.level.icon)
                .foregroundStyle(color(for: entry.level))
                .font(.caption)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.message)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    Text(entry.timestamp.formatted(date: .abbreviated, time: .standard))
                    if let source = entry.source {
                        Text("•")
                        Text(source)
                    }
                    if let instanceId = entry.instanceId {
                        Text("•")
                        Text(instanceId)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(6)
    }

    private func color(for level: CCLogLevel) -> Color {
        switch level {
        case .debug: return .gray
        case .info: return .blue
        case .warning: return .orange
        case .error: return .red
        }
    }
}
