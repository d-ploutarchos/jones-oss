import SwiftUI

/// Email entry screen for OTP code auth
struct AUTH03EmailEntryView: View {
    @EnvironmentObject private var authService: AuthService
    @State private var email: String = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @FocusState private var isEmailFocused: Bool

    var onBack: () -> Void = {}
    var onCodeSent: (String) -> Void = { _ in }

    private var isValidEmail: Bool {
        let emailRegex = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
        let emailPredicate = NSPredicate(format: "SELF MATCHES %@", emailRegex)
        return emailPredicate.evaluate(with: email)
    }

    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color(hex: "#F8FAFC"), Color.white],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .onTapGesture {
                isEmailFocused = false
            }

            VStack(spacing: 0) {
                // Header with back button
                headerSection

                Spacer()

                // Email input
                emailSection

                // Error message
                if let error = errorMessage {
                    Text(error)
                        .font(JTypography.bodySmall)
                        .foregroundColor(.red)
                        .padding(.top, JSpacing.sm)
                }

                Spacer()

                // Continue button
                JButton(
                    title: isLoading ? "Sending..." : "Continue",
                    isEnabled: isValidEmail && !isLoading,
                    action: sendCode
                )
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                isEmailFocused = true
            }
        }
    }

    private func sendCode() {
        isLoading = true
        errorMessage = nil

        Task {
            do {
                try await authService.sendEmailCode(email: email)
                await MainActor.run {
                    isLoading = false
                    onCodeSent(email)
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    errorMessage = authService.error ?? "Failed to send code. Please try again."
                }
            }
        }
    }

    private var headerSection: some View {
        HStack {
            Button(action: { onBack() }) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(JColors.textPrimary)
                    .frame(width: 44, height: 44)
            }
            Spacer()
        }
        .padding(.horizontal, JSpacing.sm)
        .padding(.top, JSpacing.sm)
    }

    private var emailSection: some View {
        VStack(spacing: JSpacing.lg) {
            // Question
            Text("What's your email?")
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(JColors.textPrimary)
                .multilineTextAlignment(.center)

            // Email input
            VStack(spacing: 8) {
                TextField("Email address", text: $email)
                    .font(.system(size: 18))
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .autocapitalization(.none)
                    .autocorrectionDisabled()
                    .focused($isEmailFocused)

                // Underline
                Rectangle()
                    .fill(isEmailFocused ? JColors.accent : JColors.border)
                    .frame(height: isEmailFocused ? 2 : 1)
                    .animation(.easeInOut(duration: 0.2), value: isEmailFocused)
            }
            .padding(.horizontal, JSpacing.xl)
        }
    }
}

#Preview {
    AUTH03EmailEntryView()
        .environmentObject(AuthService())
}
