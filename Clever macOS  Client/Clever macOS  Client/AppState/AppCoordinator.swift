import Foundation
import SwiftUI
import Observation

// Owns the SDK + auth lifecycle. Decides whether to show LoginView or
// ContentView. Watches the OAuth service for state changes via a 2-second
// polling Task — mirrors the iOS pattern and stays cheap.
@MainActor
@Observable
final class AppCoordinator {

    private(set) var isAuthenticated = false
    private(set) var currentUser: String?
    private(set) var authError: String?
    private(set) var isCheckingAuth = true

    let configuration: CCConfiguration
    let oauthService: CCOAuthService
    let cleverCloudSDK: CleverCloudSDK

    private var authMonitorTask: Task<Void, Never>?

    init() {
        // clever-tools public consumer credentials.
        let configuration = CCConfiguration(
            consumerKey: "T5nFjKeHH4AIlEveuGhB5S3xg8T19e",
            consumerSecret: "MgVMqTr6fWlf2M0tkC2MXOnhfqBWDT",
            enableDebugLogging: {
                #if DEBUG
                return true
                #else
                return false
                #endif
            }()
        )
        self.configuration = configuration
        self.oauthService = CCOAuthService(configuration: configuration)
        self.cleverCloudSDK = CleverCloudSDK(configuration: configuration)
        debugLog("ℹ️ 🚀 AppCoordinator initialized")

        if injectDemoTokensIfRequested() {
            isAuthenticated = true
            isCheckingAuth = false
            debugLog("ℹ️ 🧪 Authenticated via UI_TEST_DEMO_MODE")
            return
        }

        loadTokensFromKeychain()
        isCheckingAuth = false
        startAuthenticationMonitoring()
    }

    func startAuthentication() {
        oauthService.authenticate()
    }

    func logout() {
        oauthService.logout()
        configuration.clearTokens()
        isAuthenticated = false
        currentUser = nil
        authError = nil
    }

    @ViewBuilder
    func rootView() -> some View {
        if isAuthenticated {
            ContentView()
        } else {
            LoginView()
        }
    }

    func refreshAuthenticationState() {
        loadTokensFromKeychain()
        checkAuthState()
    }

    // MARK: - Private

    private func injectDemoTokensIfRequested() -> Bool {
        let env = ProcessInfo.processInfo.environment
        guard env["UI_TEST_DEMO_MODE"] == "1" else { return false }
        guard let token = env["UI_TEST_OAUTH_TOKEN"],
              let secret = env["UI_TEST_OAUTH_SECRET"],
              !token.isEmpty, !secret.isEmpty
        else {
            debugLog("⚠️ UI_TEST_DEMO_MODE set but tokens missing")
            return false
        }
        configuration.updateTokens(accessToken: token, accessTokenSecret: secret)
        return true
    }

    private func loadTokensFromKeychain() {
        let keychain = CCKeychainManager()
        guard let creds = try? keychain.loadCredentials(),
              !creds.token.isEmpty,
              !creds.secret.isEmpty
        else {
            isAuthenticated = false
            return
        }
        configuration.updateTokens(accessToken: creds.token, accessTokenSecret: creds.secret)
        isAuthenticated = true
    }

    private func startAuthenticationMonitoring() {
        authMonitorTask?.cancel()
        let timer = AsyncTimer(every: .seconds(2))
        let stream = timer.stream
        authMonitorTask = Task { [weak self] in
            for await _ in stream {
                guard let self else { return }
                if Task.isCancelled { return }
                await MainActor.run {
                    self.checkAuthState()
                }
            }
        }
    }

    private func checkAuthState() {
        let oauthState = oauthService.isAuthenticated
        let oauthError = oauthService.authError

        if oauthState != isAuthenticated {
            if oauthState {
                loadTokensFromKeychain()
            } else {
                currentUser = nil
            }
            isAuthenticated = oauthState
        }
        if authError != oauthError {
            authError = oauthError
        }
    }
}
