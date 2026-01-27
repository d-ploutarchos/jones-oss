import Foundation

/// Manages user profiles in Convex backend
@MainActor
final class ProfileService: ObservableObject {

    // MARK: - Published State

    @Published private(set) var profile: Profile?
    @Published private(set) var isLoading = false
    @Published private(set) var error: String?

    // MARK: - Private

    private let convexClient: ConvexClient
    private let configuration: AppConfiguration

    // MARK: - Types

    struct Profile: Codable, Equatable {
        let id: String
        let tokenIdentifier: String
        let name: String
        let email: String?
        let timezone: String
        let units: String
        let primaryGoal: String?
        let telegramChatId: String?
        let whatsappPhoneNumber: String?
        let onboardingCompletedAt: Double?
        let createdAt: Double

        enum CodingKeys: String, CodingKey {
            case id = "_id"
            case tokenIdentifier
            case name
            case email
            case timezone
            case units
            case primaryGoal
            case telegramChatId
            case whatsappPhoneNumber
            case onboardingCompletedAt
            case createdAt
        }

        var hasCompletedOnboarding: Bool {
            onboardingCompletedAt != nil
        }

        var isTelegramLinked: Bool {
            telegramChatId != nil && !telegramChatId!.isEmpty
        }

        var isWhatsAppLinked: Bool {
            whatsappPhoneNumber != nil && !whatsappPhoneNumber!.isEmpty
        }
    }

    struct CreateProfileResult: Codable {
        let profileId: String
        let created: Bool
    }

    struct OnboardingProgress: Codable {
        let currentStep: String
        let firstName: String?
        let biologicalSex: String?
        let unitSystem: String?
        let age: Int?
        let heightCm: Double?
        let weightKg: Double?
        let rankedGoals: [String]?
        let trainingFrequency: String?
        let trainingModalities: [String]?
        let trainingLocations: [String]?
        let wearableType: String?
        let messengerType: String?
        let updatedAt: Double?
    }

    struct SaveProgressResult: Codable {
        let success: Bool
    }

    // MARK: - Magic Moment Types

    struct MagicMomentAnalysis: Codable {
        let status: String  // "pending" | "ready" | "insufficient" | "failed"
        let metrics: MagicMomentMetrics?
        let insights: MagicMomentInsights?
        let generatedAt: Double?
        let model: String?
        let claudeRequestMs: Double?
    }

    struct MagicMomentMetrics: Codable {
        let dataWindowDays: Double
        let workoutCount: Double
        let avgWorkoutsPerWeek: Double
        let dominantWorkoutType: String?
        let avgSleepMinutes: Double?  // Optional - may have no sleep data
        let avgWeekdaySleepMinutes: Double?
        let avgWeekendSleepMinutes: Double?
        let avgRecoveryScore: Double?
        let avgStrainScore: Double?
        let avgHRV: Double?
    }

    struct MagicMomentInsights: Codable {
        let training: InsightCard
        let recovery: InsightCard
        let sleep: InsightCard
        let wow: WowInsight?
        let generatedBy: String?  // "claude" | "fallback"
    }

    struct InsightCard: Codable {
        let headline: String
        let subtext: String
    }

    struct WowInsight: Codable {
        let headline: String
        let followup: String
    }

    // MARK: - Init

    init(convexClient: ConvexClient? = nil, configuration: AppConfiguration = .shared) {
        self.configuration = configuration
        self.convexClient = convexClient ?? ConvexClient(deploymentURL: configuration.convexURL)
    }

    // MARK: - Public Methods

