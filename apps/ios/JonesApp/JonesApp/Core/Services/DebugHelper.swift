import Foundation

#if DEBUG
/// Debug utilities for testing - only available in DEBUG builds
@MainActor
enum DebugHelper {

    /// Clear all local state and force a complete reset
    /// Use this after deleting Clerk user + Convex profile externally
    static func resetAllLocalState() {
        print("[DEBUG] Resetting all local state...")

        let userDefaults = UserDefaults.standard

        // Clear auth state
        userDefaults.removeObject(forKey: "jones_authenticated")
        userDefaults.removeObject(forKey: "jones_user_id")

        // Clear onboarding state
        userDefaults.removeObject(forKey: "jones_onboarding_complete")
        userDefaults.removeObject(forKey: "jones_onboarding_state")
        userDefaults.removeObject(forKey: "jones_onboarding_state_timestamp")

        // Sync to disk immediately
        userDefaults.synchronize()

        print("[DEBUG] All local state cleared. Restart the app to see Apple Sign In.")
    }
}
#endif
