import SwiftUI

/// Underline-style text field for onboarding screens
/// Matches design-preview/src/components/screens/onboarding/ONB03FirstName.tsx
struct JUnderlineTextField: View {
    @Binding var text: String
    var placeholder: String = ""
    var keyboardType: UIKeyboardType = .default
    var textAlignment: TextAlignment = .center
    var maxWidth: CGFloat = 280
    var autoFocus: Bool = false

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            TextField(placeholder, text: $text)
                .font(JTypography.underlineInput)
                .foregroundColor(JColors.textPrimary)
                .multilineTextAlignment(textAlignment)
                .keyboardType(keyboardType)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .focused($isFocused)
                .padding(.vertical, 12)
                .frame(maxWidth: maxWidth)

            Rectangle()
                .fill(isFocused ? JColors.textPrimary : JColors.inputBorder)
                .frame(height: 1)
                .frame(maxWidth: maxWidth)
                .animation(.easeInOut(duration: 0.2), value: isFocused)
        }
        .onAppear {
            // Delay auto-focus to let the view hierarchy stabilize
            // Prevents RTIInputSystemClient sessionID errors on real devices
            if autoFocus {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    isFocused = true
                }
            }
        }
    }
}

/// Filled-style input for forms
/// Matches design-preview/src/components/ui/Input.tsx
struct JTextField: View {
    @Binding var text: String
    var placeholder: String = ""
    var label: String? = nil
    var suffix: String? = nil
    var keyboardType: UIKeyboardType = .default
    var isDisabled: Bool = false

    @FocusState private var isFocused: Bool
    @State private var isReady = false

    var body: some View {
        VStack(alignment: .leading, spacing: JSpacing.inputLabelGap) {
            if let label = label {
                Text(label)
                    .font(JTypography.inputLabel)
                    .foregroundColor(JColors.textSecondary)
            }

            HStack {
                TextField(placeholder, text: $text)
                    .font(JTypography.inputText)
                    .foregroundColor(JColors.textPrimary)
                    .keyboardType(keyboardType)
                    .focused($isFocused)
                    .disabled(isDisabled || !isReady)

                if let suffix = suffix {
                    Text(suffix)
                        .font(JTypography.inputText)
                        .foregroundColor(JColors.textSecondary)
                }
            }
            .padding(.horizontal, JSpacing.md)
            .frame(height: JSizes.inputHeight)
            .background(JColors.inputBg)
            .cornerRadius(JRadius.input)
            .overlay(
                RoundedRectangle(cornerRadius: JRadius.input)
                    .stroke(
                        isFocused ? JColors.inputFocusBorder : Color.clear,
                        lineWidth: 2
                    )
            )
            .opacity(isDisabled ? 0.5 : 1)
        }
        .animation(.easeInOut(duration: 0.2), value: isFocused)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isReady = true
            }
        }
    }
}

/// Number input field with optional suffix
struct JNumberField: View {
    @Binding var value: String
    var placeholder: String = ""
    var label: String? = nil
    var suffix: String? = nil
    var autoFocus: Bool = false

    @FocusState private var isFocused: Bool
    @State private var isReady = false

    var body: some View {
        VStack(alignment: .leading, spacing: JSpacing.inputLabelGap) {
            if let label = label {
                Text(label)
                    .font(JTypography.inputLabel)
                    .foregroundColor(JColors.textSecondary)
            }

            HStack {
                TextField(placeholder, text: $value)
                    .font(JTypography.inputText)
                    .foregroundColor(JColors.textPrimary)
                    .keyboardType(.numberPad)
                    .focused($isFocused)
                    .disabled(!isReady)

                if let suffix = suffix {
                    Text(suffix)
                        .font(JTypography.inputText)
                        .foregroundColor(JColors.textSecondary)
                }
            }
            .padding(.horizontal, JSpacing.md)
            .frame(height: JSizes.inputHeight)
            .background(JColors.inputBg)
            .cornerRadius(JRadius.input)
            .overlay(
                RoundedRectangle(cornerRadius: JRadius.input)
                    .stroke(
                        isFocused ? JColors.inputFocusBorder : Color.clear,
                        lineWidth: 2
                    )
            )
        }
        .animation(.easeInOut(duration: 0.2), value: isFocused)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isReady = true
            }
            if autoFocus {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    isFocused = true
                }
            }
        }
    }
}

// MARK: - Preview

#Preview("Underline TextField") {
    VStack(spacing: 32) {
        JUnderlineTextField(
            text: .constant(""),
            placeholder: "(e.g. John)"
        )
        JUnderlineTextField(
            text: .constant("John"),
            placeholder: "(e.g. John)"
        )
    }
    .padding(24)
}

#Preview("Filled TextField") {
    VStack(spacing: 16) {
        JTextField(
            text: .constant(""),
            placeholder: "Enter your email",
            label: "Email"
        )
        JTextField(
            text: .constant("john@example.com"),
            placeholder: "Enter your email",
            label: "Email"
        )
        JNumberField(
            value: .constant(""),
            placeholder: "0",
            label: "Age",
            suffix: "years"
        )
        JNumberField(
            value: .constant("180"),
            placeholder: "0",
            label: "Height",
            suffix: "cm"
        )
    }
    .padding(24)
}
