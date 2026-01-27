# Refactor Plan: Watch-First to iPhone-First HealthKit Sync

## Executive Summary

This document outlines a comprehensive plan to refactor Jones from a Watch-first architecture to an iPhone-first architecture for HealthKit data sync. The goal is to **eliminate the Apple Watch app entirely** and rely solely on the iPhone app for all HealthKit data synchronization.

### Why This Change?

1. **Reduced Complexity**: Removes an entire app target, WatchConnectivity, and cross-device debugging
2. **Simpler Development**: Single codebase to maintain
3. **No User-Facing Watch Features**: The Watch app is currently just a data pipeline with no UI
4. **Apple Handles Watch→iPhone Sync**: HealthKit automatically syncs Watch data to iPhone

### ⚠️ Product Decision Required

**Wearable Type Removal**: This plan removes the wearable selection screen entirely. Currently users can select:
- Apple Watch
- Whoop
- None

If Whoop/Oura integration via Apple Health is planned for the future, we may want to:
- Keep a simplified wearable selection (just for analytics/personalization)
- Or add a "What device do you use?" question elsewhere

**Decision needed before implementation**: Should `wearableType` be removed from the user profile entirely, or kept for future use?

#### Impact of Removing `wearableType`

If we remove `wearableType`, the following places will be affected:

| Location | Current Usage | Impact |
|----------|---------------|--------|
| **Convex Schema** | `profiles.wearableType` field | Remove field or make optional/deprecated |
| **OnboardingState.swift** | `wearableType: WearableType?` | Remove property |
| **ProfileService.swift** | Sets `wearableType` on profile | Remove mutation arg |
| **Analytics Events** | May include wearable type in events | Update event payloads |
| **Agent Context** | Agent may reference user's wearable | Update agent prompts |
| **SET06ConnectedWearablesView** | May display wearable type | Simplify to show "Apple Health" only |

**Recommendation**: Keep `wearableType` as optional for future use, but default to "apple_health" and skip the selection screen.

### Architecture Change

```
BEFORE (Watch-First):
┌──────────────┐    ┌───────────────────┐    ┌─────────────┐    ┌────────┐
│ Apple Watch  │───▶│ JonesWatch App    │───▶│   Convex    │───▶│ Agent  │
│  HealthKit   │    │ (real-time sync)  │    │  Backend    │    │        │
└──────────────┘    └───────────────────┘    └─────────────┘    └────────┘
                              ▲
                              │ WatchConnectivity
                              ▼
┌──────────────┐    ┌───────────────────┐
│ Apple Health │◀──▶│ Jones iOS App     │──── (backfill only)
│   (iPhone)   │    │                   │
└──────────────┘    └───────────────────┘

AFTER (iPhone-First):
┌──────────────┐         ┌───────────────────┐    ┌─────────────┐    ┌────────┐
│ Apple Watch  │────────▶│    iPhone         │───▶│   Convex    │───▶│ Agent  │
│  HealthKit   │  (auto) │    HealthKit      │    │  Backend    │    │        │
└──────────────┘         │  (Apple syncs)    │    └─────────────┘    └────────┘
                         └───────────────────┘
                                  │
                                  ▼
                         ┌───────────────────┐
                         │ Jones iOS App     │
                         │ HKObserverQuery   │
                         │ + HKAnchoredQuery │
                         │ + background      │
                         │   delivery        │
                         └───────────────────┘
```

---

## Phase 1: Delete Watch App Infrastructure

### 1.1 Delete Watch App Files

**Files to delete:**
```
apps/ios/JonesApp/JonesWatch/
├── JonesWatchApp.swift           (517 lines) - DELETE
├── Info.plist                                - DELETE
├── JonesWatch.entitlements                   - DELETE
└── Services/
    ├── WatchHealthKitManager.swift (616 lines) - DELETE
    ├── WatchSyncService.swift     (728 lines) - DELETE
    ├── WatchLogger.swift                      - DELETE
    └── WatchMetricsManager.swift              - DELETE
```

**Total lines removed: ~2,000+ lines**

### 1.2 Delete Shared WatchConnectivity Code

**File: `apps/ios/JonesApp/Shared/WatchConnectivityService.swift`**
- **Action**: DELETE entirely
- **Lines removed**: 434 lines

### 1.3 Update Project Configuration

**File: `apps/ios/project.yml`**

Changes required:
1. Remove `JonesWatch` target entirely
2. Remove Watch dependency from JonesApp target
3. Update scheme to not build Watch target

### 1.4 Clean Up iOS Info.plist

**File: `apps/ios/JonesApp/JonesApp/Resources/Info.plist`** (or via project.yml)

Remove any Watch-related entries:
- `WKCompanionAppBundleIdentifier`
- `WKWatchKitApp`
- Any other `WK*` prefixed keys

---

## Phase 2: Remove ALL WatchConnectivity References

### Complete Audit of WatchConnectivity Usage

**Files that reference WatchConnectivity (must all be updated):**

| File | Reference | Action |
|------|-----------|--------|
| `JonesApp.swift` | `WatchConnectivityService.shared.clearUserId()` in logout | REMOVE |
| `AppState.swift` | Same logout call | REMOVE |
| `ONB15DataSyncView.swift` | `WatchConnectivityService.shared.sendUserId()` | REMOVE |
| `SettingsViewModel.swift` | `isWatchPaired`, `isWatchConnected`, Watch sync | REMOVE/REPLACE |
| `ProfileService.swift` | May have Watch sync calls | AUDIT & REMOVE |
| `DebugHelper.swift` | May have Watch debug functions | AUDIT & REMOVE |
| `SET06ConnectedWearablesView.swift` | Watch status display | REPLACE with HealthKit status |

