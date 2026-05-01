import Foundation
import Testing
@testable import Clever_macOS__Client

@Suite("CCOAuthSigner — RFC 3986 + HMAC-SHA512")
struct CCOAuthSignerTests {

    // MARK: - Percent encoding

    @Test("oauthPercentEncoded preserves the RFC 3986 unreserved set")
    func percentEncodingUnreserved() {
        let unreserved = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~"
        #expect(unreserved.oauthPercentEncoded() == unreserved)
    }

    @Test("oauthPercentEncoded encodes reserved characters")
    func percentEncodingReserved() {
        #expect(" ".oauthPercentEncoded() == "%20")
        #expect("&".oauthPercentEncoded() == "%26")
        #expect("=".oauthPercentEncoded() == "%3D")
        #expect("/".oauthPercentEncoded() == "%2F")
        #expect(":".oauthPercentEncoded() == "%3A")
        #expect("+".oauthPercentEncoded() == "%2B")
    }

    @Test("oauthPercentEncoded handles UTF-8 correctly")
    func percentEncodingUTF8() {
        // Café: é = U+00E9 = 0xC3 0xA9 in UTF-8
        #expect("Café".oauthPercentEncoded() == "Caf%C3%A9")
    }

    // MARK: - HMAC-SHA512

    @Test("HMAC-SHA512 matches the openssl reference vector")
    func hmacReferenceVector() {
        let signer = CCOAuthSigner(configuration: .stub())
        let result = signer.hmacSHA512(
            message: "The quick brown fox jumps over the lazy dog",
            key: "key"
        )
        // Generated via: printf "..." | openssl dgst -sha512 -hmac "key" -binary | base64
        #expect(result == "tCrwkFe6weLUFwjkipAuCbX/fxKrQopP6GZTxz3SSPuC+UilSfe3kaW0GRXuTR7Dk1NX5OIxclDQNyr6Lr7rOg==")
    }

    // MARK: - Signature base string

    @Test("Signature base string canonicalizes method, URL and params")
    func signatureBaseStringFormat() {
        let signer = CCOAuthSigner(configuration: .stub())
        let url = URL(string: "https://api.clever-cloud.com/v2/self")!
        let base = signer.signatureBaseString(
            httpMethod: "get",
            url: url,
            parameters: [
                "oauth_consumer_key": "ck",
                "oauth_nonce": "n",
                "oauth_signature_method": "HMAC-SHA512",
                "oauth_timestamp": "1700000000",
                "oauth_token": "at",
                "oauth_version": "1.0",
            ]
        )
        let expected = """
        GET&https%3A%2F%2Fapi.clever-cloud.com%2Fv2%2Fself&\
        oauth_consumer_key%3Dck%26oauth_nonce%3Dn%26oauth_signature_method%3DHMAC-SHA512%26\
        oauth_timestamp%3D1700000000%26oauth_token%3Dat%26oauth_version%3D1.0
        """
        #expect(base == expected)
    }

    @Test("Signature base string preserves percent-encoded path segments")
    func signatureBaseStringEncodedPath() {
        let signer = CCOAuthSigner(configuration: .stub())
        // App IDs contain underscores; vhosts contain dots and dashes; here we
        // use an encoded segment to confirm we don't double-decode.
        let url = URL(string: "https://api.clever-cloud.com/v2/self/applications/app_abc/vhosts/foo%2Ebar")!
        let base = signer.signatureBaseString(
            httpMethod: "GET",
            url: url,
            parameters: [:]
        )
        #expect(base.contains("%2Fapplications%2Fapp_abc%2Fvhosts%2Ffoo%252Ebar"))
    }

    // MARK: - End-to-end header

    @Test("Authorization header is deterministic when timestamp and nonce are pinned")
    func headerIsDeterministic() {
        let signer = CCOAuthSigner(configuration: .stub())
        let url = URL(string: "https://api.clever-cloud.com/v2/self")!
        let header1 = signer.generateAuthorizationHeader(
            httpMethod: "GET",
            url: url,
            parameters: [:],
            timestamp: "1700000000",
            nonce: "abc123abc123abc123abc123abc123ab"
        )
        let header2 = signer.generateAuthorizationHeader(
            httpMethod: "GET",
            url: url,
            parameters: [:],
            timestamp: "1700000000",
            nonce: "abc123abc123abc123abc123abc123ab"
        )
        #expect(header1 == header2)
        #expect(header1.hasPrefix("OAuth "))
        #expect(header1.contains("oauth_consumer_key=\"ck\""))
        #expect(header1.contains("oauth_token=\"at\""))
        #expect(header1.contains("oauth_signature_method=\"HMAC-SHA512\""))
        #expect(header1.contains("oauth_signature="))
    }

    @Test("Different nonces produce different signatures")
    func differentNoncesDifferentSignatures() {
        let signer = CCOAuthSigner(configuration: .stub())
        let url = URL(string: "https://api.clever-cloud.com/v2/self")!
        let h1 = signer.generateAuthorizationHeader(
            httpMethod: "GET", url: url, parameters: [:],
            timestamp: "1700000000",
            nonce: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
        )
        let h2 = signer.generateAuthorizationHeader(
            httpMethod: "GET", url: url, parameters: [:],
            timestamp: "1700000000",
            nonce: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
        )
        #expect(h1 != h2)
    }

    @Test("signRequest fails if no OAuth tokens configured")
    func signRequestFailsWithoutTokens() throws {
        let signer = CCOAuthSigner(configuration: CCConfiguration(
            consumerKey: "ck", consumerSecret: "cs"
        ))
        let url = URL(string: "https://api.clever-cloud.com/v2/self")!
        do {
            _ = try signer.signRequest(URLRequest(url: url))
            Issue.record("Expected throw")
        } catch let error as CCError {
            #expect(error == .authenticationFailed)
        }
    }
}

private extension CCConfiguration {
    static func stub() -> CCConfiguration {
        CCConfiguration(
            consumerKey: "ck",
            consumerSecret: "cs",
            accessToken: "at",
            accessTokenSecret: "ats"
        )
    }
}
