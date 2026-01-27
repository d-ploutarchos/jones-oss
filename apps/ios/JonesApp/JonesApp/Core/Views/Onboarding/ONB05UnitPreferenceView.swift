import SwiftUI

/// Unit preference selection screen
struct ONB05UnitPreferenceView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var selected: UnitSystem = .metric

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            Spacer(minLength: 24)

            // Question + options
            VStack(spacing: JSpacing.lg) {
                Text("Which units do you prefer?")
                    .font(JTypography.titleLarge)
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)

                VStack(spacing: 10) {
                    JSelectionButton(
                        title: "Metric",
                        subtitle: "kg, cm",
                        type: .radio,
                        isSelected: selected == .metric,
                        action: { selected = .metric }
                    )

                    JSelectionButton(
                        title: "Imperial",
                        subtitle: "lb, ft/in",
                        type: .radio,
                        isSelected: selected == .imperial,
                        action: { selected = .imperial }
                    )
                }
            }
            .padding(.horizontal, JSpacing.screenHorizontal)

            Spacer(minLength: 24)

            // CTA
            JButton(
                title: "Continue",
                action: {
                    viewModel.setUnitSystem(selected)
                    viewModel.navigateNext()
                }
            )
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.bottom, JSpacing.screenBottom)
        }
        .background(Color.white)
        .onAppear {
            selected = viewModel.state.unitSystem
        }
    }
}

#Preview {
    ONB05UnitPreferenceView()
        .environmentObject(OnboardingViewModel())
}
