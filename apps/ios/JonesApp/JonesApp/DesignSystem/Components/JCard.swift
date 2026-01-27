import SwiftUI

/// Standard card component
struct JCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(JSpacing.cardPadding)
            .background(Color.white)
            .cornerRadius(JRadius.card)
            .jonesShadow(JShadow.sm)
    }
}

/// Card with custom background color
struct JColoredCard<Content: View>: View {
    let backgroundColor: Color
    let content: Content

    init(backgroundColor: Color, @ViewBuilder content: () -> Content) {
        self.backgroundColor = backgroundColor
        self.content = content()
    }

    var body: some View {
        content
            .padding(JSpacing.cardPadding)
            .background(backgroundColor)
            .cornerRadius(JRadius.card)
    }
}

/// Insight card for Magic Moment screen (ONB17)
struct JInsightCard: View {
    let icon: String
    let iconColor: Color
    let iconBackgroundColor: Color
    let label: String
    let headline: String
    let subtext: String?

    init(
        icon: String,
        iconColor: Color,
        iconBackgroundColor: Color,
        label: String,
        headline: String,
        subtext: String? = nil
    ) {
        self.icon = icon
        self.iconColor = iconColor
        self.iconBackgroundColor = iconBackgroundColor
        self.label = label
        self.headline = headline
        self.subtext = subtext
    }

    var body: some View {
        HStack(alignment: .top, spacing: JSpacing.xs) {
            // Icon
            ZStack {
                Circle()
                    .fill(iconBackgroundColor)
                    .frame(width: 40, height: 40)

                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(iconColor)
            }

            // Text content
            VStack(alignment: .leading, spacing: 4) {
                Text(label.uppercased())
                    .font(JTypography.labelSmall)
                    .foregroundColor(JColors.textTertiary)
                    .tracking(0.5)

                Text(headline)
                    .font(JTypography.titleSmall)
                    .foregroundColor(JColors.textPrimary)

                if let subtext = subtext {
                    Text(subtext)
                        .font(JTypography.bodySmall)
                        .foregroundColor(JColors.textSecondary)
                }
            }

            Spacer()
        }
        .padding(JSpacing.cardPadding)
        .background(Color.white)
        .cornerRadius(JRadius.card)
        .overlay(
            RoundedRectangle(cornerRadius: JRadius.card)
                .stroke(JColors.borderSubtle, lineWidth: 1)
        )
        .jonesShadow(JShadow.sm)
    }
}

/// Highlighted insight card (yellow) for Magic Moment
struct JHighlightedInsightCard: View {
    let icon: String
    let label: String
    let headline: String
    let subtext: String?

    var body: some View {
        HStack(alignment: .top, spacing: JSpacing.xs) {
            // Icon
            ZStack {
                Circle()
                    .fill(JColors.highlightYellowDark)
                    .frame(width: 40, height: 40)

                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "#92400E"))
            }

            // Text content
            VStack(alignment: .leading, spacing: 4) {
                Text(label.uppercased())
                    .font(JTypography.labelSmall)
                    .foregroundColor(Color(hex: "#92400E"))
                    .tracking(0.5)

                Text(headline)
                    .font(JTypography.titleSmall)
                    .foregroundColor(JColors.textPrimary)

                if let subtext = subtext {
                    Text(subtext)
                        .font(JTypography.bodySmall)
                        .foregroundColor(JColors.textSecondary)
                }
            }

            Spacer()
        }
        .padding(JSpacing.cardPadding)
        .background(
            LinearGradient(
                colors: [JColors.highlightYellowLight, JColors.highlightYellowDark.opacity(0.3)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(JRadius.card)
        .overlay(
            RoundedRectangle(cornerRadius: JRadius.card)
                .stroke(JColors.highlightYellowBorder, lineWidth: 1)
        )
    }
}

// MARK: - Preview

#Preview("Standard Card") {
    JCard {
        VStack(alignment: .leading, spacing: 8) {
            Text("Card Title")
                .font(JTypography.titleMedium)
            Text("This is some card content that demonstrates the card component.")
                .font(JTypography.bodyMedium)
                .foregroundColor(JColors.textSecondary)
        }
    }
    .padding(24)
    .background(JColors.background)
}

#Preview("Insight Cards") {
    VStack(spacing: 12) {
        JInsightCard(
            icon: "flame.fill",
            iconColor: JColors.recovery,
            iconBackgroundColor: JColors.recoveryBg,
            label: "Training",
            headline: "Ready for intensity",
            subtext: "Your recovery supports a challenging workout today"
        )

        JInsightCard(
            icon: "heart.fill",
            iconColor: Color(hex: "#F43F5E"),
            iconBackgroundColor: Color(hex: "#FFF1F2"),
            label: "Recovery",
            headline: "HRV trending up",
            subtext: "Your body is adapting well to recent training"
        )

        JHighlightedInsightCard(
            icon: "lightbulb.fill",
            label: "Something I noticed",
            headline: "Your sleep has been inconsistent",
            subtext: "Try going to bed 30 minutes earlier this week"
        )
    }
    .padding(24)
    .background(JColors.background)
}
