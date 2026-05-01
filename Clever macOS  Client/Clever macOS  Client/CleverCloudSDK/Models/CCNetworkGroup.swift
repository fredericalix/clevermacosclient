import Foundation

// MARK: - CCNetworkGroup Models

/// Represents a Clever Cloud Network Group for secure networking between applications
public nonisolated struct CCNetworkGroup: Codable, Sendable, Identifiable, Equatable, Hashable {

    // MARK: - Core Properties

    /// Unique network group identifier
    public let id: String

    /// Network group display name
    public let name: String

    /// Network group description
    public let description: String?

    /// Organization ID that owns this network group
    public let organizationId: String

    /// Network CIDR block (e.g., "10.0.0.0/16")
    public let cidr: String?

    /// Creation timestamp
    public let createdAt: Date?

    /// Last modification timestamp
    public let updatedAt: Date?

    /// Network group status (e.g., "active", "creating", "error")
    public let status: String?

    /// WireGuard configuration endpoint
    public let wireGuardEndpoint: String?

    /// Network group region
    public let region: String?

    // MARK: - Computed Properties

    /// Display name for the network group
    public var displayName: String {
        return name.isEmpty ? "Unnamed Network Group" : name
    }

    /// Status color for UI
    public var statusColor: String {
        switch status?.lowercased() {
        case "active":
            return "systemGreen"
        case "creating", "updating":
            return "systemOrange"
        case "error", "failed":
            return "systemRed"
        default:
            return "systemGray"
        }
    }

    /// Is network group operational
    public var isActive: Bool {
        return status?.lowercased() == "active"
    }

    // MARK: - CodingKeys
    enum CodingKeys: String, CodingKey {
        case id
        case name = "label"
        case description
        case organizationId = "ownerId"
        case cidr = "networkIp"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case status
        case wireGuardEndpoint = "wireguard_endpoint"
        case region
    }

    public init(
        id: String,
        name: String,
        description: String? = nil,
        organizationId: String,
        cidr: String? = nil,
        createdAt: Date? = nil,
        updatedAt: Date? = nil,
        status: String? = nil,
        wireGuardEndpoint: String? = nil,
        region: String? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.organizationId = organizationId
        self.cidr = cidr
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.status = status
        self.wireGuardEndpoint = wireGuardEndpoint
        self.region = region
    }
}

// MARK: - CCNetworkGroupMember

/// Represents a member of a network group (application or add-on)
public nonisolated struct CCNetworkGroupMember: Codable, Sendable, Identifiable, Equatable {

    /// Unique member identifier
    public let id: String

    /// Member type ("application" or "addon")
    public let type: CCNetworkGroupMemberType

    /// Member name (application or add-on name)
    public let name: String

    /// Member description
    public let description: String?

    /// Application or add-on ID
    public let resourceId: String

    /// IP address assigned in the network group
    public let ipAddress: String?

    /// Join timestamp
    public let joinedAt: Date?

    /// Member status in the network group
    public let status: String?

    // MARK: - Computed Properties

    /// Display name with type icon
    public var displayNameWithIcon: String {
        let icon = type == .application ? "📱" : "🔧"
        return "\(icon) \(name)"
    }

    /// Status color for UI
    public var statusColor: String {
        switch status?.lowercased() {
        case "connected":
            return "systemGreen"
        case "connecting":
            return "systemOrange"
        case "disconnected", "error":
            return "systemRed"
        default:
            return "systemGray"
        }
    }

    // MARK: - CodingKeys
    enum CodingKeys: String, CodingKey {
        case type = "kind"
        case name = "label"
        case description
        case resourceId = "id"
        case ipAddress = "ip_address"
        case joinedAt = "joined_at"
        case status
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        let apiId = try container.decode(String.self, forKey: .resourceId)
        self.id = "member_\(apiId)"
        self.resourceId = apiId
        self.type = try container.decode(CCNetworkGroupMemberType.self, forKey: .type)
        self.name = try container.decode(String.self, forKey: .name)
        self.description = try container.decodeIfPresent(String.self, forKey: .description)
        self.ipAddress = try container.decodeIfPresent(String.self, forKey: .ipAddress)
        self.joinedAt = try container.decodeIfPresent(Date.self, forKey: .joinedAt)
        self.status = try container.decodeIfPresent(String.self, forKey: .status) ?? "connected"
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(resourceId, forKey: .resourceId)
        try container.encode(type, forKey: .type)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(ipAddress, forKey: .ipAddress)
        try container.encodeIfPresent(joinedAt, forKey: .joinedAt)
        try container.encodeIfPresent(status, forKey: .status)
    }
}

