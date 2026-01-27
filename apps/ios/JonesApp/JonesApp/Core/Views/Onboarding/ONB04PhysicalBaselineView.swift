import SwiftUI

/// Biological sex selection screen
struct ONB04PhysicalBaselineView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var selected: BiologicalSex?

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            Spacer(minLength: 24)

            // Question + options
            VStack(spacing: JSpacing.lg) {
                Text("What's your biological sex?")
                    .font(JTypography.titleLarge)
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)

                VStack(spacing: 10) {
                    ForEach(BiologicalSex.allCases, id: \.self) { option in
                        JSelectionButton(
                            title: option.displayName,
                            type: .radio,
                            isSelected: selected == option,
                            action: { selected = option }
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
                    if let sex = selected {
                        viewModel.setBiologicalSex(sex)
                        viewModel.navigateNext()
                    }
                }
            )
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.bottom, JSpacing.screenBottom)
        }
        .background(Color.white)
        .onAppear {
            selected = viewModel.state.biologicalSex
        }
    }
}

#Preview {
    ONB04PhysicalBaselineView()
        .environmentObject(OnboardingViewModel())
}
