import Foundation

/// Service for managing Clever Cloud add-ons (databases, caches, etc.).
public nonisolated final class CCAddonService: Sendable {

    // MARK: - Properties

    private let httpClient: CCHTTPClient

    // MARK: - Initialization

    public init(httpClient: CCHTTPClient) {
        self.httpClient = httpClient
    }

    // MARK: - Add-on CRUD Operations

    /// Get all add-ons for the current user.
    public func getUserAddons() async throws -> [CCAddon] {
        debugLog("ℹ️ 🚀 CCAddonService.getUserAddons()")
        return try await httpClient.get("/self/addons", apiVersion: .v2)
    }

    /// Get add-ons for a specific organization.
    public func getAddons(forOrganization organizationId: String) async throws -> [CCAddon] {
        try await httpClient.get("/organisations/\(organizationId)/addons", apiVersion: .v2)
    }

    /// Get a specific add-on by ID.
    public func getAddon(addonId: String, organizationId: String? = nil) async throws -> CCAddon {
        let endpoint = orgScopedPath("addons/\(addonId)", organizationId: organizationId)
        return try await httpClient.get(endpoint, apiVersion: .v2)
    }

    /// Preorder an add-on to validate configuration and get pricing.
    public func preorderAddon(
        request: CCAddonCreationRequest,
        organizationId: String? = nil
    ) async throws -> CCAddonPreorderResponse {
        debugLog("ℹ️ 🚀 CCAddonService.preorderAddon(name: \(request.name))")
        let endpoint = orgScopedPath("addons/preorders", organizationId: organizationId)
        return try await httpClient.post(endpoint, body: request, apiVersion: .v2)
    }

    /// Create a new add-on using the new creation request model.
    public func createAddon(
        request: CCAddonCreationRequest,
        organizationId: String? = nil
    ) async throws -> CCAddon {
        debugLog("ℹ️ 🚀 CCAddonService.createAddon(name: \(request.name))")
        let endpoint = orgScopedPath("addons", organizationId: organizationId)
        return try await httpClient.post(endpoint, body: request, apiVersion: .v2)
    }

    /// Create a new add-on (legacy model).
    public func createAddon(
        _ addon: CCAddonCreate,
        organizationId: String? = nil
    ) async throws -> CCAddon {
        let endpoint = orgScopedPath("addons", organizationId: organizationId)
        return try await httpClient.post(endpoint, body: addon, apiVersion: .v2)
    }

    /// Update an existing add-on.
    public func updateAddon(
        addonId: String,
        update: CCAddonUpdate,
        organizationId: String? = nil
    ) async throws -> CCAddon {
        let endpoint = orgScopedPath("addons/\(addonId)", organizationId: organizationId)
        return try await httpClient.put(endpoint, body: update, apiVersion: .v2)
    }

    /// Delete an add-on.
    public func deleteAddon(addonId: String, organizationId: String? = nil) async throws {
        let endpoint = orgScopedPath("addons/\(addonId)", organizationId: organizationId)
        try await httpClient.deleteRaw(endpoint, apiVersion: .v2)
    }

    // MARK: - Add-on Environment Variables

    /// Get environment variables for an add-on.
    public func getAddonEnvironmentVariables(
        addonId: String,
        organizationId: String? = nil
    ) async throws -> [String: String] {
        let endpoint = orgScopedPath("addons/\(addonId)/env", organizationId: organizationId)
        debugLog("ℹ️ 🔍 [CCAddonService] Getting environment variables from \(endpoint)")

        // The API returns an array of objects with name/value pairs.
        let array: [EnvironmentVariable] = try await httpClient.get(endpoint, apiVersion: .v2)
        var dict: [String: String] = [:]
        for env in array {
            dict[env.name] = env.value
        }
        debugLog("ℹ️ ✅ [CCAddonService] Converted \(array.count) variables to dictionary")
        return dict
    }

    // MARK: - Add-on Providers & Plans

    /// Get all available add-on providers.
    public func getAddonProviders() async throws -> [CCAddonProvider] {
        try await httpClient.get("/products/addonproviders", apiVersion: .v2)
    }

    /// Get add-on provider details including plans.
    public func getAddonProvider(providerId: String) async throws -> CCAddonProvider {
        try await httpClient.get("/products/addonproviders/\(providerId)", apiVersion: .v2)
    }

    /// Get available plans for a provider.
    public func getAddonPlans(forProvider providerId: String) async throws -> [CCAddonPlan] {
        try await httpClient.get("/products/addonproviders/\(providerId)/plans", apiVersion: .v2)
    }

    // MARK: - Add-on Application Links

    /// Get applications linked to an add-on. The API returns either a list of
    /// strings (app IDs) or a list of objects; we normalize to a list of links.
    public func getLinkedApplications(
        addonId: String,
        organizationId: String? = nil
    ) async throws -> [CCAddonApplicationLink] {
        let endpoint = orgScopedPath("addons/\(addonId)/applications", organizationId: organizationId)
        debugLog("ℹ️ 🔗 [CCAddonService] Getting linked applications from \(endpoint)")

        let data = try await httpClient.getRawData(endpoint, apiVersion: .v2)

        // Try array of strings first
        if let appIds = try? JSONDecoder().decode([String].self, from: data) {
            return appIds.map { CCAddonApplicationLink(appId: $0, name: "Application", realId: nil) }
        }

        // Fallback to array of objects
        if let links = try? JSONDecoder().decode([CCAddonApplicationLink].self, from: data) {
            return links
        }

        debugLog("⚠️ [CCAddonService] Could not decode linked applications, returning []")
        return []
    }

    // MARK: - Add-on Tags Management

    public func getAddonTags(
        addonId: String,
        organizationId: String? = nil
    ) async throws -> [String] {
        let endpoint = orgScopedPath("addons/\(addonId)/tags", organizationId: organizationId)
        return try await httpClient.get(endpoint, apiVersion: .v2)
    }

    public func addAddonTag(
        addonId: String,
        tag: String,
        organizationId: String? = nil
    ) async throws {
        let endpoint = orgScopedPath("addons/\(addonId)/tags/\(tag)", organizationId: organizationId)
        let _: CCHTTPClient.EmptyResponse = try await httpClient.put(endpoint, body: EmptyRequest(), apiVersion: .v2)
    }

    public func removeAddonTag(
        addonId: String,
        tag: String,
        organizationId: String? = nil
    ) async throws {
        let endpoint = orgScopedPath("addons/\(addonId)/tags/\(tag)", organizationId: organizationId)
        try await httpClient.deleteRaw(endpoint, apiVersion: .v2)
    }

    public func replaceAddonTags(
        addonId: String,
        tags: [String],
        organizationId: String? = nil
    ) async throws -> [String] {
        let endpoint = orgScopedPath("addons/\(addonId)/tags", organizationId: organizationId)
        return try await httpClient.put(endpoint, body: tags, apiVersion: .v2)
    }

    // MARK: - Add-on Migration & Plan Changes

    public func changeAddonPlan(
        addonId: String,
        newPlanId: String,
        organizationId: String? = nil
    ) async throws {
        let endpoint = orgScopedPath("addons/\(addonId)/plan", organizationId: organizationId)
        let body = AddonPlanChangeRequest(plan: newPlanId)
        let _: CCHTTPClient.EmptyResponse = try await httpClient.put(endpoint, body: body, apiVersion: .v2)
    }

    // MARK: - Add-on SSO

    public func getAddonSSOData(
        addonId: String,
        organizationId: String? = nil
    ) async throws -> CCAddonSSOData {
        let endpoint = orgScopedPath("addons/\(addonId)/sso", organizationId: organizationId)
        return try await httpClient.get(endpoint, apiVersion: .v2)
    }

    // MARK: - Add-on Logs

    /// Fetch logs for an add-on. The /logs/{addonId} endpoint returns the
    /// Elasticsearch log shape, which we re-map to `CCLogEntry`.
    public func getAddonLogs(
        addonId: String,
        organizationId: String? = nil,
        limit: Int = 100,
        order: String = "desc"
    ) async throws -> [CCLogEntry] {
        let endpoint = "/logs/\(addonId)?limit=\(limit)&order=\(order)"
        debugLog("ℹ️ 🔍 [CCAddonService] Getting logs from \(endpoint)")

        let elasticLogs: [ElasticsearchLogEntry] = try await httpClient.get(endpoint, apiVersion: .v2)
        return elasticLogs.compactMap { elastic in
            let timestamp = ISO8601DateFormatter().date(from: elastic.source.timestamp) ?? Date()

            let level: CCLogLevel
            if let severity = elastic.source.syslogSeverity {
                switch severity.lowercased() {
                case "error", "critical": level = .error
                case "warning", "warn": level = .warning
                case "debug": level = .debug
                default: level = .info
                }
            } else {
                let lower = elastic.source.message.lowercased()
                if lower.contains("error") || lower.contains("fail") || lower.contains("attack") || lower.contains("aborted") {
                    level = .error
                } else if lower.contains("warn") {
                    level = .warning
                } else if lower.contains("debug") {
                    level = .debug
                } else {
                    level = .info
                }
            }

            return CCLogEntry(
                timestamp: timestamp,
                message: elastic.source.message,
                level: level,
                source: elastic.source.syslogProgram,
                instanceId: elastic.source.host
            )
        }
    }

    // MARK: - Add-on Consumption

    public func getAddonConsumption(
        addonId: String,
        organizationId: String? = nil,
        from: Date? = nil,
        to: Date? = nil
    ) async throws -> CCAddonConsumption {
        var endpoint = orgScopedPath("addons/\(addonId)/consumption", organizationId: organizationId)

        var queryParams: [String] = []
        if let fromDate = from {
            queryParams.append("from=\(ISO8601DateFormatter().string(from: fromDate))")
        }
        if let toDate = to {
            queryParams.append("to=\(ISO8601DateFormatter().string(from: toDate))")
        }
        if !queryParams.isEmpty {
            endpoint += "?" + queryParams.joined(separator: "&")
        }

        return try await httpClient.get(endpoint, apiVersion: .v2)
    }

    // MARK: - Add-on Time Series Metrics (v4)

    public func getAddonTimeSeries(
        addonId: String,
        organizationId: String? = nil,
        metric: String,
        interval: String = "5m",
        from: Date? = nil,
        to: Date? = nil
    ) async throws -> [CCAddonMetricPoint] {
        let resourceScope = organizationId ?? "self"
        var endpoint = "/stats/organisations/\(resourceScope)/resources/\(addonId)/metrics"

        var queryParams: [String] = []
        queryParams.append("only=\(metric)")
        queryParams.append("interval=\(interval)")
        if let fromDate = from, let toDate = to {
            let timeInterval = toDate.timeIntervalSince(fromDate)
            let hours = Int(timeInterval / 3600)
            if hours < 24 {
                queryParams.append("span=\(hours)h")
            } else {
                let days = hours / 24
                queryParams.append("span=\(days)d")
            }
            queryParams.append("end=\(ISO8601DateFormatter().string(from: toDate))")
        } else {
            queryParams.append("span=24h")
        }
        queryParams.append("fill=null")

        endpoint += "?" + queryParams.joined(separator: "&")

        debugLog("ℹ️ 📈 [CCAddonService] Getting time series from \(endpoint)")
        return try await httpClient.get(endpoint, apiVersion: .v4)
    }

    // MARK: - Convenience Methods

    /// Get all add-ons enriched with their provider details (best-effort).
    public func getAddonsWithProviderDetails(organizationId: String? = nil) async throws -> [CCAddonWithProvider] {
        let addons: [CCAddon]
        if let orgId = organizationId {
            addons = try await getAddons(forOrganization: orgId)
        } else {
            addons = try await getUserAddons()
        }

        var enriched: [CCAddonWithProvider] = []
        enriched.reserveCapacity(addons.count)
        for addon in addons {
            do {
                let provider = try await getAddonProvider(providerId: addon.provider.id)
                enriched.append(CCAddonWithProvider(addon: addon, provider: provider))
            } catch {
                enriched.append(CCAddonWithProvider(addon: addon, provider: nil))
            }
        }
        return enriched
    }

    // MARK: - Metrics Token (Experimental)

    /// Fetch a metrics-read token for an organization. The endpoint may return
    /// either a plain string or a JSON object — we normalize to a dictionary
    /// with a "token" key so callers can read either shape.
    public func getMetricsToken(organizationId: String) async throws -> [String: String] {
        let endpoint = "/metrics/read/\(organizationId)"
        let data = try await httpClient.requestRaw(method: .GET, endpoint: endpoint, body: nil, apiVersion: .v2)

        guard let raw = String(data: data, encoding: .utf8) else {
            throw CCError.parsingError(NSError(domain: "CCAddonService", code: 0, userInfo: [NSLocalizedDescriptionKey: "Non-UTF8 metrics response"]))
        }

        if !raw.hasPrefix("{") && !raw.hasPrefix("[") {
            return ["token": raw.trimmingCharacters(in: .whitespacesAndNewlines)]
        }

        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            // Coerce values to strings — we only need "token".
            var result: [String: String] = [:]
            for (k, v) in json {
                if let s = v as? String {
                    result[k] = s
                }
            }
            return result
        }

        throw CCError.parsingError(NSError(domain: "CCAddonService", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to parse metrics response"]))
    }

    // MARK: - Helpers

    private func orgScopedPath(_ tail: String, organizationId: String?) -> String {
        if let orgId = organizationId {
            return "/organisations/\(orgId)/\(tail)"
        }
        return "/self/\(tail)"
    }
}

// MARK: - Supporting Models

/// Enriched add-on model with provider information
public nonisolated struct CCAddonWithProvider: Sendable, Identifiable {
    public let id: String
    public let addon: CCAddon
    public let provider: CCAddonProvider?

    public init(addon: CCAddon, provider: CCAddonProvider?) {
        self.id = addon.id
        self.addon = addon
        self.provider = provider
    }
}

/// Model for add-on application links
public nonisolated struct CCAddonApplicationLink: Codable, Sendable, Identifiable {
    public var id: String { appId }
    public let appId: String
    public let name: String
    public let realId: String?

    enum CodingKeys: String, CodingKey {
        case appId = "app_id"
        case name
        case realId = "real_id"
    }

    public init(appId: String, name: String, realId: String? = nil) {
        self.appId = appId
        self.name = name
        self.realId = realId
    }

    public init(from decoder: Decoder) throws {
        // Handle "just a string app ID" responses.
        if let singleValue = try? decoder.singleValueContainer(),
           let appIdString = try? singleValue.decode(String.self) {
            self.appId = appIdString
            self.name = "Application"
            self.realId = nil
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.appId = try container.decode(String.self, forKey: .appId)
        self.name = (try? container.decode(String.self, forKey: .name)) ?? "Unknown App"
        self.realId = try? container.decode(String.self, forKey: .realId)
    }
}

/// Model for add-on SSO data
public nonisolated struct CCAddonSSOData: Codable, Sendable {
    public let url: String?
    public let token: String?
    public let nav_data: String?

    public init(url: String? = nil, token: String? = nil, nav_data: String? = nil) {
        self.url = url
        self.token = token
        self.nav_data = nav_data
    }
}

/// Request model for changing add-on plan (private to module).
nonisolated struct AddonPlanChangeRequest: Codable, Sendable {
    let plan: String
}

/// Model for environment variable from API (private to module).
nonisolated struct EnvironmentVariable: Codable, Sendable {
    let name: String
    let value: String
}
