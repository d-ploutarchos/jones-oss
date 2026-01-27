import SwiftUI

/// Value proposition screen - "Your Personal AI Coach"
struct ONB02ValuePropositionView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel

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

                // Header
                headerSection

                // Value points
                valuePointsSection

                // Supporting copy
                supportingCopy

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

    private var headerSection: some View {
        VStack(spacing: JSpacing.md) {
            // Chat bubble icon
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#E0E7FF"), Color(hex: "#C7D2FE")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 64, height: 64)

                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 28))
                    .foregroundColor(Color(hex: "#6366F1"))
            }

            Text("Your Personal AI Coach")
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(JColors.textPrimary)
                .multilineTextAlignment(.center)
        }
        .padding(.bottom, JSpacing.xl)
    }

    private var valuePointsSection: some View {
        VStack(spacing: JSpacing.sm) {
            ValuePointRow(
                icon: "message.fill",
                iconColor: Color(hex: "#10B981"),
                iconBackground: Color(hex: "#ECFDF5"),
                text: "Ask anything about training, nutrition, supplements, recovery — Jones has your data and gives personalized answers"
            )

            ValuePointRow(
                icon: "brain.head.profile",
                iconColor: Color(hex: "#8B5CF6"),
                iconBackground: Color(hex: "#F5F3FF"),
                text: "No more copying stats into ChatGPT — Jones already knows your sleep, HRV, workouts, and trends"
            )

            ValuePointRow(
                icon: "sparkles",
                iconColor: Color(hex: "#F59E0B"),
                iconBackground: Color(hex: "#FFFBEB"),
                text: "Jones learns from every conversation, building a relationship and getting smarter over time"
            )
        }
        .padding(.horizontal, JSpacing.screenHorizontal)
    }

    private var supportingCopy: some View {
        Text("Think of Jones as your health advisor, coach, and confidant — available 24/7, powered by frontier AI, and always up to date on your body.")
            .font(JTypography.bodyMedium)
            .foregroundColor(JColors.textSecondary)
            .multilineTextAlignment(.center)
            .lineSpacing(4)
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.top, JSpacing.lg)
    }
}

/// Value point row component
private struct ValuePointRow: View {
    let icon: String
    let iconColor: Color
    let iconBackground: Color
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            // Icon
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(iconBackground)
                    .frame(width: 40, height: 40)

                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(iconColor)
            }

            // Text
            Text(text)
                .font(JTypography.bodyMedium)
                .foregroundColor(JColors.textSecondary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .cornerRadius(JRadius.md)
        .overlay(
            RoundedRectangle(cornerRadius: JRadius.md)
                .stroke(Color(hex: "#F3F4F6"), lineWidth: 1)
        )
    }
}

#Preview {
    ONB02ValuePropositionView()
        .environmentObject(OnboardingViewModel())
}
