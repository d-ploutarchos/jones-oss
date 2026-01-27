import SwiftUI

/// Score education screen - explains the three rings
struct ONB18ScoreEducationView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel

    // These would come from the sync in production
    @State private var recoveryScore: Int = 64
    @State private var sleepScore: Int = 71
    @State private var strainScore: Int = 38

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

                // Score rows + takeaway copy
                VStack(spacing: 20) {
                    scoreRowsSection
                    takeawaySection
                }
                .padding(.top, 4)

                Spacer()

                // CTA
                JButton(
                    title: "Continue",
                    action: { viewModel.navigateNext() }
                )
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            }
        }
    }

    private var headerSection: some View {
        VStack(spacing: 8) {
            Text("The three rings")
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(JColors.textPrimary)

            Text("The scores I track for you daily")
                .font(JTypography.bodyLarge)
                .foregroundColor(JColors.textSecondary)
        }
        .padding(.top, 32)
        .padding(.bottom, 24)
    }

    private var scoreRowsSection: some View {
        VStack(spacing: 12) {
            ScoreEducationRow(
                score: recoveryScore,
                label: "Recovery",
                description: "How ready you are today. Calculated each morning from HRV, resting HR, and sleep.",
                color: JColors.recovery,
                gradientId: "education-recovery"
            )

            ScoreEducationRow(
                score: sleepScore,
                label: "Sleep",
                description: "How well you slept last night. Based on duration, stages, and consistency.",
                color: JColors.sleep,
                gradientId: "education-sleep"
            )

            ScoreEducationRow(
                score: strainScore,
                label: "Strain",
                description: "How hard you pushed today. Tracks cardio + muscular exertion and resets nightly.",
                color: JColors.strain,
                gradientId: "education-strain"
            )
        }
        .padding(.horizontal, 20)
    }

    private var takeawaySection: some View {
        (
            Text("I use these to know when to ")
                .foregroundColor(JColors.textSecondary)
            + Text("push you")
                .fontWeight(.semibold)
                .foregroundColor(JColors.recovery)
            + Text(" and when to ")
                .foregroundColor(JColors.textSecondary)
            + Text("protect you")
                .fontWeight(.semibold)
                .foregroundColor(JColors.strain)
            + Text(".")
                .foregroundColor(JColors.textSecondary)
        )
        .font(.system(size: 15))
        .multilineTextAlignment(.center)
        .lineSpacing(3)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, JSpacing.screenHorizontal)
    }
}

/// Score education row with bevel ring
private struct ScoreEducationRow: View {
    let score: Int
    let label: String
    let description: String
    let color: Color
    let gradientId: String

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            // Bevel ring
            JBevelScoreRing(
                score: score,
                color: color,
                label: "",
                outerSize: 70,
                ringSize: 58,
                strokeWidth: 4.5
            )

            // Label and description
            VStack(alignment: .leading, spacing: 6) {
                Text(label)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(JColors.textPrimary)

                Text(description)
                    .font(.system(size: 14))
                    .foregroundColor(JColors.textSecondary)
                    .lineSpacing(3)
            }

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .background(Color.white)
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color(hex: "#F3F4F6"), lineWidth: 1)
        )
    }
}

#Preview {
    ONB18ScoreEducationView()
        .environmentObject(OnboardingViewModel())
}
