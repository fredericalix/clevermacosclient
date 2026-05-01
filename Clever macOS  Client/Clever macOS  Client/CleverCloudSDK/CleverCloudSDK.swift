import Foundation

// Top-level SDK facade. Owns the HTTP client and exposes one service per
// Clever Cloud API domain. Sendable so it can be shared across @MainActor
// state objects and nonisolated tasks.
public nonisolated final class CleverCloudSDK: Sendable {

    public static let version = "1.0.0-macos"

    public let configuration: CCConfiguration
    public let httpClient: CCHTTPClient

    public let applications: CCApplicationService
    public let organizations: CCOrganizationService
    public let addons: CCAddonService
    public let deployments: CCDeploymentService
    public let environment: CCEnvironmentService
    public let networkGroups: CCNetworkGroupService
    public let metrics: CCApplicationMetricsService
    public let warp10: CCWarp10Client
    public let events: CCEventsService

    public init(configuration: CCConfiguration) {
        self.configuration = configuration
        self.httpClient = CCHTTPClient(configuration: configuration)
        self.applications = CCApplicationService(httpClient: httpClient)
        self.organizations = CCOrganizationService(httpClient: httpClient)
        self.addons = CCAddonService(httpClient: httpClient)
        self.deployments = CCDeploymentService(httpClient: httpClient)
        self.environment = CCEnvironmentService(httpClient: httpClient)
        self.networkGroups = CCNetworkGroupService(httpClient: httpClient)
        self.metrics = CCApplicationMetricsService(httpClient: httpClient)
        self.warp10 = CCWarp10Client(httpClient: httpClient)
        self.events = CCEventsService(baseURL: CCConfiguration.apiV2BaseURL)

        if configuration.enableDebugLogging {
            debugLog("ℹ️ 🚀 [CleverCloudSDK] v\(Self.version) initialized")
        }
    }
}
