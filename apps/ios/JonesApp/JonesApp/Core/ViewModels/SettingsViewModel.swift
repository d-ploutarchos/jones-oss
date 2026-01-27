import SwiftUI

/// ViewModel for settings screens
@MainActor
class SettingsViewModel: ObservableObject {
    @Published var userName: String = ""
    @Published var userEmail: String = ""
    @Published var memberSince: String = ""

    // Connections
    @Published var connectedWearable: WearableType?
    @Published var connectedMessenger: MessengerType?
    @Published var messengerUsername: String = ""
    @Published var isTelegramLinked: Bool = false
    @Published var isWhatsAppLinked: Bool = false

    // Sync status
    @Published var lastSyncTime: String = "Never"
    @Published var isSyncing: Bool = false
    @Published var healthKitStatus: iOSHealthKitManager.AuthStatus = .unknown

    // Today's data from wearable (will be populated from Convex)
    @Published var recoveryScore: Int?
    @Published var sleepScore: Int?
    @Published var strainScore: Int?

    // Subscription
    @Published var subscriptionPlan: String = "Pro ($20/mo)"
    @Published var notificationsEnabled: Bool = true

    // App info
    var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }
    var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    // Sign out callback - set by parent view
    var onSignOut: (() -> Void)?

    // Messenger linking
    @Published var isLinkingMessenger: Bool = false
    @Published var linkingError: String?

    // Dependencies (set by parent)
    var messagingService: MessagingService?
    var profileId: String?
    var authService: AuthService?

    // Keys for UserDefaults
    private enum Keys {
        static let lastSyncTimestamp = "jones_last_sync_timestamp"
    }

    // MARK: - Computed Properties

    var isHealthKitAuthorized: Bool {
        healthKitStatus == .authorized
    }

    // MARK: - Init

    init() {
        // Load last sync time from UserDefaults
        updateLastSyncTimeDisplay()

        // Load wearable/messenger from stored onboarding state
        loadStoredPreferences()

        // Check HealthKit status
        checkHealthKitStatus()
    }

    /// Load wearable and messenger preferences from stored onboarding state
    private func loadStoredPreferences() {
        let stateKey = "jones_onboarding_state"
        if let data = UserDefaults.standard.data(forKey: stateKey),
           let state = try? JSONDecoder().decode(OnboardingState.self, from: data) {
            connectedWearable = state.wearableType
            connectedMessenger = state.messengerType
        }
    }

    // MARK: - HealthKit Status

    /// Check current HealthKit authorization status
    func checkHealthKitStatus() {
        Task {
            await iOSHealthKitManager.shared.refreshAuthorizationStatus()
            healthKitStatus = iOSHealthKitManager.shared.authorizationStatus
        }
    }

    // MARK: - Computed Properties

    /// Get display name for connected wearable
    var wearableDisplayName: String {
        connectedWearable?.displayName ?? "Apple Health"
    }

    /// Get display name for connected messenger
    var messengerDisplayName: String {
        connectedMessenger?.displayName ?? "Not connected"
    }

    /// Connection status text
    var connectionStatusText: String {
        switch healthKitStatus {
        case .authorized:
            return "Connected to Apple Health"
        case .denied:
            return "Access denied - tap to fix"
        case .notAvailable:
            return "HealthKit not available"
        case .unknown:
            return "Checking..."
        }
    }

    // MARK: - Public Methods

    /// Update user info from profile
    func updateFromProfile(_ profile: ProfileService.Profile?) {
        guard let profile = profile else { return }
        userName = profile.name
        userEmail = profile.email ?? ""

        // Format member since date
        let date = Date(timeIntervalSince1970: profile.createdAt / 1000)
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM yyyy"
        memberSince = formatter.string(from: date)

        // Update linked status
        isTelegramLinked = profile.isTelegramLinked
        isWhatsAppLinked = profile.isWhatsAppLinked
    }

    /// Update wearable and messenger from onboarding state
    func updateFromOnboardingState(_ state: OnboardingState) {
        connectedWearable = state.wearableType
        connectedMessenger = state.messengerType
    }

    /// Record a sync event (call this when data is synced)
    func recordSyncEvent() {
        let timestamp = Date().timeIntervalSince1970
        UserDefaults.standard.set(timestamp, forKey: Keys.lastSyncTimestamp)
        updateLastSyncTimeDisplay()
    }

    /// Update the last sync time display string
    private func updateLastSyncTimeDisplay() {
        let timestamp = UserDefaults.standard.double(forKey: Keys.lastSyncTimestamp)
        guard timestamp > 0 else {
            lastSyncTime = "Never"
            return
        }

        let date = Date(timeIntervalSince1970: timestamp)
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        lastSyncTime = formatter.localizedString(for: date, relativeTo: Date())
    }

    /// Force sync with HealthKit
    func forceSync() async {
        isSyncing = true

        // Trigger manual sync via iOSSyncService
        await iOSSyncService.shared.manualSync()

        // Update display
        recordSyncEvent()
        isSyncing = false
    }

    /// Refresh sync status
    func refreshSyncStatus() {
        updateLastSyncTimeDisplay()
        checkHealthKitStatus()
    }

    /// Sign out the user
    func signOut() {
        print("[SettingsViewModel] Sign out requested, onSignOut is \(onSignOut == nil ? "nil" : "set")")
        if let callback = onSignOut {
            callback()
        } else {
            print("[SettingsViewModel] ERROR: onSignOut callback not set!")
        }
    }

    /// Delete account
    func deleteAccount() {
        // In production, this would call backend to delete account
        print("Account deletion requested")
    }

    /// Open iOS Health Settings
    func openHealthSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Messenger Connection

    /// Connect Telegram account
    func connectTelegram() async {
        guard let service = messagingService, let userId = profileId else {
            print("[SettingsViewModel] Cannot connect Telegram: missing service or profileId")
            linkingError = "Unable to connect. Please try again."
            return
        }

        isLinkingMessenger = true
        linkingError = nil

        await service.connectTelegram(userId: userId)

        // Wait for linking to complete or timeout
        // The MessagingService handles polling
        for await _ in AsyncStream<Void> { continuation in
            Task {
                while service.isLinking {
                    try? await Task.sleep(nanoseconds: 500_000_000) // 0.5s
                }
                continuation.finish()
            }
        } {
            break
        }

        isLinkingMessenger = false

        switch service.linkStatus {
        case .success:
            isTelegramLinked = true
            connectedMessenger = .telegram
            print("[SettingsViewModel] Telegram connected successfully")
        case .expired:
            linkingError = "Link expired. Please try again."
        case .failed(let error):
            linkingError = error
        default:
            break
        }
    }

    /// Connect WhatsApp account
    func connectWhatsApp() async {
        // WhatsApp requires a different linking flow (QR code scanning)
        // For now, show a message that it's coming soon
        linkingError = "WhatsApp support coming soon"
    }

    /// Cancel messenger linking
    func cancelMessengerLinking() {
        messagingService?.cancelLinking()
        isLinkingMessenger = false
    }

    // MARK: - Clawdbot Connection

    @Published var isConnectingClawdbot: Bool = false
    @Published var clawdbotError: String?

    /// Connect to Clawdbot - generates token and opens Safari
    func connectClawdbot() async {
        isConnectingClawdbot = true
        clawdbotError = nil

        do {
            // Get auth token for authenticated Convex calls (uses "convex" JWT template)
            let authToken = await authService?.getConvexToken()
            print("[SettingsViewModel] Auth token: \(authToken != nil ? "present (\(authToken!.prefix(20))...)" : "nil")")
            
            // Debug: decode JWT to see issuer/audience
            if let token = authToken {
                let parts = token.split(separator: ".")
                if parts.count >= 2 {
                    var base64 = String(parts[1])
                    // Add padding if needed
                    while base64.count % 4 != 0 { base64 += "=" }
                    if let data = Data(base64Encoded: base64),
                       let json = String(data: data, encoding: .utf8) {
                        print("[SettingsViewModel] JWT payload: \(json)")
                    }
                }
            }
            
            guard let token = authToken else {
                print("[SettingsViewModel] No auth token available")
                clawdbotError = "Not authenticated. Please sign in again."
                isConnectingClawdbot = false
                return
            }
            
            // Create ConvexClient with auth
            let convexClient = ConvexClient(deploymentURL: AppConfiguration.shared.convexURL, authToken: token)
            print("[SettingsViewModel] Calling generateConnectToken...")

            // Call mutation to generate connect token
            struct GenerateTokenResult: Codable {
                let token: String
                let expiresAt: Double
            }

            let result: GenerateTokenResult = try await convexClient.mutation(
                "src/connect:generateConnectToken",
                args: [:]
            )
            print("[SettingsViewModel] Got connect token: \(result.token.prefix(10))...")

            // Open Safari to the connect page
            let connectURL = URL(string: "https://jones-connect.vercel.app/connect/\(result.token)")!

            #if os(iOS)
            await MainActor.run {
                UIApplication.shared.open(connectURL)
            }
            #endif

            print("[SettingsViewModel] Clawdbot connect URL opened: \(connectURL)")

        } catch {
            print("[SettingsViewModel] Failed to generate Clawdbot connect token: \(error)")
            print("[SettingsViewModel] Error type: \(type(of: error))")
            if let convexError = error as? ConvexClient.ConvexError {
                print("[SettingsViewModel] Convex error message: \(convexError.message)")
                clawdbotError = convexError.message
            } else {
                clawdbotError = "Failed to generate connection token: \(error.localizedDescription)"
            }
        }

        isConnectingClawdbot = false
    }

    // MARK: - Messenger Disconnection

    @Published var isDisconnectingMessenger: Bool = false

    /// Disconnect Telegram account
    func disconnectTelegram() async {
        guard let service = messagingService, let userId = profileId else {
            print("[SettingsViewModel] Cannot disconnect Telegram: missing service or profileId")
            linkingError = "Unable to disconnect. Please try again."
            return
        }

        isDisconnectingMessenger = true
        linkingError = nil

        let success = await service.unlinkMessenger(userId: userId, platform: "telegram")

        isDisconnectingMessenger = false

        if success {
            isTelegramLinked = false
            if connectedMessenger == MessengerType.telegram {
                connectedMessenger = nil
            }
            print("[SettingsViewModel] Telegram disconnected successfully")
        } else {
            linkingError = "Failed to disconnect. Please try again."
        }
    }

    /// Disconnect WhatsApp account
    func disconnectWhatsApp() async {
        guard let service = messagingService, let userId = profileId else {
            print("[SettingsViewModel] Cannot disconnect WhatsApp: missing service or profileId")
            linkingError = "Unable to disconnect. Please try again."
            return
        }

        isDisconnectingMessenger = true
        linkingError = nil

        let success = await service.unlinkMessenger(userId: userId, platform: "whatsapp")

        isDisconnectingMessenger = false

        if success {
            isWhatsAppLinked = false
            if connectedMessenger == MessengerType.whatsapp {
                connectedMessenger = nil
            }
            print("[SettingsViewModel] WhatsApp disconnected successfully")
        } else {
            linkingError = "Failed to disconnect. Please try again."
        }
    }
}
