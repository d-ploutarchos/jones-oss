import Foundation
import Clerk
import SwiftUI
import AuthenticationServices

/// Manages authentication state using Clerk
@MainActor
final class AuthService: ObservableObject {

    // MARK: - Published State

    @Published private(set) var isLoading = true
    @Published private(set) var isAuthenticated = false
    @Published private(set) var currentUser: ClerkUser?
    @Published private(set) var error: String?

    // Email OTP flow state
    @Published private(set) var isEmailFlowInProgress = false
    @Published private(set) var isSignUp = false // true if new user, false if existing

    // MARK: - Private

    private let clerk: Clerk
    private let configuration: AppConfiguration

    // MARK: - Init

    init(clerk: Clerk = .shared, configuration: AppConfiguration = .shared) {
        self.clerk = clerk
        self.configuration = configuration
    }

    // MARK: - Setup

    func configure() {
        guard configuration.isClerkConfigured else {
            print("[AuthService] Clerk not configured - running in demo mode")
            isLoading = false
            return
        }

        clerk.configure(publishableKey: configuration.clerkPublishableKey)
    }

    func load() async {
        guard configuration.isClerkConfigured else {
            isLoading = false
            return
        }

        do {
            try await clerk.load()
            updateAuthState()
            isLoading = false
        } catch {
            print("[AuthService] Failed to load Clerk: \(error)")
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    // MARK: - Auth Actions

    /// Sign in with Apple using Clerk's ID Token flow
    func signInWithApple() async {
        guard configuration.isClerkConfigured else {
            // Demo mode - simulate successful auth
            isAuthenticated = true
            currentUser = ClerkUser(
                id: "demo_user_123",
                email: "demo@jones.app",
                firstName: "Demo",
                lastName: "User"
            )
            return
        }

        do {
            // Use Clerk's SignInWithAppleHelper to get Apple credential
            let credential = try await SignInWithAppleHelper.getAppleIdCredential()

            // Convert the identityToken data to String format
            guard let tokenData = credential.identityToken,
                  let idToken = String(data: tokenData, encoding: .utf8) else {
                self.error = "Failed to get Apple ID token"
                return
            }

            // Authenticate with Clerk using the ID token
            try await SignIn.authenticateWithIdToken(provider: .apple, idToken: idToken)

            // Update auth state after successful sign in
            updateAuthState()
        } catch {
            print("[AuthService] Apple Sign In failed: \(error)")
            self.error = error.localizedDescription
        }
    }

    // MARK: - Email OTP Authentication

    /// Send a verification code to the email address
    /// Tries sign-in first (existing user), falls back to sign-up (new user)
    func sendEmailCode(email: String) async throws {
        guard configuration.isClerkConfigured else {
            // Demo mode - simulate successful code send
            isEmailFlowInProgress = true
            isSignUp = false
            return
        }

        error = nil
        isEmailFlowInProgress = true

        do {
            try await ensureClerkLoadedIfNeeded()

            // Try sign-in first (existing user)
            do {
                let signIn = try await SignIn.create(strategy: .identifier(email, strategy: .emailCode()))
                print("[AuthService] Sign-in created for existing user, status: \(signIn.status)")
                isSignUp = false
                return
            } catch {
                if !isIdentifierNotFound(error) {
                    print("[AuthService] Sign-in failed with non-identifier error: \(error)")
                    self.error = userFacingSendCodeError(for: error)
                    isEmailFlowInProgress = false
                    throw error
                }
                print("[AuthService] Sign-in not found, trying sign-up: \(error)")
            }

            // Sign-in not found - try sign-up (new user)
            do {
                let signUp = try await SignUp.create(strategy: .standard(emailAddress: email, password: nil))
                try await signUp.prepareVerification(strategy: .emailCode)
                print("[AuthService] Sign-up created for new user")
                isSignUp = true
            } catch let signUpError {
                print("[AuthService] Sign-up also failed: \(signUpError)")
                if isEmailAlreadyRegistered(signUpError) {
                    self.error = "This email is already registered. Try signing in with Apple."
                } else {
                    self.error = userFacingSendCodeError(for: signUpError)
                }
                isEmailFlowInProgress = false
                throw signUpError
            }
        }
    }

    /// Verify the OTP code entered by the user
    func verifyEmailCode(code: String) async throws {
        guard configuration.isClerkConfigured else {
            // Demo mode - simulate successful verification
            isAuthenticated = true
            currentUser = ClerkUser(
                id: "demo_user_123",
                email: "demo@jones.app",
                firstName: "Demo",
                lastName: "User"
            )
            isEmailFlowInProgress = false
            return
        }

        error = nil

        do {
            try await ensureClerkLoadedIfNeeded()

            if isSignUp {
                // Complete sign-up verification
                guard let signUp = clerk.client?.signUp else {
                    throw AuthError.noActiveFlow("No active sign-up found")
                }

                if signUp.status != .complete {
                    let updatedSignUp = try await signUp.attemptVerification(strategy: .emailCode(code: code))
                    print("[AuthService] Sign-up verification successful, status: \(updatedSignUp.status)")

                    if updatedSignUp.status != .complete {
                        throw AuthError.verificationFailed("Sign-up not complete after verification. Please try again.")
                    }
                }
            } else {
                // Complete sign-in verification
                guard let signIn = clerk.client?.signIn else {
                    throw AuthError.noActiveFlow("No active sign-in found")
                }

                if signIn.status != .complete {
                    let updatedSignIn = try await signIn.attemptFirstFactor(strategy: .emailCode(code: code))
                    print("[AuthService] Sign-in verification successful, status: \(updatedSignIn.status)")

                    if updatedSignIn.status != .complete {
                        throw AuthError.verificationFailed("Sign-in not complete after verification. Please try again.")
                    }
                }
            }

            try await completeEmailVerification()

            print("[AuthService] Email verification complete, isAuthenticated: \(isAuthenticated)")
        } catch {
            print("[AuthService] Code verification failed: \(error)")
            let errorString = String(describing: error)
            if errorString.contains("already_verified") || errorString.contains("already verified") {
                do {
                    try await completeEmailVerification()
                    print("[AuthService] Already verified; completed auth")
                    return
                } catch {
                    self.error = "Verification completed but no user was found. Please try again."
                    throw error
                }
            } else if let authError = error as? AuthError {
                self.error = authError.errorDescription
            } else {
                self.error = "Invalid code. Please try again."
            }
            throw error
        }
    }

    /// Cancel the email OTP flow
    func cancelEmailFlow() {
        isEmailFlowInProgress = false
        isSignUp = false
        error = nil
    }

    /// DEBUG: Clear any Clerk session and local auth state
    func clearSessionForDebug() async {
        error = nil
        isEmailFlowInProgress = false
        isSignUp = false

        guard configuration.isClerkConfigured else {
            isAuthenticated = false
            currentUser = nil
            return
        }

        do {
            try await ensureClerkLoadedIfNeeded()
            try await clerk.signOut()
            print("[AuthService] Debug session clear succeeded")
        } catch {
            print("[AuthService] Debug session clear failed: \(error)")
        }

        updateAuthState()
        if isAuthenticated {
            isAuthenticated = false
            currentUser = nil
        }
    }

    /// Sign out the current user
    func signOut() async {
        print("[AuthService] signOut() called, isClerkConfigured: \(configuration.isClerkConfigured)")
        guard configuration.isClerkConfigured else {
            print("[AuthService] Demo mode - setting isAuthenticated to false")
            isAuthenticated = false
            currentUser = nil
            return
        }

        do {
            try await clerk.signOut()
            print("[AuthService] Clerk signOut succeeded")
            updateAuthState()
            print("[AuthService] After updateAuthState, isAuthenticated: \(isAuthenticated)")
        } catch {
            print("[AuthService] Sign out failed: \(error)")
            self.error = error.localizedDescription
        }
    }

    /// Get the current session token for API calls
    func getSessionToken() async -> String? {
        guard configuration.isClerkConfigured else {
            return "demo_token"
        }

        return try? await clerk.session?.getToken()?.jwt
    }
    
    /// Get a session token for Convex API calls (requires "convex" JWT template in Clerk Dashboard)
    func getConvexToken() async -> String? {
        guard configuration.isClerkConfigured else {
            return "demo_token"
        }

        do {
            let token = try await clerk.session?.getToken(.init(template: "convex"))
            print("[AuthService] getConvexToken success, jwt length: \(token?.jwt.count ?? 0)")
            return token?.jwt
        } catch {
            print("[AuthService] getConvexToken error: \(error)")
            // Fallback to regular token if template fails
            return try? await clerk.session?.getToken()?.jwt
        }
    }

    // MARK: - Private

    private func updateAuthState() {
        if let user = clerk.user {
            isAuthenticated = true
            currentUser = ClerkUser(
                id: user.id,
                email: user.primaryEmailAddress?.emailAddress ?? "",
                firstName: user.firstName,
                lastName: user.lastName
            )
        } else {
            isAuthenticated = false
            currentUser = nil
        }
    }

    private func ensureClerkLoadedIfNeeded() async throws {
        if clerk.client == nil {
            try await clerk.load()
        }
    }

    private func completeEmailVerification() async throws {
        // Reload Clerk to get the updated session/user
        try await clerk.load()

        if clerk.user == nil {
            // Give Clerk a moment to finalize session creation
            try await Task.sleep(nanoseconds: 300_000_000)
            try await clerk.load()
        }

        guard clerk.user != nil else {
            isEmailFlowInProgress = false
            throw AuthError.verificationFailed("No user after verification. Please try again.")
        }

        // Update auth state
        updateAuthState()
        isEmailFlowInProgress = false
    }

    private func isEmailAlreadyRegistered(_ error: Error) -> Bool {
        let text = errorText(error)
        return text.contains("email_address_taken")
            || text.contains("identifier_already_exists")
            || text.contains("email address already exists")
            || text.contains("email address already in use")
    }

    private func isIdentifierNotFound(_ error: Error) -> Bool {
        let text = errorText(error)
        return text.contains("identifier_not_found")
            || text.contains("not found")
            || text.contains("does not exist")
    }

    private func userFacingSendCodeError(for error: Error) -> String {
        let text = errorText(error)
        if text.contains("rate") || text.contains("too many") || text.contains("too_many") {
            return "Too many attempts. Please wait a minute and try again."
        }
        if text.contains("network") || text.contains("offline") || text.contains("timed out") {
            return "Network issue sending code. Please check your connection and try again."
        }
        return "Failed to send verification code. Please try again."
    }

    private func errorText(_ error: Error) -> String {
        let description = error.localizedDescription.lowercased()
        let debugDescription = String(describing: error).lowercased()
        if description == debugDescription {
            return description
        }
        return "\(description) \(debugDescription)"
    }
}

// MARK: - User Model

struct ClerkUser: Equatable, Sendable {
    let id: String
    let email: String
    let firstName: String?
    let lastName: String?

    var displayName: String {
        if let first = firstName, !first.isEmpty {
            return first
        }
        return email.components(separatedBy: "@").first ?? "User"
    }
}

// MARK: - Auth Errors

enum AuthError: LocalizedError {
    case noActiveFlow(String)
    case verificationFailed(String)

    var errorDescription: String? {
        switch self {
        case .noActiveFlow(let message):
            return message
        case .verificationFailed(let message):
            return message
        }
    }
}
