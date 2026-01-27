import SwiftUI

/// Value proposition screen - minutes saved
struct ONB14ValueMinutesView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel

    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color(hex: "#F8F9FA"), Color(hex: "#ECEEF0")],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // Icon
                ZStack {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color.white)
                        .frame(width: 72, height: 72)
                        .shadow(color: .black.opacity(0.08), radius: 16, x: 0, y: 4)

                    Image(systemName: "clock.fill")
                        .font(.system(size: 32))
                        .foregroundColor(JColors.textPrimary)
                }
                .padding(.bottom, 28)

                // Headline
                Text("5 minutes, not 50")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 12)

                // Subtext
                Text("No more scrolling forums or watching videos. Just ask me. I'll give you what you need to know, right now.")
                    .font(JTypography.bodyLarge)
                    .foregroundColor(JColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .frame(maxWidth: 300)

                Spacer()

                // CTA
                JButton(
                    title: "Continue",
                    action: { viewModel.navigateNext() }
                )
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            }
        }
    }
}

#Preview {
    ONB14ValueMinutesView()
        .environmentObject(OnboardingViewModel())
}
