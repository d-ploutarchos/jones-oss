import SwiftUI

/// Body metrics input screen (age, height, weight)
struct ONB06BodyMetricsView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel

    @State private var age: String = ""
    @State private var height: String = ""
    @State private var weight: String = ""

    private var isValid: Bool {
        !age.isEmpty && !height.isEmpty && !weight.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            Spacer(minLength: 24)

            // Question + inputs
            VStack(spacing: JSpacing.lg) {
                Text("Tell me about yourself")
                    .font(JTypography.titleLarge)
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)

                VStack(spacing: JSpacing.sm) {
                    JNumberField(
                        value: $age,
                        label: "Age",
                        suffix: "years",
                        autoFocus: true
                    )

                    JNumberField(
                        value: $height,
                        label: "Height",
                        suffix: viewModel.state.unitSystem.heightUnit
                    )

                    JNumberField(
                        value: $weight,
                        label: "Weight",
                        suffix: viewModel.state.unitSystem.weightUnit
                    )
                }
            }
            .padding(.horizontal, JSpacing.screenHorizontal)

            Spacer(minLength: 24)

            // CTA
            JButton(
                title: "Continue",
                isEnabled: isValid,
                action: {
                    viewModel.setBodyMetrics(
                        age: Int(age),
                        height: Double(height),
                        weight: Double(weight)
                    )
                    viewModel.navigateNext()
                }
            )
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.bottom, JSpacing.screenBottom)
        }
        .background(Color.white)
        .onAppear {
            if let existingAge = viewModel.state.age {
                age = String(existingAge)
            }
            if let existingHeight = viewModel.state.heightCm {
                height = String(Int(existingHeight))
            }
            if let existingWeight = viewModel.state.weightKg {
                weight = String(Int(existingWeight))
            }
        }
    }
}

#Preview {
    ONB06BodyMetricsView()
        .environmentObject(OnboardingViewModel())
}