    /// Fetch or create a profile for the authenticated user
    func ensureProfile(tokenIdentifier: String, name: String, email: String?) async {
        isLoading = true
        error = nil

        do {
            // First, try to fetch existing profile (can return null)
            let existingProfile: Profile? = try await convexClient.queryOptional(
                "src/profiles:getByToken",
                args: ["tokenIdentifier": tokenIdentifier]
            )

            if let existingProfile = existingProfile {
                self.profile = existingProfile
                isLoading = false
                print("[ProfileService] Found existing profile: \(existingProfile.id)")
                return
            }

            print("[ProfileService] No existing profile found, creating new one")

            // No existing profile, create a new one
            let result: CreateProfileResult = try await convexClient.mutation(
                "src/profiles:create",
                args: [
                    "tokenIdentifier": tokenIdentifier,
                    "name": name,
                    "email": email as Any,
                    "timezone": TimeZone.current.identifier,
                    "units": "metric"
                ]
            )

            print("[ProfileService] Created new profile: \(result.profileId), new: \(result.created)")

            // If this is a brand new profile, clear any stale local onboarding state
            if result.created {
                clearLocalOnboardingState()
            }

            // Fetch the created profile
            let newProfile: Profile? = try await convexClient.queryOptional(
                "src/profiles:get",
                args: ["userId": result.profileId]
            )

            if let newProfile = newProfile {
                self.profile = newProfile
                print("[ProfileService] Fetched new profile successfully")
            } else {
                print("[ProfileService] Warning: Could not fetch newly created profile")
            }

            isLoading = false

        } catch {
            print("[ProfileService] Error ensuring profile: \(error)")
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    /// Fetch profile by ID
    func fetchProfile(userId: String) async {
        isLoading = true
        error = nil

        do {
            let fetchedProfile: Profile? = try await convexClient.queryOptional(
                "src/profiles:get",
                args: ["userId": userId]
            )
            self.profile = fetchedProfile
            isLoading = false
        } catch {
            print("[ProfileService] Error fetching profile: \(error)")
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    /// Clear the current profile (on logout)
    func clearProfile() {
        profile = nil
        error = nil
    }

    // MARK: - Onboarding Progress

    /// Save onboarding progress incrementally (called after each screen)
    func saveOnboardingProgress(state: OnboardingState, currentStep: OnboardingStep) async {
        guard let profileId = profile?.id else {
            print("[ProfileService] Cannot save progress: no profile")
            return
        }

        // Build progress object with current data
        var progress: [String: Any] = [
            "currentStep": currentStep.progressKey
        ]

        // Add all collected data so far
        if !state.firstName.isEmpty {
            progress["firstName"] = state.firstName
        }
        if let sex = state.biologicalSex {
            progress["biologicalSex"] = sex.rawValue
        }
        progress["unitSystem"] = state.unitSystem.rawValue
        if let age = state.age {
            progress["age"] = age
        }
        if let height = state.heightCm {
            progress["heightCm"] = height
        }
        if let weight = state.weightKg {
            progress["weightKg"] = weight
        }
        if !state.rankedGoals.isEmpty {
            progress["rankedGoals"] = state.rankedGoals.map { $0.rawValue }
        }
        if let frequency = state.trainingFrequency {
            progress["trainingFrequency"] = frequency.rawValue
        }
        if !state.trainingModalities.isEmpty {
            progress["trainingModalities"] = Array(state.trainingModalities).map { $0.rawValue }
        }
        if !state.trainingLocations.isEmpty {
            progress["trainingLocations"] = Array(state.trainingLocations).map { $0.rawValue }
        }
        if let wearable = state.wearableType {
            progress["wearableType"] = wearable.rawValue
        }
        if let messenger = state.messengerType {
            progress["messengerType"] = messenger.rawValue
        }

        do {
            let _: SaveProgressResult = try await convexClient.mutation(
                "src/profiles:updateOnboardingProgress",
                args: [
                    "userId": profileId,
                    "progress": progress
                ]
            )
            print("[ProfileService] Saved onboarding progress at step: \(currentStep.progressKey)")
        } catch {
            print("[ProfileService] Error saving onboarding progress: \(error)")
            // Don't set error state - this is a background save, don't block the user
        }
    }

    /// Fetch onboarding progress from server (for resuming on different device)
    func getOnboardingProgress() async -> OnboardingProgress? {
        guard let profileId = profile?.id else {
            print("[ProfileService] Cannot get progress: no profile")
            return nil
        }

        do {
            let progress: OnboardingProgress? = try await convexClient.queryOptional(
                "src/profiles:getOnboardingProgress",
                args: ["userId": profileId]
            )
            if let progress = progress {
                print("[ProfileService] Found onboarding progress at step: \(progress.currentStep)")
            }
            return progress
        } catch {
            print("[ProfileService] Error fetching onboarding progress: \(error)")
            return nil
        }
    }

    /// Complete onboarding with all collected data
    func completeOnboarding(state: OnboardingState) async -> Bool {
        guard let profileId = profile?.id else {
            error = "No profile found"
            return false
        }

        do {
            var args: [String: Any] = ["userId": profileId]

            // Body metrics
            if let sex = state.biologicalSex {
                args["biologicalSex"] = sex.rawValue
            }
            if let age = state.age {
                args["age"] = age
            }
            if let height = state.heightCm {
                args["heightCm"] = height
            }
            if let weight = state.weightKg {
                args["weightKg"] = weight
            }

            // Goals - use first ranked goal as primary
            if let primaryGoal = state.rankedGoals.first {
                args["primaryGoal"] = primaryGoal.rawValue
            }
            // All goals as array
            if !state.rankedGoals.isEmpty {
                args["goals"] = state.rankedGoals.map { $0.rawValue }
            }

            // Training preferences
            if let frequency = state.trainingFrequency {
                args["trainingFrequency"] = frequency.rawValue
            }
            if !state.trainingModalities.isEmpty {
                args["trainingModalities"] = Array(state.trainingModalities).map { $0.rawValue }
            }
            if !state.trainingLocations.isEmpty {
                args["trainingLocations"] = Array(state.trainingLocations).map { $0.rawValue }
            }

            // Connections
            if let wearable = state.wearableType {
                args["wearableType"] = wearable.rawValue
            }
            if let messenger = state.messengerType {
                args["messengerType"] = messenger.rawValue
            }

            print("[ProfileService] Completing onboarding with args: \(args)")
            try await convexClient.mutation("src/profiles:completeOnboarding", args: args)

            // Refresh profile
            await fetchProfile(userId: profileId)

            print("[ProfileService] Onboarding completed successfully")
            return true
        } catch {
            print("[ProfileService] Error completing onboarding: \(error)")
            self.error = error.localizedDescription
            return false
        }
    }

    /// Record user activity (for engagement tracking)
    func recordActivity(type: String) async {
        guard let profileId = profile?.id else { return }

        do {
            try await convexClient.mutation(
                "src/profiles:recordActivity",
                args: [
                    "userId": profileId,
                    "activityType": type
                ]
            )
        } catch {
            print("[ProfileService] Error recording activity: \(error)")
        }
    }

    // MARK: - Magic Moment Analysis

    /// Get the Magic Moment analysis for onboarding
    /// Returns nil if analysis hasn't been generated yet
    func getMagicMomentAnalysis() async -> MagicMomentAnalysis? {
        guard let profileId = profile?.id else {
            print("[ProfileService] Cannot get magic moment: no profile")
            return nil
        }

        do {
            let analysis: MagicMomentAnalysis? = try await convexClient.queryOptional(
                "src/magicMoment:getMagicMomentAnalysis",
                args: ["userId": profileId]
            )
            return analysis
        } catch {
            print("[ProfileService] Error fetching magic moment analysis: \(error)")
            return nil
        }
    }

    /// Retrigger Magic Moment analysis if it failed or is stuck pending
    /// Note: Backend allows retrigger for "pending" and "failed" status only
    /// (not for "ready" or "insufficient" which are final success states)
    func retriggerMagicMomentAnalysis() async {
        guard let profileId = profile?.id else {
            print("[ProfileService] Cannot retrigger magic moment: no profile")
            return
        }

        do {
            let _: TriggerResult = try await convexClient.mutation(
                "src/magicMoment:triggerMagicMomentAnalysis",
                args: ["userId": profileId]
            )
            print("[ProfileService] Magic moment analysis retriggered")
        } catch {
            print("[ProfileService] Error retriggering magic moment: \(error)")
        }
    }

    private struct TriggerResult: Codable {
        let triggered: Bool
    }

    // MARK: - Local State Management

    /// Clear local onboarding state (called when a new profile is created)
    /// This ensures users start fresh if their backend profile was deleted
    private func clearLocalOnboardingState() {
        let stateKey = "jones_onboarding_state"
        UserDefaults.standard.removeObject(forKey: stateKey)
        UserDefaults.standard.removeObject(forKey: "\(stateKey)_timestamp")
        UserDefaults.standard.removeObject(forKey: "jones_onboarding_complete")
        print("[ProfileService] Cleared local onboarding state for fresh start")

        // Notify the app to reset onboarding state
        NotificationCenter.default.post(name: .onboardingStateReset, object: nil)
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let onboardingStateReset = Notification.Name("jonesOnboardingStateReset")
}
