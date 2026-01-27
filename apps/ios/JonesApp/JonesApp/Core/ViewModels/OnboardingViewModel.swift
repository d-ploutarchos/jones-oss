import SwiftUI

/// ViewModel for onboarding flow
/// Manages navigation and state persistence
@MainActor
class OnboardingViewModel: ObservableObject {
    // MARK: - Published State

    @Published var state: OnboardingState {
        didSet { saveState() }
    }

    @Published var currentStep: OnboardingStep = .welcome
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    // MARK: - Dependencies

    /// ProfileService for syncing progress to server (set by container view)
    var profileService: ProfileService?

    // MARK: - Private

    private let userDefaults = UserDefaults.standard
    private let stateKey = "jones_onboarding_state"

    /// Debounce task for server sync - prevents OCC errors when rapidly navigating
    private var syncTask: Task<Void, Never>?

    // MARK: - Init

    init() {
        // Load saved state or create new
        if let data = userDefaults.data(forKey: stateKey),
           let saved = try? JSONDecoder().decode(OnboardingState.self, from: data) {
            self.state = saved
            self.currentStep = saved.currentStep
        } else {
            self.state = OnboardingState()
        }

        // Listen for state reset notifications (when profile is recreated)
        NotificationCenter.default.addObserver(
            forName: .onboardingStateReset,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.resetState()
        }
    }

    /// Reset state to initial values (called when backend profile is recreated)
    private func resetState() {
        print("[Onboarding] Resetting state due to profile recreation")
        state = OnboardingState()
        currentStep = .welcome
    }

    // MARK: - Navigation

    func navigateNext() {
        guard let next = currentStep.next else {
            completeOnboarding()
            return
        }

        withAnimation(.easeInOut(duration: 0.3)) {
            currentStep = next
            state.currentStep = next
        }

        // Sync progress to server (fire and forget - don't block UI)
        syncProgressToServer()
    }

    // MARK: - Server Sync

    /// Sync current progress to Convex (called after each screen)
    /// Uses debouncing to prevent OCC errors when rapidly navigating
    private func syncProgressToServer() {
        // Cancel any pending sync to avoid concurrent mutations
        syncTask?.cancel()

        // Capture current values
        let stateSnapshot = state
        let stepSnapshot = currentStep

        // Debounce: wait 300ms before syncing to coalesce rapid navigation
        syncTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000) // 300ms

            // Check if cancelled (user navigated again)
            guard !Task.isCancelled else { return }

