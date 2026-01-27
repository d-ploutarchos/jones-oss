import SwiftUI

/// Training modalities multi-select screen
struct ONB09TrainingModalitiesView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var selectedModalities: Set<TrainingModality> = []

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            Spacer(minLength: 24)

            // Question + options
            VStack(spacing: JSpacing.lg) {
                VStack(spacing: 8) {
                    Text("What type of training?")
                        .font(JTypography.titleLarge)
                        .foregroundColor(JColors.textPrimary)

                    Text("Select all that apply")
                        .font(JTypography.bodyMedium)
                        .foregroundColor(JColors.textSecondary)
                }
                .multilineTextAlignment(.center)

                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(TrainingModality.allCases, id: \.self) { modality in
                            JSelectionButton(
                                title: modality.displayName,
                                subtitle: modality.subtitle,
                                type: .checkbox,
                                isSelected: selectedModalities.contains(modality),
                                action: { toggleModality(modality) }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, JSpacing.screenHorizontal)

            Spacer(minLength: 24)

            // CTA
            JButton(
                title: "Continue",
                isEnabled: !selectedModalities.isEmpty,
                action: {
                    viewModel.state.trainingModalities = selectedModalities
                    viewModel.navigateNext()
                }
            )
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.bottom, JSpacing.screenBottom)
        }
        .background(Color.white)
        .onAppear {
            selectedModalities = viewModel.state.trainingModalities
        }
    }

    private func toggleModality(_ modality: TrainingModality) {
        if selectedModalities.contains(modality) {
            selectedModalities.remove(modality)
        } else {
            selectedModalities.insert(modality)
        }
    }
}

#Preview {
    ONB09TrainingModalitiesView()
        .environmentObject(OnboardingViewModel())
}
