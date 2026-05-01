import Foundation

// MARK: - Common Request/Response Models

/// Empty request for endpoints that don't require a body
public nonisolated struct EmptyRequest: Codable, Sendable {
    public init() {}
}

/// Empty response for endpoints that don't return data
public nonisolated struct EmptyResponse: Codable, Sendable {
    public init() {}
}
