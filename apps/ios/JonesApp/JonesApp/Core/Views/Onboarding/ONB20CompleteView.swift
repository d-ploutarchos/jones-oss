import SwiftUI

/// Onboarding complete screen with time-based greeting
struct ONB20CompleteView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var showContent = false

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let name = viewModel.state.firstName.isEmpty ? "there" : viewModel.state.firstName

        switch hour {
        case 5..<12:
            return "Good morning, \(name)"
        case 12..<17:
            return "Good afternoon, \(name)"
        case 17..<21:
            return "Good evening, \(name)"
        default:
            return "Hey, \(name)"
        }
    }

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
                Spacer()

                // Success icon
                ZStack {
                    Circle()
                        .fill(JColors.recoveryBg)
                        .frame(width: 80, height: 80)

                    Image(systemName: "checkmark")
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(JColors.recovery)
                }
                .scaleEffect(showContent ? 1 : 0.5)
                .opacity(showContent ? 1 : 0)
                .padding(.bottom, 32)

                // Greeting
                Text(greeting)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .opacity(showContent ? 1 : 0)
                    .offset(y: showContent ? 0 : 10)
                    .padding(.bottom, 12)

                // Subtext
                Text("You're all set up.\nLet's start your journey.")
                    .font(JTypography.bodyLarge)
                    .foregroundColor(JColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .opacity(showContent ? 1 : 0)
                    .offset(y: showContent ? 0 : 10)

                Spacer()

                // CTA
                JButton(
                    title: "Let's go",
                    action: { viewModel.navigateNext() }
                )
                .opacity(showContent ? 1 : 0)
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.2)) {
                showContent = true
            }
        }
    }
}

#Preview {
    ONB20CompleteView()
        .environmentObject(OnboardingViewModel())
}
