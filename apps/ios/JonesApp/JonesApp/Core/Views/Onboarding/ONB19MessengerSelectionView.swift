import SwiftUI

/// Connect Coach screen - Clawdbot-agnostic channel setup
/// Replaces messenger selection with generic "Connect your coach" flow
struct ONB19MessengerSelectionView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var isConnecting = false

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            Spacer(minLength: 24)

            VStack(spacing: JSpacing.lg) {
                // Title
                Text("Connect your coach")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(Color(hex: "#1A1A1A"))
                    .lineSpacing(22 * 0.3)
                    .multilineTextAlignment(.center)

                // Subtitle
                Text("I'll send you morning briefings, post-workout feedback, and personalized coaching through your preferred messaging app.")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(Color(hex: "#888888"))
                    .lineSpacing(15 * 0.5)
                    .multilineTextAlignment(.center)

                // Channel options info
                VStack(spacing: 16) {
                    ChannelFeature(
                        emoji: "💬",
                        title: "Message Anywhere",
                        description: "Telegram, WhatsApp, Discord, SMS — you choose"
                    )
                    
                    ChannelFeature(
                        emoji: "🔔",
                        title: "Smart Notifications",
                        description: "Timely insights when you need them"
                    )
                    
                    ChannelFeature(
                        emoji: "🔐",
                        title: "Your Data, Your Control",
                        description: "Full privacy with encrypted messaging"
                    )
                }
                .padding(.vertical, JSpacing.md)
            }
            .padding(.horizontal, JSpacing.screenHorizontal)

            Spacer(minLength: 24)

            // CTA
            JButton(
                title: isConnecting ? "Connecting..." : "Connect Coach",
                isEnabled: !isConnecting,
                action: {
                    isConnecting = true
                    // In production, this would open Clawdbot channel linking
                    // For now, we'll just mark as connected and continue
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        viewModel.markCoachConnected()
                        viewModel.navigateNext()
                    }
                }
            )
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.bottom, 40)
        }
        .background(Color.white)
    }
}

/// Channel feature row
private struct ChannelFeature: View {
    let emoji: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(emoji)
                .font(.system(size: 32))
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Color(hex: "#1A1A1A"))
                
                Text(description)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(Color(hex: "#888888"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            Spacer()
        }
    }
}

#Preview {
    ONB19MessengerSelectionView()
        .environmentObject(OnboardingViewModel())
}
