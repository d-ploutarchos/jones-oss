import SwiftUI

/// Confirmation dialog modal
struct ConfirmationDialogView: View {
    let title: String
    let message: String
    var confirmLabel: String
    var cancelLabel: String
    var variant: Variant
    var onConfirm: () -> Void
    var onCancel: () -> Void

    enum Variant {
        case `default`
        case destructive
    }

    init(
        title: String = "Are you sure?",
        message: String = "This action cannot be undone.",
        confirmLabel: String = "Confirm",
        cancelLabel: String = "Cancel",
        variant: Variant = .default,
        onConfirm: @escaping () -> Void = {},
        onCancel: @escaping () -> Void = {}
    ) {
        self.title = title
        self.message = message
        self.confirmLabel = confirmLabel
        self.cancelLabel = cancelLabel
        self.variant = variant
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    var body: some View {
        ZStack {
            // Background overlay
            Color.black.opacity(0.2)
                .ignoresSafeArea()
                .onTapGesture {
                    onCancel()
                }

            // Modal content
            VStack(spacing: 0) {
                Spacer()

                VStack(spacing: 0) {
                    // Icon for destructive variant
                    if variant == .destructive {
                        ZStack {
                            Circle()
                                .fill(JColors.strainBg)
                                .frame(width: 64, height: 64)

                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 32))
                                .foregroundColor(JColors.strain)
                        }
                        .padding(.top, JSpacing.lg)
                        .padding(.bottom, JSpacing.md)
                    } else {
                        Spacer().frame(height: JSpacing.lg)
                    }

                    // Content
                    Text(title)
                        .font(JTypography.headlineMedium)
                        .foregroundColor(JColors.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 8)

                    Text(message)
                        .font(JTypography.bodyMedium)
                        .foregroundColor(JColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, JSpacing.md)
                        .padding(.bottom, JSpacing.lg)

                    // Actions
                    VStack(spacing: JSpacing.xs) {
                        Button(action: onConfirm) {
                            Text(confirmLabel)
                                .font(JTypography.labelLarge)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: JSize.buttonLarge)
                                .background(confirmButtonColor)
                                .cornerRadius(JRadius.button)
                        }

                        Button(action: onCancel) {
                            Text(cancelLabel)
                                .font(JTypography.labelMedium)
                                .foregroundColor(JColors.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                    }
                    .padding(.horizontal, JSpacing.screenHorizontal)
                    .padding(.bottom, JSpacing.lg)
                }
                .background(Color.white)
                .cornerRadius(JRadius.xl, corners: [.topLeft, .topRight])
            }
        }
    }

    private var confirmButtonColor: Color {
        switch variant {
        case .default:
            return JColors.buttonPrimaryBg
        case .destructive:
            return JColors.statusLow
        }
    }
}

#Preview("Default") {
    ConfirmationDialogView(
        title: "Save Changes?",
        message: "Your changes will be saved to your profile.",
        confirmLabel: "Save",
        cancelLabel: "Discard",
        variant: .default,
        onConfirm: {},
        onCancel: {}
    )
}

#Preview("Destructive") {
    ConfirmationDialogView(
        title: "Delete Account?",
        message: "This action cannot be undone. All your data will be permanently deleted.",
        confirmLabel: "Delete Account",
        cancelLabel: "Cancel",
        variant: .destructive,
        onConfirm: {},
        onCancel: {}
    )
}
