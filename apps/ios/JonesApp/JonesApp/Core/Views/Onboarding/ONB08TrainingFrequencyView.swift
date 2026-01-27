import SwiftUI

/// Training frequency selection screen
struct ONB08TrainingFrequencyView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var selected: TrainingFrequency?

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            Spacer(minLength: 24)

            // Question + options
            VStack(spacing: JSpacing.lg) {
                Text("How often do you train?")
                    .font(JTypography.titleLarge)
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)

                VStack(spacing: 10) {
                    ForEach(TrainingFrequency.allCases, id: \.self) { frequency in
                        JSelectionButton(
                            title: frequency.displayName,
                            type: .radio,
                            isSelected: selected == frequency,
                            action: { selected = frequency }
                        )
                    }
                }
            }
            .padding(.horizontal, JSpacing.screenHorizontal)

            Spacer(minLength: 24)

            // CTA
            JButton(
                title: "Continue",
                isEnabled: selected != nil,
                action: {
                    if let frequency = selected {
                        viewModel.setTrainingFrequency(frequency)
                        viewModel.navigateNext()
                    }
                }
            )
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.bottom, JSpacing.screenBottom)
        }
        .background(Color.white)
        .onAppear {
            selected = viewModel.state.trainingFrequency
        }
    }
}

#Preview {
    ONB08TrainingFrequencyView()
        .environmentObject(OnboardingViewModel())
}