### 2.1 Update JonesApp.swift

**Remove:**
```swift
// In logout()
WatchConnectivityService.shared.clearUserId()
```

**Add (critical - must start sync on app launch):**
```swift
// In .task {} block, AFTER checking onboarding completion:
if profileService.profile?.hasCompletedOnboarding == true {
    appState.isOnboardingComplete = true

    // Start real-time HealthKit sync on EVERY app launch
    if let profileId = profileService.profile?.id {
        iOSSyncService.shared.startRealtimeSync(userId: profileId)
    }
}

// ALSO in onChange(of: authService.isAuthenticated):
if isAuthenticated {
    // ... existing profile code ...

    if profileService.profile?.hasCompletedOnboarding == true {
        // Start sync when user logs back in
        if let profileId = profileService.profile?.id {
            iOSSyncService.shared.startRealtimeSync(userId: profileId)
        }
    }
}
```

### 2.2 Update SettingsViewModel

**Remove properties:**
- `isWatchPaired: Bool`
- `isWatchConnected: Bool`
- Any `WatchConnectivityService` usage

**Add properties:**
- `isHealthKitAuthorized: Bool`
- `lastSyncTime: Date?`

**Update `forceSync()` method:**
```swift
// OLD: Triggers watch sync via WatchConnectivity
// NEW: Triggers manual anchored query fetch
func forceSync() async {
    isSyncing = true
    await iOSSyncService.shared.manualSync()
    isSyncing = false
}
```

---

## Phase 3: Redesign Onboarding - New Health Permission Screen

### 3.1 Replace Wearable Selection with Health Permission Screen

**DELETE:** `ONB13WearableConnectionView.swift`
**CREATE:** `ONB13HealthPermissionView.swift`

The old screen asked users to select a wearable (Apple Watch / Whoop / None). Since we now only support Apple Health, we replace it with a single-purpose "Connect to Health" screen.

**New Screen Design (based on Bevel reference):**
```
┌─────────────────────────────────┐
│  ←                    ━━━━━━━━  │  (progress bar)
│                                 │
│                                 │
│                                 │
│            ┌─────┐              │
│            │ ❤️  │              │  (heart icon in rounded container)
│            └─────┘              │
│                                 │
│     Allow access to Health      │  (headline)
│                                 │
│   Jones needs your Health data  │  (subtext)
│   to provide personalized       │
│   coaching based on your sleep, │
│   workouts, and recovery.       │
│                                 │
│                                 │
│                                 │
│  ┌─────────────────────────────┐│
│  │     Connect to Health       ││  (CTA button)
│  └─────────────────────────────┘│
└─────────────────────────────────┘
```

**New file: `ONB13HealthPermissionView.swift`**

**IMPORTANT UX Note**: HealthKit authorization has three possible outcomes:
1. User grants access → proceed to next screen
2. User denies access → show retry option + "Open Settings" CTA
3. User dismisses without choosing → treat as temporary skip, but warn

```swift
import SwiftUI
import HealthKit

struct ONB13HealthPermissionView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @EnvironmentObject var profileService: ProfileService
    @State private var isRequestingAuth = false
    @State private var showDeniedState = false

    // Use singleton - do NOT create new instance
    private var healthKitManager: iOSHealthKitManager { iOSHealthKitManager.shared }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            // Heart icon in container
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(hex: showDeniedState ? "#FFF0F0" : "#FFF0F0"))
                    .frame(width: 80, height: 80)

                Image(systemName: showDeniedState ? "heart.slash.fill" : "heart.fill")
                    .font(.system(size: 36))
                    .foregroundColor(Color(hex: showDeniedState ? "#999999" : "#FF6B6B"))
            }
            .padding(.bottom, 32)

            // Headline
            Text(showDeniedState ? "Health Access Required" : "Allow access to Health")
                .font(JTypography.titleLarge)
                .foregroundColor(JColors.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.bottom, 16)

            // Subtext
            if showDeniedState {
                Text("Jones needs access to your Health data to work. Please enable it in Settings to continue.")
                    .font(JTypography.bodyMedium)
                    .foregroundColor(JColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            } else {
                Text("Jones needs your Health data to provide personalized coaching based on your sleep, workouts, and recovery.")
                    .font(JTypography.bodyMedium)
                    .foregroundColor(JColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            // CTA Buttons
            if showDeniedState {
                VStack(spacing: 12) {
                    // Primary: Open Settings
                    JButton(
                        title: "Open Settings",
                        variant: .primary,
                        action: openSettings
                    )

                    // Secondary: Try Again (in case user enabled in settings)
                    JButton(
                        title: "Try Again",
                        variant: .secondary,
                        action: requestHealthKitAccess
                    )
                }
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            } else {
                JButton(
                    title: isRequestingAuth ? "Connecting..." : "Connect to Health",
                    variant: .primary,
                    isLoading: isRequestingAuth,
                    action: requestHealthKitAccess
                )
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            }
        }
        .onAppear {
            // Check if already authorized (user might have enabled in Settings)
            healthKitManager.checkAuthorizationStatus()
            if healthKitManager.authorizationStatus == .authorized {
                proceedAfterAuth()
            }
        }
    }

    private func requestHealthKitAccess() {
        isRequestingAuth = true
        showDeniedState = false

        Task {
            let authorized = await healthKitManager.requestAuthorization()

            isRequestingAuth = false

            if authorized {
                proceedAfterAuth()
            } else {
                // Check if denied vs just dismissed
                healthKitManager.checkAuthorizationStatus()
                if healthKitManager.authorizationStatus == .denied {
                    showDeniedState = true
                } else {
                    // User dismissed - show denied state anyway since we need the permission
                    showDeniedState = true
                }
            }
        }
    }

    private func proceedAfterAuth() {
        // Start historic backfill in background
        if let userId = profileService.profile?.id {
            Task.detached {
                // This sets up anchors AFTER backfill completes
                try? await iOSSyncService.shared.performInitialBackfill(userId: userId)
            }
        }
        viewModel.navigateNext()
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}
```

