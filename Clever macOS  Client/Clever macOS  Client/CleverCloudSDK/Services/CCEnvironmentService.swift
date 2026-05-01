import Foundation

/// Service for managing application environment variables and configuration.
public nonisolated final class CCEnvironmentService: Sendable {

    // MARK: - Properties

    private let httpClient: CCHTTPClient

    // MARK: - Initialization

    public init(httpClient: CCHTTPClient) {
        self.httpClient = httpClient
    }

    // MARK: - Environment Variables Management

    /// Get all environment variables for an application.
    public func getEnvironmentVariables(for applicationId: String) async throws -> CCEnvironmentVariablesResponse {
        debugLog("ℹ️ 🔧 Getting environment variables for application: \(applicationId)")

        let endpoint = "/self/applications/\(applicationId)/env"
        let data = try await httpClient.getRawData(endpoint, apiVersion: .v2)

        // Clever Cloud format: dictionary { "name": "value" }.
        if let envDict = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
            let variables = envDict.map { name, value in
                CCEnvironmentVariable(
                    name: name,
                    value: value,
                    isSecret: Self.isSecretVariable(name: name)
                )
            }
            return CCEnvironmentVariablesResponse(variables: variables, count: variables.count)
        }

        // Fallback to typed decoding (matches CCEnvironmentVariablesResponse).
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(CCEnvironmentVariablesResponse.self, from: data)
        } catch {
            throw CCError.parsingError(error)
        }
    }

    /// Set a single environment variable for an application.
    public func setEnvironmentVariable(
        for applicationId: String,
        variable: CCEnvironmentVariableUpdate
    ) async throws -> CCConfigurationUpdateResponse {
        debugLog("ℹ️ 🔧 Setting env \(variable.name) for app: \(applicationId)")

        let endpoint = "/self/applications/\(applicationId)/env"
        let body = [variable.name: variable.value]

        do {
            let _: CCHTTPClient.EmptyResponse = try await httpClient.put(endpoint, body: body, apiVersion: .v2)
            return CCConfigurationUpdateResponse(
                success: true,
                message: "Environment variable '\(variable.name)' updated successfully"
            )
        } catch {
            debugLog("❌ Failed to set environment variable: \(error)")
            return CCConfigurationUpdateResponse(
                success: false,
                message: "Failed to update environment variable: \(error.localizedDescription)"
            )
        }
    }

    /// Update multiple environment variables at once.
    public func updateEnvironmentVariables(
        for applicationId: String,
        batch: CCEnvironmentVariablesBatch
    ) async throws -> CCConfigurationUpdateResponse {
        debugLog("ℹ️ 🔧 Batch update env for app: \(applicationId)")

        var updateDict: [String: String] = [:]
        for variable in batch.variables {
            updateDict[variable.name] = variable.value
        }
        if let deleteVars = batch.deleteVariables {
            for varName in deleteVars {
                updateDict[varName] = ""
            }
        }

        let endpoint = "/self/applications/\(applicationId)/env"

        do {
            let _: CCHTTPClient.EmptyResponse = try await httpClient.put(endpoint, body: updateDict, apiVersion: .v2)
            return CCConfigurationUpdateResponse(
                success: true,
                message: "Environment variables updated (\(batch.variables.count) updated, \(batch.deleteVariables?.count ?? 0) deleted)"
            )
        } catch {
            debugLog("❌ Failed to batch update env: \(error)")
            return CCConfigurationUpdateResponse(
                success: false,
                message: "Failed to update environment variables: \(error.localizedDescription)"
            )
        }
    }

    /// Delete an environment variable.
    public func deleteEnvironmentVariable(
        for applicationId: String,
        variableName: String
    ) async throws -> CCConfigurationUpdateResponse {
        debugLog("ℹ️ 🔧 Deleting env \(variableName) for app: \(applicationId)")

        let endpoint = "/self/applications/\(applicationId)/env/\(variableName)"

        do {
            try await httpClient.deleteRaw(endpoint, apiVersion: .v2)
            return CCConfigurationUpdateResponse(
                success: true,
                message: "Environment variable '\(variableName)' deleted successfully"
            )
        } catch {
            debugLog("❌ Failed to delete env: \(error)")
            return CCConfigurationUpdateResponse(
                success: false,
                message: "Failed to delete environment variable: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Application Configuration Management

    /// Get application configuration.
    public func getApplicationConfiguration(for applicationId: String) async throws -> CCApplicationConfig {
        debugLog("ℹ️ 🔧 Getting configuration for application: \(applicationId)")

        let endpoint = "/applications/\(applicationId)"
        let data = try await httpClient.getRawData(endpoint, apiVersion: .v2)

        if let appData = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return try Self.parseApplicationConfiguration(from: appData, applicationId: applicationId)
        }

        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(CCApplicationConfig.self, from: data)
        } catch {
            throw CCError.parsingError(error)
        }
    }

    /// Update application scaling configuration following the official
    /// clever-tools `setScalability` flow:
    /// 1. Fetch current application.
    /// 2. Convert flavor objects to strings.
    /// 3. Merge with new parameters (auto-adjust on conflict).
    /// 4. PUT to the application endpoint.
    public func updateInstanceConfiguration(
        for applicationId: String,
        instanceConfig: CCAppInstanceConfiguration,
        organizationId: String? = nil
    ) async throws -> CCConfigurationUpdateResponse {
        debugLog("ℹ️ 🔧 Scaling app: \(applicationId)")

        let getAppEndpoint = orgScopedPath("applications/\(applicationId)", organizationId: organizationId)
        let currentApp: CCApplication = try await httpClient.get(getAppEndpoint, apiVersion: .v2)

        // The new flavor applies to both min and max in the iOS impl; keep that.
        let newFlavor = instanceConfig.flavor
        let configMinInstances = instanceConfig.minInstances
        let configMaxInstances = instanceConfig.maxInstances

        let scalabilityParams = CCScalabilityParameters(
            minFlavor: newFlavor,
            maxFlavor: newFlavor,
            minInstances: configMinInstances,
            maxInstances: configMaxInstances
        )

        let mergedConfig = Self.mergeScalabilityParameters(scalabilityParams, with: currentApp.instance)

        let endpoint = orgScopedPath("applications/\(applicationId)", organizationId: organizationId)

        do {
            // The API returns the full updated application — we don't need it,
            // so fire a request that drops the response body. We still send the
            // body though, so use httpClient.put with EmptyResponse.
            let _: CCHTTPClient.EmptyResponse = try await httpClient.put(endpoint, body: mergedConfig, apiVersion: .v2)
            return CCConfigurationUpdateResponse(
                success: true,
                message: "Application configuration updated successfully"
            )
        } catch {
            debugLog("❌ Failed to update application configuration: \(error)")
            return CCConfigurationUpdateResponse(
                success: false,
                message: "Failed to update application configuration: \(error.localizedDescription)"
            )
        }
    }

    // MARK: - Domains

    public func getApplicationDomains(for applicationId: String) async throws -> [String] {
        debugLog("ℹ️ 🔧 Getting domains for app: \(applicationId)")

        let endpoint = "/applications/\(applicationId)/vhosts"
        let data = try await httpClient.getRawData(endpoint, apiVersion: .v2)

        if let domains = try? JSONSerialization.jsonObject(with: data) as? [String] {
            return domains
        }
        if let domainsData = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            return domainsData.compactMap { $0["fqdn"] as? String }
        }
        return []
    }

    public func addCustomDomain(
        for applicationId: String,
        domain: String
    ) async throws -> CCConfigurationUpdateResponse {
        debugLog("ℹ️ 🔧 Adding domain \(domain) for app: \(applicationId)")
        let endpoint = "/applications/\(applicationId)/vhosts"
        let body = ["fqdn": domain]
        do {
            let _: CCHTTPClient.EmptyResponse = try await httpClient.post(endpoint, body: body, apiVersion: .v2)
            return CCConfigurationUpdateResponse(success: true, message: "Custom domain '\(domain)' added successfully")
        } catch {
            return CCConfigurationUpdateResponse(success: false, message: "Failed to add custom domain: \(error.localizedDescription)")
        }
    }

    public func removeCustomDomain(
        for applicationId: String,
        domain: String
    ) async throws -> CCConfigurationUpdateResponse {
        debugLog("ℹ️ 🔧 Removing domain \(domain) for app: \(applicationId)")
        let endpoint = "/applications/\(applicationId)/vhosts/\(domain)"
        do {
            try await httpClient.deleteRaw(endpoint, apiVersion: .v2)
            return CCConfigurationUpdateResponse(success: true, message: "Custom domain '\(domain)' removed successfully")
        } catch {
            return CCConfigurationUpdateResponse(success: false, message: "Failed to remove custom domain: \(error.localizedDescription)")
        }
    }

    // MARK: - Application Lifecycle Management

    public func startApplication(
        for applicationId: String,
        organizationId: String? = nil
    ) async throws -> CCConfigurationUpdateResponse {
        debugLog("ℹ️ 🔧 Starting application: \(applicationId)")
        let endpoint = orgScopedPath("applications/\(applicationId)/instances", organizationId: organizationId)
        do {
            let _: CCHTTPClient.EmptyResponse = try await httpClient.post(endpoint, body: [String: String](), apiVersion: .v2)
            return CCConfigurationUpdateResponse(success: true, message: "Application start command sent successfully")
        } catch {
            return CCConfigurationUpdateResponse(success: false, message: "Failed to start application: \(error.localizedDescription)")
        }
    }

    public func restartApplication(
        for applicationId: String,
        organizationId: String? = nil
    ) async throws -> CCConfigurationUpdateResponse {
        debugLog("ℹ️ 🔧 Restarting application: \(applicationId)")
        let endpoint = orgScopedPath("applications/\(applicationId)/instances", organizationId: organizationId)
        do {
            let _: CCHTTPClient.EmptyResponse = try await httpClient.put(endpoint, body: [String: String](), apiVersion: .v2)
            return CCConfigurationUpdateResponse(success: true, message: "Application restart command sent successfully")
        } catch {
            return CCConfigurationUpdateResponse(success: false, message: "Failed to restart application: \(error.localizedDescription)")
        }
    }

    public func stopApplication(
        for applicationId: String,
        organizationId: String? = nil
    ) async throws -> CCConfigurationUpdateResponse {
        debugLog("ℹ️ 🔧 Stopping application: \(applicationId)")
        let endpoint = orgScopedPath("applications/\(applicationId)/instances", organizationId: organizationId)
        do {
            try await httpClient.deleteRaw(endpoint, apiVersion: .v2)
            return CCConfigurationUpdateResponse(success: true, message: "Application stop command sent successfully")
        } catch {
            return CCConfigurationUpdateResponse(success: false, message: "Failed to stop application: \(error.localizedDescription)")
        }
    }

    // MARK: - Environment Templates

    /// Predefined env-var templates (synchronous, no I/O).
    public func getEnvironmentTemplates() -> [CCEnvironmentVariableUpdate] {
        return [
            // Node.js
            CCEnvironmentVariableUpdate(name: "NODE_ENV", value: "production"),
            CCEnvironmentVariableUpdate(name: "PORT", value: "8080"),
            CCEnvironmentVariableUpdate(name: "NPM_CONFIG_PRODUCTION", value: "true"),
            // PHP
            CCEnvironmentVariableUpdate(name: "PHP_VERSION", value: "8.1"),
            CCEnvironmentVariableUpdate(name: "DOCUMENT_ROOT", value: "/app"),
            // Python
            CCEnvironmentVariableUpdate(name: "PYTHON_VERSION", value: "3.9"),
            CCEnvironmentVariableUpdate(name: "PYTHONPATH", value: "/app"),
            // Database
            CCEnvironmentVariableUpdate(name: "DATABASE_URL", value: "", isSecret: true),
            CCEnvironmentVariableUpdate(name: "REDIS_URL", value: "", isSecret: true),
            // Common security
            CCEnvironmentVariableUpdate(name: "JWT_SECRET", value: "", isSecret: true),
            CCEnvironmentVariableUpdate(name: "API_KEY", value: "", isSecret: true),
            CCEnvironmentVariableUpdate(name: "SESSION_SECRET", value: "", isSecret: true),
        ]
    }

    // MARK: - Helpers

    private func orgScopedPath(_ tail: String, organizationId: String?) -> String {
        if let orgId = organizationId {
            return "/organisations/\(orgId)/\(tail)"
        }
        return "/self/\(tail)"
    }

    /// Merge scalability parameters following clever-tools logic.
    static func mergeScalabilityParameters(
        _ params: CCScalabilityParameters,
        with instance: CCInstance
    ) -> CCInstanceUpdateRequest {
        let flavors = ["pico", "nano", "XS", "S", "M", "L", "XL", "2XL", "3XL"]

        var minFlavor = instance.minFlavor.name
        var maxFlavor = instance.maxFlavor.name
        var minInstances = instance.minInstances
        var maxInstances = instance.maxInstances

        if let newMin = params.minFlavor {
            minFlavor = newMin
            if let minIdx = flavors.firstIndex(of: minFlavor),
               let maxIdx = flavors.firstIndex(of: maxFlavor),
               minIdx > maxIdx {
                maxFlavor = minFlavor
            }
        }

        if let newMax = params.maxFlavor {
            maxFlavor = newMax
            if let minIdx = flavors.firstIndex(of: minFlavor),
               let maxIdx = flavors.firstIndex(of: maxFlavor),
               minIdx > maxIdx, params.minFlavor == nil {
                minFlavor = maxFlavor
            }
        }

        if let newMin = params.minInstances {
            minInstances = newMin
            if minInstances > maxInstances {
                maxInstances = minInstances
            }
        }

        if let newMax = params.maxInstances {
            maxInstances = newMax
            if minInstances > maxInstances, params.minInstances == nil {
                minInstances = maxInstances
            }
        }

        return CCInstanceUpdateRequest(
            minFlavor: minFlavor,
            maxFlavor: maxFlavor,
            minInstances: minInstances,
            maxInstances: maxInstances
        )
    }

    /// Determine if a variable should be treated as secret based on its name.
    static func isSecretVariable(name: String) -> Bool {
        let secretPatterns = [
            "password", "secret", "key", "token", "auth", "credential",
            "private", "api_key", "database_url", "redis_url", "mongodb_uri",
            "jwt", "session", "oauth", "webhook_secret",
        ]
        let lower = name.lowercased()
        return secretPatterns.contains { lower.contains($0) }
    }

    /// Parse application configuration from a raw API response.
    static func parseApplicationConfiguration(
        from data: [String: Any],
        applicationId: String
    ) throws -> CCApplicationConfig {
        let instance = data["instance"] as? [String: Any] ?? [:]
        let instanceConfig = CCAppInstanceConfiguration(
            minInstances: instance["minInstances"] as? Int ?? 1,
            maxInstances: instance["maxInstances"] as? Int ?? 1,
            flavor: (instance["minFlavor"] as? [String: Any])?["name"] as? String ?? "nano"
        )
        let deploymentConfig = CCDeploymentConfiguration(
            autoDeployment: data["autoDeployment"] as? Bool ?? false,
            deploymentStrategy: "rolling",
            buildTimeout: 900
        )
        return CCApplicationConfig(
            id: UUID().uuidString,
            applicationId: applicationId,
            instanceConfiguration: instanceConfig,
            deploymentConfiguration: deploymentConfig
        )
    }
}
