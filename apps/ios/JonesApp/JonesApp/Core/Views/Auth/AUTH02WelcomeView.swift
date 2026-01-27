import SwiftUI
import AuthenticationServices

/// Welcome screen with Apple Sign-In
struct AUTH02WelcomeView: View {
    @EnvironmentObject private var authService: AuthService
    @EnvironmentObject private var appState: AppState

    var onEmailSignIn: () -> Void = {}
    var onAuthSuccess: () -> Void = {}

    @State private var isSigningIn = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color(hex: "#F8FAFC"), Color.white],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // Logo and tagline
                logoSection

                Spacer()

                // Error message
                if let error = errorMessage {
                    Text(error)
                        .font(JTypography.bodySmall)
                        .foregroundColor(.red)
                        .padding(.horizontal, JSpacing.screenHorizontal)
                        .padding(.bottom, JSpacing.sm)
                }

                // Auth buttons
                authButtons
            }
        }
    }

    private var logoSection: some View {
        VStack(spacing: 16) {
            // Logo
            ZStack {
                RoundedRectangle(cornerRadius: 24)
                    .fill(JColors.textPrimary)
                    .frame(width: 88, height: 88)

                Text("J")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(.white)
            }

            // App name
            Text("JONES")
                .font(.system(size: 32, weight: .bold))
                .foregroundColor(JColors.textPrimary)
                .tracking(2)

            // Tagline
            Text("Your AI fitness coach")
                .font(JTypography.bodyLarge)
                .foregroundColor(JColors.textSecondary)
        }
    }

    private var authButtons: some View {
        VStack(spacing: JSpacing.md) {
            // Apple Sign In button
            Button(action: signInWithApple) {
                HStack(spacing: 8) {
                    if isSigningIn {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    } else {
                        Image(systemName: "apple.logo")
                            .font(.system(size: 20, weight: .medium))
                    }
                    Text(isSigningIn ? "Signing in..." : "Continue with Apple")
                        .font(JTypography.buttonLarge)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: JSizes.buttonLarge)
                .background(JColors.textPrimary)
                .cornerRadius(JRadius.button)
            }
            .disabled(isSigningIn)

            // Email option
            Button(action: onEmailSignIn) {
                Text("Use email instead")
                    .font(JTypography.labelMedium)
                    .foregroundColor(JColors.textSecondary)
            }
            .padding(.top, JSpacing.xs)
            .disabled(isSigningIn)
        }
        .padding(.horizontal, JSpacing.screenHorizontal)
        .padding(.bottom, JSpacing.screenBottom)
    }

    private func signInWithApple() {
        isSigningIn = true
        errorMessage = nil

        Task {
            await authService.signInWithApple()

            await MainActor.run {
                isSigningIn = false

                if let error = authService.error {
                    errorMessage = error
                } else if authService.isAuthenticated {
                    onAuthSuccess()
                }
            }
        }
    }
}

#Preview {
    AUTH02WelcomeView()
        .environmentObject(AuthService())
        .environmentObject(AppState())
}
