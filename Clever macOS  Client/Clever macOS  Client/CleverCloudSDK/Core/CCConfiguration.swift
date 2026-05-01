import Foundation
import os

// Holds the OAuth 1.0a credentials used by the SDK. Consumer key/secret are
// fixed at init (clever-tools public credentials); access tokens are mutated
// by the OAuth flow and on logout. Reads happen from many concurrent contexts
// (HTTP signing, polling tasks); writes are rare. We use OSAllocatedUnfairLock
// to keep token reads cheap and lock-free in practice.
public nonisolated final class CCConfiguration: Sendable {

    public static let apiV2BaseURL = "https://api.clever-cloud.com/v2"
    public static let apiV4BaseURL = "https://api.clever-cloud.com/v4"
    public static let oauthRequestTokenURL = "https://api.clever-cloud.com/v2/oauth/request_token"
    public static let oauthAccessTokenURL = "https://api.clever-cloud.com/v2/oauth/access_token"
    public static let oauthAuthorizeURL = "https://api.clever-cloud.com/v2/oauth/authorize"

    public let consumerKey: String
    public let consumerSecret: String
    public let enableDebugLogging: Bool

    private struct Tokens: Sendable {
        var accessToken: String
        var accessTokenSecret: String
    }

    private let tokens: OSAllocatedUnfairLock<Tokens>

    public init(
        consumerKey: String,
        consumerSecret: String,
        accessToken: String = "",
        accessTokenSecret: String = "",
        enableDebugLogging: Bool = false
    ) {
        self.consumerKey = consumerKey
        self.consumerSecret = consumerSecret
        self.enableDebugLogging = enableDebugLogging
        self.tokens = OSAllocatedUnfairLock(initialState: Tokens(
            accessToken: accessToken,
            accessTokenSecret: accessTokenSecret
        ))
    }

    public var accessToken: String {
        tokens.withLock { $0.accessToken }
    }

    public var accessTokenSecret: String {
        tokens.withLock { $0.accessTokenSecret }
    }

    public var hasOAuthTokens: Bool {
        tokens.withLock { !$0.accessToken.isEmpty && !$0.accessTokenSecret.isEmpty }
            && !consumerKey.isEmpty
            && !consumerSecret.isEmpty
    }

    public func updateTokens(accessToken: String, accessTokenSecret: String) {
        tokens.withLock {
            $0.accessToken = accessToken
            $0.accessTokenSecret = accessTokenSecret
        }
        if enableDebugLogging {
            debugLog("ℹ️ ✅ CCConfiguration: Tokens updated")
        }
    }

    public func clearTokens() {
        tokens.withLock {
            $0.accessToken = ""
            $0.accessTokenSecret = ""
        }
        if enableDebugLogging {
            debugLog("ℹ️ 🗑️ CCConfiguration: Tokens cleared")
        }
    }
}
