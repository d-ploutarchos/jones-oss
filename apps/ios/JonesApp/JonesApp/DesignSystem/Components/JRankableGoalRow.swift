import SwiftUI

/// A row component for drag-to-rank goal selection
/// Used in ONB-07 Goals screen for stack ranking priorities
struct JRankableGoalRow: View {
    let goal: FitnessGoal
    let rank: Int? // nil = unranked
    let onTap: () -> Void

    private var isRanked: Bool { rank != nil }

    var body: some View {
        HStack(spacing: 12) {
            // Rank badge or empty circle
            if let rank = rank {
                Text("\(rank)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 28, height: 28)
                    .background(JColors.textPrimary)
                    .clipShape(Circle())
            } else {
                Circle()
                    .stroke(JColors.border, lineWidth: 1.5)
                    .frame(width: 28, height: 28)
            }

            // Goal info
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.displayName)
                    .font(JTypography.bodyLarge)
                    .foregroundColor(isRanked ? JColors.textPrimary : JColors.textTertiary)

                Text(goal.subtitle)
                    .font(JTypography.bodySmall)
                    .foregroundColor(isRanked ? JColors.textSecondary : JColors.textTertiary)
            }

            Spacer()

            // Drag handle (only for ranked items)
            if isRanked {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(JColors.textTertiary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(isRanked ? Color.white : JColors.inputBg.opacity(0.5))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isRanked ? JColors.border : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

// MARK: - Preview

#Preview("Ranked Goals") {
    VStack(spacing: 12) {
        JRankableGoalRow(
            goal: .performance,
            rank: 1,
            onTap: {}
        )
        JRankableGoalRow(
            goal: .aesthetics,
            rank: 2,
            onTap: {}
        )
        JRankableGoalRow(
            goal: .healthLongevity,
            rank: 3,
            onTap: {}
        )
    }
    .padding()
}

#Preview("Unranked Goals") {
    VStack(spacing: 12) {
        JRankableGoalRow(
            goal: .mentalWellbeing,
            rank: nil,
            onTap: {}
        )
        JRankableGoalRow(
            goal: .weightGoal,
            rank: nil,
            onTap: {}
        )
    }
    .padding()
}