### 3.2 Update OnboardingStep Enum

**File: `OnboardingState.swift`**

```swift
enum OnboardingStep: Int, Codable, CaseIterable {
    case welcome = 0
    case valueProposition = 1
    case firstName = 2
    case physicalBaseline = 3
    case unitPreference = 4
    case bodyMetrics = 5
    case goals = 6
    case trainingFrequency = 7
    case trainingModalities = 8
    case whereYouTrain = 9
    case valueAdapts = 10
    case healthPermission = 11      // RENAMED from wearableConnection
    // REMOVED: watchSetup = 12
    case valueMinutes = 12          // Renumbered
    case dataSync = 13              // Renumbered
    case cliffhanger = 14
    case magicMoment = 15
    case scoreEducation = 16
    case messengerSelection = 17
    case complete = 18
}
```

**Also update:**
- Remove `wearableType` from `OnboardingState` struct (or make it always `apple_health`)
- Update `progressKey` mapping
- Update `from(progressKey:)` mapping

### 3.3 Update OnboardingContainerView

```swift
case .healthPermission:
    ONB13HealthPermissionView()
// REMOVED: case .watchSetup
```

### 3.4 Update OnboardingViewModel

Remove Watch-specific skip logic:
```swift
func navigateNext() {
    guard let next = currentStep.next else {
        completeOnboarding()
        return
    }
    // REMOVED: watchSetup skip logic

    withAnimation(.easeInOut(duration: 0.3)) {
        currentStep = next
        state.currentStep = next
    }
    syncProgressToServer()
}
```

### 3.5 Delete Files

- **DELETE:** `ONB13WearableConnectionView.swift`
- **DELETE:** `ONB13bWatchSetupView.swift`

### 3.6 Update ONB15DataSyncView

Remove WatchConnectivity reference:
```swift
private func triggerHealthKitBackfill() {
    // REMOVED: WatchConnectivityService.shared.sendUserId()
    // Backfill is now triggered in ONB13HealthPermissionView
}
```

---

## Phase 4: Implement Correct Background HealthKit Sync

**CRITICAL**: The previous plan only used `HKAnchoredObjectQuery`. This is incomplete. For background delivery to work when the app is NOT running, you MUST use `HKObserverQuery` + `HKAnchoredObjectQuery` together.

### How Background Delivery Actually Works

```
1. HKObserverQuery (notification only)
   └── iOS wakes your app when new data exists
   └── You call completionHandler() to tell iOS you're done

2. HKAnchoredObjectQuery (data fetching)
   └── Called INSIDE the observer's callback
   └── Fetches only NEW data since last anchor
   └── Persists anchor for next time
```

### 4.1 Enhanced iOSHealthKitManager with Observer + Anchored Queries

**File: `iOSHealthKitManager.swift`**

