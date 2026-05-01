import SwiftUI

// Add-on logs tab. The Clever Cloud add-on log endpoint is request/response
// (no SSE), so we model this as a snapshot loader with a manual Refresh +
// optional auto-refresh polling every 3 s. Buffer-cap policy mirrors the
// iOS reference (max 250 entries).
//
// Filtering: text search + log-level chip. Anchored to the top because newest
// entries arrive at the front (`order=desc`).
struct AddonLogsTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    let addon: CCAddon
    let organizationId: String?

    private static let initialLogsLimit = 50
    private static let maxLogsBufferSize = 250

    @State private var logs: [CCLogEntry] = []
    @State private var isLoadingLogs = false
    @State private var logsError: String?
    @State private var searchText = ""
    @State private var selectedLogLevel: CCLogLevel?
    @State private var autoRefresh = false
    @State private var pollTask: Task<Void, Never>?

    private var filteredLogs: [CCLogEntry] {
        logs.filter { entry in
            (selectedLogLevel == nil || entry.level == selectedLogLevel) &&
            (searchText.isEmpty || entry.message.localizedCaseInsensitiveContains(searchText))
        }
        .sorted { $0.timestamp < $1.timestamp }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Add-on Logs")
                    .font(.title2)
                    .fontWeight(.bold)
                if autoRefresh {
                    Label("Polling", systemImage: "dot.radiowaves.left.and.right")
                        .font(.caption)
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(.green.opacity(0.12), in: Capsule())
                }
                Spacer()
                Button {
                    logs.removeAll()
                } label: {
                    Label("Clear", systemImage: "trash")
                }
                .buttonStyle(.bordered)
                .keyboardShortcut("k", modifiers: .command)
                .disabled(logs.isEmpty)

                Toggle(isOn: Binding(
                    get: { autoRefresh },
                    set: { newValue in
                        autoRefresh = newValue
                        if newValue { startPolling() } else { stopPolling() }
                    }
                )) {
                    Label(autoRefresh ? "Pause" : "Auto-refresh",
                          systemImage: autoRefresh ? "pause.fill" : "play.fill")
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)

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
        .task(id: addon.id) {
            stopPolling()
            autoRefresh = false
            await loadLogs()
        }
        .onDisappear {
            stopPolling()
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
            let isUnsupported = logsError.contains("400") || logsError.contains("404")
            VStack(spacing: 8) {
                Image(systemName: isUnsupported ? "exclamationmark.octagon" : "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundStyle(isUnsupported ? .red : .orange)
                Text(isUnsupported ? "Logs Not Available" : "Failed to load logs")
                    .font(.headline)
                Text(isUnsupported
                     ? "This add-on doesn't support logs via the API yet."
                     : logsError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if !isUnsupported {
                    Button("Retry") { Task { await loadLogs() } }
                        .buttonStyle(.borderedProminent)
                }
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
                Text("Snapshot fetches up to \(Self.initialLogsLimit) entries. Auto-refresh polls every 3 seconds and keeps a rolling buffer of \(Self.maxLogsBufferSize).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(filteredLogs) { entry in
                            AddonLogRow(entry: entry)
                                .id(entry.id)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 12)
                }
                .onChange(of: filteredLogs.last?.id) { _, _ in
                    if autoRefresh, let last = filteredLogs.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    // MARK: - Loading

    private func loadLogs() async {
        isLoadingLogs = true
        defer { isLoadingLogs = false }
        do {
            let newLogs = try await coordinator.cleverCloudSDK.addons.getAddonLogs(
                addonId: addon.id,
                organizationId: organizationId,
                limit: Self.initialLogsLimit,
                order: "desc"
            )
            // Merge: keep only entries we don't already have, prepend the rest,
            // then trim the rolling buffer cap.
            let existingIds = Set(logs.map { $0.id })
            let unique = newLogs.filter { !existingIds.contains($0.id) }
            var merged = unique + logs
            if merged.count > Self.maxLogsBufferSize {
                merged = Array(merged.prefix(Self.maxLogsBufferSize))
            }
            logs = merged
            logsError = nil
        } catch {
            logsError = error.localizedDescription
        }
    }

    // MARK: - Polling

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { @MainActor in
            while !Task.isCancelled && autoRefresh {
                await loadLogs()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }
}

// MARK: - Log row

private struct AddonLogRow: View {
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
