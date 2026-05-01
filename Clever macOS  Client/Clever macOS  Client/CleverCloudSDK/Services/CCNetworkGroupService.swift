import Foundation

// MARK: - CCNetworkGroupService
/// Service for managing Clever Cloud Network Groups.
///
/// Currently the Network Groups feature is gated off behind
/// `isNetworkGroupsEnabled` because Clever Cloud is still stabilising the
/// public API. Most calls fail fast with a `featureDisabledError` to make it
/// obvious in the UI; flipping the flag re-enables the underlying network
/// requests without further changes.
public nonisolated final class CCNetworkGroupService: Sendable {

    // MARK: - Properties
    private let httpClient: CCHTTPClient

    /// Toggle for the (still-WIP) Network Groups feature. Flip to `true` once
    /// the upstream API is stable.
    private let isNetworkGroupsEnabled = false

    private static let featureDisabledError = CCError.invalidParameters(
        "Network Groups feature is temporarily disabled. Please wait for Clever Cloud to stabilize this feature."
    )

    // MARK: - Initialization
    public init(httpClient: CCHTTPClient) {
        self.httpClient = httpClient
    }

    // MARK: - Network Groups Management

    public func getNetworkGroups(organizationId: String) async throws -> [CCNetworkGroup] {
        try ensureEnabled()
        return try await httpClient.get(
            "/networkgroups/organisations/\(organizationId)/networkgroups",
            apiVersion: .v4
        )
    }

    public func getNetworkGroup(organizationId: String, networkGroupId: String) async throws -> CCNetworkGroup {
        try ensureEnabled()
        return try await httpClient.get(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)",
            apiVersion: .v4
        )
    }

    /// Create a network group, then re-fetch the list to find the newly
    /// created entry by name (the API doesn't return the new ID directly).
    public func createNetworkGroup(
        organizationId: String,
        networkGroup: CCNetworkGroupCreate
    ) async throws -> CCNetworkGroup {
        try ensureEnabled()
        try await httpClient.postRaw(
            "/networkgroups/organisations/\(organizationId)/networkgroups",
            body: networkGroup,
            apiVersion: .v4
        )

        // Brief delay so the API has time to commit the new resource.
        try? await Task.sleep(for: .milliseconds(500))

        let allGroups = try await getNetworkGroups(organizationId: organizationId)
        let newest = allGroups
            .filter { $0.name == networkGroup.name }
            .max { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }

        guard let created = newest else {
            throw CCError.invalidParameters("Failed to retrieve created network group")
        }
        return created
    }

    public func updateNetworkGroup(
        organizationId: String,
        networkGroupId: String,
        networkGroupUpdate: CCNetworkGroupUpdate
    ) async throws -> CCNetworkGroup {
        try ensureEnabled()
        return try await httpClient.put(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)",
            body: networkGroupUpdate,
            apiVersion: .v4
        )
    }

    public func deleteNetworkGroup(organizationId: String, networkGroupId: String) async throws {
        try ensureEnabled()
        try await httpClient.deleteRaw(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)",
            apiVersion: .v4
        )
    }

    // MARK: - Network Group Members Management

    public func getNetworkGroupMembers(organizationId: String, networkGroupId: String) async throws -> [CCNetworkGroupMember] {
        try ensureEnabled()
        return try await httpClient.get(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/members",
            apiVersion: .v4
        )
    }

    public func getNetworkGroupMember(
        organizationId: String,
        networkGroupId: String,
        memberId: String
    ) async throws -> CCNetworkGroupMember {
        try await httpClient.get(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/members/\(memberId)",
            apiVersion: .v4
        )
    }

    public func addNetworkGroupMember(
        organizationId: String,
        networkGroupId: String,
        member: CCNetworkGroupMemberCreate
    ) async throws -> CCNetworkGroupMember {
        try ensureEnabled()
        return try await httpClient.post(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/members",
            body: member,
            apiVersion: .v4
        )
    }

    public func removeNetworkGroupMember(
        organizationId: String,
        networkGroupId: String,
        memberId: String
    ) async throws {
        try ensureEnabled()
        try await httpClient.deleteRaw(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/members/\(memberId)",
            apiVersion: .v4
        )
    }

    // MARK: - Network Group Peers Management

    public func getNetworkGroupPeers(organizationId: String, networkGroupId: String) async throws -> [CCNetworkGroupPeer] {
        try ensureEnabled()
        return try await httpClient.get(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/peers",
            apiVersion: .v4
        )
    }

    public func getNetworkGroupPeer(
        organizationId: String,
        networkGroupId: String,
        peerId: String
    ) async throws -> CCNetworkGroupPeer {
        try await httpClient.get(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/peers/\(peerId)",
            apiVersion: .v4
        )
    }

    public func removeNetworkGroupPeer(
        organizationId: String,
        networkGroupId: String,
        peerId: String
    ) async throws {
        try await httpClient.deleteRaw(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/peers/\(peerId)",
            apiVersion: .v4
        )
    }

    // MARK: - External Peers Management

    public func addNetworkGroupExternalPeer(
        organizationId: String,
        networkGroupId: String,
        externalPeer: CCNetworkGroupExternalPeerCreate
    ) async throws -> CCNetworkGroupPeer {
        try await httpClient.post(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/external-peers",
            body: externalPeer,
            apiVersion: .v4
        )
    }

    public func removeNetworkGroupExternalPeer(
        organizationId: String,
        networkGroupId: String,
        peerId: String
    ) async throws {
        try await httpClient.deleteRaw(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/external-peers/\(peerId)",
            apiVersion: .v4
        )
    }

    // MARK: - WireGuard Configuration Management

    public func getWireGuardConfiguration(
        organizationId: String,
        networkGroupId: String,
        peerId: String
    ) async throws -> CCWireGuardConfiguration {
        try ensureEnabled()
        return try await httpClient.get(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/peers/\(peerId)/wireguard/configuration",
            apiVersion: .v4
        )
    }

    public func getWireGuardConfigurationStream(
        organizationId: String,
        networkGroupId: String,
        peerId: String
    ) async throws -> String {
        try ensureEnabled()
        return try await httpClient.get(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/peers/\(peerId)/wireguard/configuration/stream",
            apiVersion: .v4
        )
    }

    // MARK: - Real-time Network Group Monitoring

    public func getNetworkGroupStream(organizationId: String, networkGroupId: String) async throws -> String {
        try await httpClient.get(
            "/networkgroups/organisations/\(organizationId)/networkgroups/\(networkGroupId)/stream",
            apiVersion: .v4
        )
    }

    // MARK: - Convenience Methods

    public func addApplicationToNetworkGroup(
        organizationId: String,
        networkGroupId: String,
        applicationId: String
    ) async throws -> CCNetworkGroupMember {
        try ensureEnabled()
        let member = CCNetworkGroupMemberCreate(type: .application, resourceId: applicationId)
        return try await addNetworkGroupMember(
            organizationId: organizationId,
            networkGroupId: networkGroupId,
            member: member
        )
    }

    public func addAddonToNetworkGroup(
        organizationId: String,
        networkGroupId: String,
        addonId: String
    ) async throws -> CCNetworkGroupMember {
        let member = CCNetworkGroupMemberCreate(type: .addon, resourceId: addonId)
        return try await addNetworkGroupMember(
            organizationId: organizationId,
            networkGroupId: networkGroupId,
            member: member
        )
    }

    /// Fetch group + members + peers in parallel.
    public func getCompleteNetworkGroupData(
        organizationId: String,
        networkGroupId: String
    ) async throws -> (CCNetworkGroup, [CCNetworkGroupMember], [CCNetworkGroupPeer]) {
        try ensureEnabled()
        async let group = getNetworkGroup(organizationId: organizationId, networkGroupId: networkGroupId)
        async let members = getNetworkGroupMembers(organizationId: organizationId, networkGroupId: networkGroupId)
        async let peers = getNetworkGroupPeers(organizationId: organizationId, networkGroupId: networkGroupId)
        return try await (group, members, peers)
    }

    public func searchNetworkGroups(organizationId: String, searchTerm: String) async throws -> [CCNetworkGroup] {
        let groups = try await getNetworkGroups(organizationId: organizationId)
        return groups.filter { group in
            group.name.localizedCaseInsensitiveContains(searchTerm) ||
            group.description?.localizedCaseInsensitiveContains(searchTerm) == true
        }
    }

    public func getNetworkGroupStatistics(
        organizationId: String,
        networkGroupId: String
    ) async throws -> CCNetworkGroupStats {
        let (_, members, peers) = try await getCompleteNetworkGroupData(
            organizationId: organizationId,
            networkGroupId: networkGroupId
        )
        let connectedMembers = members.filter { $0.status?.lowercased() == "connected" }.count
        let activePeers = peers.filter { $0.status?.lowercased() == "connected" }.count

        return CCNetworkGroupStats(
            connectedMembers: connectedMembers,
            totalMembers: members.count,
            activePeers: activePeers,
            dataTransferred: nil,
            lastActivity: Date()
        )
    }

    // MARK: - Helpers

    private func ensureEnabled() throws {
        guard isNetworkGroupsEnabled else {
            throw Self.featureDisabledError
        }
    }
}
