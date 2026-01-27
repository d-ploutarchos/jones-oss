import SwiftUI

/// First name input screen
struct ONB03FirstNameView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var name: String = ""
    @FocusState private var isTextFieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            // Centered content
            VStack(spacing: 0) {
                Spacer()

                Text("What's your first name?")
                    .font(JTypography.headlineSmall)
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 32)

                // Simple inline TextField for better keyboard responsiveness
                VStack(spacing: 0) {
                    TextField("(e.g. John)", text: $name)
                        .font(JTypography.underlineInput)
                        .foregroundColor(JColors.textPrimary)
                        .multilineTextAlignment(.center)
                        .textContentType(.givenName)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .focused($isTextFieldFocused)
                        .submitLabel(.continue)
                        .onSubmit {
                            if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                viewModel.setFirstName(name)
                                viewModel.navigateNext()
                            }
                        }
                        .padding(.vertical, 12)
                        .frame(maxWidth: 280)

                    Rectangle()
                        .fill(isTextFieldFocused ? JColors.textPrimary : JColors.inputBorder)
                        .frame(height: 1)
                        .frame(maxWidth: 280)
                        .animation(.easeInOut(duration: 0.2), value: isTextFieldFocused)
                }

                Spacer()
            }
            .padding(.horizontal, JSpacing.screenHorizontal)

            // CTA
            VStack {
                JButton(
                    title: "Continue",
                    isEnabled: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    action: {
                        viewModel.setFirstName(name)
                        viewModel.navigateNext()
                    }
                )
            }
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.bottom, JSpacing.screenBottom)
    }
        .background(Color.white)
        .onAppear {
            name = viewModel.state.firstName
            // Delay to ensure focus sticks after transition
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                isTextFieldFocused = true
            }
        }
    }
}

#Preview {
    ONB03FirstNameView()
        .environmentObject(OnboardingViewModel())
}
