import SwiftUI

/// About screen
struct SET09AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Logo and version
            logoSection

            // Links
            linksSection

            Spacer()

            // Footer
            footerSection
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
                Text("About")
                    .font(JTypography.titleMedium)
                    .foregroundColor(JColors.textPrimary)
            }
        }
        .navigationBarBackButtonHidden(true)
    }

    private var logoSection: some View {
        VStack(spacing: 0) {
            // App icon
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(JColors.textPrimary)
                    .frame(width: 72, height: 72)

                Text("J")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.white)
            }
            .padding(.bottom, 16)

            Text("Jones")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(JColors.textPrimary)

            Text("Version \(viewModel.appVersion) (Build \(viewModel.buildNumber))")
                .font(.system(size: 14))
                .foregroundColor(JColors.textTertiary)
                .padding(.top, 4)
        }
        .padding(.vertical, 32)
    }

    private var linksSection: some View {
        VStack(spacing: 0) {
            AboutLinkRow(
                icon: "doc.text.fill",
                label: "Terms of Service",
                showDivider: true,
                action: { openURL("https://jones.health/terms") }
            )

            AboutLinkRow(
                icon: "doc.text.fill",
                label: "Privacy Policy",
                showDivider: true,
                action: { openURL("https://jones.health/privacy") }
            )

            AboutLinkRow(
                icon: "envelope.fill",
                label: "Contact Us",
                showDivider: true,
                action: { openURL("mailto:support@jones.health") }
            )

            AboutLinkRow(
                icon: "star.fill",
                label: "Rate Jones",
                showDivider: false,
                action: { openAppStoreForRating() }
            )
        }
        .background(JColors.surfaceSecondary)
        .cornerRadius(JRadius.md)
        .padding(.horizontal, JSpacing.screenHorizontal)
    }

    private var footerSection: some View {
        VStack(spacing: 4) {
            Text("Made with care by the Jones team")
                .font(.system(size: 13))
                .foregroundColor(JColors.textTertiary)

            Text("© 2026 Jones Health, Inc.")
                .font(.system(size: 13))
                .foregroundColor(JColors.textQuaternary)
        }
        .padding(.bottom, JSpacing.screenBottom)
    }

    private func openURL(_ urlString: String) {
        if let url = URL(string: urlString) {
            UIApplication.shared.open(url)
        }
    }

    private func openAppStoreForRating() {
        // Replace with actual App Store ID
        let appStoreURL = "https://apps.apple.com/app/id123456789?action=write-review"
        openURL(appStoreURL)
    }
}

/// About link row
private struct AboutLinkRow: View {
    let icon: String
    let label: String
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
        SET09AboutView()
            .environmentObject(SettingsViewModel())
    }
}
