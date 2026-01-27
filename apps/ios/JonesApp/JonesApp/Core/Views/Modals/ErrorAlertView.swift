import SwiftUI

/// Error alert modal
struct ErrorAlertView: View {
    let title: String
    let message: String
    var onDismiss: () -> Void = {}
    var onRetry: (() -> Void)?

    init(
        title: String = "Something went wrong",
        message: String = "We couldn't complete your request. Please try again.",
        onDismiss: @escaping () -> Void = {},
        onRetry: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.onDismiss = onDismiss
        self.onRetry = onRetry
    }

    var body: some View {
        ZStack {
            // Background overlay
            Color.black.opacity(0.2)
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }

            // Modal content
            VStack(spacing: 0) {
                Spacer()

                VStack(spacing: 0) {
                    // Close button
                    HStack {
                        Spacer()
                        Button(action: onDismiss) {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(JColors.textTertiary)
                                .frame(width: 32, height: 32)
                        }
                    }
                    .padding(.trailing, 8)
                    .padding(.top, 8)

                    // Icon
                    ZStack {
                        Circle()
                            .fill(JColors.strainBg)
                            .frame(width: 64, height: 64)

                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 32))
                            .foregroundColor(JColors.strain)
                    }
                    .padding(.bottom, JSpacing.md)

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
                        if let onRetry = onRetry {
                            JButton(
                                title: "Try Again",
                                action: onRetry
                            )
                        }

                        Button(action: onDismiss) {
                            Text("Dismiss")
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
}

/// Corner radius modifier for specific corners
extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

/// Rounded corner shape for specific corners
struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

#Preview {
    ErrorAlertView(
        title: "Connection Failed",
        message: "Unable to connect to your wearable. Please check your Bluetooth settings.",
        onDismiss: {},
        onRetry: {}
    )
}
