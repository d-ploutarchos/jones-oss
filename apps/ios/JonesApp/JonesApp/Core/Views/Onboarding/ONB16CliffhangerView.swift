import SwiftUI

/// Cliffhanger/suspense screen before magic moment
struct ONB16CliffhangerView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var showContent = false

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

                // Icon with subtle animation
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: "#E0E7FF"), Color(hex: "#C7D2FE")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 72, height: 72)

                    Image(systemName: "sparkles")
                        .font(.system(size: 32))
                        .foregroundColor(Color(hex: "#6366F1"))
                }
                .scaleEffect(showContent ? 1 : 0.8)
                .opacity(showContent ? 1 : 0)
                .padding(.bottom, 28)

                // Headline
                Text("I've been analyzing\nyour data...")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .opacity(showContent ? 1 : 0)
                    .offset(y: showContent ? 0 : 10)
                    .padding(.bottom, 12)

                // Subtext
                Text("Let me show you what I found.")
                    .font(JTypography.bodyLarge)
                    .foregroundColor(JColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .opacity(showContent ? 1 : 0)
                    .offset(y: showContent ? 0 : 10)

                Spacer()

                // CTA
                JButton(
                    title: "Show me",
                    action: { viewModel.navigateNext() }
                )
                .opacity(showContent ? 1 : 0)
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.6).delay(0.3)) {
                showContent = true
            }
        }
    }
}

#Preview {
    ONB16CliffhangerView()
        .environmentObject(OnboardingViewModel())
}
