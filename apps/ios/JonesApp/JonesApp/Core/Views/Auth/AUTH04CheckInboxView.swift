import SwiftUI

/// Code entry screen for OTP verification
struct AUTH04CheckInboxView: View {
    @EnvironmentObject private var authService: AuthService
    let email: String
    var onBack: () -> Void = {}
    var onResend: () async throws -> Void = {}
    var onAuthenticated: () -> Void = {}

    @State private var code: String = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var countdown: Int = 30
    @State private var canResend: Bool = false
    @State private var timer: Timer?
    @FocusState private var isCodeFocused: Bool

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
                isCodeFocused = false
            }

            VStack(spacing: 0) {
                // Header with back button
                headerSection

                Spacer()

                // Content
                contentSection

                // Error message
                if let error = errorMessage {
                    Text(error)
                        .font(JTypography.bodySmall)
                        .foregroundColor(.red)
                        .padding(.top, JSpacing.sm)
                }

                Spacer()

                // Verify button & resend
                VStack(spacing: JSpacing.md) {
                    JButton(
                        title: isLoading ? "Verifying..." : "Verify Code",
                        isEnabled: code.count == 6 && !isLoading,
                        action: verifyCode
                    )

                    resendButton
                }
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            }
        }
        .onAppear {
            startCountdown()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                isCodeFocused = true
            }
        }
        .onDisappear {
            timer?.invalidate()
        }
    }

    private var contentSection: some View {
        VStack(spacing: JSpacing.lg) {
            // Envelope icon
            ZStack {
                Circle()
                    .fill(JColors.recoveryBg)
                    .frame(width: 80, height: 80)

                Image(systemName: "envelope.badge.fill")
                    .font(.system(size: 36))
                    .foregroundColor(JColors.recovery)
            }

            // Header
            Text("Enter your code")
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(JColors.textPrimary)
                .multilineTextAlignment(.center)

            // Instructions
            VStack(spacing: 8) {
                Text("We sent a 6-digit code to")
                    .font(JTypography.bodyMedium)
                    .foregroundColor(JColors.textSecondary)

                Text(email)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(JColors.textPrimary)
            }
            .multilineTextAlignment(.center)

            // Code input
            codeInputField
        }
        .padding(.horizontal, JSpacing.screenHorizontal)
    }

    private var codeInputField: some View {
        VStack(spacing: 8) {
            TextField("000000", text: $code)
                .font(.system(size: 32, weight: .semibold, design: .monospaced))
                .foregroundColor(JColors.textPrimary)
                .multilineTextAlignment(.center)
                .keyboardType(.numberPad)
                .focused($isCodeFocused)
                .onChange(of: code) { _, newValue in
                    // Limit to 6 digits
                    if newValue.count > 6 {
                        code = String(newValue.prefix(6))
                    }
                    // Filter non-digits
                    code = code.filter { $0.isNumber }
                }

            // Underline
            Rectangle()
                .fill(isCodeFocused ? JColors.accent : JColors.border)
                .frame(height: isCodeFocused ? 2 : 1)
                .frame(width: 180)
                .animation(.easeInOut(duration: 0.2), value: isCodeFocused)
        }
        .padding(.top, JSpacing.md)
    }

    private var resendButton: some View {
        Group {
            if canResend {
                Button(action: resendCode) {
                    Text("Resend Code")
                        .font(JTypography.labelMedium)
                        .foregroundColor(JColors.accent)
                }
            } else {
                Text("Resend code in \(countdown)s")
                    .font(JTypography.labelMedium)
                    .foregroundColor(JColors.textTertiary)
            }
        }
    }

    private var headerSection: some View {
        HStack {
            Button(action: {
                authService.cancelEmailFlow()
                onBack()
            }) {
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

    private func verifyCode() {
        isLoading = true
        errorMessage = nil

        Task {
            do {
                try await authService.verifyEmailCode(code: code)
                await MainActor.run {
                    isLoading = false
                    if authService.isAuthenticated {
                        onAuthenticated()
                    }
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    errorMessage = authService.error ?? "Invalid code. Please try again."
                }
            }
        }
    }

    private func resendCode() {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil

        Task {
            do {
                try await onResend()
                await MainActor.run {
                    isLoading = false
                    canResend = false
                    countdown = 30
                    startCountdown()
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    errorMessage = authService.error ?? "Failed to resend code. Please try again."
                    canResend = true
                }
            }
        }
    }

    private func startCountdown() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            if countdown > 0 {
                countdown -= 1
            } else {
                canResend = true
                timer?.invalidate()
            }
        }
    }
}

#Preview {
    AUTH04CheckInboxView(email: "alex@example.com")
        .environmentObject(AuthService())
}