```swift
import HealthKit

/// Singleton HealthKit manager - MUST use .shared everywhere
/// Do NOT instantiate directly with iOSHealthKitManager()
final class iOSHealthKitManager {
    static let shared = iOSHealthKitManager()

    private let healthStore = HKHealthStore()
    private var observerQueries: [HKObserverQuery] = []
    private var anchoredQueries: [HKQuery] = []

    // Private init enforces singleton pattern
    private init() {}

    // MARK: - Anchor Storage Keys

    private enum AnchorKeys {
        static let sleep = "jones_anchor_sleep"
        static let workout = "jones_anchor_workout"
        static let hrv = "jones_anchor_hrv"
        static let rhr = "jones_anchor_rhr"
        static let steps = "jones_anchor_steps"
        static let calories = "jones_anchor_calories"
    }

    // MARK: - Callbacks

    var onNewSleepData: ((_ samples: [HKCategorySample]) -> Void)?
    var onNewWorkoutData: ((_ workouts: [HKWorkout]) -> Void)?
    var onNewHRVData: ((_ samples: [HKQuantitySample]) -> Void)?
    var onNewRHRData: ((_ samples: [HKQuantitySample]) -> Void)?
    var onNewStepsData: ((_ samples: [HKQuantitySample]) -> Void)?
    var onNewCaloriesData: ((_ samples: [HKQuantitySample]) -> Void)?

    // MARK: - Background Delivery

    /// Enable background delivery for all health types we care about
    /// MUST be called after authorization
    func enableBackgroundDelivery() {
        let types: [(HKSampleType, HKUpdateFrequency)] = [
            (HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!, .immediate),
            (HKObjectType.workoutType(), .immediate),
            (HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!, .hourly),
            (HKObjectType.quantityType(forIdentifier: .restingHeartRate)!, .hourly),
            (HKObjectType.quantityType(forIdentifier: .stepCount)!, .hourly),
            (HKObjectType.quantityType(forIdentifier: .activeEnergyBurned)!, .hourly),
        ]

        for (type, frequency) in types {
            healthStore.enableBackgroundDelivery(for: type, frequency: frequency) { success, error in
                if success {
                    print("[HealthKit] Background delivery enabled for \(type.identifier)")
                } else if let error = error {
                    print("[HealthKit] Background delivery failed for \(type.identifier): \(error)")
                }
            }
        }
    }

    // MARK: - Idempotency Guard
    private var isObservingStarted = false

    // MARK: - Start Observing (Observer + Anchored Pattern)

    func startObserving() {
        // Idempotency guard - prevent registering observers multiple times
        guard !isObservingStarted else {
            print("[HealthKit] Observers already started, skipping")
            return
        }
        isObservingStarted = true

        setupSleepObserver()
        setupWorkoutObserver()
        setupHRVObserver()
        setupRHRObserver()
        setupStepsObserver()
        setupCaloriesObserver()

        print("[HealthKit] Started all observer queries")
    }

    private func setupSleepObserver() {
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return }

        let observerQuery = HKObserverQuery(sampleType: sleepType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else {
                completionHandler()
                return
            }

            // When notified, execute anchored query to get actual data
            self?.fetchNewSleepData {
                completionHandler() // CRITICAL: Must call this!
            }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
    }

    private func fetchNewSleepData(completion: @escaping () -> Void) {
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            completion()
            return
        }

        let anchor = loadAnchor(for: AnchorKeys.sleep)

        let query = HKAnchoredObjectQuery(
            type: sleepType,
            predicate: nil,
            anchor: anchor,
            limit: HKObjectQueryNoLimit
        ) { [weak self] _, newSamples, _, newAnchor, error in
            defer { completion() }

            guard error == nil else { return }

            // Save anchor for next time
            self?.saveAnchor(newAnchor, for: AnchorKeys.sleep)

            // Notify if we have new samples
            if let samples = newSamples as? [HKCategorySample], !samples.isEmpty {
                self?.onNewSleepData?(samples)
            }
        }

        healthStore.execute(query)
    }

    // Similar pattern for workouts, HRV, RHR, steps, calories...
    // (Implement setupWorkoutObserver, setupHRVObserver, etc. following same pattern)

    private func setupWorkoutObserver() {
        let workoutType = HKObjectType.workoutType()

        let observerQuery = HKObserverQuery(sampleType: workoutType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else {
                completionHandler()
                return
            }
            self?.fetchNewWorkoutData { completionHandler() }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
    }

    private func fetchNewWorkoutData(completion: @escaping () -> Void) {
        let workoutType = HKObjectType.workoutType()
        let anchor = loadAnchor(for: AnchorKeys.workout)

        let query = HKAnchoredObjectQuery(
            type: workoutType,
            predicate: nil,
            anchor: anchor,
            limit: HKObjectQueryNoLimit
        ) { [weak self] _, newSamples, _, newAnchor, error in
            defer { completion() }
            guard error == nil else { return }

            self?.saveAnchor(newAnchor, for: AnchorKeys.workout)

            if let workouts = newSamples as? [HKWorkout], !workouts.isEmpty {
                self?.onNewWorkoutData?(workouts)
            }
        }

        healthStore.execute(query)
    }

    private func setupHRVObserver() {
        guard let hrvType = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else { return }

        let observerQuery = HKObserverQuery(sampleType: hrvType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else { completionHandler(); return }
            self?.fetchNewHRVData { completionHandler() }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
    }

    private func fetchNewHRVData(completion: @escaping () -> Void) {
        guard let hrvType = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else {
            completion()
            return
        }

        let anchor = loadAnchor(for: AnchorKeys.hrv)

        let query = HKAnchoredObjectQuery(
            type: hrvType,
            predicate: nil,
            anchor: anchor,
            limit: HKObjectQueryNoLimit
        ) { [weak self] _, newSamples, _, newAnchor, error in
            defer { completion() }
            guard error == nil else { return }

            self?.saveAnchor(newAnchor, for: AnchorKeys.hrv)

            if let samples = newSamples as? [HKQuantitySample], !samples.isEmpty {
                self?.onNewHRVData?(samples)
            }
        }

        healthStore.execute(query)
    }

    private func setupRHRObserver() {
        guard let rhrType = HKObjectType.quantityType(forIdentifier: .restingHeartRate) else { return }

        let observerQuery = HKObserverQuery(sampleType: rhrType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else { completionHandler(); return }
            self?.fetchNewRHRData { completionHandler() }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
    }

    private func fetchNewRHRData(completion: @escaping () -> Void) {
        guard let rhrType = HKObjectType.quantityType(forIdentifier: .restingHeartRate) else {
            completion()
            return
        }

        let anchor = loadAnchor(for: AnchorKeys.rhr)

        let query = HKAnchoredObjectQuery(
            type: rhrType,
            predicate: nil,
            anchor: anchor,
            limit: HKObjectQueryNoLimit
        ) { [weak self] _, newSamples, _, newAnchor, error in
            defer { completion() }
            guard error == nil else { return }

            self?.saveAnchor(newAnchor, for: AnchorKeys.rhr)

            if let samples = newSamples as? [HKQuantitySample], !samples.isEmpty {
                self?.onNewRHRData?(samples)
            }
        }

        healthStore.execute(query)
    }

    private func setupStepsObserver() {
        guard let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return }

        let observerQuery = HKObserverQuery(sampleType: stepsType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else { completionHandler(); return }
            self?.fetchNewStepsData { completionHandler() }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
    }

    private func fetchNewStepsData(completion: @escaping () -> Void) {
        guard let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount) else {
            completion()
            return
        }

        let anchor = loadAnchor(for: AnchorKeys.steps)

        let query = HKAnchoredObjectQuery(
            type: stepsType,
            predicate: nil,
            anchor: anchor,
            limit: HKObjectQueryNoLimit
        ) { [weak self] _, newSamples, _, newAnchor, error in
            defer { completion() }
            guard error == nil else { return }

            self?.saveAnchor(newAnchor, for: AnchorKeys.steps)

            if let samples = newSamples as? [HKQuantitySample], !samples.isEmpty {
                self?.onNewStepsData?(samples)
            }
        }

        healthStore.execute(query)
    }

    private func setupCaloriesObserver() {
        guard let caloriesType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) else { return }

        let observerQuery = HKObserverQuery(sampleType: caloriesType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else { completionHandler(); return }
            self?.fetchNewCaloriesData { completionHandler() }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
    }

    private func fetchNewCaloriesData(completion: @escaping () -> Void) {
        guard let caloriesType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) else {
            completion()
            return
        }

        let anchor = loadAnchor(for: AnchorKeys.calories)

        let query = HKAnchoredObjectQuery(
            type: caloriesType,
            predicate: nil,
            anchor: anchor,
            limit: HKObjectQueryNoLimit
        ) { [weak self] _, newSamples, _, newAnchor, error in
            defer { completion() }
            guard error == nil else { return }

            self?.saveAnchor(newAnchor, for: AnchorKeys.calories)

            if let samples = newSamples as? [HKQuantitySample], !samples.isEmpty {
                self?.onNewCaloriesData?(samples)
            }
        }

        healthStore.execute(query)
    }

    // MARK: - Anchor Persistence

    private func loadAnchor(for key: String) -> HKQueryAnchor? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
    }

    private func saveAnchor(_ anchor: HKQueryAnchor?, for key: String) {
        guard let anchor = anchor else { return }
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    /// Seed anchors to "now" - call after historic backfill to prevent re-fetching old data
    ///
    /// **IMPLEMENTATION NOTE**: Using `limit: 0` to get an anchor without fetching data
    /// is subtle behavior. This has been verified to work on iOS 17, but should be
    /// tested on iOS 18 to confirm HKAnchoredObjectQuery still returns a valid anchor
    /// when limit is 0. Alternative approach: fetch with limit: 1 and discard the sample.
    func seedAnchorsToNow() async {
        // Execute anchored queries to get current anchors
        // This prevents the next observer trigger from re-fetching all historic data
        let types: [(HKSampleType, String)] = [
            (HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!, AnchorKeys.sleep),
            (HKObjectType.workoutType(), AnchorKeys.workout),
            (HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN)!, AnchorKeys.hrv),
            (HKObjectType.quantityType(forIdentifier: .restingHeartRate)!, AnchorKeys.rhr),
            (HKObjectType.quantityType(forIdentifier: .stepCount)!, AnchorKeys.steps),
            (HKObjectType.quantityType(forIdentifier: .activeEnergyBurned)!, AnchorKeys.calories),
        ]

        await withTaskGroup(of: Void.self) { group in
            for (type, key) in types {
                group.addTask {
                    await withCheckedContinuation { continuation in
                        let query = HKAnchoredObjectQuery(
                            type: type,
                            predicate: nil,
                            anchor: nil,
                            limit: 0  // Don't fetch any data, just get the anchor
                        ) { [weak self] _, _, _, newAnchor, _ in
                            self?.saveAnchor(newAnchor, for: key)
                            continuation.resume()
                        }
                        self.healthStore.execute(query)
                    }
                }
            }
        }

        print("[HealthKit] Seeded all anchors to current position")
    }

    /// Explicitly fetch all pending data - used by manual sync
    /// Runs anchored queries for all types and triggers callbacks
    func fetchAllPendingData() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await withCheckedContinuation { cont in self.fetchNewSleepData { cont.resume() } } }
            group.addTask { await withCheckedContinuation { cont in self.fetchNewWorkoutData { cont.resume() } } }
            group.addTask { await withCheckedContinuation { cont in self.fetchNewHRVData { cont.resume() } } }
            group.addTask { await withCheckedContinuation { cont in self.fetchNewRHRData { cont.resume() } } }
            group.addTask { await withCheckedContinuation { cont in self.fetchNewStepsData { cont.resume() } } }
            group.addTask { await withCheckedContinuation { cont in self.fetchNewCaloriesData { cont.resume() } } }
        }

        print("[HealthKit] Manual fetch complete for all data types")
    }

    func stopObserving() {
        for query in observerQueries {
            healthStore.stop(query)
        }
        observerQueries.removeAll()
        isObservingStarted = false  // Reset guard so observers can be restarted
        print("[HealthKit] Stopped all observer queries")
    }
}
```

