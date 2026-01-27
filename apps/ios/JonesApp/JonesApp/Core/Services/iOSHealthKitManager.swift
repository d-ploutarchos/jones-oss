import HealthKit

/// Singleton HealthKit manager - MUST use .shared everywhere
/// Manages HealthKit authorization, background delivery, and data fetching
/// Do NOT instantiate directly - use iOSHealthKitManager.shared
final class iOSHealthKitManager: ObservableObject {

    // MARK: - Singleton

    static let shared = iOSHealthKitManager()

    // MARK: - Published State

    @Published private(set) var authorizationStatus: AuthStatus = .unknown
    @Published private(set) var isAuthorizing = false
    @Published private(set) var error: String?

    // MARK: - Private

    private let healthStore = HKHealthStore()
    private var observerQueries: [HKObserverQuery] = []
    private var isObservingStarted = false

    // Private init enforces singleton pattern
    private init() {}

    // MARK: - Types

    enum AuthStatus {
        case unknown
        case authorized
        case denied
        case notAvailable
    }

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

    // MARK: - Health Types

    /// Types we need to read from HealthKit
    private var readTypes: Set<HKSampleType> {
        var types = Set<HKSampleType>()

        // Sleep
        if let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            types.insert(sleepType)
        }

        // Heart rate & HRV
        if let hrType = HKObjectType.quantityType(forIdentifier: .heartRate) {
            types.insert(hrType)
        }
        if let hrvType = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) {
            types.insert(hrvType)
        }
        if let rhrType = HKObjectType.quantityType(forIdentifier: .restingHeartRate) {
            types.insert(rhrType)
        }

        // Activity
        if let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount) {
            types.insert(stepsType)
        }
        if let caloriesType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) {
            types.insert(caloriesType)
        }

        // Workouts
        types.insert(HKObjectType.workoutType())

        return types
    }

    // MARK: - Public API

    /// Check if HealthKit is available on this device
    var isAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    /// Request HealthKit authorization
    /// - Returns: true if authorization was granted
    func requestAuthorization() async -> Bool {
        guard isAvailable else {
            authorizationStatus = .notAvailable
            error = "HealthKit is not available on this device"
            return false
        }

        isAuthorizing = true
        error = nil

        do {
            // Request read-only access (we don't write to HealthKit)
            try await healthStore.requestAuthorization(toShare: [], read: readTypes)

            // HealthKit doesn't throw on denial; confirm actual status.
            await refreshAuthorizationStatus()
            isAuthorizing = false

            let granted = authorizationStatus == .authorized
            print("[HealthKitManager] Authorization request completed, granted: \(granted)")
            return granted

        } catch {
            print("[HealthKitManager] Authorization error: \(error)")
            self.error = error.localizedDescription
            authorizationStatus = .denied
            isAuthorizing = false
            return false
        }
    }

    /// Refresh authorization status for read-only access.
    /// Note: authorizationStatus(for:) only applies to *share* permissions.
    /// For read permissions, we probe with a lightweight query.
    func refreshAuthorizationStatus() async {
        guard isAvailable else {
            await MainActor.run { self.authorizationStatus = .notAvailable }
            return
        }

        // Check whether we should request authorization again.
        let requestStatus = await withCheckedContinuation { continuation in
            healthStore.getRequestStatusForAuthorization(toShare: [], read: readTypes) { status, _ in
                continuation.resume(returning: status)
            }
        }

        if requestStatus == .shouldRequest {
            await MainActor.run { self.authorizationStatus = .unknown }
            return
        }

        // Probe read access by running a lightweight query.
        let probeType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)
            ?? HKObjectType.workoutType()

        let predicate = HKQuery.predicateForSamples(
            withStart: Date.distantPast,
            end: Date(),
            options: .strictStartDate
        )

        let probeStatus = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: probeType,
                predicate: predicate,
                limit: 1,
                sortDescriptors: nil
            ) { _, _, error in
                if let hkError = error as? HKError, hkError.code == .errorAuthorizationDenied {
                    continuation.resume(returning: AuthStatus.denied)
                } else {
                    // No error means we can read (even if no samples).
                    continuation.resume(returning: AuthStatus.authorized)
                }
            }
            self.healthStore.execute(query)
        }

        await MainActor.run { self.authorizationStatus = probeStatus }
    }

    // MARK: - Background Delivery

    /// Enable background delivery for all health types we care about
    /// MUST be called after authorization
    func enableBackgroundDelivery() {
        guard isAvailable else {
            print("[HealthKit] Background delivery skipped - HealthKit not available")
            return
        }

        var types: [(HKSampleType, HKUpdateFrequency)] = []
        if let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            types.append((sleepType, .immediate))
        }
        types.append((HKObjectType.workoutType(), .immediate))
        if let hrvType = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) {
            types.append((hrvType, .hourly))
        }
        if let rhrType = HKObjectType.quantityType(forIdentifier: .restingHeartRate) {
            types.append((rhrType, .hourly))
        }
        if let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount) {
            types.append((stepsType, .hourly))
        }
        if let caloriesType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) {
            types.append((caloriesType, .hourly))
        }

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

    // MARK: - Start Observing (Observer + Anchored Pattern)

    /// Start observer queries for real-time updates
    /// Uses HKObserverQuery for background wakeup + HKAnchoredObjectQuery for delta fetching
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

    func stopObserving() {
        for query in observerQueries {
            healthStore.stop(query)
        }
        observerQueries.removeAll()
        isObservingStarted = false
        print("[HealthKit] Stopped all observer queries")
    }

    // MARK: - Sleep Observer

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

    func fetchNewSleepData(completion: @escaping () -> Void) {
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

    // MARK: - Workout Observer

    private func setupWorkoutObserver() {
        let workoutType = HKObjectType.workoutType()

        let observerQuery = HKObserverQuery(sampleType: workoutType, predicate: nil) { [weak self] _, completionHandler, error in
            print("[HealthKit] WorkoutObserver triggered!")
            guard error == nil else {
                print("[HealthKit] WorkoutObserver error: \(error!)")
                completionHandler()
                return
            }
            self?.fetchNewWorkoutData { completionHandler() }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
        print("[HealthKit] Workout observer query registered")
    }

    func fetchNewWorkoutData(completion: @escaping () -> Void) {
        let workoutType = HKObjectType.workoutType()
        let anchor = loadAnchor(for: AnchorKeys.workout)
        print("[HealthKit] fetchNewWorkoutData: anchor exists = \(anchor != nil)")

        let query = HKAnchoredObjectQuery(
            type: workoutType,
            predicate: nil,
            anchor: anchor,
            limit: HKObjectQueryNoLimit
        ) { [weak self] _, newSamples, _, newAnchor, error in
            defer { completion() }

            if let error = error {
                print("[HealthKit] fetchNewWorkoutData error: \(error)")
                return
            }

            self?.saveAnchor(newAnchor, for: AnchorKeys.workout)

            if let workouts = newSamples as? [HKWorkout], !workouts.isEmpty {
                print("[HealthKit] fetchNewWorkoutData: Found \(workouts.count) new workouts")
                self?.onNewWorkoutData?(workouts)
            } else {
                print("[HealthKit] fetchNewWorkoutData: No new workouts (samples: \(newSamples?.count ?? 0))")
            }
        }

        healthStore.execute(query)
    }

    // MARK: - HRV Observer

    private func setupHRVObserver() {
        guard let hrvType = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else { return }

        let observerQuery = HKObserverQuery(sampleType: hrvType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else { completionHandler(); return }
            self?.fetchNewHRVData { completionHandler() }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
    }

    func fetchNewHRVData(completion: @escaping () -> Void) {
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

    // MARK: - RHR Observer

    private func setupRHRObserver() {
        guard let rhrType = HKObjectType.quantityType(forIdentifier: .restingHeartRate) else { return }

        let observerQuery = HKObserverQuery(sampleType: rhrType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else { completionHandler(); return }
            self?.fetchNewRHRData { completionHandler() }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
    }

    func fetchNewRHRData(completion: @escaping () -> Void) {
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

    // MARK: - Steps Observer

    private func setupStepsObserver() {
        guard let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return }

        let observerQuery = HKObserverQuery(sampleType: stepsType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else { completionHandler(); return }
            self?.fetchNewStepsData { completionHandler() }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
    }

    func fetchNewStepsData(completion: @escaping () -> Void) {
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

    // MARK: - Calories Observer

    private func setupCaloriesObserver() {
        guard let caloriesType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) else { return }

        let observerQuery = HKObserverQuery(sampleType: caloriesType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else { completionHandler(); return }
            self?.fetchNewCaloriesData { completionHandler() }
        }

        healthStore.execute(observerQuery)
        observerQueries.append(observerQuery)
    }

    func fetchNewCaloriesData(completion: @escaping () -> Void) {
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
                group.addTask { [weak self] in
                    guard let self = self else { return }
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

    // MARK: - Historic Data Fetching (for backfill)

    /// Fetch historic health data for initial sync during onboarding
    /// - Parameter weeks: Number of weeks of data to fetch (default: 2)
    /// - Returns: HistoricHealthData containing sleep, workouts, HRV, and daily stats
    func fetchHistoricData(weeks: Int = 2) async -> HistoricHealthData {
        let now = Date()
        let startDate = Calendar.current.date(byAdding: .weekOfYear, value: -weeks, to: now)!

        print("[iOSHealthKitManager] Fetching \(weeks) weeks of historic data from \(startDate) to \(now)")

        async let sleep = fetchSleepInRange(start: startDate, end: now)
        async let workouts = fetchWorkoutsInRange(start: startDate, end: now)
        async let hrv = fetchHRVInRange(start: startDate, end: now)
        async let rhr = fetchRHRInRange(start: startDate, end: now)
        async let steps = fetchStepsInRange(start: startDate, end: now)
        async let calories = fetchActiveCaloriesInRange(start: startDate, end: now)

        let data = await HistoricHealthData(
            sleepSamples: sleep,
            workoutSamples: workouts,
            hrvSamples: hrv,
            rhrSamples: rhr,
            stepsSamples: steps,
            caloriesSamples: calories,
            dateRange: startDate...now
        )

        print("[iOSHealthKitManager] Fetched: \(data.sleepSamples.count) sleep, \(data.workoutSamples.count) workouts, \(data.hrvSamples.count) HRV, \(data.rhrSamples.count) RHR samples")

        return data
    }

    /// Fetch sleep samples in a date range
    func fetchSleepInRange(start: Date, end: Date) async -> [HKCategorySample] {
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            print("[iOSHealthKitManager] Sleep type not available")
            return []
        }

        print("[iOSHealthKitManager] Fetching sleep from \(start) to \(end)")

        // Use no options to get all samples that overlap the range
        // This is more permissive than strictStartDate
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]
            ) { _, samples, error in
                if let error = error {
                    print("[iOSHealthKitManager] Sleep fetch error: \(error)")
                    continuation.resume(returning: [])
                    return
                }

                let categorySamples = (samples as? [HKCategorySample]) ?? []
                print("[iOSHealthKitManager] Fetched \(categorySamples.count) sleep samples")

                // Log sources for debugging
                var sourceNames: [String: Int] = [:]
                for sample in categorySamples {
                    let name = sample.sourceRevision.source.name
                    sourceNames[name, default: 0] += 1
                }
                if !sourceNames.isEmpty {
                    print("[iOSHealthKitManager] Sleep data sources: \(sourceNames)")
                }

                continuation.resume(returning: categorySamples)
            }
            self.healthStore.execute(query)
        }
    }

    /// Fetch workout samples in a date range
    func fetchWorkoutsInRange(start: Date, end: Date) async -> [HKWorkout] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]
            ) { _, samples, error in
                if let error = error {
                    print("[iOSHealthKitManager] Workout fetch error: \(error)")
                }
                continuation.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            self.healthStore.execute(query)
        }
    }

    /// Fetch HRV samples in a date range
    func fetchHRVInRange(start: Date, end: Date) async -> [HKQuantitySample] {
        guard let hrvType = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: hrvType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]
            ) { _, samples, error in
                if let error = error {
                    print("[iOSHealthKitManager] HRV fetch error: \(error)")
                }
                continuation.resume(returning: (samples as? [HKQuantitySample]) ?? [])
            }
            self.healthStore.execute(query)
        }
    }

    /// Fetch resting heart rate samples in a date range
    func fetchRHRInRange(start: Date, end: Date) async -> [HKQuantitySample] {
        guard let rhrType = HKObjectType.quantityType(forIdentifier: .restingHeartRate) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: rhrType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]
            ) { _, samples, error in
                if let error = error {
                    print("[iOSHealthKitManager] RHR fetch error: \(error)")
                }
                continuation.resume(returning: (samples as? [HKQuantitySample]) ?? [])
            }
            self.healthStore.execute(query)
        }
    }

    /// Fetch step count samples in a date range
    func fetchStepsInRange(start: Date, end: Date) async -> [HKQuantitySample] {
        guard let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: stepsType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]
            ) { _, samples, error in
                if let error = error {
                    print("[iOSHealthKitManager] Steps fetch error: \(error)")
                }
                continuation.resume(returning: (samples as? [HKQuantitySample]) ?? [])
            }
            self.healthStore.execute(query)
        }
    }

    /// Fetch active energy burned samples in a date range
    func fetchActiveCaloriesInRange(start: Date, end: Date) async -> [HKQuantitySample] {
        guard let caloriesType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: caloriesType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)]
            ) { _, samples, error in
                if let error = error {
                    print("[iOSHealthKitManager] Calories fetch error: \(error)")
                }
                continuation.resume(returning: (samples as? [HKQuantitySample]) ?? [])
            }
            self.healthStore.execute(query)
        }
    }

    /// Fetch heart rate samples in a date range (for workout HR zones)
    func fetchHeartRateInRange(start: Date, end: Date) async -> [HKQuantitySample] {
        guard let hrType = HKObjectType.quantityType(forIdentifier: .heartRate) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: hrType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
            ) { _, samples, error in
                if let error = error {
                    print("[iOSHealthKitManager] Heart rate fetch error: \(error)")
                }
                continuation.resume(returning: (samples as? [HKQuantitySample]) ?? [])
            }
            self.healthStore.execute(query)
        }
    }
}

// MARK: - Historic Health Data Container

/// Container for historic health data fetched during onboarding
struct HistoricHealthData {
    let sleepSamples: [HKCategorySample]
    let workoutSamples: [HKWorkout]
    let hrvSamples: [HKQuantitySample]
    let rhrSamples: [HKQuantitySample]
    let stepsSamples: [HKQuantitySample]
    let caloriesSamples: [HKQuantitySample]
    let dateRange: ClosedRange<Date>

    var isEmpty: Bool {
        sleepSamples.isEmpty && workoutSamples.isEmpty && hrvSamples.isEmpty
    }

    var totalSampleCount: Int {
        sleepSamples.count + workoutSamples.count + hrvSamples.count + rhrSamples.count
    }
}
