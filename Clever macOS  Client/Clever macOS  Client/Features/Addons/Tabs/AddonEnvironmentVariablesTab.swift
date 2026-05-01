import SwiftUI

// Add-on environment variables tab.
// Pulls the env-var dictionary from CCAddonService.getAddonEnvironmentVariables.
// On macOS, copy buttons go through Pasteboard.copy and a brief inline
// "Copied" badge replaces the iOS UINotificationFeedbackGenerator.
//
// Secrets-by-name (anything matching key/secret/password/token, case-insensitive)
// are masked behind a Show/Hide toggle so connection-string passwords don't
// flash in the UI when the user reaches for the copy button.
struct AddonEnvironmentVariablesTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    let addon: CCAddon
    let organizationId: String?

    @State private var environmentVariables: [String: String] = [:]
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var copyAllConfirmed = false

    private var sortedVariables: [(key: String, value: String)] {
        environmentVariables
            .sorted { $0.key < $1.key }
            .map { (key: $0.key, value: $0.value) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Environment Variables")
                    .font(.title2)
                    .fontWeight(.bold)
                Spacer()
                if !environmentVariables.isEmpty {
                    Button {
                        copyAllVariables()
                    } label: {
                        Label(copyAllConfirmed ? "Copied!" : "Copy All",
                              systemImage: copyAllConfirmed ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                }
                Button {
                    Task { await loadEnvironmentVariables() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(isLoading)
            }
            .padding()

            if isLoading && environmentVariables.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Loading environment variables...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundStyle(.orange)
                    Text("Failed to load environment variables")
                        .font(.headline)
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Retry") {
                        Task { await loadEnvironmentVariables() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else if environmentVariables.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "lock.doc")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No environment variables")
                        .font(.headline)
                    Text("This add-on doesn't expose any environment variables.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(sortedVariables, id: \.key) { entry in
                            AddonEnvVarRow(name: entry.key, value: entry.value)
                        }

                        UsageInstructionsCard(providerId: addon.provider.id)
                            .padding(.top, 16)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 16)
                }
            }
        }
        .task(id: addon.id) {
            await loadEnvironmentVariables()
        }
    }

    // MARK: - Loading

    private func loadEnvironmentVariables() async {
        // Prefer the embedded copy if the addon list response carried it.
        if let embedded = addon.env, !embedded.isEmpty {
            environmentVariables = embedded
            errorMessage = nil
            return
        }

        isLoading = true
        defer { isLoading = false }

        let addonIdToUse = addon.realId ?? addon.id
        do {
            let vars = try await coordinator.cleverCloudSDK.addons.getAddonEnvironmentVariables(
                addonId: addonIdToUse,
                organizationId: organizationId
            )
            environmentVariables = vars
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Actions

    private func copyAllVariables() {
        let envString = environmentVariables
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "\n")
        Pasteboard.copy(envString)
        copyAllConfirmed = true
        Task {
            try? await Task.sleep(for: .seconds(1))
            copyAllConfirmed = false
        }
    }
}

// MARK: - Single env-var row

private struct AddonEnvVarRow: View {
    let name: String
    let value: String

    @State private var showValue = false
    @State private var isCopied = false

    private var isSecret: Bool {
        let lower = name.lowercased()
        return lower.contains("secret")
            || lower.contains("password")
            || lower.contains("token")
            || lower.contains("key")
    }

    private var displayValue: String {
        if isSecret && !showValue { return "••••••••" }
        return value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: isSecret ? "lock.fill" : "textformat")
                    .foregroundStyle(isSecret ? .orange : .blue)
                Text(name)
                    .font(.system(.subheadline, design: .monospaced))
                    .fontWeight(.semibold)
                if isSecret {
                    Text("SECRET")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.2))
                        .foregroundStyle(.orange)
                        .cornerRadius(4)
                }
                Spacer()
                if isSecret {
                    Button(showValue ? "Hide" : "Show") {
                        showValue.toggle()
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                }
                Button {
                    Pasteboard.copy(value)
                    isCopied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1))
                        isCopied = false
                    }
                } label: {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(isCopied ? .green : .blue)
                }
                .buttonStyle(.borderless)
                .help("Copy value")
            }
            Text(displayValue)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .truncationMode(.tail)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(10)
    }
}

// MARK: - Usage instructions

private struct UsageInstructionsCard: View {
    let providerId: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Usage Instructions")
                .font(.headline)
            Text(usage)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .windowBackgroundColor))
                .cornerRadius(8)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(10)
    }

    private var usage: String {
        switch providerId.lowercased() {
        case "postgresql-addon", "postgres":
            return """
            // Node.js example
            const { Client } = require('pg');
            const client = new Client({
              connectionString: process.env.POSTGRESQL_ADDON_URI
            });
            """
        case "mysql-addon":
            return """
            // Node.js example
            const mysql = require('mysql2');
            const connection = mysql.createConnection(
              process.env.MYSQL_ADDON_URI
            );
            """
        case "redis-addon":
            return """
            // Node.js example
            const redis = require('redis');
            const client = redis.createClient({
              url: process.env.REDIS_URL
            });
            """
        case "mongodb-addon", "mongo":
            return """
            // Node.js example
            const { MongoClient } = require('mongodb');
            const client = new MongoClient(
              process.env.MONGODB_ADDON_URI
            );
            """
        default:
            return "Check the add-on documentation for usage instructions."
        }
    }
}
