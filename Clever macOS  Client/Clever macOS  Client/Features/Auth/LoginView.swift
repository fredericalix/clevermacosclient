import SwiftUI

// Sign-in view for the macOS app. Mirrors the iOS LoginView layout (logo,
// branded gradient button, security footer) on top of the shared
// LiquidBackgroundView so the two clients feel like the same product. macOS
// adaptations: no `navigationBarHidden`, hover tracking via `.onHover`
// instead of the iPad simultaneousGesture trick, fixed-size frame so the
// content doesn't sprawl on a maximised window.
struct LoginView: View {
    @Environment(AppCoordinator.self) private var coordinator

    @State private var logoScale: CGFloat = 0.8
    @State private var contentOpacity: Double = 0
    @State private var buttonHover = false

    var body: some View {
        ZStack {
            LiquidBackgroundView()

            VStack(spacing: 32) {
                Spacer(minLength: 0)
                logoSection
                    .scaleEffect(logoScale)
                Spacer(minLength: 0)
                authenticationSection
                Spacer(minLength: 0)
                footerSection
                Spacer(minLength: 0)
            }
            .padding(.vertical, 48)
            .padding(.horizontal, 40)
            .opacity(contentOpacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 560, minHeight: 620)
        .onAppear { startAppearanceAnimations() }
    }

    // MARK: - Logo

    private var logoSection: some View {
        VStack(spacing: 28) {
            // Official Clever Cloud wordmark — the SVG's native fill is dark
            // purple (#39396D), invisible on the navy backdrop, so we render
            // it as a template and tint white. The drop-shadow picks up the
            // brand pink to keep continuity with the wave animation behind.
            Image("CleverCloudLogo")
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(height: 64)
                .foregroundStyle(Color.cleverNeutralWhite)
                .shadow(color: Color.cleverPrimary.opacity(0.45), radius: 24, y: 8)

            VStack(spacing: 8) {
                Text("Welcome to the Admin")
                    .font(.title3.weight(.light))
                    .foregroundStyle(Color.cleverNeutralWhite.opacity(0.85))

                Text("Manage your applications, add-ons, and deployments.")
                    .font(.subheadline)
                    .foregroundStyle(Color.cleverNeutralWhite.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }
        }
    }

    // MARK: - Authentication

    @ViewBuilder
    private var authenticationSection: some View {
        VStack(spacing: 24) {
            if coordinator.oauthService.isAuthenticating {
                authenticatingView
            } else {
                loginButton
            }
            if let error = coordinator.authError {
                errorCard(error: error)
            }
        }
        .frame(maxWidth: 420)
    }

    private var loginButton: some View {
        Button {
            coordinator.startAuthentication()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.badge.key.fill")
                    .font(.system(size: 18, weight: .semibold))
                Text("Sign in with Clever Cloud")
                    .font(.headline)
            }
            .foregroundStyle(Color.cleverNeutralWhite)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                LinearGradient.cleverLinearRed.opacity(buttonHover ? 1 : 0.9),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.cleverNeutralWhite.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: Color.cleverPrimary.opacity(0.35),
                    radius: buttonHover ? 22 : 12,
                    y: buttonHover ? 10 : 6)
            .scaleEffect(buttonHover ? 1.015 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: buttonHover)
        }
        .buttonStyle(.plain)
        .onHover { buttonHover = $0 }
    }

    private var authenticatingView: some View {
        VStack(spacing: 20) {
            LoadingWaveView()
                .frame(height: 60)

            VStack(spacing: 8) {
                Text("Opening your browser…")
                    .font(.headline)
                    .foregroundStyle(Color.cleverNeutralWhite)

                Text("Complete the sign-in in your browser, then come back here.")
                    .font(.subheadline)
                    .foregroundStyle(Color.cleverNeutralWhite.opacity(0.8))
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func errorCard(error: String) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.cleverOrange)
                Text("Authentication error")
                    .font(.headline)
                    .foregroundStyle(Color.cleverNeutralWhite)
            }
            Text(error)
                .font(.subheadline)
                .foregroundStyle(Color.cleverNeutralWhite.opacity(0.9))
                .multilineTextAlignment(.center)
            Button("Try again") {
                coordinator.startAuthentication()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.cleverNeutralWhite)
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .background(Color.cleverOrange.opacity(0.85), in: Capsule())
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.cleverOrange.opacity(0.35), lineWidth: 1)
        )
    }

    // MARK: - Footer

    private var footerSection: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(Color.cleverProductGreen)
                Text("Secure OAuth via clever-tools")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.cleverNeutralWhite.opacity(0.9))
            }
            Text("Same authentication path as the official Clever Cloud CLI.")
                .font(.caption2)
                .foregroundStyle(Color.cleverNeutralWhite.opacity(0.65))
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Appearance

    private func startAppearanceAnimations() {
        withAnimation(.spring(response: 1.0, dampingFraction: 0.8).delay(0.2)) {
            logoScale = 1
        }
        withAnimation(.easeInOut(duration: 0.9).delay(0.35)) {
            contentOpacity = 1
        }
    }
}

// 5-dot pulsing wave shown while we wait for the browser to complete OAuth.
private struct LoadingWaveView: View {
    @State private var phase: Double = 0

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<5, id: \.self) { index in
                Circle()
                    .fill(Color.cleverNeutralWhite)
                    .frame(width: 12, height: 12)
                    .scaleEffect(1 + 0.5 * sin(phase + Double(index) * 0.6))
                    .opacity(0.5 + 0.5 * sin(phase + Double(index) * 0.6))
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 2).repeatForever(autoreverses: false)) {
                phase = 2 * .pi
            }
        }
    }
}

#Preview {
    LoginView()
        .environment(AppCoordinator())
        .frame(width: 600, height: 680)
}