// MARK: - CCNetworkGroupMemberType

/// Type of network group member
public nonisolated enum CCNetworkGroupMemberType: String, Sendable, Codable, CaseIterable {
    case application = "APPLICATION"
    case addon = "ADDON"

    public var displayName: String {
        switch self {
        case .application:
            return "Application"
        case .addon:
            return "Add-on"
        }
    }

    public var icon: String {
        switch self {
        case .application:
            return "app.badge"
        case .addon:
            return "gear.badge"
        }
    }
}

// MARK: - CCNetworkGroupPeer

/// Represents an external peer in a network group
public nonisolated struct CCNetworkGroupPeer: Codable, Sendable, Identifiable, Equatable {

    /// Unique peer identifier
    public let id: String

    /// Peer name
    public let name: String

    /// Peer description
    public let description: String?

    /// Peer type ("external" or "internal")
    public let type: String

    /// Public key for WireGuard
    public let publicKey: String?

    /// Allowed IPs for this peer
    public let allowedIps: [String]?

    /// Endpoint for external peers
    public let endpoint: String?

    /// Creation timestamp
    public let createdAt: Date?

    /// Peer status
    public let status: String?

    // MARK: - Computed Properties

    /// Display name with type indicator
    public var displayNameWithType: String {
        let typeIcon = type == "external" ? "🌐" : "🏠"
        return "\(typeIcon) \(name)"
    }

    /// Is external peer
    public var isExternal: Bool {
        return type == "external"
    }

    /// Status color for UI
    public var statusColor: String {
        switch status?.lowercased() {
        case "connected":
            return "systemGreen"
        case "connecting":
            return "systemOrange"
        case "disconnected", "error":
            return "systemRed"
        default:
            return "systemGray"
        }
    }

    // MARK: - CodingKeys
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case type
        case publicKey = "public_key"
        case allowedIps = "allowed_ips"
        case endpoint
        case createdAt = "created_at"
        case status
    }

    public init(
        id: String,
        name: String,
        description: String? = nil,
        type: String,
        publicKey: String? = nil,
        allowedIps: [String]? = nil,
        endpoint: String? = nil,
        createdAt: Date? = nil,
        status: String? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.type = type
        self.publicKey = publicKey
        self.allowedIps = allowedIps
        self.endpoint = endpoint
        self.createdAt = createdAt
        self.status = status
    }
}

// MARK: - CCNetworkGroupCreate

/// Model for creating a new network group
public nonisolated struct CCNetworkGroupCreate: Codable, Sendable {

    /// Network group name
    public let name: String

    /// Network group description
    public let description: String?

    /// Network CIDR block (optional, auto-assigned if not provided)
    public let cidr: String?

    /// Region where to create the network group
    public let region: String?

    public init(
        name: String,
        description: String? = nil,
        cidr: String? = nil,
        region: String? = nil
    ) {
        self.name = name
        self.description = description
        self.cidr = cidr
        self.region = region
    }

    enum CodingKeys: String, CodingKey {
        case name = "label"
        case description = "description"
        case cidr = "networkIp"
        case region = "region"
    }
}

// MARK: - CCNetworkGroupUpdate

/// Model for updating an existing network group
public nonisolated struct CCNetworkGroupUpdate: Codable, Sendable {

    public let name: String?
    public let description: String?
    public let cidr: String?
    public let region: String?

    public init(
        name: String? = nil,
        description: String? = nil,
        cidr: String? = nil,
        region: String? = nil
    ) {
        self.name = name
        self.description = description
        self.cidr = cidr
        self.region = region
    }

    enum CodingKeys: String, CodingKey {
        case name = "label"
        case description = "description"
        case cidr = "networkIp"
        case region = "region"
    }
}

// MARK: - CCNetworkGroupMemberCreate

/// Model for adding a member to a network group
public nonisolated struct CCNetworkGroupMemberCreate: Codable, Sendable {

    public let type: CCNetworkGroupMemberType
    public let resourceId: String

    public init(type: CCNetworkGroupMemberType, resourceId: String) {
        self.type = type
        self.resourceId = resourceId
    }

    enum CodingKeys: String, CodingKey {
        case type
        case resourceId = "resource_id"
    }
}

