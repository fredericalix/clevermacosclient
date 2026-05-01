import Foundation

// MARK: - CCOrganizationService
/// Service for managing Clever Cloud organizations and personal spaces.
///
/// All endpoints are signed with OAuth 1.0a via the shared `CCHTTPClient`.
public nonisolated final class CCOrganizationService: Sendable {

    // MARK: - Properties
    private let httpClient: CCHTTPClient

    // MARK: - Initialization
    public init(httpClient: CCHTTPClient) {
        self.httpClient = httpClient
    }

    // MARK: - Organization Management

    /// Get all organizations accessible to the current user.
    public func getAllOrganizations() async throws -> [CCOrganization] {
        try await httpClient.get("/organisations", apiVersion: .v2)
    }

    /// Get organization details by ID.
    public func getOrganization(id organizationId: String) async throws -> CCOrganization {
        try await httpClient.get("/organisations/\(organizationId)", apiVersion: .v2)
    }

    /// Get current user's personal space (profile) by using the organizations
    /// endpoint. Workaround for `/v2/self` which has OAuth 1.0a issues.
    public func getUserProfile() async throws -> CCOrganization {
        let organizations = try await getAllOrganizations()
        guard let personalSpace = organizations.first else {
            throw CCError.resourceNotFound
        }
        return personalSpace
    }

    /// Create a new organization.
    public func createOrganization(_ organization: CCOrganizationCreate) async throws -> CCOrganization {
        try await httpClient.post("/organisations", body: organization, apiVersion: .v2)
    }

    /// Update organization information.
    /// - Parameters:
    ///   - organizationId: Organization ID (nil for current user's personal space)
    ///   - updates: Organization update data
    public func updateOrganization(
        id organizationId: String? = nil,
        updates: CCOrganizationUpdate
    ) async throws -> CCOrganization {
        let endpoint = organizationId.map { "/organisations/\($0)" } ?? "/self"
        return try await httpClient.put(endpoint, body: updates, apiVersion: .v2)
    }

    /// Delete an organization.
    /// - Parameter organizationId: Organization ID (nil for current user's personal space)
    public func deleteOrganization(id organizationId: String? = nil) async throws {
        let endpoint = organizationId.map { "/organisations/\($0)" } ?? "/self"
        try await httpClient.deleteRaw(endpoint, apiVersion: .v2)
    }

    // MARK: - Organization Members Management

    /// Get all members of an organization.
    public func getOrganizationMembers(organizationId: String) async throws -> [CCOrganizationMember] {
        try await httpClient.get("/organisations/\(organizationId)/members", apiVersion: .v2)
    }
}

// MARK: - Supporting Models

/// Organization member model
public nonisolated struct CCOrganizationMember: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let email: String
    public let role: MemberRole
    public let joinedAt: Date

    public enum MemberRole: String, Sendable, Codable {
        case admin = "ADMIN"
        case developer = "DEVELOPER"
        case accountant = "ACCOUNTANT"
        case viewer = "VIEWER"

        public var description: String {
            switch self {
            case .admin: return "Administrator"
            case .developer: return "Developer"
            case .accountant: return "Accountant"
            case .viewer: return "Viewer"
            }
        }
    }
}

/// Model for adding organization member
public nonisolated struct CCOrganizationMemberAdd: Codable, Sendable {
    public let email: String
    public let role: CCOrganizationMember.MemberRole

    public init(email: String, role: CCOrganizationMember.MemberRole) {
        self.email = email
        self.role = role
    }
}

/// Model for updating organization member
public nonisolated struct CCOrganizationMemberUpdate: Codable, Sendable {
    public let role: CCOrganizationMember.MemberRole

    public init(role: CCOrganizationMember.MemberRole) {
        self.role = role
    }
}

/// Payment information model
public nonisolated struct CCPaymentInfo: Codable, Sendable {
    public let canPay: Bool
    public let paymentMethods: [PaymentMethod]
    public let defaultMethod: String?

    public struct PaymentMethod: Codable, Sendable, Identifiable {
        public let id: String
        public let type: String
        public let brand: String?
        public let lastFour: String?
        public let expiryMonth: Int?
        public let expiryYear: Int?
    }
}

/// Credits information model
public nonisolated struct CCCreditsInfo: Codable, Sendable {
    public let currentCredits: Double
    public let maxCreditsPerMonth: Double?
    public let isRecurrentPaymentEnabled: Bool
}

/// Consumption data model
public nonisolated struct CCConsumptionData: Codable, Sendable {
    public let consumptions: [Consumption]
    public let total: Double

    public struct Consumption: Codable, Sendable, Identifiable {
        public let id: String
        public let appId: String?
        public let appName: String?
        public let instanceType: String
        public let instanceCount: Int
        public let duration: TimeInterval
        public let cost: Double
        public let date: Date
    }
}
