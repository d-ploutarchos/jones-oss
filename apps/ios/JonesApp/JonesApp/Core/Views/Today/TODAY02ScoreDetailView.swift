import SwiftUI

/// Score detail screen with breakdown cards
struct TODAY02ScoreDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var viewModel: DashboardViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: JSpacing.md) {
                // Three rings in a card
                ringsSection

                // Score breakdown cards
                scoreCards
            }
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.top, JSpacing.sm)
            .padding(.bottom, JSpacing.screenBottom)
        }
        .background(Color.white)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: { dismiss() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(JColors.textPrimary)
                }
            }
            ToolbarItem(placement: .principal) {
                Text("Score Details")
                    .font(JTypography.titleMedium)
                    .foregroundColor(JColors.textPrimary)
            }
        }
        .navigationBarBackButtonHidden(true)
    }

    private var ringsSection: some View {
        HStack(spacing: 0) {
            // Strain
            ScoreRingDetail(
                value: viewModel.strainScore,
                label: "Strain",
                color: JColors.strain
            )

            Spacer()

            Rectangle()
                .fill(Color(hex: "#E5E7EB"))
                .frame(width: 1, height: 50)

            Spacer()

            // Recovery
            ScoreRingDetail(
                value: viewModel.recoveryScore,
                label: "Recovery",
                color: JColors.recovery
            )

            Spacer()

            Rectangle()
                .fill(Color(hex: "#E5E7EB"))
                .frame(width: 1, height: 50)

            Spacer()

            // Sleep
            ScoreRingDetail(
                value: viewModel.sleepScore,
                label: "Sleep",
                color: JColors.sleep
            )
        }
        .padding(JSpacing.md)
        .background(JColors.surfaceSecondary)
        .cornerRadius(JRadius.card)
    }

    private var scoreCards: some View {
        VStack(spacing: JSpacing.xs) {
            // Strain card
            ScoreBreakdownCard(
                name: "Strain",
                value: viewModel.strainScore,
                trend: viewModel.strainTrend,
                color: JColors.strain,
                factors: [
                    ScoreFactor(name: "Activity", value: "\(viewModel.activityMinutes) min"),
                    ScoreFactor(name: "Peak HR", value: "\(viewModel.peakHeartRate) bpm"),
                    ScoreFactor(name: "Calories", value: "\(viewModel.caloriesBurned)")
                ]
            )

            // Recovery card
            ScoreBreakdownCard(
                name: "Recovery",
                value: viewModel.recoveryScore,
                trend: viewModel.recoveryTrend,
                color: JColors.recovery,
                factors: [
                    ScoreFactor(name: "HRV", value: "\(viewModel.hrv)ms"),
                    ScoreFactor(name: "Resting HR", value: "\(viewModel.restingHeartRate) bpm"),
                    ScoreFactor(name: "Sleep", value: String(format: "%.1fh", viewModel.sleepHours))
                ]
            )

            // Sleep card
            ScoreBreakdownCard(
                name: "Sleep",
                value: viewModel.sleepScore,
                trend: viewModel.sleepTrend,
                color: JColors.sleep,
                factors: [
                    ScoreFactor(name: "Duration", value: viewModel.sleepDuration),
                    ScoreFactor(name: "REM", value: viewModel.remSleep),
                    ScoreFactor(name: "Deep", value: viewModel.deepSleep)
                ]
            )
        }
    }
}

/// Small score ring for detail view
private struct ScoreRingDetail: View {
    let value: Int
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 8) {
            JBevelScoreRing(
                score: value,
                color: color,
                label: "",
                outerSize: 70,
                ringSize: 58,
                strokeWidth: 4.5
            )

            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(JColors.textSecondary)
        }
    }
}

/// Score breakdown card with factors
private struct ScoreBreakdownCard: View {
    let name: String
    let value: Int
    let trend: Int
    let color: Color
    let factors: [ScoreFactor]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 10) {
                    Circle()
                        .fill(color)
                        .frame(width: 10, height: 10)

                    Text(name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(JColors.textPrimary)
                }

                Spacer()

                HStack(spacing: 8) {
                    Text("\(value)")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(JColors.textPrimary)

                    TrendIndicator(trend: trend)
                }
            }
            .padding(14)
            .background(JColors.surfaceSecondary)

            Rectangle()
                .fill(Color(hex: "#E8E8E8"))
                .frame(height: 1)

            // Factors
            VStack(spacing: 0) {
                ForEach(factors) { factor in
                    HStack {
                        Text(factor.name)
                            .font(.system(size: 14))
                            .foregroundColor(JColors.textSecondary)

                        Spacer()

                        Text(factor.value)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(JColors.textPrimary)
                    }
                    .padding(.vertical, 6)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(JColors.surfaceSecondary)
        }
        .cornerRadius(JRadius.md)
    }
}

/// Trend indicator with icon
private struct TrendIndicator: View {
    let trend: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: trendIcon)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(trendColor)

            Text("\(abs(trend))%")
                .font(.system(size: 13))
                .foregroundColor(JColors.textSecondary)
        }
    }

    private var trendIcon: String {
        if trend > 0 { return "arrow.up.right" }
        if trend < 0 { return "arrow.down.right" }
        return "minus"
    }

    private var trendColor: Color {
        if trend > 0 { return JColors.statusGood }
        if trend < 0 { return JColors.strain }
        return JColors.textTertiary
    }
}

/// Score factor model
private struct ScoreFactor: Identifiable {
    let id = UUID()
    let name: String
    let value: String
}

#Preview {
    NavigationStack {
        TODAY02ScoreDetailView()
            .environmentObject(DashboardViewModel())
    }
}
