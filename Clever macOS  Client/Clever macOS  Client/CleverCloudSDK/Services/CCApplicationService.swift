import Foundation

/// Service for managing Clever Cloud applications.
///
/// All public methods are async/throws and signed with OAuth 1.0a through
/// the shared `CCHTTPClient`. Originally Combine-based on iOS.
public nonisolated final class CCApplicationService: Sendable {

    // MARK: - Properties

    private let httpClient: CCHTTPClient

    /// JavaScript encodeURIComponent-compatible character set for domain encoding.
    private static let jsEncodeURIComponentAllowed = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()"
    )

    // MARK: - Initialization

    public init(httpClient: CCHTTPClient) {
        self.httpClient = httpClient
    }

    // MARK: - CRUD Operations

    /// Get all applications for the current user.
    public func getApplications() async throws -> [CCApplication] {
        debugLog("ℹ️ 🚀 CCApplicationService.getApplications()")
        return try await httpClient.get("/self/applications", apiVersion: .v2)
    }

    /// Get applications for a specific organization.
    public func getApplications(forOrganization organizationId: String) async throws -> [CCApplication] {
        try await httpClient.get("/organisations/\(organizationId)/applications", apiVersion: .v2)
    }

    /// Get a specific application by ID (personal space).
    public func getApplication(applicationId: String) async throws -> CCApplication {
        try await httpClient.get("/self/applications/\(applicationId)", apiVersion: .v2)
    }

    /// Update an existing application.
    public func updateApplication(
        applicationId: String,
        update: CCApplicationUpdate
    ) async throws -> CCApplication {
        try await httpClient.put("/self/applications/\(applicationId)", body: update, apiVersion: .v2)
    }

    /// Delete an application.
    /// - Parameters:
    ///   - applicationId: The application ID to delete.
    ///   - organizationId: Organization ID, nil for personal space.
    public func deleteApplication(applicationId: String, organizationId: String? = nil) async throws {
        let endpoint = buildApplicationEndpoint(applicationId: applicationId, organizationId: organizationId)
        try await httpClient.deleteRaw(endpoint, apiVersion: .v2)
    }

    // MARK: - Application State Management

    /// Start an application (redeploy) - same as restart.
    public func startApplication(applicationId: String, organizationId: String? = nil) async throws {
        let endpoint = buildApplicationEndpoint(applicationId: applicationId, organizationId: organizationId, path: "/instances")
        let _: CCHTTPClient.EmptyResponse = try await httpClient.postWithoutBody(endpoint, apiVersion: .v2)
    }

    /// Stop an application (undeploy).
    public func stopApplication(applicationId: String, organizationId: String? = nil) async throws {
        let endpoint = buildApplicationEndpoint(applicationId: applicationId, organizationId: organizationId, path: "/instances")
        try await httpClient.deleteRaw(endpoint, apiVersion: .v2)
    }

    /// Restart an application (redeploy) - same as start.
    public func restartApplication(applicationId: String, organizationId: String? = nil) async throws {
        let endpoint = buildApplicationEndpoint(applicationId: applicationId, organizationId: organizationId, path: "/instances")
        let _: CCHTTPClient.EmptyResponse = try await httpClient.postWithoutBody(endpoint, apiVersion: .v2)
    }

    // MARK: - Helper Methods

    private func buildApplicationEndpoint(applicationId: String, organizationId: String?, path: String = "") -> String {
        if let orgId = organizationId, orgId.hasPrefix("orga_") {
            return "/organisations/\(orgId)/applications/\(applicationId)\(path)"
        } else {
            return "/self/applications/\(applicationId)\(path)"
        }
    }

    // MARK: - Application Instance Management

    /// Get all instances for an application (personal space).
    public func getApplicationInstances(applicationId: String) async throws -> [CCApplicationInstance] {
        debugLog("ℹ️ 🚀 CCApplicationService.getApplicationInstances(\(applicationId))")
        return try await httpClient.get("/self/applications/\(applicationId)/instances", apiVersion: .v2)
    }

    /// Get all instances for an application in an organization.
    public func getApplicationInstances(applicationId: String, organizationId: String) async throws -> [CCApplicationInstance] {
        debugLog("ℹ️ 🚀 CCApplicationService.getApplicationInstances(\(applicationId), org: \(organizationId))")
        return try await httpClient.get("/organisations/\(organizationId)/applications/\(applicationId)/instances", apiVersion: .v2)
    }

    // MARK: - Environment Variables

    /// Get environment variables for an application.
    public func getEnvironmentVariables(applicationId: String, organizationId: String? = nil) async throws -> [CCEnvironmentVariable] {
        let endpoint = orgScopedPath("applications/\(applicationId)/env", organizationId: organizationId)
        return try await httpClient.get(endpoint, apiVersion: .v2)
    }

    /// Set environment variables for an application.
    public func setEnvironmentVariables(
        applicationId: String,
        variables: [CCEnvironmentVariable],
        organizationId: String? = nil
    ) async throws {
        let endpoint = orgScopedPath("applications/\(applicationId)/env", organizationId: organizationId)
        let _: CCHTTPClient.EmptyResponse = try await httpClient.put(endpoint, body: variables, apiVersion: .v2)
    }

    /// Add or update a single environment variable.
    public func setEnvironmentVariable(
        applicationId: String,
        variable: CCEnvironmentVariable,
        organizationId: String? = nil
    ) async throws {
        let endpoint = orgScopedPath("applications/\(applicationId)/env/\(variable.name)", organizationId: organizationId)
        let _: CCHTTPClient.EmptyResponse = try await httpClient.put(endpoint, body: variable, apiVersion: .v2)
    }

    /// Remove an environment variable.
    public func removeEnvironmentVariable(
        applicationId: String,
        name: String,
        organizationId: String? = nil
    ) async throws {
        let endpoint = orgScopedPath("applications/\(applicationId)/env/\(name)", organizationId: organizationId)
        try await httpClient.deleteRaw(endpoint, apiVersion: .v2)
    }

    // MARK: - Scaling

    /// Static catalogue of available flavors. Mirrors `/v2/products/instances`
    /// from the Clever Cloud API (kept hard-coded here to avoid an extra round-trip).
    public func getAvailableFlavors() async throws -> [CCFlavor] {
        return [
            CCFlavor(name: "pico", mem: 337, cpus: 1, gpus: 0, disk: 0, price: 0.0,
                     available: true, microservice: false, machine_learning: false, nice: 0, price_id: "pico",
                     memory: CCMemoryInfo(unit: "MB", value: 337, formatted: "337 MB"),
                     cpuFactor: 1.0, memFactor: 1.0),
            CCFlavor(name: "nano", mem: 582, cpus: 1, gpus: 0, disk: 0, price: 0.0083333333,
                     available: true, microservice: false, machine_learning: false, nice: 0, price_id: "nano",
                     memory: CCMemoryInfo(unit: "MB", value: 582, formatted: "582 MB"),
                     cpuFactor: 1.0, memFactor: 1.0),
            CCFlavor(name: "XS", mem: 1152, cpus: 1, gpus: 0, disk: 0, price: 0.0222222222,
                     available: true, microservice: false, machine_learning: false, nice: 0, price_id: "XS",
                     memory: CCMemoryInfo(unit: "MB", value: 1152, formatted: "1152 MB"),
                     cpuFactor: 1.0, memFactor: 1.0),
            CCFlavor(name: "S", mem: 2048, cpus: 2, gpus: 0, disk: 0, price: 0.0444444444,
                     available: true, microservice: false, machine_learning: false, nice: 0, price_id: "S",
                     memory: CCMemoryInfo(unit: "MB", value: 2048, formatted: "2 GB"),
                     cpuFactor: 2.0, memFactor: 2.0),
            CCFlavor(name: "M", mem: 4096, cpus: 4, gpus: 0, disk: 0, price: 0.0888888889,
                     available: true, microservice: false, machine_learning: false, nice: 0, price_id: "M",
                     memory: CCMemoryInfo(unit: "MB", value: 4096, formatted: "4 GB"),
                     cpuFactor: 4.0, memFactor: 4.0),
            CCFlavor(name: "L", mem: 8192, cpus: 6, gpus: 0, disk: 0, price: 0.1777777778,
                     available: true, microservice: false, machine_learning: false, nice: 0, price_id: "L",
                     memory: CCMemoryInfo(unit: "MB", value: 8192, formatted: "8 GB"),
                     cpuFactor: 6.0, memFactor: 6.0),
            CCFlavor(name: "XL", mem: 16384, cpus: 8, gpus: 0, disk: 0, price: 0.3555555556,
                     available: true, microservice: false, machine_learning: false, nice: 0, price_id: "XL",
                     memory: CCMemoryInfo(unit: "MB", value: 16384, formatted: "16 GB"),
                     cpuFactor: 8.0, memFactor: 8.0),
            CCFlavor(name: "2XL", mem: 24576, cpus: 12, gpus: 0, disk: 0, price: 0.5333333334,
                     available: true, microservice: false, machine_learning: false, nice: 0, price_id: "2XL",
                     memory: CCMemoryInfo(unit: "MB", value: 24576, formatted: "24 GB"),
                     cpuFactor: 12.0, memFactor: 12.0),
            CCFlavor(name: "3XL", mem: 32768, cpus: 16, gpus: 0, disk: 0, price: 0.7111111112,
                     available: true, microservice: false, machine_learning: false, nice: 0, price_id: "3XL",
                     memory: CCMemoryInfo(unit: "MB", value: 32768, formatted: "32 GB"),
                     cpuFactor: 16.0, memFactor: 16.0),
        ]
    }

    // MARK: - Domains

    /// Get domains for an application (personal space).
    public func getDomains(applicationId: String) async throws -> [CCDomain] {
        try await httpClient.get("/self/applications/\(applicationId)/vhosts", apiVersion: .v2)
    }

    /// Get domains for an application with organization context.
    public func getDomainsForOrganization(applicationId: String, organizationId: String) async throws -> [CCDomain] {
        try await httpClient.get("/organisations/\(organizationId)/applications/\(applicationId)/vhosts", apiVersion: .v2)
    }

    /// Add a domain to an application.
    public func addDomain(applicationId: String, organizationId: String, domain: String) async throws {
        guard let encodedDomain = domain.addingPercentEncoding(withAllowedCharacters: Self.jsEncodeURIComponentAllowed) else {
            throw CCError.invalidParameters("Invalid domain name")
        }
        let _: CCHTTPClient.EmptyResponse = try await httpClient.put(
            "/organisations/\(organizationId)/applications/\(applicationId)/vhosts/\(encodedDomain)",
            body: EmptyRequest(),
            apiVersion: .v2
        )
    }

    /// Remove a domain from an application.
    public func removeDomain(applicationId: String, organizationId: String, domain: String) async throws {
        guard let encodedDomain = domain.addingPercentEncoding(withAllowedCharacters: Self.jsEncodeURIComponentAllowed) else {
            throw CCError.invalidParameters("Failed to encode domain name")
        }
        try await httpClient.deleteRaw(
            "/organisations/\(organizationId)/applications/\(applicationId)/vhosts/\(encodedDomain)",
            apiVersion: .v2
        )
    }

    /// Set favorite domain for an application.
    public func setFavoriteDomain(applicationId: String, organizationId: String, domain: String) async throws {
        let body = FavoriteDomainRequest(fqdn: domain)
        let _: CCHTTPClient.EmptyResponse = try await httpClient.put(
            "/organisations/\(organizationId)/applications/\(applicationId)/vhosts/favourite",
            body: body,
            apiVersion: .v2
        )
    }

    // MARK: - Deployment Management

    /// Get deployment information.
    public func getDeployments(applicationId: String) async throws -> [CCDeployment] {
        try await httpClient.get("/self/applications/\(applicationId)/deployments", apiVersion: .v2)
    }

    /// Trigger a new deployment.
    public func deploy(applicationId: String) async throws -> CCDeployment {
        try await httpClient.post("/self/applications/\(applicationId)/deployments", body: EmptyRequest(), apiVersion: .v2)
    }

    /// Cancel a deployment.
    public func cancelDeployment(applicationId: String, deploymentId: String) async throws {
        try await httpClient.deleteRaw("/self/applications/\(applicationId)/deployments/\(deploymentId)", apiVersion: .v2)
    }

    // MARK: - Add-ons

    /// Get linked add-ons for an application.
    public func getLinkedAddons(applicationId: String) async throws -> [CCAddonLink] {
        try await httpClient.get("/self/applications/\(applicationId)/addons", apiVersion: .v2)
    }

    /// Link an add-on to an application.
    public func linkAddon(applicationId: String, addonId: String) async throws {
        let body = AddonLinkRequest(addon_id: addonId)
        let _: CCHTTPClient.EmptyResponse = try await httpClient.post("/self/applications/\(applicationId)/addons", body: body, apiVersion: .v2)
    }

    /// Unlink an add-on from an application.
    public func unlinkAddon(applicationId: String, addonId: String) async throws {
        try await httpClient.deleteRaw("/self/applications/\(applicationId)/addons/\(addonId)", apiVersion: .v2)
    }

    // MARK: - Application Logs

    /// Fetch a one-shot historical batch of log entries from the SSE endpoint.
    ///
    /// The continuous live-tail (AsyncThrowingStream) lands in Phase 6.
    /// - Parameters:
    ///   - applicationId: Application ID.
    ///   - organizationId: Optional organization ID.
    ///   - limit: Maximum number of log entries to fetch (default 100).
    ///   - since: Earliest timestamp to fetch from. Defaults to 24h ago.
    public func getApplicationLogs(
        applicationId: String,
        organizationId: String? = nil,
        limit: Int = 100,
        since: Date? = nil
    ) async throws -> [CCLogEntry] {
        let sinceDate = since ?? Date().addingTimeInterval(-24 * 3600)
        let sinceStr = ISO8601DateFormatter().string(from: sinceDate)
        let endpoint = Self.logsEndpoint(applicationId: applicationId, organizationId: organizationId)
            + "?limit=\(limit)&since=\(sinceStr)"

        let data = try await httpClient.getSSEData(endpoint, apiVersion: .v4, timeout: 10)
        let sseText = String(data: data, encoding: .utf8) ?? ""
        return Self.parseSSELogEvents(sseText)
    }

    /// Live-tail logs as an AsyncThrowingStream. Yields entries as they arrive
    /// from the SSE endpoint; reconnects with exponential backoff on transient
    /// errors (sleep/wake, server hiccup). Cancellation propagates from the
    /// consumer via Task.cancel().
    public func streamApplicationLogs(
        applicationId: String,
        organizationId: String? = nil
    ) -> AsyncThrowingStream<CCLogEntry, Error> {
        let endpoint = Self.logsEndpoint(applicationId: applicationId, organizationId: organizationId)
        let httpClient = self.httpClient

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await event in httpClient.sseEvents(endpoint, apiVersion: .v4) {
                        try Task.checkCancellation()
                        if let entry = Self.parseSSEEvent(event) {
                            continuation.yield(entry)
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func logsEndpoint(applicationId: String, organizationId: String?) -> String {
        if let orgId = organizationId {
            return "/logs/organisations/\(orgId)/applications/\(applicationId)/logs"
        }
        return "/logs/self/applications/\(applicationId)/logs"
    }

    // MARK: - SSE parsing helpers

    /// Parse a stream of SSE text into log entries by iterating each line and
    /// decoding any `data:` line independently. Doesn't rely on `\n\n` event
    /// boundaries because URLSession.bytes.lines doesn't yield empty lines —
    /// the buffer never contains them — so block-based splitting was always
    /// returning a single monolithic event.
    static func parseSSELogEvents(_ sseText: String) -> [CCLogEntry] {
        var entries: [CCLogEntry] = []
        for rawLine in sseText.components(separatedBy: "\n") {
            guard rawLine.hasPrefix("data:") else { continue }
            var jsonString = String(rawLine.dropFirst(5))
            if jsonString.hasPrefix(" ") { jsonString = String(jsonString.dropFirst()) }
            if let entry = parseLogJSON(jsonString) {
                entries.append(entry)
            }
        }
        debugLog("ℹ️ 📋 [CCApplicationService] Parsed \(entries.count) log entries from \(sseText.count) bytes of SSE")
        if entries.isEmpty && sseText.count > 0 {
            debugLog("⚠️ [CCApplicationService] SSE preview: \(sseText.prefix(400))")
        }
        entries.sort { $0.timestamp > $1.timestamp }
        return entries
    }

    /// Parse a single SSE event frame (one block yielded by sseEvents). Returns
    /// nil for explicit HEARTBEAT events and unrecognised event types,
    /// otherwise tries each `data:` line in the frame and returns the first
    /// log entry it can decode.
    static func parseSSEEvent(_ event: String) -> CCLogEntry? {
        var eventType: String?
        var dataLines: [String] = []
        for line in event.components(separatedBy: "\n") {
            if line.hasPrefix("data:") {
                var value = String(line.dropFirst(5))
                if value.hasPrefix(" ") { value = String(value.dropFirst()) }
                dataLines.append(value)
            } else if line.hasPrefix("event:") {
                var value = String(line.dropFirst(6))
                if value.hasPrefix(" ") { value = String(value.dropFirst()) }
                eventType = value
            }
        }
        if let eventType {
            if eventType == "HEARTBEAT" { return nil }
            if eventType != "APPLICATION_LOG", eventType != "log" { return nil }
        }
        for jsonString in dataLines {
            if let entry = parseLogJSON(jsonString) { return entry }
        }
        return nil
    }

    /// Decode a single `data:` payload (already stripped of the `data:` prefix)
    /// into a CCLogEntry. Returns nil if the JSON doesn't look like a log
    /// frame (no message, can't decode).
    static func parseLogJSON(_ jsonString: String) -> CCLogEntry? {
        guard !jsonString.isEmpty,
              let data = jsonString.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message = (json["message"] as? String) ?? (json["msg"] as? String)
        else { return nil }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp: Date
        if let dateStr = json["date"] as? String {
            timestamp = iso.date(from: dateStr) ?? ISO8601DateFormatter().date(from: dateStr) ?? Date()
        } else {
            timestamp = Date()
        }

        let level: CCLogLevel
        if let severity = json["severity"] as? String {
            switch severity.lowercased() {
            case "debug": level = .debug
            case "warning", "warn": level = .warning
            case "error", "err", "critical", "alert", "emergency": level = .error
            default: level = .info
            }
        } else {
            level = .info
        }

        return CCLogEntry(
            timestamp: timestamp,
            message: message,
            level: level,
            source: json["service"] as? String,
            instanceId: json["instanceId"] as? String
        )
    }

    // MARK: - Path helpers

    private func orgScopedPath(_ tail: String, organizationId: String?) -> String {
        if let orgId = organizationId {
            return "/organisations/\(orgId)/\(tail)"
        }
        return "/self/\(tail)"
    }
}

// MARK: - Supporting Models

/// Domain model
public nonisolated struct CCDomain: Codable, Sendable, Identifiable {
    public var id: String { fqdn }
    public let fqdn: String
    public let isCanonical: Bool?

    enum CodingKeys: String, CodingKey {
        case fqdn
        case isCanonical = "is_canonical"
    }

    public init(fqdn: String, isCanonical: Bool? = nil) {
        self.fqdn = fqdn
        self.isCanonical = isCanonical
    }
}

/// Add-on link model
public nonisolated struct CCAddonLink: Codable, Sendable, Identifiable {
    public var id: String { "\(addon_id)-\(application_id ?? "")" }
    public let addon_id: String
    public let application_id: String?

    public init(addon_id: String, application_id: String? = nil) {
        self.addon_id = addon_id
        self.application_id = application_id
    }
}

/// Request model for linking add-ons (private to module).
nonisolated struct AddonLinkRequest: Codable, Sendable {
    let addon_id: String
}

/// Request model for setting favorite domain (private to module).
nonisolated struct FavoriteDomainRequest: Codable, Sendable {
    let fqdn: String
}