// MARK: - CCNetworkGroupExternalPeerCreate

/// Model for creating an external peer
public nonisolated struct CCNetworkGroupExternalPeerCreate: Codable, Sendable {

    public let name: String
    public let description: String?
    public let publicKey: String
    public let allowedIps: [String]
    public let endpoint: String?

    public init(
        name: String,
        description: String? = nil,
        publicKey: String,
        allowedIps: [String],
        endpoint: String? = nil
    ) {
        self.name = name
        self.description = description
        self.publicKey = publicKey
        self.allowedIps = allowedIps
        self.endpoint = endpoint
    }

    enum CodingKeys: String, CodingKey {
        case name
        case description
        case publicKey = "public_key"
        case allowedIps = "allowed_ips"
        case endpoint
    }
}

// MARK: - CCWireGuardConfiguration

/// WireGuard configuration for a peer
public nonisolated struct CCWireGuardConfiguration: Codable, Sendable {

    public let interface: WireGuardInterface
    public let peers: [WireGuardPeer]
    public let configContent: String?

    enum CodingKeys: String, CodingKey {
        case interface = "Interface"
        case peers = "Peer"
        case configContent = "config_content"
    }

    public init(interface: WireGuardInterface, peers: [WireGuardPeer], configContent: String? = nil) {
        self.interface = interface
        self.peers = peers
        self.configContent = configContent
    }
}

// MARK: - WireGuardInterface

/// WireGuard interface configuration
public nonisolated struct WireGuardInterface: Codable, Sendable {

    public let privateKey: String
    public let address: String
    public let dns: [String]?

    enum CodingKeys: String, CodingKey {
        case privateKey = "PrivateKey"
        case address = "Address"
        case dns = "DNS"
    }

    public init(privateKey: String, address: String, dns: [String]? = nil) {
        self.privateKey = privateKey
        self.address = address
        self.dns = dns
    }
}

// MARK: - WireGuardPeer

/// WireGuard peer configuration
public nonisolated struct WireGuardPeer: Codable, Sendable {

    public let publicKey: String
    public let allowedIPs: String
    public let endpoint: String?
    public let persistentKeepalive: Int?

    enum CodingKeys: String, CodingKey {
        case publicKey = "PublicKey"
        case allowedIPs = "AllowedIPs"
        case endpoint = "Endpoint"
        case persistentKeepalive = "PersistentKeepalive"
    }

    public init(publicKey: String, allowedIPs: String, endpoint: String? = nil, persistentKeepalive: Int? = nil) {
        self.publicKey = publicKey
        self.allowedIPs = allowedIPs
        self.endpoint = endpoint
        self.persistentKeepalive = persistentKeepalive
    }
}

// MARK: - CCNetworkGroupStats

/// Network group statistics and metrics
public nonisolated struct CCNetworkGroupStats: Codable, Sendable {

    public let connectedMembers: Int
    public let totalMembers: Int
    public let activePeers: Int
    public let dataTransferred: Int64?
    public let lastActivity: Date?

    /// Computed connection rate
    public var connectionRate: Double {
        guard totalMembers > 0 else { return 0.0 }
        return Double(connectedMembers) / Double(totalMembers)
    }

    enum CodingKeys: String, CodingKey {
        case connectedMembers = "connected_members"
        case totalMembers = "total_members"
        case activePeers = "active_peers"
        case dataTransferred = "data_transferred"
        case lastActivity = "last_activity"
    }

    public init(
        connectedMembers: Int,
        totalMembers: Int,
        activePeers: Int,
        dataTransferred: Int64? = nil,
        lastActivity: Date? = nil
    ) {
        self.connectedMembers = connectedMembers
        self.totalMembers = totalMembers
        self.activePeers = activePeers
        self.dataTransferred = dataTransferred
        self.lastActivity = lastActivity
    }
}

// MARK: - Example Data

extension CCNetworkGroup {
    /// Creates an example network group for previews and testing
    public static func example() -> CCNetworkGroup {
        return CCNetworkGroup(
            id: "ng_example_123",
            name: "Example Network Group",
            description: "A sample network group for demonstration purposes",
            organizationId: "orga_example",
            cidr: "10.0.0.0/24",
            createdAt: Date(),
            updatedAt: Date(),
            status: "active",
            wireGuardEndpoint: "vpn.clever-cloud.com:51820",
            region: "par"
        )
    }
}