            await profileService?.saveOnboardingProgress(state: stateSnapshot, currentStep: stepSnapshot)
        }
    }

    /// Restore progress from server (called on app launch/resume)
    /// Compares server progress with local and uses the most recent
    func restoreProgressFromServer() async {
        // Check if profile exists first
        guard let profile = await MainActor.run(body: { profileService?.profile }) else {
            print("[Onboarding] No profile yet, starting fresh")
            await MainActor.run {
                resetState()
                clearState()
            }
            return
        }

        // Check if profile has completed onboarding (if so, this shouldn't be called)
        if profile.hasCompletedOnboarding {
            print("[Onboarding] Profile has completed onboarding, skipping restore")
            return
        }

        guard let serverProgress = await profileService?.getOnboardingProgress() else {
            print("[Onboarding] No server progress found, starting fresh")
            await MainActor.run {
                resetState()
                clearState()
            }
            return
        }

        // Parse the server step
        guard let serverStep = OnboardingStep.from(progressKey: serverProgress.currentStep) else {
            print("[Onboarding] Could not parse server step: \(serverProgress.currentStep)")
            return
        }

        // Compare timestamps - use server if it's newer
        let serverUpdatedAt = serverProgress.updatedAt ?? 0
        let localData = userDefaults.data(forKey: stateKey)
        let localTimestamp: Double = localData != nil ? (userDefaults.double(forKey: "\(stateKey)_timestamp")) : 0

        // If server is newer (or local doesn't exist), restore from server
        if serverUpdatedAt > localTimestamp {
            print("[Onboarding] Restoring from server progress (step: \(serverProgress.currentStep))")

            // Build state from server progress
            var restoredState = OnboardingState()
            restoredState.currentStep = serverStep

            if let firstName = serverProgress.firstName {
                restoredState.firstName = firstName
            }
            if let sexRaw = serverProgress.biologicalSex, let sex = BiologicalSex(rawValue: sexRaw) {
                restoredState.biologicalSex = sex
            }
            if let unitRaw = serverProgress.unitSystem, let unit = UnitSystem(rawValue: unitRaw) {
                restoredState.unitSystem = unit
            }
            if let age = serverProgress.age {
                restoredState.age = age
            }
            if let height = serverProgress.heightCm {
                restoredState.heightCm = height
            }
            if let weight = serverProgress.weightKg {
                restoredState.weightKg = weight
            }
            if let goalsRaw = serverProgress.rankedGoals {
                restoredState.rankedGoals = goalsRaw.compactMap { FitnessGoal(rawValue: $0) }
            }
            if let freqRaw = serverProgress.trainingFrequency, let freq = TrainingFrequency(rawValue: freqRaw) {
                restoredState.trainingFrequency = freq
            }
            if let modsRaw = serverProgress.trainingModalities {
                restoredState.trainingModalities = Set(modsRaw.compactMap { TrainingModality(rawValue: $0) })
            }
            if let locsRaw = serverProgress.trainingLocations {
                restoredState.trainingLocations = Set(locsRaw.compactMap { TrainingLocation(rawValue: $0) })
            }
            if let wearableRaw = serverProgress.wearableType, let wearable = WearableType(rawValue: wearableRaw) {
                restoredState.wearableType = wearable
            }
            if let messengerRaw = serverProgress.messengerType, let messenger = MessengerType(rawValue: messengerRaw) {
                restoredState.messengerType = messenger
            }

            // Apply restored state
            await MainActor.run {
                self.state = restoredState
                self.currentStep = serverStep
                // Save locally so we have it cached
                self.saveState()
                // Save the timestamp for future comparisons
                userDefaults.set(serverUpdatedAt, forKey: "\(stateKey)_timestamp")
            }
        } else {
            print("[Onboarding] Local progress is newer, keeping local state")
        }
    }

    func navigateBack() {
        guard let previous = currentStep.previous else { return }
        withAnimation(.easeInOut(duration: 0.3)) {
            currentStep = previous
            state.currentStep = previous
        }
    }

    func navigateTo(_ step: OnboardingStep) {
        withAnimation(.easeInOut(duration: 0.3)) {
            currentStep = step
            state.currentStep = step
        }
    }

    // MARK: - Validation

    func canProceed(from step: OnboardingStep) -> Bool {
        switch step {
        case .welcome, .valueProposition:
            return true // Informational screens
        case .firstName:
            return !state.firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .physicalBaseline:
            return state.biologicalSex != nil
        case .unitPreference:
            return true // Always has default
        case .bodyMetrics:
            return state.age != nil && state.heightCm != nil && state.weightKg != nil
        case .goals:
            return !state.rankedGoals.isEmpty
        case .trainingFrequency:
            return state.trainingFrequency != nil
        case .trainingModalities:
            return !state.trainingModalities.isEmpty
        case .whereYouTrain:
            return !state.trainingLocations.isEmpty
        case .valueAdapts, .valueMinutes, .cliffhanger, .magicMoment, .scoreEducation:
            return true // Informational/value screens
        case .healthPermission:
            return true // HealthKit authorization handled in the view itself
        case .dataSync:
            return true // Auto-advances
        case .connectCoach:
            return state.coachConnected
        case .complete:
            return true
        }
    }

    // MARK: - State Updates

    func setFirstName(_ name: String) {
        state.firstName = name
    }

    func setBiologicalSex(_ sex: BiologicalSex) {
        state.biologicalSex = sex
    }

    func setUnitSystem(_ system: UnitSystem) {
        state.unitSystem = system
    }

    func setBodyMetrics(age: Int?, height: Double?, weight: Double?) {
        state.age = age
        state.heightCm = height
        state.weightKg = weight
    }

    func setGoals(_ goals: [FitnessGoal]) {
        state.rankedGoals = goals
    }

    func toggleGoal(_ goal: FitnessGoal) {
        if let index = state.rankedGoals.firstIndex(of: goal) {
            state.rankedGoals.remove(at: index)
        } else {
            state.rankedGoals.append(goal)
        }
    }

    func setTrainingFrequency(_ frequency: TrainingFrequency) {
        state.trainingFrequency = frequency
    }

    func toggleModality(_ modality: TrainingModality) {
        if state.trainingModalities.contains(modality) {
            state.trainingModalities.remove(modality)
        } else {
            state.trainingModalities.insert(modality)
        }
    }

    func toggleTrainingLocation(_ location: TrainingLocation) {
        if state.trainingLocations.contains(location) {
            state.trainingLocations.remove(location)
        } else {
            state.trainingLocations.insert(location)
        }
    }

    func setWearableType(_ type: WearableType) {
        state.wearableType = type
    }

    func setMessengerType(_ type: MessengerType) {
        state.messengerType = type
    }
    
    /// Mark coach as connected (Clawdbot-agnostic)
    /// Replaces messenger-specific connection logic
    func markCoachConnected() {
        state.coachConnected = true
    }

    // MARK: - Persistence

    private func saveState() {
        if let data = try? JSONEncoder().encode(state) {
            userDefaults.set(data, forKey: stateKey)
            // Save timestamp for comparing with server progress
            userDefaults.set(Date().timeIntervalSince1970 * 1000, forKey: "\(stateKey)_timestamp")
        }
    }

    func clearState() {
        state = OnboardingState()
        currentStep = .welcome
        userDefaults.removeObject(forKey: stateKey)
    }

    // MARK: - Completion

    private func completeOnboarding() {
        // Mark onboarding as complete
        userDefaults.set(true, forKey: "jones_onboarding_complete")

        // Save final state
        saveState()

        // Post notification for app to switch views
        NotificationCenter.default.post(name: .onboardingCompleted, object: nil)
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let onboardingCompleted = Notification.Name("jonesOnboardingCompleted")
    static let magicLinkReceived = Notification.Name("jonesMagicLinkReceived")
}
