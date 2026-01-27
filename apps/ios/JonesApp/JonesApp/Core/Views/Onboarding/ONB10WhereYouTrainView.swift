import SwiftUI

/// Training location selection screen (multi-select)
struct ONB10WhereYouTrainView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var selected: Set<TrainingLocation> = []

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            Spacer(minLength: 24)

            // Question + options
            VStack(spacing: JSpacing.lg) {
                VStack(spacing: 8) {
                    Text("Where do you train?")
                        .font(JTypography.titleLarge)
                        .foregroundColor(JColors.textPrimary)
                        .multilineTextAlignment(.center)

                    Text("Select all that apply")
                        .font(JTypography.bodyMedium)
                        .foregroundColor(JColors.textSecondary)
                }

                VStack(spacing: 10) {
                    ForEach(TrainingLocation.allCases, id: \.self) { location in
                        JSelectionButton(
                            title: location.displayName,
                            type: .checkbox,
                            isSelected: selected.contains(location),
                            action: { toggleLocation(location) }
                        )
                    }
                }
            }
            .padding(.horizontal, JSpacing.screenHorizontal)

            Spacer(minLength: 24)

            // CTA
            JButton(
                title: "Continue",
                isEnabled: !selected.isEmpty,
                action: {
                    // Update all selections in viewModel
                    for location in TrainingLocation.allCases {
                        if selected.contains(location) && !viewModel.state.trainingLocations.contains(location) {
                            viewModel.toggleTrainingLocation(location)
                        } else if !selected.contains(location) && viewModel.state.trainingLocations.contains(location) {
                            viewModel.toggleTrainingLocation(location)
                        }
                    }
                    viewModel.navigateNext()
                }
            )
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.bottom, JSpacing.screenBottom)
        }
        .background(Color.white)
        .onAppear {
            selected = viewModel.state.trainingLocations
        }
    }

    private func toggleLocation(_ location: TrainingLocation) {
        if selected.contains(location) {
            selected.remove(location)
        } else {
            selected.insert(location)
        }
    }
}

#Preview {
    ONB10WhereYouTrainView()
        .environmentObject(OnboardingViewModel())
}
