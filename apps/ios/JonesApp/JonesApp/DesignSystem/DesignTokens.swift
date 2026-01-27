import SwiftUI

// MARK: - Jones Design System
// Translated from design-preview/src/app/globals.css and tailwind.config.ts

// MARK: - Colors

enum JColors {
    // Foundation - Light Mode
    static let background = Color(hex: "#FAFAFA")
    static let surface = Color.white
    static let surfaceSecondary = Color(hex: "#F5F5F5")
    static let textPrimary = Color(hex: "#1A1A1A")
    static let textSecondary = Color(hex: "#6B6B6B")
    static let textTertiary = Color(hex: "#9A9A9A")
    static let textQuaternary = Color(hex: "#ADADAD")
    static let border = Color(hex: "#E5E5E5")
    static let borderSubtle = Color(hex: "#F0F0F0")

    // Accent - Sage Green
    static let accent = Color(hex: "#4A7C59")
    static let accentLight = Color(hex: "#7FB285")
    static let accentDark = Color(hex: "#2E5339")
    static let accentSubtle = Color(hex: "#E8F5E9")

    // Score Ring Colors (matches React palette)
    static let recovery = Color(hex: "#34C759")
    static let recoveryDark = Color(hex: "#248A3D")
    static let recoveryBg = Color(hex: "#E8F5E9")

    static let sleep = Color(hex: "#5856D6")
    static let sleepDark = Color(hex: "#4240B3")
    static let sleepBg = Color(hex: "#EEEEFF")

    static let strain = Color(hex: "#FF9500")
    static let strainDark = Color(hex: "#CC7700")
    static let strainBg = Color(hex: "#FFF4E6")

    // Status Colors
    static let statusPeak = Color(hex: "#2E7D32")
    static let statusGood = Color(hex: "#66BB6A")
    static let statusModerate = Color(hex: "#FFC107")
    static let statusLow = Color(hex: "#FF9800")
    static let statusPoor = Color(hex: "#EF5350")

    // Button States (Bevel Style)
    static let buttonPrimaryBg = Color(hex: "#1A1A1A")
    static let buttonPrimaryText = Color.white
    static let buttonDisabledBg = Color(hex: "#E5E5E5")
    static let buttonDisabledText = Color(hex: "#ABABAB")
    static let buttonSecondaryBg = Color(hex: "#F0F0F0")

    // Input Colors
    static let inputBg = Color(hex: "#F3F3F3")
    static let inputBorder = Color(hex: "#E0E0E0")
    static let inputPlaceholder = Color(hex: "#ABABAB")
    static let inputFocusBorder = Color(hex: "#3D3D3D")

    // Selection Button
    static let selectionBorder = Color(hex: "#E5E5E5")
    static let selectionBorderSelected = Color(hex: "#1A1A1A")
    static let checkboxBorder = Color(hex: "#D0D0D0")

    // Magic Moment Card (Yellow highlight)
    static let highlightYellowLight = Color(hex: "#FEF3C7")
    static let highlightYellowDark = Color(hex: "#FDE68A")
    static let highlightYellowBorder = Color(hex: "#FCD34D")
}

// MARK: - Dark Mode Colors

extension JColors {
    // Foundation - Dark Mode
    static let backgroundDark = Color(hex: "#0A0A0A")
    static let surfaceDark = Color(hex: "#1A1A1A")
    static let surfaceSecondaryDark = Color(hex: "#141414")
    static let textPrimaryDark = Color(hex: "#FAFAFA")
    static let textSecondaryDark = Color(hex: "#9A9A9A")
    static let textTertiaryDark = Color(hex: "#6B6B6B")
    static let borderDark = Color(hex: "#2A2A2A")
    static let borderSubtleDark = Color(hex: "#1F1F1F")
}

// MARK: - Typography

enum JTypography {
    // Display
    static let displayLarge = Font.system(size: 57, weight: .bold)
    static let displayMedium = Font.system(size: 45, weight: .bold)
    static let displaySmall = Font.system(size: 36, weight: .bold)

    // Headline
    static let headlineLarge = Font.system(size: 32, weight: .semibold)
    static let headlineMedium = Font.system(size: 28, weight: .semibold)
    static let headlineSmall = Font.system(size: 24, weight: .semibold)

