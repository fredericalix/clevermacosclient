import SwiftUI

// Placeholder LoginView. Phase 3 will replace this with the real OAuth flow:
// "Sign in with Clever Cloud" → AppCoordinator.startAuthentication() →
// browser opens → polling completes → ContentView appears.
struct LoginView: View {
    @Environment(AppCoordinator.self) private var coordinator

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "cloud.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text("Clever Cloud")
                .font(.largeTitle).bold()
            Text("Sign in to manage your applications, add-ons and deployments.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            Button {
                coordinator.startAuthentication()
            } label: {
                Label("Sign in with Clever Cloud", systemImage: "person.crop.circle.badge.checkmark")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)

            if coordinator.oauthService.isAuthenticating {
                ProgressView("Waiting for browser sign-in…")
                    .padding(.top, 8)
            }
            if let error = coordinator.authError {
                Text(error)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(40)
        .frame(width: 480, height: 380)
    }
}

#Preview {
    LoginView()
        .environment(AppCoordinator())
}