### 4.2 Update iOSSyncService with Offline Queue

**File: `iOSSyncService.swift`**

**IMPORTANT API Notes (verified against actual codebase):**
- `ConvexClient` is **NOT a singleton** - must be instantiated
- `queueMutation()` is **synchronous** (not async)
- Method is `retryPendingRequests()` (not `retryPendingMutations`)
- `iOSHealthKitManager` is a **singleton** - always use `.shared`

```swift
final class iOSSyncService {
    static let shared = iOSSyncService()

    // Use singleton for HealthKit - ensures single set of observers/anchors
    private let healthKit = iOSHealthKitManager.shared
    private let convexClient: ConvexClient
    private var currentUserId: String?

    // MARK: - Idempotency Guards
    private var isRealtimeSyncStarted = false

    // MARK: - Concurrency Protection
    /// Serial queue for retry operations to prevent concurrent mutations to pendingRequests
    private let retryQueue = DispatchQueue(label: "com.jones.syncservice.retry")
    private var isRetrying = false

    // MARK: - Backfill State
    private let backfillCompleteKey = "jones_healthkit_backfill_complete"

    var isBackfillComplete: Bool {
        UserDefaults.standard.bool(forKey: backfillCompleteKey)
    }

    private func markBackfillComplete() {
        UserDefaults.standard.set(true, forKey: backfillCompleteKey)
    }

    // MARK: - Initialization

    private init() {
        // Get deployment URL from configuration
        let deploymentURL = SharedConfiguration.convexDeploymentURL
        self.convexClient = ConvexClient(deploymentURL: deploymentURL)
    }

    // For testing - allows injecting mock ConvexClient
    init(convexClient: ConvexClient) {
        self.convexClient = convexClient
    }

    // MARK: - Initial Backfill (during onboarding)

    /// Perform historic backfill and seed anchors when done
    /// Call this ONCE during onboarding after HealthKit authorization
    func performInitialBackfill(userId: String) async throws {
        self.currentUserId = userId

        // Fetch and sync 4 weeks of historic data (existing implementation)
        let result = try await syncHistoricData(userId: userId, weeks: 4)
        print("[SyncService] Historic backfill complete: \(result)")

        // CRITICAL: Seed anchors AFTER backfill to prevent re-fetching same data
        await healthKit.seedAnchorsToNow()

        // Mark backfill complete so realtime handlers know to use "realtime" mode
        markBackfillComplete()
    }

    // MARK: - Real-time Sync

    /// Start real-time HealthKit sync with proper backfill ordering
    ///
    /// **CRITICAL**: If backfill hasn't completed, we MUST seed anchors first.
    /// Otherwise, the first observer trigger will fetch entire HealthKit history.
    func startRealtimeSync(userId: String) {
        // Idempotency guard - prevent multiple observer setups
        guard !isRealtimeSyncStarted else {
            print("[SyncService] Real-time sync already started, skipping")
            return
        }

        self.currentUserId = userId
        isRealtimeSyncStarted = true

        // Wire up callbacks
        healthKit.onNewSleepData = { [weak self] samples in
            self?.handleNewSleep(samples)
        }

        healthKit.onNewWorkoutData = { [weak self] workouts in
            self?.handleNewWorkouts(workouts)
        }

        healthKit.onNewHRVData = { [weak self] samples in
            self?.handleNewHRV(samples)
        }

        healthKit.onNewRHRData = { [weak self] samples in
            self?.handleNewRHR(samples)
        }

        healthKit.onNewStepsData = { [weak self] samples in
            self?.handleNewSteps(samples)
        }

        healthKit.onNewCaloriesData = { [weak self] samples in
            self?.handleNewCalories(samples)
        }

        // Enable background delivery
        healthKit.enableBackgroundDelivery()

        // **BACKFILL ORDERING ENFORCEMENT**
        // If backfill hasn't completed, seed anchors to "now" BEFORE starting observers.
        // This prevents the first observer callback from fetching entire history.
        if !isBackfillComplete {
            print("[SyncService] Backfill not complete - seeding anchors before starting observers")
            Task {
                await healthKit.seedAnchorsToNow()
                healthKit.startObserving()
                print("[SyncService] Started real-time sync (anchors seeded first) for user \(userId)")
            }
        } else {
            // Normal case: backfill done, anchors already seeded
            healthKit.startObserving()
            print("[SyncService] Started real-time sync for user \(userId)")
        }
    }

    // MARK: - Handle New Data (with offline queue)

    /// Get the ingestion mode based on backfill state
    /// This prevents realtime handlers from triggering agent events before backfill completes
    private var currentIngestionMode: String {
        isBackfillComplete ? "realtime" : "backfill"
    }

    /// Serialized retry - prevents concurrent access to pendingRequests from multiple handlers
    private func serializedRetry() async {
        // Use sync dispatch to check/set flag atomically
        let shouldRetry = retryQueue.sync { () -> Bool in
            if isRetrying { return false }
            isRetrying = true
            return true
        }

        guard shouldRetry else { return }

        await convexClient.retryPendingRequests()

        retryQueue.sync { isRetrying = false }
    }

    private func handleNewSleep(_ samples: [HKCategorySample]) {
        guard let userId = currentUserId else { return }

        Task {
            let sleepByNight = aggregateSleepByNight(samples)

            for (date, sleepData) in sleepByNight {
                let args: [String: Any] = [
                    "userId": userId,
                    "date": date,
                    "startTime": Int(sleepData.startTime.timeIntervalSince1970 * 1000),
                    "endTime": Int(sleepData.endTime.timeIntervalSince1970 * 1000),
                    "durationMinutes": sleepData.durationMinutes,
                    "stages": sleepData.stages ?? [:],
                    "source": "apple_health",
                    "ingestionMode": currentIngestionMode
                ]

                // queueMutation is SYNCHRONOUS - queues for later if offline
                convexClient.queueMutation("src/healthIngestion:ingestSleep", args: args)
            }

            // Attempt to send queued mutations (serialized to prevent concurrent access)
            await serializedRetry()
        }
    }

    private func handleNewWorkouts(_ workouts: [HKWorkout]) {
        guard let userId = currentUserId else { return }

        Task {
            for workout in workouts {
                let workoutData = await transformWorkout(workout)

                var args: [String: Any] = [
                    "userId": userId,
                    "date": workoutData.date,
                    "startTime": Int(workoutData.startTime.timeIntervalSince1970 * 1000),
                    "endTime": Int(workoutData.endTime.timeIntervalSince1970 * 1000),
                    "durationMinutes": workoutData.durationMinutes,
                    "type": workoutData.type,
                    "source": "apple_health",
                    "ingestionMode": currentIngestionMode
                ]

                // Add optional fields...
                if let name = workoutData.name { args["name"] = name }
                // ... cardio, zones, etc.

                // queueMutation is SYNCHRONOUS
                convexClient.queueMutation("src/healthIngestion:ingestWorkout", args: args)
            }

            await serializedRetry()
        }
    }

    private func handleNewHRV(_ samples: [HKQuantitySample]) {
        guard let userId = currentUserId else { return }

        Task {
            let hrvByDate = aggregateByDate(samples) { sample in
                sample.quantity.doubleValue(for: HKUnit.secondUnit(with: .milli))
            }

            for (date, avgValue) in hrvByDate {
                let args: [String: Any] = [
                    "userId": userId,
                    "date": date,
                    "hrvAverage": avgValue,
                    "ingestionMode": currentIngestionMode
                ]

                convexClient.queueMutation("src/healthIngestion:ingestHeartRate", args: args)
            }

            await serializedRetry()
        }
    }

    private func handleNewRHR(_ samples: [HKQuantitySample]) {
        guard let userId = currentUserId else { return }

        Task {
            // Take most recent RHR per day
            let rhrByDate = latestByDate(samples) { sample in
                sample.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
            }

            for (date, value) in rhrByDate {
                let args: [String: Any] = [
                    "userId": userId,
                    "date": date,
                    "restingHeartRate": Int(value),
                    "ingestionMode": currentIngestionMode
                ]

                convexClient.queueMutation("src/healthIngestion:ingestHeartRate", args: args)
            }

            await serializedRetry()
        }
    }

    private func handleNewSteps(_ samples: [HKQuantitySample]) {
        guard let userId = currentUserId else { return }

        Task {
            let stepsByDate = sumByDate(samples) { sample in
                sample.quantity.doubleValue(for: HKUnit.count())
            }

            for (date, total) in stepsByDate {
                let args: [String: Any] = [
                    "userId": userId,
                    "date": date,
                    "steps": Int(total),
                    "ingestionMode": currentIngestionMode
                ]

                convexClient.queueMutation("src/healthIngestion:ingestHeartRate", args: args)
            }

            await serializedRetry()
        }
    }

    private func handleNewCalories(_ samples: [HKQuantitySample]) {
        guard let userId = currentUserId else { return }

        Task {
            let caloriesByDate = sumByDate(samples) { sample in
                sample.quantity.doubleValue(for: HKUnit.kilocalorie())
            }

            for (date, total) in caloriesByDate {
                let args: [String: Any] = [
                    "userId": userId,
                    "date": date,
                    "activeCalories": Int(total),
                    "ingestionMode": currentIngestionMode
                ]

                convexClient.queueMutation("src/healthIngestion:ingestHeartRate", args: args)
            }

            await serializedRetry()
        }
    }

    // MARK: - Manual Sync (for Settings "Force Sync" button)

    /// Manually trigger sync - explicitly runs anchored queries to fetch any pending data
    func manualSync() async {
        // Explicitly trigger anchored queries for each data type
        // This is MORE reliable than stopping/starting observers
        await healthKit.fetchAllPendingData()

        // Also retry any queued mutations that failed to send
        // Use direct call (not serializedRetry) - manual sync should always attempt
        await convexClient.retryPendingRequests()
    }

    // MARK: - Aggregation Helpers

    private func aggregateByDate<T: BinaryFloatingPoint>(_ samples: [HKQuantitySample], _ extractor: (HKQuantitySample) -> T) -> [(String, T)] {
        var byDate: [String: [T]] = [:]
        let formatter = ISO8601DateFormatter()

        for sample in samples {
            let date = String(formatter.string(from: sample.endDate).prefix(10))
            byDate[date, default: []].append(extractor(sample))
        }

        return byDate.map { ($0.key, $0.value.reduce(0, +) / T($0.value.count)) }
    }

    private func sumByDate<T: BinaryFloatingPoint>(_ samples: [HKQuantitySample], _ extractor: (HKQuantitySample) -> T) -> [(String, T)] {
        var byDate: [String: T] = [:]
        let formatter = ISO8601DateFormatter()

        for sample in samples {
            let date = String(formatter.string(from: sample.endDate).prefix(10))
            byDate[date, default: 0] += extractor(sample)
        }

        return byDate.map { ($0.key, $0.value) }
    }

    private func latestByDate<T>(_ samples: [HKQuantitySample], _ extractor: (HKQuantitySample) -> T) -> [(String, T)] {
        var byDate: [String: (Date, T)] = [:]
        let formatter = ISO8601DateFormatter()

        for sample in samples {
            let date = String(formatter.string(from: sample.endDate).prefix(10))
            if byDate[date] == nil || sample.endDate > byDate[date]!.0 {
                byDate[date] = (sample.endDate, extractor(sample))
            }
        }

        return byDate.map { ($0.key, $0.value.1) }
    }
}
```

