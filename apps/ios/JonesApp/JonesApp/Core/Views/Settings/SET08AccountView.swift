import SwiftUI

/// Account settings screen
struct SET08AccountView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var viewModel: SettingsViewModel
    @State private var showDeleteAlert = false

    var body: some View {
        VStack(spacing: 0) {
            // Profile section
            profileSection

            // Settings list
            settingsList

            Spacer()

            // Delete account
            deleteAccountButton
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
                Text("Account")
                    .font(JTypography.titleMedium)
                    .foregroundColor(JColors.textPrimary)
            }
        }
        .navigationBarBackButtonHidden(true)
        .alert("Delete Account", isPresented: $showDeleteAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                viewModel.deleteAccount()
            }
        } message: {
            Text("Are you sure you want to delete your account? This action cannot be undone.")
        }
    }

    private var profileSection: some View {
        HStack(spacing: 14) {
            // Avatar
            ZStack {
                Circle()
                    .fill(JColors.textPrimary)
                    .frame(width: 56, height: 56)

                Text(viewModel.userName.prefix(1).uppercased())
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white)
            }

            // Info
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.userName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(JColors.textPrimary)

                Text(viewModel.userEmail)
                    .font(.system(size: 14))
                    .foregroundColor(JColors.textSecondary)
            }

            Spacer()
        }
        .padding(JSpacing.md)
        .background(JColors.surfaceSecondary)
        .cornerRadius(JRadius.md)
        .padding(.horizontal, JSpacing.screenHorizontal)
        .padding(.top, JSpacing.sm)
        .padding(.bottom, JSpacing.md)
    }

    private var settingsList: some View {
        VStack(spacing: 0) {
            AccountSettingRow(
                icon: "creditcard.fill",
                label: "Subscription",
                value: viewModel.subscriptionPlan,
                showDivider: true,
                action: { /* Navigate to subscription */ }
            )

            AccountSettingRow(
                icon: "bell.fill",
                label: "Notifications",
                value: viewModel.notificationsEnabled ? "On" : "Off",
                showDivider: true,
                action: { /* Navigate to notifications */ }
            )

            AccountSettingRow(
                icon: "shield.fill",
                label: "Privacy",
                value: nil,
                showDivider: false,
                action: { /* Navigate to privacy */ }
            )
        }
        .background(JColors.surfaceSecondary)
        .cornerRadius(JRadius.md)
        .padding(.horizontal, JSpacing.screenHorizontal)
    }

    private var deleteAccountButton: some View {
        Button(action: { showDeleteAlert = true }) {
            HStack(spacing: 8) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 15))
                Text("Delete Account")
                    .font(.system(size: 15, weight: .medium))
            }
            .foregroundColor(JColors.statusLow)
        }
        .padding(.bottom, JSpacing.screenBottom)
    }
}

/// Account setting row
private struct AccountSettingRow: View {
    let icon: String
    let label: String
    let value: String?
    let showDivider: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Image(systemName: icon)
                        .font(.system(size: 17))
                        .foregroundColor(JColors.textSecondary)
                        .frame(width: 20)

                    Text(label)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(JColors.textPrimary)

                    Spacer()

                    if let value = value {
                        Text(value)
                            .font(.system(size: 14))
                            .foregroundColor(JColors.textTertiary)
                    }

                    Image(systemName: "chevron.right")
                        .font(.system(size: 13))
                        .foregroundColor(JColors.textTertiary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                if showDivider {
                    Rectangle()
                        .fill(Color(hex: "#E8E8E8"))
                        .frame(height: 1)
                        .padding(.leading, 50)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack {
        SET08AccountView()
            .environmentObject(SettingsViewModel())
    }
}
