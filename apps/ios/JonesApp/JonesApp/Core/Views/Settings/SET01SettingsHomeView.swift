import SwiftUI

/// Main settings screen
struct SET01SettingsHomeView: View {
    @EnvironmentObject var viewModel: SettingsViewModel
    @State private var showSignOutAlert = false
    @State private var showClawdbotErrorAlert = false
    #if DEBUG
    @State private var showDebugAlert = false
    #endif

    var body: some View {
        ScrollView {
            VStack(spacing: JSpacing.md) {
                // Custom header: 24/700 "Settings"
                HStack {
                    Text("Settings")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(JColors.textPrimary)
                    Spacer()
                }
                .padding(.top, JSpacing.md)

                // Profile card
                profileCard

                // Settings sections
                connectionsSection
                accountSection

                // Sign out
                signOutButton

                // DEBUG section
                #if DEBUG
                debugSection
                #endif
            }
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.top, JSpacing.sm)
            .padding(.bottom, JSpacing.screenBottom)
        }
        .background(Color.white)
        .ignoresSafeArea(edges: .bottom)
        .navigationBarHidden(true)
        .alert("Sign Out", isPresented: $showSignOutAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Sign Out", role: .destructive) {
                viewModel.signOut()
            }
        } message: {
            Text("Are you sure you want to sign out?")
        }
        .alert("Connection Error", isPresented: $showClawdbotErrorAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.clawdbotError ?? "Failed to connect to Clawdbot")
        }
        #if DEBUG
        .alert("Debug Reset", isPresented: $showDebugAlert) {
            Button("Reset All Local State", role: .destructive) {
                DebugHelper.resetAllLocalState()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears all local auth & onboarding state. Restart the app to see Apple Sign In.")
        }
        #endif
    }

    private var profileCard: some View {
        NavigationLink(destination: SET08AccountView()) {
            HStack(spacing: 14) {
                // Avatar
                ZStack {
                    Circle()
                        .fill(JColors.textPrimary)
                        .frame(width: 52, height: 52)

                    Text(viewModel.userName.prefix(1).uppercased())
                        .font(.system(size: 20, weight: .semibold))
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

                    Text("Member since \(viewModel.memberSince)")
                        .font(.system(size: 13))
                        .foregroundColor(JColors.textTertiary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundColor(JColors.textTertiary)
            }
            .padding(JSpacing.md)
            .background(Color(hex: "#F8F8FA"))
            .cornerRadius(JRadius.md)
        }
        .buttonStyle(.plain)
    }

    private var connectionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CONNECTIONS")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(JColors.textTertiary)
                .tracking(0.5)

            VStack(spacing: 0) {
                NavigationLink(destination: SET03ConnectedAccountsView()) {
                    SettingsRow(
                        icon: "message.fill",
                        label: "Messaging",
                        subtitle: viewModel.messengerDisplayName,
                        showDivider: true
                    )
                }
                .buttonStyle(.plain)

                NavigationLink(destination: SET06ConnectedWearablesView()) {
                    SettingsRow(
                        icon: "applewatch",
                        label: "Wearables",
                        subtitle: viewModel.wearableDisplayName,
                        showDivider: true
                    )
                }
                .buttonStyle(.plain)

                Button(action: {
                    Task {
                        await viewModel.connectClawdbot()
                        if viewModel.clawdbotError != nil {
                            showClawdbotErrorAlert = true
                        }
                    }
                }) {
                    SettingsRow(
                        icon: "sparkles",
                        label: "Clawdbot",
                        subtitle: viewModel.isConnectingClawdbot ? "Generating token..." : "Connect your AI assistant",
                        showDivider: false
                    )
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isConnectingClawdbot)
            }
            .background(Color(hex: "#F8F8FA"))
            .cornerRadius(JRadius.md)
        }
    }

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ACCOUNT")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(JColors.textTertiary)
                .tracking(0.5)

            VStack(spacing: 0) {
                NavigationLink(destination: SET08AccountView()) {
                    SettingsRow(
                        icon: "person.fill",
                        label: "Account Settings",
                        subtitle: "Email, units, sign out",
                        showDivider: true
                    )
                }
                .buttonStyle(.plain)

                NavigationLink(destination: SET09AboutView()) {
                    SettingsRow(
                        icon: "info.circle.fill",
                        label: "About Jones",
                        subtitle: "Version \(viewModel.appVersion)",
                        showDivider: false
                    )
                }
                .buttonStyle(.plain)
            }
            .background(Color(hex: "#F8F8FA"))
            .cornerRadius(JRadius.md)
        }
    }

    private var signOutButton: some View {
        Button(action: { showSignOutAlert = true }) {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 15))
                Text("Sign Out")
                    .font(.system(size: 15, weight: .medium))
            }
            .foregroundColor(Color(hex: "#FF3B30"))
        }
        .padding(.top, JSpacing.md)
    }

    #if DEBUG
    private var debugSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("DEBUG")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.red)
                .tracking(0.5)

            VStack(spacing: 0) {
                Button(action: { showDebugAlert = true }) {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.red.opacity(0.1))
                                .frame(width: 36, height: 36)

                            Image(systemName: "trash")
                                .font(.system(size: 15))
                                .foregroundColor(.red)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Reset All Local State")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.red)

                            Text("Clear auth + onboarding cache")
                                .font(.system(size: 13))
                                .foregroundColor(JColors.textTertiary)
                        }

                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.plain)
            }
            .background(Color.red.opacity(0.05))
            .cornerRadius(JRadius.md)
        }
        .padding(.top, JSpacing.md)
    }
    #endif
}

/// Settings row component
private struct SettingsRow: View {
    let icon: String
    let label: String
    let subtitle: String
    let showDivider: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                // Icon container
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.white)
                        .frame(width: 36, height: 36)
                        .shadow(color: .black.opacity(0.04), radius: 1, x: 0, y: 1)

                    Image(systemName: icon)
                        .font(.system(size: 15))
                        .foregroundColor(JColors.textSecondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(JColors.textPrimary)

                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(JColors.textTertiary)
                }

                Spacer()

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
                    .padding(.leading, 66)
            }
        }
    }
}

#Preview {
    NavigationStack {
        SET01SettingsHomeView()
            .environmentObject(SettingsViewModel())
    }
}
