import SwiftUI

/// Goals stack-rank screen (ONB-07)
/// Users drag to rank their top 3 priorities
struct ONB07GoalsView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var rankedGoals: [FitnessGoal] = []

    private var unrankedGoals: [FitnessGoal] {
        FitnessGoal.allCases.filter { !rankedGoals.contains($0) }
    }

    private var canAddMoreRanked: Bool {
        rankedGoals.count < 3
    }

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            ScrollView {
                VStack(spacing: 0) {
                    // Header
                    VStack(spacing: 8) {
                        Text("What matters most?")
                            .font(JTypography.titleLarge)
                            .foregroundColor(JColors.textPrimary)

                        Text("Most people want all of these. Ranking helps me make the right call when they conflict.")
                            .font(JTypography.bodyMedium)
                            .foregroundColor(JColors.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 24)
                    .padding(.horizontal, JSpacing.screenHorizontal)

                    // Instruction
                    Text("Tap to rank your top 3:")
                        .font(JTypography.labelMedium)
                        .foregroundColor(JColors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 24)
                        .padding(.bottom, 12)
                        .padding(.horizontal, JSpacing.screenHorizontal)

                    // Ranked goals section (tap to remove)
                    VStack(spacing: 10) {
                        ForEach(Array(rankedGoals.enumerated()), id: \.element) { index, goal in
                            JRankableGoalRow(
                                goal: goal,
                                rank: index + 1,
                                onTap: { removeFromRanked(goal) }
                            )
                        }
                    }
                    .padding(.horizontal, JSpacing.screenHorizontal)

                    // Divider line (only if there are unranked goals)
                    if !unrankedGoals.isEmpty && !rankedGoals.isEmpty {
                        HStack {
                            Rectangle()
                                .fill(JColors.border)
                                .frame(height: 1)
                        }
                        .padding(.horizontal, JSpacing.screenHorizontal)
                        .padding(.vertical, 16)
                    }

                    // Unranked goals section
                    VStack(spacing: 10) {
                        ForEach(unrankedGoals, id: \.self) { goal in
                            JRankableGoalRow(
                                goal: goal,
                                rank: nil,
                                onTap: { addToRanked(goal) }
                            )
                            .opacity(canAddMoreRanked ? 1.0 : 0.5)
                        }
                    }
                    .padding(.horizontal, JSpacing.screenHorizontal)
                    .padding(.bottom, 24)
                }
            }

            // CTA
            JButton(
                title: "Continue",
                isEnabled: !rankedGoals.isEmpty,
                action: {
                    viewModel.setGoals(rankedGoals)
                    viewModel.navigateNext()
                }
            )
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.bottom, JSpacing.screenBottom)
        }
        .background(Color.white)
        .onAppear {
            // Restore any previously selected goals
            if !viewModel.state.rankedGoals.isEmpty {
                rankedGoals = viewModel.state.rankedGoals
            }
        }
    }

    // MARK: - Actions

    private func addToRanked(_ goal: FitnessGoal) {
        guard canAddMoreRanked else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            rankedGoals.append(goal)
        }
    }

    private func removeFromRanked(_ goal: FitnessGoal) {
        withAnimation(.easeInOut(duration: 0.2)) {
            rankedGoals.removeAll { $0 == goal }
        }
    }
}

#Preview {
    ONB07GoalsView()
        .environmentObject(OnboardingViewModel())
}
