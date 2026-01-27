import SwiftUI

/// Linear progress bar for onboarding header
/// Matches design-preview/src/components/ui/ProgressBar.tsx
struct JProgressBar: View {
    let current: Int
    let total: Int

    private var progress: CGFloat {
        guard total > 0 else { return 0 }
        return min(max(CGFloat(current) / CGFloat(total), 0), 1)
    }

    var body: some View {
        HStack {
            Spacer()
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // Background track
                    RoundedRectangle(cornerRadius: JRadius.progressBar)
                        .fill(JColors.border)
                        .frame(width: JSizes.progressBarWidth, height: JSizes.progressBarHeight)

                    // Progress fill
                    RoundedRectangle(cornerRadius: JRadius.progressBar)
                        .fill(JColors.textPrimary)
                        .frame(
                            width: JSizes.progressBarWidth * progress,
                            height: JSizes.progressBarHeight
                        )
                        .animation(.easeOut(duration: 0.3), value: progress)
                }
                .frame(width: JSizes.progressBarWidth, height: JSizes.progressBarHeight)
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
            }
            .frame(height: JSizes.progressBarHeight)
            Spacer()
        }
        .padding(.vertical, JSpacing.xxs)
    }
}

// MARK: - Preview

#Preview("Progress States") {
    VStack(spacing: 24) {
        JProgressBar(current: 1, total: 18)
        JProgressBar(current: 5, total: 18)
        JProgressBar(current: 10, total: 18)
        JProgressBar(current: 18, total: 18)
    }
    .padding(24)
}
