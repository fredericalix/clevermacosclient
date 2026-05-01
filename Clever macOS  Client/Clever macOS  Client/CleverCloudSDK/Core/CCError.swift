import Foundation

public enum CCError: Error, LocalizedError, Sendable, Equatable {

    case invalidToken
    case tokenExpired
    case authenticationFailed
    case userCancelled

    case networkError(any Error & Sendable)
    case timeout
    case invalidURL

    case httpError(statusCode: Int, message: String?)
    case invalidResponse
    case parsingError(any Error & Sendable)
    case rateLimitExceeded

    case resourceNotFound
    case accessDenied
    case resourceExists

    case invalidParameters(String)
    case missingRequiredField(String)

    case unknown(any Error & Sendable)

    public var errorDescription: String? {
        switch self {
        case .invalidToken: return "Invalid API token. Please check your authentication credentials."
        case .tokenExpired: return "API token has expired. Please refresh your authentication."
        case .authenticationFailed: return "Authentication failed. Please verify your credentials."
        case .userCancelled: return "Authentication was cancelled."
        case .networkError(let error): return "Network error occurred: \(error.localizedDescription)"
        case .timeout: return "Request timed out. Please check your internet connection and try again."
        case .invalidURL: return "Invalid URL configuration."
        case .httpError(let statusCode, let message):
            let base = "HTTP error \(statusCode)"
            return message.map { "\(base): \($0)" } ?? base
        case .invalidResponse: return "Invalid response format received from server."
        case .parsingError(let error): return "Failed to parse server response: \(error.localizedDescription)"
        case .rateLimitExceeded: return "API rate limit exceeded. Please wait before making more requests."
        case .resourceNotFound: return "The requested resource was not found."
        case .accessDenied: return "Access denied. You don't have permission to access this resource."
        case .resourceExists: return "Resource already exists."
        case .invalidParameters(let details): return "Invalid parameters: \(details)"
        case .missingRequiredField(let field): return "Missing required field: \(field)"
        case .unknown(let error): return "An unexpected error occurred: \(error.localizedDescription)"
        }
    }

    public static func == (lhs: CCError, rhs: CCError) -> Bool {
        switch (lhs, rhs) {
        case (.invalidToken, .invalidToken),
             (.tokenExpired, .tokenExpired),
             (.authenticationFailed, .authenticationFailed),
             (.userCancelled, .userCancelled),
             (.timeout, .timeout),
             (.invalidURL, .invalidURL),
             (.invalidResponse, .invalidResponse),
             (.rateLimitExceeded, .rateLimitExceeded),
             (.resourceNotFound, .resourceNotFound),
             (.accessDenied, .accessDenied),
             (.resourceExists, .resourceExists):
            return true
        case (.httpError(let lc, let lm), .httpError(let rc, let rm)):
            return lc == rc && lm == rm
        case (.invalidParameters(let l), .invalidParameters(let r)):
            return l == r
        case (.missingRequiredField(let l), .missingRequiredField(let r)):
            return l == r
        default:
            return false
        }
    }

    public var isAuthenticationError: Bool {
        switch self {
        case .invalidToken, .tokenExpired, .authenticationFailed:
            return true
        case .httpError(let statusCode, _):
            return statusCode == 401 || statusCode == 403
        default:
            return false
        }
    }

    public var isRetryable: Bool {
        switch self {
        case .networkError, .timeout, .rateLimitExceeded:
            return true
        case .httpError(let statusCode, _):
            return statusCode >= 500
        default:
            return false
        }
    }
}
