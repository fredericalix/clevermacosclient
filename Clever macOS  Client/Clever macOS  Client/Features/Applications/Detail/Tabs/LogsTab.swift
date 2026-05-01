import SwiftUI

// Logs tab with two modes:
//   - Snapshot (default): one-shot historical fetch (last 24 h, capped to 250).
//   - Live tail: AsyncThrowingStream from CCApplicationService that yields
//     entries as they arrive, with auto-reconnect on transient errors and a
//     500-entry rolling buffer.
struct LogsTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    let application: CCApplication
    let organizationId: String?

    private static let maxBuffer = 500

    @State private var logs: [CCLogEntry] = []
    @State private var isLoadingLogs = false
    @State private var logsError: String?
    @State private var searchText: String = ""
    @State private var selectedLogLevel: CCLogLevel?
    @State private var isLive = false
    @State private var liveTask: Task<Void, Never>?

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
                if isLive {
                    Label("Live", systemImage: "dot.radiowaves.left.and.right")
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
                    get: { isLive },
                    set: { newValue in
                        isLive = newValue
                        if newValue { startLiveTail() } else { stopLiveTail() }
                    }
                )) {
                    Label(isLive ? "Pause" : "Live tail",
                          systemImage: isLive ? "pause.fill" : "play.fill")
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)

                Button {
                    Task { await loadSnapshot() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(isLoadingLogs || isLive)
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
            // Stop any previous live tail when switching apps.
            stopLiveTail()
            isLive = false
            await loadSnapshot()
        }
        .onDisappear {
            stopLiveTail()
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
                Button("Retry") { Task { await loadSnapshot() } }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        } else if filteredLogs.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text(logs.isEmpty ? (isLive ? "Waiting for live entries…" : "No logs yet") : "No matching logs")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text("Snapshot fetches up to 250 entries. Live tail buffers \(Self.maxBuffer); older entries roll off.")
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
                            LogRow(entry: entry)
                                .id(entry.id)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 12)
                }
                .onChange(of: filteredLogs.first?.id) { _, _ in
                    if isLive, let first = filteredLogs.first {
                        proxy.scrollTo(first.id, anchor: .top)
                    }
                }
            }
        }
    }

    private func loadSnapshot() async {
        isLoadingLogs = true
        logsError = nil
        defer { isLoadingLogs = false }
        do {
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

    private func startLiveTail() {
        liveTask?.cancel()
        logsError = nil
        let stream = coordinator.cleverCloudSDK.applications.streamApplicationLogs(
            applicationId: application.id,
            organizationId: organizationId
        )
        liveTask = Task { @MainActor in
            do {
                for try await entry in stream {
                    if Task.isCancelled { return }
                    logs.insert(entry, at: 0)
                    if logs.count > Self.maxBuffer {
                        logs.removeLast(logs.count - Self.maxBuffer)
                    }
                }
            } catch {
                if !Task.isCancelled {
                    logsError = "Live tail error: \(error.localizedDescription)"
                    isLive = false
                }
            }
        }
    }

    private func stopLiveTail() {
        liveTask?.cancel()
        liveTask = nil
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