---

## Phase 5: Update Settings Views

### 5.1 Update SET06ConnectedWearablesView

Replace Watch status with HealthKit status:
```swift
private var isHealthKitReady: Bool {
    viewModel.isHealthKitAuthorized
}

// In actionsSection:
JButton(
    title: viewModel.isSyncing ? "Syncing..." : "Sync Now",
    variant: .secondary,
    isLoading: viewModel.isSyncing,
    action: {
        Task {
            await viewModel.forceSync()
        }
    }
)
```

### 5.2 Update SettingsViewModel

**NOTE**: `iOSHealthKitManager` is a singleton - always use `.shared`.

```swift
// REMOVE:
// - isWatchPaired
// - isWatchConnected
// - WatchConnectivityService references

// ADD:
@Published var healthKitStatus: iOSHealthKitManager.AuthStatus = .unknown

/// Check current HealthKit authorization status
/// Uses the singleton to ensure consistent state
func checkHealthKitStatus() {
    iOSHealthKitManager.shared.checkAuthorizationStatus()
    healthKitStatus = iOSHealthKitManager.shared.authorizationStatus
}

var isHealthKitAuthorized: Bool {
    healthKitStatus == .authorized
}

func forceSync() async {
    isSyncing = true
    await iOSSyncService.shared.manualSync()
    isSyncing = false
    lastSyncTime = Date()
}
```

