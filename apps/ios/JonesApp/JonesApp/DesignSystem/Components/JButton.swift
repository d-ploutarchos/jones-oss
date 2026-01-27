import SwiftUI

/// Bevel-style button component
/// Matches design-preview/src/components/ui/Button.tsx
struct JButton: View {
    enum Variant {
        case primary
        case secondary
        case ghost
    }

    enum Size {
        case large
        case medium
        case small

        var height: CGFloat {
            switch self {
            case .large: return JSizes.buttonLarge   // 56
            case .medium: return JSizes.buttonMedium // 50
            case .small: return JSizes.buttonSmall   // 44
            }
        }

        var font: Font {
            switch self {
            case .large: return JTypography.buttonLarge
            case .medium: return JTypography.buttonMedium
            case .small: return JTypography.buttonSmall
            }
        }

        var horizontalPadding: CGFloat {
            switch self {
            case .large: return 32
            case .medium: return 28
            case .small: return 24
            }
        }
    }

    let title: String
    var variant: Variant = .primary
    var size: Size = .large
    var isEnabled: Bool = true
    var isLoading: Bool = false
    var fullWidth: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: {
            if isEnabled && !isLoading {
                action()
            }
        }) {
            HStack(spacing: JSpacing.xxs) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: foregroundColor))
                        .scaleEffect(0.8)
                }
                Text(title)
                    .font(size.font)
                    .tracking(-0.2)
            }
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: size.height)
            .padding(.horizontal, fullWidth ? 0 : size.horizontalPadding)
            .background(backgroundColor)
            .foregroundColor(foregroundColor)
            .cornerRadius(JRadius.button)
        }
        .buttonStyle(JButtonStyle(isEnabled: isEnabled && !isLoading))
        .disabled(!isEnabled || isLoading)
        .animation(.easeInOut(duration: JAnimation.fast), value: isEnabled)
    }

    private var backgroundColor: Color {
        switch variant {
        case .primary:
            return isEnabled ? JColors.buttonPrimaryBg : JColors.buttonDisabledBg
        case .secondary:
            return isEnabled ? JColors.buttonSecondaryBg : JColors.buttonSecondaryBg.opacity(0.5)
        case .ghost:
            return .clear
        }
    }

    private var foregroundColor: Color {
        switch variant {
        case .primary:
            return isEnabled ? JColors.buttonPrimaryText : JColors.buttonDisabledText
        case .secondary:
            return isEnabled ? JColors.textPrimary : JColors.buttonDisabledText
        case .ghost:
            return isEnabled ? JColors.textSecondary : JColors.buttonDisabledText
        }
    }
}

/// Custom button style for press effect
struct JButtonStyle: ButtonStyle {
    let isEnabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && isEnabled ? 0.98 : 1.0)
            .opacity(configuration.isPressed && isEnabled ? 0.9 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Preview

#Preview("Primary Button") {
    VStack(spacing: 16) {
        JButton(title: "Continue", action: {})
        JButton(title: "Disabled", isEnabled: false, action: {})
        JButton(title: "Loading", isLoading: true, action: {})
    }
    .padding(24)
}

#Preview("Button Variants") {
    VStack(spacing: 16) {
        JButton(title: "Primary", variant: .primary, action: {})
        JButton(title: "Secondary", variant: .secondary, action: {})
        JButton(title: "Ghost", variant: .ghost, action: {})
    }
    .padding(24)
}

#Preview("Button Sizes") {
    VStack(spacing: 16) {
        JButton(title: "Large", size: .large, action: {})
        JButton(title: "Medium", size: .medium, action: {})
        JButton(title: "Small", size: .small, action: {})
    }
    .padding(24)
}