    // Title
    static let titleLarge = Font.system(size: 22, weight: .semibold)
    static let titleMedium = Font.system(size: 16, weight: .semibold)
    static let titleSmall = Font.system(size: 14, weight: .semibold)

    // Body
    static let bodyLarge = Font.system(size: 16, weight: .regular)
    static let bodyMedium = Font.system(size: 14, weight: .regular)
    static let bodySmall = Font.system(size: 12, weight: .regular)

    // Label
    static let labelLarge = Font.system(size: 14, weight: .medium)
    static let labelMedium = Font.system(size: 12, weight: .medium)
    static let labelSmall = Font.system(size: 11, weight: .medium)

    // Button Text
    static let buttonLarge = Font.system(size: 17, weight: .medium)
    static let buttonMedium = Font.system(size: 16, weight: .medium)
    static let buttonSmall = Font.system(size: 15, weight: .medium)

    // Input Text
    static let inputText = Font.system(size: 17, weight: .regular)
    static let inputLabel = Font.system(size: 14, weight: .medium)

    // Underline Input (Onboarding)
    static let underlineInput = Font.system(size: 20, weight: .regular)
}

// MARK: - Spacing

enum JSpacing {
    static let xxxs: CGFloat = 4
    static let xxs: CGFloat = 8
    static let xs: CGFloat = 12
    static let sm: CGFloat = 16
    static let md: CGFloat = 20
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
    static let xxl: CGFloat = 40
    static let xxxl: CGFloat = 48

    // Screen Layout
    static let screenHorizontal: CGFloat = 24
    static let screenBottom: CGFloat = 40
    static let headerPadding: CGFloat = 16

    // Component Spacing
    static let cardPadding: CGFloat = 16
    static let buttonGap: CGFloat = 8
    static let inputLabelGap: CGFloat = 8
}

// MARK: - Corner Radius

enum JRadius {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let full: CGFloat = 9999

    // Component-specific
    static let button: CGFloat = 16
    static let card: CGFloat = 14
    static let input: CGFloat = 16
    static let checkbox: CGFloat = 6
    static let progressBar: CGFloat = 2
}

// MARK: - Sizes

enum JSizes {
    // Button Heights
    static let buttonLarge: CGFloat = 56
    static let buttonMedium: CGFloat = 50
    static let buttonSmall: CGFloat = 44

    // Input Heights
    static let inputHeight: CGFloat = 56
    static let selectionButtonHeight: CGFloat = 56
    static let selectionButtonWithSubtitleHeight: CGFloat = 64

    // Progress Bar
    static let progressBarWidth: CGFloat = 120
    static let progressBarHeight: CGFloat = 4

    // Back Button
    static let backButtonSize: CGFloat = 40

    // Checkbox/Radio
    static let checkboxSize: CGFloat = 24
    static let radioSize: CGFloat = 24
    static let radioBorderSelected: CGFloat = 7
}

// Backwards compatibility alias
typealias JSize = JSizes

// MARK: - Animation Durations

enum JAnimation {
    static let fast: Double = 0.15
    static let standard: Double = 0.3
    static let slow: Double = 0.5
    static let ringFill: Double = 0.8

    // Easing
    static let easeOut = Animation.easeOut(duration: standard)
    static let easeInOut = Animation.easeInOut(duration: standard)
    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.7)
}

// MARK: - Shadows

enum JShadow {
    static let sm = Shadow(color: .black.opacity(0.05), radius: 2, x: 0, y: 1)
    static let md = Shadow(color: .black.opacity(0.08), radius: 4, x: 0, y: 2)
    static let lg = Shadow(color: .black.opacity(0.10), radius: 8, x: 0, y: 4)
    static let xl = Shadow(color: .black.opacity(0.12), radius: 16, x: 0, y: 8)

    // Bevel Ring Shadow
    static let bevelRing = Shadow(color: .black.opacity(0.08), radius: 12, x: 0, y: 4)
}

struct Shadow {
    let color: Color
    let radius: CGFloat
    let x: CGFloat
    let y: CGFloat
}

// MARK: - Color Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - View Modifiers

extension View {
    func jonesShadow(_ shadow: Shadow) -> some View {
        self.shadow(color: shadow.color, radius: shadow.radius, x: shadow.x, y: shadow.y)
    }
}