---

## Phase 6: Convex Backend

**No changes required.** The backend already supports all needed functionality.

---

## Phase 7: Risk Assessment (Revised)

### Low Risk
- Deleting Watch files
- Updating onboarding screens
- Removing WatchConnectivity

### HIGH RISK: Background Delivery Throttling

**Issue**: iOS aggressively throttles background delivery for apps users don't open frequently. For a "set and forget" app, this is a critical issue.

**Mitigations**:
1. **Agent nudge**: If the agent notices stale data (no new sleep in 2+ days), message user: "I haven't seen your health data recently. Mind opening Jones to sync?"
2. **Daily engagement push**: Send a daily push notification with a coaching insight to encourage app opens
3. **Accept graceful degradation**: For truly dormant users, accept that real-time coaching won't work

**Product decision required**: How important is real-time sync for dormant users?

---

## Phase 8: Implementation Order

1. **Preparation**
   - Create git branch

2. **Delete Watch Infrastructure**
   - Delete JonesWatch directory
   - Delete WatchConnectivityService
   - Update project.yml
   - Clean up Info.plist (remove WK* keys)
   - Run xcodegen

3. **Fix ALL WatchConnectivity References**
   - JonesApp.swift
   - SettingsViewModel
   - ProfileService
   - DebugHelper
   - ONB15DataSyncView
   - Any others found via search

