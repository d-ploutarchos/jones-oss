import SwiftUI
import Clerk // from local package target "Clerk"

/// Jones iOS App Entry Point
@main
struct JonesApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()
    @StateObject private var authService = AuthService()
    @StateObject private var profileService = ProfileService()
    @StateObject private var settingsViewModel = SettingsViewModel()
    @StateObject private var messagingService = MessagingService()
    @State private var clerk = Clerk.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(authService)
                .environmentObject(profileService)
                .environmentObject(settingsViewModel)
                .environment(\.clerk, clerk)
                .onAppear {
                    // Preload keyboard after window is available
                    KeyboardPreloader.shared.preload()
                }
                .task {
                    authService.configure()
                    await authService.load()

                    // Wire up settingsViewModel dependencies
                    settingsViewModel.messagingService = messagingService
                    settingsViewModel.authService = authService
                    settingsViewModel.onSignOut = {
                        print("[JonesApp] onSignOut callback triggered")
                        Task { @MainActor in
                            print("[JonesApp] Calling authService.signOut()")
                            await authService.signOut()
                            print("[JonesApp] authService.signOut() completed, isAuthenticated: \(authService.isAuthenticated)")

                            // Directly trigger logout since onChange may not fire from nested Task
                            if !authService.isAuthenticated {
                                print("[JonesApp] Directly calling appState.logout()")
                                appState.logout()
                                profileService.clearProfile()
                            }
                        }
                    }

                    // Sync auth state from Clerk to AppState and ensure profile exists
                    if authService.isAuthenticated, let user = authService.currentUser {
                        appState.setUserId(user.id)
                        await profileService.ensureProfile(
                            tokenIdentifier: user.id,
                            name: user.displayName,
                            email: user.email
                        )

                        // Update settings with profile info
                        settingsViewModel.updateFromProfile(profileService.profile)
                        settingsViewModel.profileId = profileService.profile?.id

                        // Check if onboarding was completed
                        if profileService.profile?.hasCompletedOnboarding == true {
                            appState.isOnboardingComplete = true

                            // Start real-time HealthKit sync for authenticated users who completed onboarding
                            if let profileId = profileService.profile?.id {
                                iOSSyncService.shared.startRealtimeSync(userId: profileId)
                            }
                        }
                    }
                }
                .onOpenURL { url in
                    handleDeepLink(url)
                }
                .onChange(of: authService.isAuthenticated) { _, isAuthenticated in
                    print("[JonesApp] onChange authService.isAuthenticated: \(isAuthenticated)")
                    if isAuthenticated, let user = authService.currentUser {
                        appState.setUserId(user.id)

                        // Ensure profile exists after authentication
                        Task {
                            await profileService.ensureProfile(
                                tokenIdentifier: user.id,
                                name: user.displayName,
                                email: user.email
                            )

                            // Update settings with profile info
                            await MainActor.run {
                                settingsViewModel.updateFromProfile(profileService.profile)
                                settingsViewModel.profileId = profileService.profile?.id
                            }

                            // Check if onboarding was completed
                            if profileService.profile?.hasCompletedOnboarding == true {
                                await MainActor.run {
                                    appState.isOnboardingComplete = true
                                }

                                // Start real-time HealthKit sync for authenticated users who completed onboarding
                                if let profileId = profileService.profile?.id {
                                    iOSSyncService.shared.startRealtimeSync(userId: profileId)
                                }
                            }
                        }
                    } else if !isAuthenticated {
                        // Stop real-time sync on logout
                        iOSSyncService.shared.stopRealtimeSync()
                        appState.logout()
                        profileService.clearProfile()
                    }
                }
                .onChange(of: appState.isOnboardingComplete) { _, isComplete in
                    // Start real-time sync when onboarding completes
                    if isComplete, let profileId = profileService.profile?.id {
                        iOSSyncService.shared.startRealtimeSync(userId: profileId)
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background {
                        BackgroundSyncScheduler.schedule()
                    }
                }
        }
    }

    /// Handle deep links for magic link authentication
    private func handleDeepLink(_ url: URL) {
        // Handle custom jonesapp:// deep links
        guard url.scheme == "jonesapp" else { return }

        if url.host == "auth" && url.path == "/callback" {
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let token = components.queryItems?.first(where: { $0.name == "token" })?.value {
                NotificationCenter.default.post(
                    name: .magicLinkReceived,
                    object: nil,
                    userInfo: ["token": token]
                )
            }
        }
    }
}

/// Global app state
@MainActor
class AppState: ObservableObject {
    @Published var isAuthenticated: Bool
    @Published var isOnboardingComplete: Bool
    @Published var userId: String?

    private let userDefaults = UserDefaults.standard

    init() {
        self.isAuthenticated = userDefaults.bool(forKey: "jones_authenticated")
        self.isOnboardingComplete = userDefaults.bool(forKey: "jones_onboarding_complete")
        self.userId = userDefaults.string(forKey: "jones_user_id")

        NotificationCenter.default.addObserver(
            forName: .onboardingCompleted,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isOnboardingComplete = true
        }
    }

    func setAuthenticated(_ value: Bool) {
        isAuthenticated = value
        userDefaults.set(value, forKey: "jones_authenticated")
    }

    func setUserId(_ id: String) {
        userId = id
        userDefaults.set(id, forKey: "jones_user_id")
        setAuthenticated(true)
    }

    func logout() {
        print("[AppState] logout() called")
        isAuthenticated = false
        isOnboardingComplete = false
        userId = nil
        userDefaults.removeObject(forKey: "jones_authenticated")
        userDefaults.removeObject(forKey: "jones_onboarding_complete")
        userDefaults.removeObject(forKey: "jones_user_id")
        userDefaults.removeObject(forKey: "jones_onboarding_state")

        print("[AppState] logout() completed, isAuthenticated: \(isAuthenticated)")
    }
}
