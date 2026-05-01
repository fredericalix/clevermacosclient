import Foundation

/// Service for managing Clever Cloud application deployments.
public nonisolated final class CCDeploymentService: Sendable {

    // MARK: - Properties

    private let httpClient: CCHTTPClient

    // MARK: - Initialization

    public init(httpClient: CCHTTPClient) {
        self.httpClient = httpClient
    }

    // MARK: - Deployment Management

    /// Get deployment history for an application.
    /// - Parameters:
    ///   - applicationId: The application ID.
    ///   - organizationId: Optional organization ID (nil for personal space).
    ///   - filter: Optional deployment filter parameters.
    public func getDeployments(
        applicationId: String,
        organizationId: String? = nil,
        filter: CCDeploymentFilter? = nil
    ) async throws -> [CCDeployment] {
        debugLog("ℹ️ 🚀 CCDeploymentService.getDeployments() for app: \(applicationId)")

        let basePath = orgScopedPath("applications/\(applicationId)/deployments", organizationId: organizationId)
        let endpoint = basePath + buildQueryString(from: filter)

        // Use raw data + custom decoder so we can apply ISO8601 date strategy
        // (the API mixes ISO8601 strings and ms-since-epoch timestamps).
        let data = try await httpClient.getRawData(endpoint, apiVersion: .v2)
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([CCDeployment].self, from: data)
        } catch {
            throw CCError.parsingError(error)
        }
    }

    /// Get a specific deployment.
    public func getDeployment(
        deploymentId: String,
        applicationId: String,
        organizationId: String? = nil
    ) async throws -> CCDeployment {
        let endpoint = orgScopedPath("applications/\(applicationId)/deployments/\(deploymentId)", organizationId: organizationId)
        return try await httpClient.get(endpoint, apiVersion: .v2)
    }

    /// Create a new deployment.
    public func createDeployment(
        applicationId: String,
        deployment: CCDeploymentCreate,
        organizationId: String? = nil
    ) async throws -> CCDeployment {
        debugLog("ℹ️ 🚀 CCDeploymentService.createDeployment() for app: \(applicationId)")
        let endpoint = orgScopedPath("applications/\(applicationId)/deployments", organizationId: organizationId)
        return try await httpClient.post(endpoint, body: deployment, apiVersion: .v2)
    }

    /// Cancel a running deployment.
    public func cancelDeployment(
        deploymentId: String,
        applicationId: String,
        organizationId: String? = nil,
        cancellation: CCDeploymentCancel? = nil
    ) async throws {
        let endpoint = orgScopedPath("applications/\(applicationId)/deployments/\(deploymentId)/cancel", organizationId: organizationId)
        let body = cancellation ?? CCDeploymentCancel()
        try await httpClient.postRaw(endpoint, body: body, apiVersion: .v2)
    }

    // MARK: - Deployment Logs

    /// Get deployment logs.
    public func getDeploymentLogs(
        deploymentId: String,
        applicationId: String,
        organizationId: String? = nil,
        since: Date? = nil,
        limit: Int? = nil
    ) async throws -> [CCDeploymentLog] {
        let basePath = orgScopedPath("applications/\(applicationId)/deployments/\(deploymentId)/logs", organizationId: organizationId)

        var queryItems: [String] = []
        if let since = since {
            queryItems.append("since=\(ISO8601DateFormatter().string(from: since))")
        }
        if let limit = limit {
            queryItems.append("limit=\(String(limit))")
        }
        let endpoint = queryItems.isEmpty ? basePath : "\(basePath)?\(queryItems.joined(separator: "&"))"
        return try await httpClient.get(endpoint, apiVersion: .v2)
    }

    // MARK: - Quick Actions

    /// Restart an application (creates a restart deployment).
    public func restartApplication(
        applicationId: String,
        organizationId: String? = nil
    ) async throws -> CCDeployment {
        let endpoint = orgScopedPath("applications/\(applicationId)/restart", organizationId: organizationId)
        return try await httpClient.post(endpoint, body: EmptyRequest(), apiVersion: .v2)
    }

    /// Redeploy an application with the same configuration.
    public func redeployApplication(
        applicationId: String,
        organizationId: String? = nil
    ) async throws -> CCDeployment {
        let endpoint = orgScopedPath("applications/\(applicationId)/redeploy", organizationId: organizationId)
        return try await httpClient.post(endpoint, body: EmptyRequest(), apiVersion: .v2)
    }

    /// Stop an application (undeploy).
    public func stopApplication(
        applicationId: String,
        organizationId: String? = nil
    ) async throws -> CCDeployment {
        let endpoint = orgScopedPath("applications/\(applicationId)/stop", organizationId: organizationId)
        return try await httpClient.post(endpoint, body: EmptyRequest(), apiVersion: .v2)
    }

    // MARK: - Git Integration

    /// Deploy from a specific Git commit.
    public func deployFromCommit(
        applicationId: String,
        commit: String,
        branch: String? = nil,
        organizationId: String? = nil
    ) async throws -> CCDeployment {
        let deployment = CCDeploymentCreate(commit: commit, branch: branch)
        return try await createDeployment(applicationId: applicationId, deployment: deployment, organizationId: organizationId)
    }

    /// Deploy from a specific Git branch.
    public func deployFromBranch(
        applicationId: String,
        branch: String,
        organizationId: String? = nil
    ) async throws -> CCDeployment {
        let deployment = CCDeploymentCreate(branch: branch)
        return try await createDeployment(applicationId: applicationId, deployment: deployment, organizationId: organizationId)
    }

    // MARK: - Deployment Analytics

    /// Get deployment statistics for an application.
    public func getDeploymentStats(
        applicationId: String,
        period: String = "30d",
        organizationId: String? = nil
    ) async throws -> CCDeploymentStats {
        let basePath = orgScopedPath("applications/\(applicationId)/deployments/stats", organizationId: organizationId)
        let endpoint = "\(basePath)?period=\(period)"
        return try await httpClient.get(endpoint, apiVersion: .v2)
    }

    // MARK: - Deployment Monitoring

    /// Get active deployments across all applications.
    public func getActiveDeployments(organizationId: String? = nil) async throws -> [CCDeployment] {
        let endpoint = orgScopedPath("deployments/active", organizationId: organizationId)
        return try await httpClient.get(endpoint, apiVersion: .v2)
    }

    /// Get recent deployments across all applications.
    public func getRecentDeployments(
        limit: Int = 20,
        organizationId: String? = nil
    ) async throws -> [CCDeployment] {
        let basePath = orgScopedPath("deployments/recent", organizationId: organizationId)
        return try await httpClient.get("\(basePath)?limit=\(limit)", apiVersion: .v2)
    }

    // MARK: - Helpers

    private func orgScopedPath(_ tail: String, organizationId: String?) -> String {
        if let orgId = organizationId {
            return "/organisations/\(orgId)/\(tail)"
        }
        return "/self/\(tail)"
    }

    private func buildQueryString(from filter: CCDeploymentFilter?) -> String {
        guard let filter = filter else { return "" }

        var queryItems: [String] = []
        if let states = filter.states, !states.isEmpty {
            queryItems.append("state=\(states.joined(separator: ","))")
        }
        if let actions = filter.actions, !actions.isEmpty {
            queryItems.append("action=\(actions.joined(separator: ","))")
        }
        if let since = filter.since {
            queryItems.append("since=\(ISO8601DateFormatter().string(from: since))")
        }
        if let until = filter.until {
            queryItems.append("until=\(ISO8601DateFormatter().string(from: until))")
        }
        if let commit = filter.commit { queryItems.append("commit=\(commit)") }
        if let branch = filter.branch { queryItems.append("branch=\(branch)") }
        if let triggeredBy = filter.triggeredBy { queryItems.append("triggered_by=\(triggeredBy)") }
        if let limit = filter.limit { queryItems.append("limit=\(limit)") }
        if let offset = filter.offset { queryItems.append("offset=\(offset)") }

        return queryItems.isEmpty ? "" : "?" + queryItems.joined(separator: "&")
    }
}

// MARK: - Supporting Models

/// Enhanced deployment model with application information
public nonisolated struct CCDeploymentWithApp: Sendable, Identifiable {
    public let id: String
    public let deployment: CCDeployment
    public let applicationName: String

    public init(deployment: CCDeployment, applicationName: String) {
        self.id = deployment.id
        self.deployment = deployment
        self.applicationName = applicationName
    }

    /// Combined display title
    public var displayTitle: String {
        return "\(applicationName): \(deployment.displayAction)"
    }
}
