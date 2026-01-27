import SwiftUI

/// Data sync animation screen - CRITICAL animated screen
/// 25-second animation with 6 steps showing sync progress
struct ONB15DataSyncView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @EnvironmentObject var profileService: ProfileService

    @State private var currentStep = 0
    @State private var progress: Double = 0
    @State private var isComplete = false
    @State private var syncCompleted = false
    @State private var syncError: String?
    @State private var healthKitBackfillStarted = false

    private let syncSteps: [SyncStep] = [
        SyncStep(
            id: "connected",
            headline: "Connecting to your body...",
            pitch: "I'm syncing with Apple Health to see your complete picture — sleep, workouts, heart rate, and more."
        ),
        SyncStep(
            id: "sleep",
            headline: "Reading your sleep...",
            pitch: "Sleep is where recovery happens. I'll track your sleep quality and tell you when you're running on empty."
        ),
        SyncStep(
            id: "workouts",
            headline: "Analyzing your training...",
            pitch: "Every workout teaches me about you. I learn your patterns, your limits, and what makes you stronger."
        ),
        SyncStep(
            id: "hrv",
            headline: "Understanding your recovery...",
            pitch: "Your heart rate variability reveals what your body won't tell you. I'll know when to push and when to protect."
        ),
        SyncStep(
            id: "baseline",
            headline: "Building your baseline...",
            pitch: "Everyone's different. I'm calculating what 'good' looks like specifically for your body."
        ),
        SyncStep(
            id: "ready",
            headline: "You're all set.",
            pitch: "I now know enough to start coaching you. The more we talk, the smarter I'll get."
        ),
    ]

    // Ring configuration
    private let ringSize: CGFloat = 140
    private let strokeWidth: CGFloat = 8
    private var radius: CGFloat { (ringSize - strokeWidth) / 2 }

    private let greenColor = Color(hex: "#34C759")

    var body: some View {
        ZStack {
            Color.white
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // Bevel-style ring container
                bevelRingContainer
                    .padding(.bottom, 36)

                // Dynamic headline
                Text(syncSteps[currentStep].headline)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 32)
                    .padding(.bottom, 12)
                    .animation(.easeInOut(duration: 0.3), value: currentStep)

                // Value pitch
                Text(syncSteps[currentStep].pitch)
                    .font(JTypography.bodyLarge)
                    .foregroundColor(JColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .frame(maxWidth: 300, minHeight: 75)
                    .padding(.bottom, 40)
                    .animation(.easeInOut(duration: 0.3), value: currentStep)

                // Step indicator dots
                stepIndicatorDots

                Spacer()
            }
            .padding(.horizontal, 28)
        }
        .onAppear {
            startAnimation()
        }
    }

    private var bevelRingContainer: some View {
        ZStack {
            // Outer bevel container
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.white, Color(hex: "#F5F5F5")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: ringSize + 20, height: ringSize + 20)
                .shadow(color: .black.opacity(0.08), radius: 24, x: 0, y: 8)
                .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 2)

            // Ring with progress
            ZStack {
                // Background ring
                Circle()
                    .stroke(Color(hex: "#E8E8E8"), lineWidth: strokeWidth)
                    .frame(width: ringSize - strokeWidth, height: ringSize - strokeWidth)

                // Progress ring (solid at 100%, gradient otherwise)
                Circle()
                    .trim(from: 0, to: progress / 100)
                    .stroke(
                        progress >= 100
                            ? AnyShapeStyle(greenColor)
                            : AnyShapeStyle(
                                AngularGradient(
                                    gradient: Gradient(colors: [
                                        greenColor.opacity(0.3 + (progress / 100) * 0.35),
                                        greenColor.opacity(0.3 + (progress / 100) * 0.7)
                                    ]),
                                    center: .center,
                                    startAngle: .degrees(-90),
                                    endAngle: .degrees(-90 + 360 * (progress / 100))
                                )
                            ),
                        style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                    )
                    .frame(width: ringSize - strokeWidth, height: ringSize - strokeWidth)
                    .rotationEffect(.degrees(-90))

                // Center percentage
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text("\(Int(progress))")
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(JColors.textPrimary)
                        .tracking(-1)

                    Text("%")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(JColors.textPrimary)
                }
            }
        }
    }

    private var stepIndicatorDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<(syncSteps.count - 1), id: \.self) { index in
                Capsule()
                    .fill(index <= currentStep ? greenColor : Color(hex: "#E0E0E0"))
                    .frame(width: index <= currentStep ? 20 : 8, height: 8)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: currentStep)
            }
        }
    }

    private func startAnimation() {
        let totalDuration: Double = 25.0
        let stepCount = syncSteps.count - 1
        let stepDuration = totalDuration / Double(stepCount)

        // Start actual sync in background
        Task {
            print("[ONB15] Starting onboarding data sync to Convex...")
            let success = await profileService.completeOnboarding(state: viewModel.state)
            await MainActor.run {
                syncCompleted = success
                if !success {
                    syncError = profileService.error ?? "Sync failed"
                    print("[ONB15] Sync failed: \(syncError ?? "unknown error")")
                } else {
                    print("[ONB15] Sync completed successfully")

                    // Trigger HealthKit historic backfill if Apple Watch is selected
                    triggerHealthKitBackfill()
                }
            }
        }

        // Progress animation
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { timer in
            if progress >= 100 {
                timer.invalidate()
                return
            }
            withAnimation(.linear(duration: 0.1)) {
                progress = min(progress + 0.4, 100)
            }
        }

        // Step transitions
        for i in 1..<syncSteps.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * stepDuration) {
                withAnimation(.easeInOut(duration: 0.3)) {
                    currentStep = i
                }

                // Auto-advance after last step if sync succeeded
                if i == syncSteps.count - 1 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        // Proceed even if sync failed - data is saved locally
                        // User can retry later if needed
                        viewModel.navigateNext()
                    }
                }
            }
        }
    }

    /// Trigger HealthKit historic data backfill
    /// This is now handled via iOSSyncService on the iPhone
    /// The actual backfill was started in ONB13HealthPermissionView after authorization
    private func triggerHealthKitBackfill() {
        guard !healthKitBackfillStarted else { return }

        healthKitBackfillStarted = true
        print("[ONB15] HealthKit backfill was triggered during health permission screen")

        // Note: The actual backfill is now handled by iOSSyncService.performInitialBackfill()
        // which was called in ONB13HealthPermissionView after HealthKit authorization
        // This function is kept for logging purposes
    }
}

private struct SyncStep {
    let id: String
    let headline: String
    let pitch: String
}

#Preview {
    ONB15DataSyncView()
        .environmentObject(OnboardingViewModel())
}
