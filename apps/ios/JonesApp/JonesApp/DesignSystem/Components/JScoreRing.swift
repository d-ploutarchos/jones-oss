import SwiftUI

/// Single score ring with gradient fill and bevel effect
struct JScoreRing: View {
    let score: Int  // 0-100
    let color: Color
    let label: String

    var strokeWidth: CGFloat = 5
    var ringSize: CGFloat = 62
    var showLabel: Bool = true
    var animateOnAppear: Bool = true

    @State private var animatedProgress: Double = 0

    private var progress: Double {
        Double(score) / 100.0
    }

    // Create smooth gradient colors with multiple stops
    private var gradientStops: [Gradient.Stop] {
        // Create 5 stops for a smooth transition from light to full color
        let startOpacity: Double = 0.4
        let endOpacity: Double = 1.0

        return [
            Gradient.Stop(color: color.opacity(startOpacity), location: 0.0),
            Gradient.Stop(color: color.opacity(startOpacity + (endOpacity - startOpacity) * 0.25), location: 0.25),
            Gradient.Stop(color: color.opacity(startOpacity + (endOpacity - startOpacity) * 0.5), location: 0.5),
            Gradient.Stop(color: color.opacity(startOpacity + (endOpacity - startOpacity) * 0.75), location: 0.75),
            Gradient.Stop(color: color.opacity(endOpacity), location: 1.0),
        ]
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                // Background ring
                Circle()
                    .stroke(Color(hex: "#E8E8E8"), lineWidth: strokeWidth)
                    .frame(width: ringSize, height: ringSize)

                // Progress ring with gradient (only render if progress > 0)
                if animatedProgress > 0 {
                    Circle()
                        .trim(from: 0, to: animatedProgress)
                        .stroke(
                            AngularGradient(
                                gradient: Gradient(stops: gradientStops),
                                center: .center,
                                startAngle: .degrees(0),
                                endAngle: .degrees(360 * animatedProgress)
                            ),
                            style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round)
                        )
                        .frame(width: ringSize, height: ringSize)
                        .rotationEffect(.degrees(-90))
                }

                // Score text with percent (19/700, letterSpacing -0.5, % at 11/600)
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(score)")
                        .font(.system(size: 19, weight: .bold))
                        .tracking(-0.5)
                        .foregroundColor(JColors.textPrimary)

                    Text("%")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(JColors.textPrimary)
                }
            }

            if showLabel {
                Text(label)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(hex: "#4A4A4A"))
            }
        }
        .onAppear {
            if animateOnAppear {
                withAnimation(.easeOut(duration: JAnimation.ringFill)) {
                    animatedProgress = progress
                }
            } else {
                animatedProgress = progress
            }
        }
        .onChange(of: score) { oldValue, newValue in
            withAnimation(.easeOut(duration: JAnimation.ringFill)) {
                animatedProgress = Double(newValue) / 100.0
            }
        }
    }
}

/// Bevel-style score ring with outer shadow container
struct JBevelScoreRing: View {
    let score: Int
    let color: Color
    let label: String

    var outerSize: CGFloat = 78
    var ringSize: CGFloat = 62
    var strokeWidth: CGFloat = 5

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                // Outer bevel container
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.white, Color(hex: "#F5F5F5")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: outerSize, height: outerSize)
                    .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: 4)
                    .shadow(color: .black.opacity(0.04), radius: 2, x: 0, y: 1)

                // Inner ring
                JScoreRing(
                    score: score,
                    color: color,
                    label: "",
                    strokeWidth: strokeWidth,
                    ringSize: ringSize,
                    showLabel: false
                )
            }

            if !label.isEmpty {
                Text(label)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(hex: "#4A4A4A"))
            }
        }
    }
}

/// Three score rings displayed horizontally (Strain → Recovery → Sleep order)
struct JTripleScoreRing: View {
    let recoveryScore: Int
    let sleepScore: Int
    let strainScore: Int

    var body: some View {
        HStack(spacing: 14) {
            JBevelScoreRing(
                score: strainScore,
                color: JColors.strain,
                label: "Strain"
            )

            ringDivider

            JBevelScoreRing(
                score: recoveryScore,
                color: JColors.recovery,
                label: "Recovery"
            )

            ringDivider

            JBevelScoreRing(
                score: sleepScore,
                color: JColors.sleep,
                label: "Sleep"
            )
        }
        .padding(.horizontal, JSpacing.sm)
    }

    private var ringDivider: some View {
        Rectangle()
            .fill(Color(hex: "#E5E5E5"))
            .frame(width: 1, height: 56)
    }
}

// MARK: - Preview

#Preview("Single Ring") {
    VStack(spacing: 24) {
        JScoreRing(score: 85, color: JColors.recovery, label: "Recovery")
        JScoreRing(score: 72, color: JColors.sleep, label: "Sleep")
        JScoreRing(score: 45, color: JColors.strain, label: "Strain")
    }
    .padding()
}

#Preview("Bevel Ring") {
    VStack(spacing: 24) {
        JBevelScoreRing(score: 85, color: JColors.recovery, label: "Recovery")
        JBevelScoreRing(score: 72, color: JColors.sleep, label: "Sleep")
        JBevelScoreRing(score: 45, color: JColors.strain, label: "Strain")
    }
    .padding()
}

#Preview("Triple Ring") {
    JTripleScoreRing(
        recoveryScore: 85,
        sleepScore: 72,
        strainScore: 45
    )
    .padding()
}
