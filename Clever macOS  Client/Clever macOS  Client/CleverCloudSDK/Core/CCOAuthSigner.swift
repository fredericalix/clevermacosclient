import Foundation
import CryptoKit

// OAuth 1.0a signer for Clever Cloud. HMAC-SHA512 signature over the
// canonicalized base string (RFC 5849 with the SHA512 variant Clever Cloud
// uses). The internal `generateAuthorizationHeader` accepts an explicit
// timestamp and nonce so tests can pin them and assert deterministic output.
public nonisolated final class CCOAuthSigner: Sendable {

    private let configuration: CCConfiguration

    public init(configuration: CCConfiguration) {
        self.configuration = configuration
    }

    public func signRequest(_ request: URLRequest) throws -> URLRequest {
        guard configuration.hasOAuthTokens else {
            throw CCError.authenticationFailed
        }
        guard let url = request.url else {
            throw CCError.invalidURL
        }

        var queryParams: [String: String] = [:]
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let queryItems = components.queryItems {
            for item in queryItems where item.value != nil {
                queryParams[item.name] = item.value
            }
        }

        let header = generateAuthorizationHeader(
            httpMethod: request.httpMethod ?? "GET",
            url: url,
            parameters: queryParams,
            timestamp: String(Int(Date().timeIntervalSince1970)),
            nonce: Self.makeNonce()
        )

        var signed = request
        signed.setValue(header, forHTTPHeaderField: "Authorization")
        return signed
    }

    // Internal — exposed for testing with pinned timestamp/nonce.
    func generateAuthorizationHeader(
        httpMethod: String,
        url: URL,
        parameters: [String: String],
        timestamp: String,
        nonce: String
    ) -> String {
        var oauthParams: [String: String] = [
            "oauth_consumer_key": configuration.consumerKey,
            "oauth_token": configuration.accessToken,
            "oauth_signature_method": "HMAC-SHA512",
            "oauth_timestamp": timestamp,
            "oauth_nonce": nonce,
            "oauth_version": "1.0",
        ]

        var allParams = parameters
        allParams.merge(oauthParams) { _, new in new }

        let baseString = signatureBaseString(
            httpMethod: httpMethod,
            url: url,
            parameters: allParams
        )

        let signingKey = makeSigningKey()
        oauthParams["oauth_signature"] = hmacSHA512(message: baseString, key: signingKey)

        return buildAuthorizationHeader(oauthParams: oauthParams)
    }

    static func makeNonce() -> String {
        let uuid = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        return String(uuid.prefix(32))
    }

    func signatureBaseString(
        httpMethod: String,
        url: URL,
        parameters: [String: String]
    ) -> String {
        let sorted = parameters.sorted { $0.key < $1.key }
        let parameterString = sorted
            .map { "\($0.key.oauthPercentEncoded())=\($0.value.oauthPercentEncoded())" }
            .joined(separator: "&")

        // Clever Cloud's OAuth signature requires the *encoded* path as it
        // appears on the wire. URL.path silently decodes percent-escapes, so
        // we slice it out of the absoluteString instead.
        let absolute = url.absoluteString
        let baseURL: String
        if let host = url.host,
           let hostEnd = absolute.range(of: host)?.upperBound {
            let pathWithQuery = String(absolute[hostEnd...])
            let path = pathWithQuery.components(separatedBy: "?").first ?? pathWithQuery
            baseURL = "\(url.scheme ?? "https")://\(host)\(path)"
        } else {
            baseURL = "\(url.scheme ?? "https")://\(url.host ?? "")\(url.path)"
        }

        return [
            httpMethod.uppercased(),
            baseURL.oauthPercentEncoded(),
            parameterString.oauthPercentEncoded(),
        ].joined(separator: "&")
    }

    private func makeSigningKey() -> String {
        let consumer = configuration.consumerSecret.oauthPercentEncoded()
        let token = configuration.accessTokenSecret.oauthPercentEncoded()
        return "\(consumer)&\(token)"
    }

    func hmacSHA512(message: String, key: String) -> String {
        let keyData = Data(key.utf8)
        let messageData = Data(message.utf8)
        let signature = HMAC<SHA512>.authenticationCode(
            for: messageData,
            using: SymmetricKey(data: keyData)
        )
        return Data(signature).base64EncodedString()
    }

    private func buildAuthorizationHeader(oauthParams: [String: String]) -> String {
        let header = oauthParams
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\"\($0.value.oauthPercentEncoded())\"" }
            .joined(separator: ", ")
        return "OAuth \(header)"
    }
}

extension String {
    // RFC 3986 unreserved set — what OAuth 1.0a percent-encoding requires.
    nonisolated func oauthPercentEncoded() -> String {
        let unreserved = CharacterSet(charactersIn:
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~"
        )
        return self.addingPercentEncoding(withAllowedCharacters: unreserved) ?? self
    }
}
