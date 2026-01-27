import UIKit

/// Preloads the iOS keyboard to avoid lag on first text field focus
/// iOS lazily loads the keyboard framework, which can cause 1-2 second delays
/// on real devices when a TextField first gains focus
final class KeyboardPreloader {
    static let shared = KeyboardPreloader()

    private var hasPreloaded = false

    private init() {}

    /// Call this early in app launch to preload the keyboard
    /// This uses a hidden text field that briefly becomes first responder
    func preload() {
        guard !hasPreloaded else { return }
        hasPreloaded = true

        // Delay slightly to ensure UIKit is fully set up
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.performPreload()
        }
    }

    private func performPreload() {
        // Get the key window scene
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let keyWindow = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first else {
            print("[KeyboardPreloader] No window available")
            return
        }

        // Create a tiny, transparent text field
        let textField = UITextField(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        textField.alpha = 0.01 // Nearly invisible but not hidden (hidden views don't trigger keyboard)
        textField.autocorrectionType = .no
        textField.spellCheckingType = .no
        textField.keyboardType = .default

        // Add to the key window
        keyWindow.addSubview(textField)

        // Become first responder to trigger keyboard loading
        let didBecomeFirstResponder = textField.becomeFirstResponder()
        print("[KeyboardPreloader] becomeFirstResponder: \(didBecomeFirstResponder)")

        // Keep keyboard active long enough to fully load (1 second)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            textField.resignFirstResponder()
            textField.removeFromSuperview()
            print("[KeyboardPreloader] Cleanup complete")
        }
    }
}
