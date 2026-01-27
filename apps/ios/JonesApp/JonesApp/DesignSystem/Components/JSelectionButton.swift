import SwiftUI

/// Bevel-style selection button with radio or checkbox indicator
/// Matches design-preview/src/components/ui/SelectionButton.tsx
struct JSelectionButton: View {
    enum SelectionType {
        case radio
        case checkbox
    }

    let title: String
    var subtitle: String? = nil
    var type: SelectionType = .radio
    var isSelected: Bool
    let action: () -> Void

    private var minHeight: CGFloat {
        subtitle != nil ? JSizes.selectionButtonWithSubtitleHeight : JSizes.selectionButtonHeight
    }

    var body: some View {
        Button(action: action) {
            HStack {
                // Text content on LEFT
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(JTypography.bodyLarge)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundColor(JColors.textPrimary)

                    if let subtitle = subtitle {
                        Text(subtitle)
                            .font(JTypography.bodyMedium)
                            .foregroundColor(JColors.textTertiary)
                    }
                }

                Spacer()

                // Indicator on RIGHT
                selectionIndicator
            }
            .padding(.horizontal, 18)
            .padding(.vertical, JSpacing.sm)
            .frame(minHeight: minHeight)
            .background(Color.white)
            .cornerRadius(JRadius.card)
            .overlay(
                RoundedRectangle(cornerRadius: JRadius.card)
                    .stroke(
                        isSelected ? JColors.selectionBorderSelected : JColors.selectionBorder,
                        lineWidth: isSelected ? 2 : 1
                    )
            )
        }
        .buttonStyle(JSelectionButtonStyle())
    }

    @ViewBuilder
    private var selectionIndicator: some View {
        switch type {
        case .radio:
            Circle()
                .stroke(
                    isSelected ? JColors.textPrimary : JColors.checkboxBorder,
                    lineWidth: isSelected ? JSizes.radioBorderSelected : 1.5
                )
                .frame(width: JSizes.radioSize, height: JSizes.radioSize)
                .animation(.easeInOut(duration: 0.12), value: isSelected)

        case .checkbox:
            RoundedRectangle(cornerRadius: JRadius.checkbox)
                .fill(isSelected ? JColors.textPrimary : Color.clear)
                .frame(width: JSizes.checkboxSize, height: JSizes.checkboxSize)
                .overlay(
                    RoundedRectangle(cornerRadius: JRadius.checkbox)
                        .stroke(
                            isSelected ? Color.clear : JColors.checkboxBorder,
                            lineWidth: 1.5
                        )
                )
                .overlay(
                    isSelected ?
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                        : nil
                )
                .animation(.easeInOut(duration: 0.12), value: isSelected)
        }
    }
}

/// Custom button style for selection buttons
struct JSelectionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.99 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Preview

#Preview("Radio Selection") {
    VStack(spacing: 12) {
        JSelectionButton(
            title: "Male",
            type: .radio,
            isSelected: true,
            action: {}
        )
        JSelectionButton(
            title: "Female",
            type: .radio,
            isSelected: false,
            action: {}
        )
        JSelectionButton(
            title: "Prefer not to say",
            type: .radio,
            isSelected: false,
            action: {}
        )
    }
    .padding(24)
    .background(JColors.background)
}

#Preview("Checkbox Selection") {
    VStack(spacing: 12) {
        JSelectionButton(
            title: "Strength training",
            subtitle: "Weights, resistance bands, bodyweight",
            type: .checkbox,
            isSelected: true,
            action: {}
        )
        JSelectionButton(
            title: "Cardio",
            subtitle: "Running, cycling, swimming",
            type: .checkbox,
            isSelected: false,
            action: {}
        )
        JSelectionButton(
            title: "HIIT",
            subtitle: "High intensity intervals",
            type: .checkbox,
            isSelected: true,
            action: {}
        )
    }
    .padding(24)
    .background(JColors.background)
}
