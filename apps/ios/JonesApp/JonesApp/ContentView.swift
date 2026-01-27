import SwiftUI

/// App state enum for navigation routing
enum AppRoute {
    case splash
    case auth
    case onboarding
    case main
}

/// Root view that routes between auth, onboarding, and main app
struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var profileService: ProfileService
    @State private var currentRoute: AppRoute = .splash
    @State private var isLoadingProfile: Bool = false

    var body: some View {
        Group {
            switch currentRoute {
            case .splash:
                AUTH01SplashView(onAnimationComplete: {
                    checkAuthState()
                })
            case .auth:
                AuthFlowView(onAuthenticated: {
                    // Don't route immediately - wait for profile to be loaded
                    // The onChange handler below will route once profile state is known
                    isLoadingProfile = true
                })
            case .onboarding:
                OnboardingContainerView()
            case .main:
                MainTabView()
            }
        }
        // Show loading overlay while fetching profile after auth
        .overlay {
            if isLoadingProfile {
                ZStack {
                    Color.black.opacity(0.3)
                        .ignoresSafeArea()
                    ProgressView()
                        .scaleEffect(1.5)
                        .tint(.white)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .onboardingCompleted)) { _ in
            withAnimation(.easeInOut(duration: 0.3)) {
                currentRoute = .main
                appState.isOnboardingComplete = true
            }
        }
        .onChange(of: appState.isAuthenticated) { _, isAuthenticated in
            // Navigate to auth screen when user signs out
            print("[ContentView] onChange appState.isAuthenticated: \(isAuthenticated), currentRoute: \(currentRoute)")
            if !isAuthenticated && currentRoute == .main {
                print("[ContentView] Navigating to auth screen")
                withAnimation(.easeInOut(duration: 0.3)) {
                    currentRoute = .auth
                }
            }
        }
        // Route after profile is loaded (triggered by JonesApp.swift's profile fetch)
        .onChange(of: profileService.profile) { _, profile in
            guard isLoadingProfile else { return }

            print("[ContentView] Profile loaded, hasCompletedOnboarding: \(profile?.hasCompletedOnboarding ?? false)")
            isLoadingProfile = false

            withAnimation(.easeInOut(duration: 0.3)) {
                if profile?.hasCompletedOnboarding == true {
                    currentRoute = .main
                } else {
                    currentRoute = .onboarding
                }
            }
        }
    }

    private func checkAuthState() {
        // Check if user is authenticated
        if appState.isAuthenticated {
            // If profile is already loaded, use it to determine route
            if let profile = profileService.profile {
                print("[ContentView] checkAuthState: profile already loaded, hasCompletedOnboarding: \(profile.hasCompletedOnboarding)")
                withAnimation(.easeInOut(duration: 0.3)) {
                    if profile.hasCompletedOnboarding {
                        currentRoute = .main
                    } else {
                        currentRoute = .onboarding
                    }
                }
            } else {
                // Profile not loaded yet - wait for it (the .task in JonesApp.swift is loading it)
                print("[ContentView] checkAuthState: waiting for profile to load")
                isLoadingProfile = true

                // Safety timeout - if profile doesn't load in 5 seconds, check appState fallback
                Task {
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    await MainActor.run {
                        if isLoadingProfile {
                            print("[ContentView] checkAuthState: timeout, falling back to appState")
                            isLoadingProfile = false
                            withAnimation(.easeInOut(duration: 0.3)) {
                                if appState.isOnboardingComplete {
                                    currentRoute = .main
                                } else {
                                    currentRoute = .onboarding
                                }
                            }
                        }
                    }
                }
            }
        } else {
            withAnimation(.easeInOut(duration: 0.3)) {
                currentRoute = .auth
            }
        }
    }
}

