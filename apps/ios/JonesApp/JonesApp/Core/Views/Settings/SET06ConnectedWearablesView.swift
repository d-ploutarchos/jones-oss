import SwiftUI

/// Connected wearables settings screen
struct SET06ConnectedWearablesView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var viewModel: SettingsViewModel

    private var isHealthKitReady: Bool {
        viewModel.isHealthKitAuthorized
    }

    var body: some View {
        VStack(spacing: 0) {
            // Description
            Text("Jones uses your wearable data to calculate Recovery, Sleep, and Strain.")
                .font(.system(size: 15))
                .foregroundColor(JColors.textSecondary)
                .lineSpacing(4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.top, JSpacing.sm)
                .padding(.bottom, JSpacing.md)

            // Connected section
            connectedSection

            // Available section
            availableSection

            // Today's data
            todaysDataSection

            Spacer()

            // Actions
            actionsSection
        }
        .background(Color.white)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: { dismiss() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(JColors.textPrimary)
                }
            }
            ToolbarItem(placement: .principal) {
                Text("Wearables")
                    .font(JTypography.titleMedium)
                    .foregroundColor(JColors.textPrimary)
            }
        }
        .navigationBarBackButtonHidden(true)
    }

    private var connectedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CONNECTED")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(JColors.textTertiary)
                .tracking(0.5)
                .padding(.horizontal, JSpacing.screenHorizontal)

            HStack(spacing: 14) {
                // Icon
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white)
                        .frame(width: 44, height: 44)
                        .shadow(color: .black.opacity(0.04), radius: 1, x: 0, y: 1)

                    Image(systemName: viewModel.connectedWearable == .appleWatch ? "applewatch" : "heart.circle")
                        .font(.system(size: 20))
                        .foregroundColor(JColors.textSecondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.wearableDisplayName)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(JColors.textPrimary)

                    Text(viewModel.connectionStatusText)
                        .font(.system(size: 13))
                        .foregroundColor(isHealthKitReady ? JColors.statusGood : JColors.textTertiary)

                    if viewModel.lastSyncTime != "Never" {
                        Text("Last sync: \(viewModel.lastSyncTime)")
                            .font(.system(size: 12))
                            .foregroundColor(JColors.textTertiary)
                    }
                }

                Spacer()

                ZStack {
                    Circle()
                        .fill(isHealthKitReady ? JColors.statusGood : Color(hex: "#E8E8E8"))
                        .frame(width: 28, height: 28)

                    Image(systemName: isHealthKitReady ? "checkmark" : "ellipsis")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(isHealthKitReady ? .white : JColors.textTertiary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(JColors.surfaceSecondary)
            .cornerRadius(JRadius.md)
            .padding(.horizontal, JSpacing.screenHorizontal)
        }
    }

    private var availableSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("AVAILABLE")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(JColors.textTertiary)
                .tracking(0.5)
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.top, JSpacing.md)

            HStack(spacing: 14) {
                // Icon
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white)
                        .frame(width: 44, height: 44)
                        .shadow(color: .black.opacity(0.04), radius: 1, x: 0, y: 1)

                    Image(systemName: viewModel.connectedWearable == .appleWatch ? "heart.circle" : "applewatch")
                        .font(.system(size: 20))
                        .foregroundColor(JColors.textSecondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.connectedWearable == .appleWatch ? "WHOOP" : "Apple Watch")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(JColors.textPrimary)

                    Text("Not connected")
                        .font(.system(size: 13))
                        .foregroundColor(JColors.textTertiary)
                }

                Spacer()

                Button(action: { /* Connect other wearable */ }) {
                    ZStack {
                        Circle()
                            .fill(Color(hex: "#E8E8E8"))
                            .frame(width: 28, height: 28)

                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(JColors.textSecondary)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(JColors.surfaceSecondary)
            .cornerRadius(JRadius.md)
            .padding(.horizontal, JSpacing.screenHorizontal)
        }
    }

    private var todaysDataSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("TODAY'S DATA")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(JColors.textTertiary)
                .tracking(0.5)
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.top, JSpacing.md)

            VStack(spacing: 0) {
                DataStatusRow(
                    label: "Recovery",
                    value: viewModel.recoveryScore.map { "\($0)%" } ?? "—",
                    color: JColors.recovery,
                    showDivider: true,
                    hasData: viewModel.recoveryScore != nil
                )
                DataStatusRow(
                    label: "Sleep",
                    value: viewModel.sleepScore.map { "\($0)%" } ?? "—",
                    color: JColors.sleep,
                    showDivider: true,
                    hasData: viewModel.sleepScore != nil
                )
                DataStatusRow(
                    label: "Strain",
                    value: viewModel.strainScore.map { "\($0)%" } ?? "—",
                    color: JColors.strain,
                    showDivider: false,
                    isLive: viewModel.strainScore != nil,
                    hasData: viewModel.strainScore != nil
                )
            }
            .padding(JSpacing.md)
            .background(JColors.surfaceSecondary)
            .cornerRadius(JRadius.md)
            .padding(.horizontal, JSpacing.screenHorizontal)

            if viewModel.recoveryScore == nil && viewModel.sleepScore == nil && viewModel.strainScore == nil {
                Text("No health data synced yet. Jones will sync automatically in the background as Apple Health records new data.")
                    .font(.system(size: 13))
                    .foregroundColor(JColors.textTertiary)
                    .padding(.horizontal, JSpacing.screenHorizontal)
                    .padding(.top, 4)
            }
        }
    }

    private var actionsSection: some View {
        VStack(spacing: 8) {
            JButton(
                title: viewModel.isSyncing ? "Syncing..." : "Force Sync",
                variant: .secondary,
                isLoading: viewModel.isSyncing,
                action: {
                    Task {
                        await viewModel.forceSync()
                    }
                }
            )

            if viewModel.connectedWearable == .appleWatch {
                Button(action: { viewModel.openHealthSettings() }) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up.forward.square")
                            .font(.system(size: 14))
                        Text("Manage in iOS Settings")
                            .font(.system(size: 14))
                    }
                    .foregroundColor(JColors.textSecondary)
                }
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, JSpacing.screenHorizontal)
        .padding(.bottom, JSpacing.screenBottom)
    }
}

/// Data status row
private struct DataStatusRow: View {
    let label: String
    let value: String
    let color: Color
    let showDivider: Bool
    var isLive: Bool = false
    var hasData: Bool = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(label)
                    .font(.system(size: 14))
                    .foregroundColor(JColors.textSecondary)

                Spacer()

                HStack(spacing: 4) {
                    if hasData {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12))
                            .foregroundColor(color)
                    }

                    Text(value)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(hasData ? color : JColors.textTertiary)

                    if isLive && hasData {
                        Text("(live)")
                            .font(.system(size: 12))
                            .foregroundColor(JColors.textTertiary)
                    }
                }
            }
            .padding(.vertical, 8)

            if showDivider {
                Rectangle()
                    .fill(Color(hex: "#E8E8E8"))
                    .frame(height: 1)
            }
        }
    }
}

#Preview {
    NavigationStack {
        SET06ConnectedWearablesView()
            .environmentObject(SettingsViewModel())
    }
}
