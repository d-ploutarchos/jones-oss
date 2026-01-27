import SwiftUI

/// Messenger selection screen - matches React design exactly
struct ONB19MessengerSelectionView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var selected: MessengerType?

    var body: some View {
        VStack(spacing: 0) {
            OnboardingHeader()

            Spacer(minLength: 24)

            VStack(spacing: JSpacing.lg) {
                // Title: 22/600, #1A1A1A, lineHeight 1.3
                Text("This is where we'll talk")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(Color(hex: "#1A1A1A"))
                    .lineSpacing(22 * 0.3)
                    .multilineTextAlignment(.center)

                // Subtitle: 15/400, #888888, marginTop 12, lineHeight 1.5
                Text("I send your morning briefing, post-workout feedback, and coaching through your favorite messenger.")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(Color(hex: "#888888"))
                    .lineSpacing(15 * 0.5)
                    .multilineTextAlignment(.center)

                // Options with SelectionButton styling (text-only, no icons)
                VStack(spacing: 12) {
                    // Telegram
                    SelectionButton(
                        title: "Telegram",
                        subtitle: "Fast, secure messaging",
                        isSelected: selected == .telegram,
                        action: { selected = .telegram }
                    )

                    // WhatsApp
                    SelectionButton(
                        title: "WhatsApp",
                        subtitle: "Familiar and easy",
                        isSelected: selected == .whatsapp,
                        action: { selected = .whatsapp }
                    )
                }
            }
            .padding(.horizontal, JSpacing.screenHorizontal)

            Spacer(minLength: 24)

            // CTA: Dynamic label based on selection
            JButton(
                title: ctaTitle,
                isEnabled: selected != nil,
                action: {
                    if let messenger = selected {
                        viewModel.setMessengerType(messenger)
                        viewModel.navigateNext()
                    }
                }
            )
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.bottom, 40)
        }
        .background(Color.white)
        .onAppear {
            selected = viewModel.state.messengerType
        }
    }

    private var ctaTitle: String {
        switch selected {
        case .telegram:
            return "Connect Telegram"
        case .whatsapp:
            return "Connect WhatsApp"
        case .none:
            return "Continue"
        }
    }
}

/// Selection button matching React design exactly
/// - Min height 64 (with subtitle), padding 16×18, radius 14
/// - Border: selected 2px #1A1A1A, unselected 1px #E5E5E5
/// - Label: 16, weight 500 (600 when selected), color #1A1A1A
/// - Subtitle: 14, color #8A8A8A, marginTop 3
/// - Radio: 24px circle, thick 7px border when selected, 1.5px #D0D0D0 when not
private struct SelectionButton: View {
    let title: String
    let subtitle: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                // Labels (text only, no icon)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 16, weight: isSelected ? .semibold : .medium))
                        .foregroundColor(Color(hex: "#1A1A1A"))

                    Text(subtitle)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(Color(hex: "#8A8A8A"))
                }

                Spacer()

                // Radio button: thick border when selected, no inner dot
                Circle()
                    .stroke(
                        isSelected ? Color(hex: "#1A1A1A") : Color(hex: "#D0D0D0"),
                        lineWidth: isSelected ? 7 : 1.5
                    )
                    .frame(width: 24, height: 24)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(minHeight: 64)
            .background(Color.white)
            .cornerRadius(14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(
                        isSelected ? Color(hex: "#1A1A1A") : Color(hex: "#E5E5E5"),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ONB19MessengerSelectionView()
        .environmentObject(OnboardingViewModel())
}
