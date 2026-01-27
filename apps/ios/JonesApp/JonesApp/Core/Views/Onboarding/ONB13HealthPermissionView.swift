import SwiftUI
import HealthKit

/// Health Permission screen - requests HealthKit authorization
/// Replaces the old wearable selection screen (ONB13WearableConnectionView)
struct ONB13HealthPermissionView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @EnvironmentObject var profileService: ProfileService
    @State private var isRequestingAuth = false
    @State private var showDeniedState = false
    @State private var didStartBackfill = false

    // Use singleton - do NOT create new instance
    private var healthKitManager: iOSHealthKitManager { iOSHealthKitManager.shared }

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            Spacer()

            // Heart icon in container
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(hex: showDeniedState ? "#F5F5F5" : "#FFF0F0"))
                    .frame(width: 80, height: 80)

                Image(systemName: showDeniedState ? "heart.slash.fill" : "heart.fill")
                    .font(.system(size: 36))
                    .foregroundColor(Color(hex: showDeniedState ? "#999999" : "#FF6B6B"))
            }
            .padding(.bottom, 32)

            // Headline
            Text(showDeniedState ? "Health Access Required" : "Allow access to Health")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(JColors.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.bottom, 16)

            // Subtext
            if showDeniedState {
                Text("Jones needs access to your Health data to work. Please enable it in Settings to continue.")
                    .font(JTypography.bodyMedium)
                    .foregroundColor(JColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            } else {
                Text("Jones needs your Health data to provide personalized coaching based on your sleep, workouts, and recovery.")
                    .font(JTypography.bodyMedium)
                    .foregroundColor(JColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            // CTA Buttons
            if showDeniedState {
                VStack(spacing: 12) {
                    // Primary: Open Settings
                    JButton(
                        title: "Open Settings",
                        variant: .primary,
                        action: openSettings
                    )

                    // Secondary: Try Again (in case user enabled in settings)
                    JButton(
                        title: "Try Again",
                        variant: .secondary,
                        action: requestHealthKitAccess
                    )
                }
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            } else {
                JButton(
                    title: isRequestingAuth ? "Connecting..." : "Connect to Health",
                    isEnabled: !isRequestingAuth,
                    action: requestHealthKitAccess
                )
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            }
        }
        .background(Color.white)
        .onAppear {
            // Check if already authorized (user might have enabled in Settings)
            Task {
                await healthKitManager.refreshAuthorizationStatus()
                if healthKitManager.authorizationStatus == .authorized {
                    proceedAfterAuth()
                }
            }
        }
    }

    private func requestHealthKitAccess() {
        isRequestingAuth = true
        showDeniedState = false

        Task {
            let authorized = await healthKitManager.requestAuthorization()

            isRequestingAuth = false

            if authorized {
                proceedAfterAuth()
            } else {
                // Check if denied vs just dismissed
                await healthKitManager.refreshAuthorizationStatus()
                if healthKitManager.authorizationStatus == .denied {
                    showDeniedState = true
                } else {
                    // User dismissed - show denied state anyway since we need the permission
                    showDeniedState = true
                }
            }
        }
    }

    private func proceedAfterAuth() {
        // Set wearable type to apple_health for consistency
        viewModel.setWearableType(.appleWatch)

        // Start historic backfill in background (wait for profile if needed)
        if !didStartBackfill {
            didStartBackfill = true
            startBackfillWhenProfileReady()
        }

        viewModel.navigateNext()
    }

    private func startBackfillWhenProfileReady() {
        Task.detached { [profileService] in
            let maxAttempts = 20
            for _ in 0..<maxAttempts {
                let userId = await MainActor.run { profileService.profile?.id }
                if let userId {
                    print("[ONB13] Starting HealthKit backfill for user: \(userId)")
                    do {
                        try await iOSSyncService.shared.performInitialBackfill(userId: userId)
                        print("[ONB13] HealthKit backfill complete")
                    } catch {
                        print("[ONB13] HealthKit backfill failed: \(error)")
                        // Non-fatal - sync can happen later
                    }
                    return
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }

            print("[ONB13] Backfill skipped - profile not ready")
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

#Preview {
    ONB13HealthPermissionView()
        .environmentObject(OnboardingViewModel())
}
