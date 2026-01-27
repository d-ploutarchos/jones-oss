import SwiftUI

/// Magic Moment screen - CRITICAL emotional beat
/// Shows personalized insights discovered from user's data
/// Now fetches real data from backend with polling
struct ONB17MagicMomentView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @EnvironmentObject var profileService: ProfileService

    // Polling state
    @State private var analysis: ProfileService.MagicMomentAnalysis?
    @State private var pollCount = 0
    @State private var isLoading = true

    // Polling configuration
    private let maxPollCount = 20     // 30s total (1.5s × 20)
    private let pollIntervalNs: UInt64 = 1_500_000_000  // 1.5 seconds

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
                // Header
                headerSection

                // Content based on status
                contentView

                // CTA
                JButton(
                    title: "Continue",
                    action: { viewModel.navigateNext() }
                )
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.top, JSpacing.sm)
                .padding(.bottom, JSpacing.screenBottom)
            }
        }
        .task {
            await loadAnalysis()
        }
    }

    // MARK: - Content Based on Status

    @ViewBuilder
    private var contentView: some View {
        switch analysis?.status {
        case "ready", "failed":
            // Show insights (from Claude or fallback)
            if let insights = analysis?.insights {
                insightsScrollView(insights: insights)
            } else {
                // Fallback: shouldn't happen, but handle gracefully
                loadingView
            }

        case "insufficient":
            // Less than 7 days of data
            insufficientDataView

        case "pending", nil:
            // Still loading or not triggered yet
            if isLoading {
                loadingView
            } else {
                // Timeout - show timeout message
                timeoutView
            }

        default:
            loadingView
        }
    }

    // MARK: - Polling Logic

    private func loadAnalysis() async {
        while pollCount < maxPollCount {
            pollCount += 1

            if let result = await profileService.getMagicMomentAnalysis() {
                analysis = result

                // Check if we have a final status
                switch result.status {
                case "ready", "failed", "insufficient":
                    isLoading = false
                    return  // Done - server has final answer

                case "pending":
                    // Still processing, continue polling
                    break

                default:
                    isLoading = false
                    return
                }
            }

            // Re-trigger logic:
            // - Poll 5 (7.5s): analysis is nil (trigger may have failed)
            // - Poll 10 (15s): analysis is pending for too long
            let shouldRetrigger = (pollCount == 5 && analysis == nil) ||
                                  (pollCount == 10 && analysis?.status == "pending")
            if shouldRetrigger {
                print("[MagicMoment] Retriggering at poll \(pollCount)")
                await profileService.retriggerMagicMomentAnalysis()
            }

            try? await Task.sleep(nanoseconds: pollIntervalNs)
        }

        // Timeout reached
        isLoading = false
    }

    // MARK: - UI Components

    private var headerSection: some View {
        VStack(spacing: 0) {
            // Sparkle icon
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#E0E7FF"), Color(hex: "#C7D2FE")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 56, height: 56)

                Image(systemName: "sparkles")
                    .font(.system(size: 28))
                    .foregroundColor(Color(hex: "#6366F1"))
            }
            .padding(.bottom, 16)

            Text("Here's what I learned")
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(JColors.textPrimary)
                .padding(.bottom, 6)

            Text(viewModel.state.firstName.isEmpty ? "there" : viewModel.state.firstName)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(Color(hex: "#6366F1"))
        }
        .padding(.top, 40)
        .padding(.bottom, 24)
    }

    private func insightsScrollView(insights: ProfileService.MagicMomentInsights) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                // Training insight
                InsightCardView(
                    icon: "figure.run",
                    iconColor: Color(hex: "#10B981"),
                    iconBackground: Color(hex: "#ECFDF5"),
                    label: "Your Training",
                    headline: insights.training.headline,
                    subtext: insights.training.subtext
                )

                // Recovery insight
                InsightCardView(
                    icon: "heart.fill",
                    iconColor: Color(hex: "#F43F5E"),
                    iconBackground: Color(hex: "#FFF1F2"),
                    label: "Your Recovery",
                    headline: insights.recovery.headline,
                    subtext: insights.recovery.subtext
                )

                // Sleep insight
                InsightCardView(
                    icon: "moon.fill",
                    iconColor: Color(hex: "#8B5CF6"),
                    iconBackground: Color(hex: "#F5F3FF"),
                    label: "Your Sleep",
                    headline: insights.sleep.headline,
                    subtext: insights.sleep.subtext
                )

                // WOW insight (only if 14+ days of data and insight exists)
                if let wow = insights.wow,
                   let metrics = analysis?.metrics,
                   metrics.dataWindowDays >= 14 {
                    wowInsightCard(wow: wow)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
    }

    private func wowInsightCard(wow: ProfileService.WowInsight) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Label row
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white)
                        .frame(width: 28, height: 28)

                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: "#D97706"))
                }

                Text("SOMETHING I NOTICED")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(hex: "#92400E"))
                    .tracking(0.5)
            }
            .padding(.bottom, 10)

            // Insight text
            Text(wow.headline)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color(hex: "#78350F"))
                .lineSpacing(4)
                .padding(.bottom, 8)

            // Followup
            Text(wow.followup)
                .font(JTypography.bodyMedium)
                .foregroundColor(Color(hex: "#92400E"))
                .lineSpacing(4)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [Color(hex: "#FEF3C7"), Color(hex: "#FDE68A")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color(hex: "#FCD34D"), lineWidth: 1)
        )
    }

    private var loadingView: some View {
        VStack(spacing: 20) {
            Spacer()

            ProgressView()
                .scaleEffect(1.2)
                .tint(Color(hex: "#6366F1"))

            Text("Analyzing your data...")
                .font(.system(size: 15))
                .foregroundColor(JColors.textSecondary)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var insufficientDataView: some View {
        VStack(spacing: 16) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Color(hex: "#F3F4F6"))
                    .frame(width: 72, height: 72)

                Image(systemName: "clock")
                    .font(.system(size: 32))
                    .foregroundColor(Color(hex: "#9CA3AF"))
            }

            Text("Need more data")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(JColors.textPrimary)

            Text("I need at least a week of health data to discover patterns. Keep wearing your device and I'll have insights for you soon!")
                .font(.system(size: 15))
                .foregroundColor(JColors.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()
        }
    }

    private var timeoutView: some View {
        VStack(spacing: 16) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Color(hex: "#FEF3C7"))
                    .frame(width: 72, height: 72)

                Image(systemName: "sparkles")
                    .font(.system(size: 32))
                    .foregroundColor(Color(hex: "#D97706"))
            }

            Text("Still analyzing...")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(JColors.textPrimary)

            Text("Your personalized insights are taking a bit longer. You can continue and check back later!")
                .font(.system(size: 15))
                .foregroundColor(JColors.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()
        }
    }
}

// MARK: - Insight Card Component

private struct InsightCardView: View {
    let icon: String
    let iconColor: Color
    let iconBackground: Color
    let label: String
    let headline: String
    let subtext: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Label row
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(iconBackground)
                        .frame(width: 28, height: 28)

                    Image(systemName: icon)
                        .font(.system(size: 14))
                        .foregroundColor(iconColor)
                }

                Text(label.uppercased())
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(hex: "#9CA3AF"))
                    .tracking(0.5)
            }
            .padding(.bottom, 10)

            // Headline
            Text(headline)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(Color(hex: "#1F2937"))
                .padding(.bottom, 4)

            // Subtext
            Text(subtext)
                .font(JTypography.bodyMedium)
                .foregroundColor(Color(hex: "#6B7280"))
                .lineSpacing(4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color(hex: "#E5E7EB"), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.04), radius: 3, x: 0, y: 1)
    }
}

#Preview {
    ONB17MagicMomentView()
        .environmentObject(OnboardingViewModel())
        .environmentObject(ProfileService())
}
