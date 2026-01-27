import SwiftUI

/// Connected messaging accounts screen
struct SET03ConnectedAccountsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var viewModel: SettingsViewModel
    @State private var showDisconnectConfirmation = false
    @State private var platformToDisconnect: String?

    var body: some View {
        VStack(spacing: 0) {
            // Description
            VStack(alignment: .leading) {
                Text("Connect a messaging app to chat with Jones and receive daily insights.")
                    .font(.system(size: 15))
                    .foregroundColor(JColors.textSecondary)
                    .lineSpacing(4)
            }
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.top, JSpacing.sm)
            .padding(.bottom, JSpacing.md)

            // Error message
            if let error = viewModel.linkingError {
                Text(error)
                    .font(.system(size: 14))
                    .foregroundColor(.red)
                    .padding(.horizontal, JSpacing.screenHorizontal)
                    .padding(.bottom, JSpacing.sm)
            }

            // Accounts list
            VStack(spacing: 0) {
                MessengerAccountRow(
                    icon: "paperplane.fill",
                    name: "Telegram",
                    isConnected: viewModel.isTelegramLinked,
                    username: viewModel.isTelegramLinked ? "Connected" : nil,
                    isLoading: viewModel.isLinkingMessenger || viewModel.isDisconnectingMessenger,
                    showDivider: true,
                    onConnect: {
                        Task {
                            await viewModel.connectTelegram()
                        }
                    },
                    onDisconnect: viewModel.isTelegramLinked ? {
                        platformToDisconnect = "Telegram"
                        showDisconnectConfirmation = true
                    } : nil
                )

                MessengerAccountRow(
                    icon: "message.fill",
                    name: "WhatsApp",
                    isConnected: viewModel.isWhatsAppLinked,
                    username: viewModel.isWhatsAppLinked ? "Connected" : nil,
                    isLoading: false,
                    showDivider: false,
                    onConnect: {
                        Task {
                            await viewModel.connectWhatsApp()
                        }
                    },
                    onDisconnect: viewModel.isWhatsAppLinked ? {
                        platformToDisconnect = "WhatsApp"
                        showDisconnectConfirmation = true
                    } : nil
                )
            }
            .background(JColors.surfaceSecondary)
            .cornerRadius(JRadius.md)
            .padding(.horizontal, JSpacing.screenHorizontal)
            .confirmationDialog(
                "Disconnect \(platformToDisconnect ?? "")?",
                isPresented: $showDisconnectConfirmation,
                titleVisibility: .visible
            ) {
                Button("Disconnect", role: .destructive) {
                    Task {
                        if platformToDisconnect == "Telegram" {
                            await viewModel.disconnectTelegram()
                        } else if platformToDisconnect == "WhatsApp" {
                            await viewModel.disconnectWhatsApp()
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You won't receive messages from Jones until you reconnect.")
            }

            // Tip
            HStack(spacing: 8) {
                Text("Tip:")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(JColors.textPrimary)

                Text("Connect at least one messaging app to get the full Jones experience.")
                    .font(.system(size: 14))
                    .foregroundColor(JColors.textSecondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(JColors.recoveryBg)
            .cornerRadius(JRadius.sm)
            .padding(.horizontal, JSpacing.screenHorizontal)
            .padding(.top, JSpacing.md)

            Spacer()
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
                Text("Messaging")
                    .font(JTypography.titleMedium)
                    .foregroundColor(JColors.textPrimary)
            }
        }
        .navigationBarBackButtonHidden(true)
    }
}

/// Messenger account row
private struct MessengerAccountRow: View {
    let icon: String
    let name: String
    let isConnected: Bool
    let username: String?
    let isLoading: Bool
    let showDivider: Bool
    let onConnect: () -> Void
    let onDisconnect: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                // Icon
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white)
                        .frame(width: 44, height: 44)
                        .shadow(color: .black.opacity(0.04), radius: 1, x: 0, y: 1)

                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundColor(JColors.textSecondary)
                }

                // Info
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(JColors.textPrimary)

                    if isConnected, let username = username {
                        Text(username)
                            .font(.system(size: 13))
                            .foregroundColor(JColors.statusGood)
                    } else {
                        Text("Not connected")
                            .font(.system(size: 13))
                            .foregroundColor(JColors.textTertiary)
                    }
                }

                Spacer()

                // Status indicator / Action button
                if isLoading {
                    ProgressView()
                        .frame(width: 28, height: 28)
                } else if isConnected {
                    // Connected - show disconnect button
                    Button(action: { onDisconnect?() }) {
                        ZStack {
                            Circle()
                                .fill(JColors.statusGood)
                                .frame(width: 28, height: 28)

                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }
                } else {
                    // Not connected - show connect button
                    Button(action: onConnect) {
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
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            if showDivider {
                Rectangle()
                    .fill(Color(hex: "#E8E8E8"))
                    .frame(height: 1)
                    .padding(.leading, 74)
            }
        }
    }
}

#Preview {
    NavigationStack {
        SET03ConnectedAccountsView()
            .environmentObject(SettingsViewModel())
    }
}