/// Auth flow container
struct AuthFlowView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var authService: AuthService
    @State private var authStep: AuthStep = .welcome
    var onAuthenticated: () -> Void

    enum AuthStep {
        case welcome
        case email
        case codeEntry
    }

    @State private var email: String = ""

    var body: some View {
        NavigationStack {
            switch authStep {
            case .welcome:
                AUTH02WelcomeView(
                    onEmailSignIn: {
                        authStep = .email
                    },
                    onAuthSuccess: {
                        // Apple Sign-In success → persist auth and continue
                        appState.setAuthenticated(true)
                        onAuthenticated()
                    }
                )
            case .email:
                AUTH03EmailEntryView(
                    onBack: {
                        authStep = .welcome
                    },
                    onCodeSent: { enteredEmail in
                        email = enteredEmail
                        authStep = .codeEntry
                    }
                )
            case .codeEntry:
                AUTH04CheckInboxView(
                    email: email,
                    onBack: {
                        authStep = .email
                    },
                    onResend: {
                        // Resend verification code
                        try await authService.sendEmailCode(email: email)
                    },
                    onAuthenticated: {
                        // Code verified → persist auth and continue
                        appState.setAuthenticated(true)
                        onAuthenticated()
                    }
                )
            }
        }
    }
}

/// Main tab navigation after onboarding
struct MainTabView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var profileService: ProfileService
    @EnvironmentObject var settingsViewModel: SettingsViewModel
    @StateObject private var dashboardViewModel = DashboardViewModel()
    @State private var selectedTab = 0
    @State private var showMessagingSheet = false

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                TODAY01DashboardView()
            }
            .environmentObject(dashboardViewModel)
            .tabItem {
                Image(systemName: "chart.bar.fill")
                Text("Today")
            }
            .tag(0)

            NavigationStack {
                ChatLauncherView()
            }
            .environmentObject(settingsViewModel)
            .tabItem {
                Image(systemName: "message.fill")
                Text("Chat")
            }
            .tag(1)
        }
        .tint(JColors.textPrimary)
        .sheet(isPresented: $showMessagingSheet) {
            NavigationStack {
                SET03ConnectedAccountsView()
                    .environmentObject(settingsViewModel)
            }
        }
        .onChange(of: selectedTab) { _, newValue in
            if newValue == 1 {
                launchChat()
            }
        }
        .task {
            // Set user ID and fetch data when view appears
            if let profileId = profileService.profile?.id {
                dashboardViewModel.setUserId(profileId)
                await dashboardViewModel.refresh()
            }
        }
        .onChange(of: profileService.profile?.id) { _, profileId in
            if let profileId {
                dashboardViewModel.setUserId(profileId)
                Task {
                    await dashboardViewModel.refresh()
                }
            }
        }
        .onChange(of: profileService.profile) { _, profile in
            settingsViewModel.updateFromProfile(profile)
        }
    }

    private func launchChat() {
        if settingsViewModel.isTelegramLinked {
            openTelegram()
        } else {
            showMessagingSheet = true
        }

        if selectedTab != 0 {
            selectedTab = 0
        }
    }

    private func openTelegram() {
        let botUsername = AppConfiguration.shared.telegramBotUsername.replacingOccurrences(of: "@", with: "")
        if let url = URL(string: "tg://resolve?domain=\(botUsername)") {
            UIApplication.shared.open(url) { success in
                if !success {
                    if let webURL = URL(string: "https://t.me/\(botUsername)") {
                        UIApplication.shared.open(webURL)
                    }
                }
            }
        }
    }
}

private struct ChatLauncherView: View {
    var body: some View {
        Color.clear
            .ignoresSafeArea()
    }
}

// MARK: - Preview

#Preview("Splash") {
    let appState = AppState()
    let profileService = ProfileService()
    let settingsViewModel = SettingsViewModel()
    let authService = AuthService()
    return ContentView()
        .environmentObject(appState)
        .environmentObject(profileService)
        .environmentObject(settingsViewModel)
        .environmentObject(authService)
}

#Preview("Main App") {
    let appState = AppState()
    appState.isAuthenticated = true
    appState.isOnboardingComplete = true
    let profileService = ProfileService()
    let settingsViewModel = SettingsViewModel()
    let authService = AuthService()
    return ContentView()
        .environmentObject(appState)
        .environmentObject(profileService)
        .environmentObject(settingsViewModel)
        .environmentObject(authService)
}
