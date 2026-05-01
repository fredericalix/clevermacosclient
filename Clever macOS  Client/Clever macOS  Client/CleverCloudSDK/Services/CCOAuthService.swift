import Foundation
import AppKit
import Observation

// CLI-token-style authentication, identical to clever-tools:
//
//   1. App generates a random cli_token.
//   2. App opens `console.clever-cloud.com/cli-oauth?cli_token=...` in the
//      user's default browser via NSWorkspace.
//   3. User signs in on the console; the server stores the resulting OAuth 1.0a
//      token+secret pair, keyed by the cli_token.
//   4. App polls `/v2/self/cli_tokens?cli_token=...` every 2 s; 404 means
//      "not ready yet", 200 returns the credentials.
//   5. App stores them in the Keychain and notifies the configuration.
//
// This flow doesn't require a redirect callback, so we don't need
// ASWebAuthenticationSession on macOS — NSWorkspace.shared.open is enough and
// works cleanly under App Sandbox.
@MainActor
@Observable
final class CCOAuthService {

    private(set) var isAuthenticating = false
    private(set) var isAuthenticated = false
    private(set) var authError: String?

    private let configuration: CCConfiguration
    private let keychain: CCKeychainManager
    private var pollingTask: Task<Void, Never>?

    private enum CLI {
        static let consoleBase = "https://console.clever-cloud.com/cli-oauth"
        static let apiHost = "https://api.clever-cloud.com"
        static let cliVersion = "macos-1.0.0"
        static let pollingInterval: Duration = .seconds(2)
        static let maxPollingAttempts = 60 // ≈ 2 minutes
    }

    private struct CLITokenResponse: Decodable, Sendable {
        let token: String
        let secret: String
    }

    init(configuration: CCConfiguration, keychain: CCKeychainManager = CCKeychainManager()) {
        self.configuration = configuration
        self.keychain = keychain
        checkExistingAuthentication()
    }

    // MARK: - Public API

    func authenticate() {
        guard !isAuthenticating else { return }
        pollingTask?.cancel()
        pollingTask = Task { [weak self] in
            await self?.runCLIAuthentication()
        }
    }

    func cancel() {
        pollingTask?.cancel()
        pollingTask = nil
        isAuthenticating = false
    }

    func logout() {
        keychain.deleteCredentials()
        configuration.clearTokens()
        isAuthenticated = false
        authError = nil
        if configuration.enableDebugLogging {
            debugLog("🔐 User logged out")
        }
    }

    // MARK: - Flow

    private func runCLIAuthentication() async {
        isAuthenticating = true
        authError = nil

        let cliToken = Self.makeCLIToken()
        guard let consoleURL = Self.makeConsoleURL(cliToken: cliToken) else {
            handleError("Failed to build console URL")
            return
        }

        if configuration.enableDebugLogging {
            debugLog("🔐 Opening console URL: \(consoleURL)")
        }
        NSWorkspace.shared.open(consoleURL)

        await pollForTokens(cliToken: cliToken)
    }

    private func pollForTokens(cliToken: String) async {
        var attempts = 0
        while attempts < CLI.maxPollingAttempts {
            try? await Task.sleep(for: CLI.pollingInterval)
            if Task.isCancelled { return }
            attempts += 1

            do {
                if let tokens = try await fetchCLITokens(cliToken: cliToken) {
                    handleTokensReceived(OAuthCredentials(token: tokens.token, secret: tokens.secret))
                    return
                }
            } catch {
                handleError("Network error: \(error.localizedDescription)")
                return
            }
        }
        handleError("Authentication timeout. Please try again.")
    }

    private func fetchCLITokens(cliToken: String) async throws -> CLITokenResponse? {
        guard var components = URLComponents(string: CLI.apiHost) else {
            throw CCError.invalidURL
        }
        components.path = "/v2/self/cli_tokens"
        components.queryItems = [URLQueryItem(name: "cli_token", value: cliToken)]
        guard let url = components.url else { throw CCError.invalidURL }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw CCError.invalidResponse
        }

        switch http.statusCode {
        case 200:
            return try JSONDecoder().decode(CLITokenResponse.self, from: data)
        case 404:
            return nil // Not ready yet
        default:
            let body = String(data: data, encoding: .utf8)
            throw CCError.httpError(statusCode: http.statusCode, message: body)
        }
    }

    private func handleTokensReceived(_ credentials: OAuthCredentials) {
        do {
            try keychain.saveCredentials(credentials)
        } catch {
            handleError("Failed to store credentials: \(error.localizedDescription)")
            return
        }
        configuration.updateTokens(
            accessToken: credentials.token,
            accessTokenSecret: credentials.secret
        )
        isAuthenticated = true
        isAuthenticating = false
        authError = nil
        pollingTask = nil
        if configuration.enableDebugLogging {
            debugLog("🎉 Authentication completed")
        }
    }

    private func handleError(_ message: String) {
        authError = message
        isAuthenticating = false
        pollingTask = nil
        if configuration.enableDebugLogging {
            debugLog("❌ Authentication error: \(message)")
        }
    }

    // MARK: - Existing credentials at launch

    private func checkExistingAuthentication() {
        guard let credentials = try? keychain.loadCredentials(),
              !credentials.token.isEmpty,
              !credentials.secret.isEmpty
        else {
            try? keychain.deleteCredentialsIfInvalid()
            isAuthenticated = false
            return
        }
        configuration.updateTokens(
            accessToken: credentials.token,
            accessTokenSecret: credentials.secret
        )
        isAuthenticated = true
        if configuration.enableDebugLogging {
            debugLog("🔐 Loaded credentials from keychain")
        }
    }

    // MARK: - Helpers

    private static func makeCLIToken() -> String {
        let bytes = (0..<20).map { _ in UInt8.random(in: 0...255) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "+", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func makeConsoleURL(cliToken: String) -> URL? {
        guard var components = URLComponents(string: CLI.consoleBase) else { return nil }
        components.queryItems = [
            URLQueryItem(name: "cli_version", value: CLI.cliVersion),
            URLQueryItem(name: "cli_token", value: cliToken),
        ]
        return components.url
    }
}

private extension CCKeychainManager {
    // No-op if the stored credentials are valid; deletes any invalid blob.
    func deleteCredentialsIfInvalid() throws {
        if let creds = try loadCredentials(), creds.token.isEmpty || creds.secret.isEmpty {
            deleteCredentials()
        }
    }
}