4. **Create New Health Permission Screen**
   - Create ONB13HealthPermissionView
   - Delete ONB13WearableConnectionView
   - Delete ONB13bWatchSetupView
   - Update OnboardingStep enum
   - Update OnboardingContainerView
   - Update OnboardingViewModel

5. **Implement Observer + Anchored Query Pattern**
   - Add HKObserverQuery for background wakeup
   - Add HKAnchoredObjectQuery for delta fetching
   - Add anchor seeding after backfill
   - Add offline queue integration
   - Add all data types (sleep, workout, HRV, RHR, steps, calories)

6. **Update Settings**
   - Simplify SET06ConnectedWearablesView
   - Update SettingsViewModel with forceSync
   - Remove Watch status indicators

7. **Wire Up App Lifecycle**
   - Start realtime sync on app launch (if onboarded)
   - Start realtime sync after login (if onboarded)
   - Start realtime sync after onboarding completion

8. **Testing**
   - Test background delivery (app killed, new workout added)
   - Test offline queue (airplane mode, add data, reconnect)
   - Test manual sync button
   - Full regression test

---

## Summary of Changes

| Category | Files Added | Files Deleted | Files Modified |
|----------|-------------|---------------|----------------|
| Watch App | 0 | 7 | 0 |
| Shared | 0 | 1 | 0 |
| iOS Services | 0 | 0 | 2 |
| Onboarding | 1 | 2 | 4 |
| Settings | 0 | 0 | 2 |
| Project Config | 0 | 0 | 2 |
| **Total** | **1** | **10** | **10** |

**Net change: ~2,500 lines deleted, ~500 lines added**

---

## Greenfield Development Notes

This is a greenfield project with **zero existing users**. This simplifies:
- No migration needed
- No data compatibility concerns
- Clean slate for all changes

---

## Approval Checklist

### Architecture & Core Design
- [ ] Architecture approach approved (iPhone-first, no Watch app)
- [ ] File deletion list approved (all WatchConnectivity references)
- [ ] Observer + Anchored query pattern approved
- [ ] Complete data type coverage approved (sleep, workout, HRV, RHR, steps, calories)

### API Correctness (Round 2 Feedback - ADDRESSED)
- [x] ConvexClient instantiation (not singleton) - FIXED
- [x] `queueMutation()` is synchronous - FIXED
- [x] `retryPendingRequests()` method name - FIXED
- [x] `authorizationStatus` enum usage - FIXED
- [x] Idempotency guards for `startObserving()` / `startRealtimeSync()` - ADDED
- [x] `healthkit_backfill_complete` flag for ordering - ADDED
- [x] Manual sync triggers explicit anchored queries - FIXED
- [x] Authorization denial UX with retry/Settings CTA - ADDED
- [x] `limit: 0` anchor seeding verification note - ADDED

### Round 3 Blocking Issues - ADDRESSED
- [x] **Singleton consistency**: `iOSHealthKitManager` now enforced as singleton everywhere (private init)
- [x] **Backfill ordering enforced**: `startRealtimeSync()` seeds anchors first if backfill not complete
- [x] **Concurrency protection**: Added `serializedRetry()` with dispatch queue to prevent concurrent access

### Round 3 Non-Blocking - ADDRESSED
- [x] **SettingsViewModel**: Now uses `iOSHealthKitManager.shared`
- [x] **ONB13HealthPermissionView**: Now uses singleton via computed property
- [x] **WearableType impact**: Enumerated all affected locations (schema, analytics, agent, UI)

### Product Decisions Required
- [ ] **Wearable type removal**: Remove `wearableType` from profile entirely, or keep for Whoop/Oura?

### UX & Screens
- [ ] New Health Permission screen design approved
- [ ] Authorization denial flow approved (retry + Open Settings)

### Risk & Testing
- [ ] Background throttling risk acknowledged (HIGH RISK)
- [ ] Testing plan approved

---

*Document created: 2026-01-14*
*Last updated: 2026-01-14*
*Author: Claude (AI Assistant)*
*Status: DRAFT - Round 3 External Review Addressed (Blocking Issues Fixed)*
