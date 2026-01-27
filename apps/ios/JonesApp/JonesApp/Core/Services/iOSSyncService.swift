import Foundation
import HealthKit

/// Service that syncs health data from iOS to Convex
/// Handles both historic backfill during onboarding and real-time sync
@MainActor
class iOSSyncService: ObservableObject {

    // MARK: - Singleton

    static let shared = iOSSyncService()

    // MARK: - Published State

    @Published var isSyncing = false
    @Published var syncProgress: SyncProgress?
    @Published var lastSyncResult: SyncResult?
    @Published var error: String?

    // MARK: - Private

    // Use singleton for HealthKit - ensures single set of observers/anchors
    private let healthKit: iOSHealthKitManager
    private let convexClient: ConvexClient
    private var currentUserId: String?

    // MARK: - Idempotency Guards

    private var isRealtimeSyncStarted = false

    // MARK: - Concurrency Protection

    /// Serial queue for retry operations to prevent concurrent mutations to pendingRequests
    private let retryQueue = DispatchQueue(label: "com.jones.syncservice.retry")
    private var isRetrying = false
    private var backgroundFlushTask: Task<Void, Never>?

    // MARK: - Snapshot Batching (HRV/RHR/Steps/Calories)

    private struct PendingSnapshot {
        let date: String
        var ingestionMode: String
        var hrvAverage: Double?
        var restingHeartRate: Int?
        var steps: Int?
        var activeCalories: Int?
    }

    private var pendingSnapshots: [String: PendingSnapshot] = [:]
    private var pendingSnapshotTasks: [String: Task<Void, Never>] = [:]
    private let snapshotFlushDelayNs: UInt64 = 5_000_000_000

    // MARK: - Backfill State

    private func backfillCompleteKey(for userId: String) -> String {
        "jones_healthkit_backfill_complete_\(userId)"
    }

    var isBackfillComplete: Bool {
        guard let userId = currentUserId else { return false }
        return UserDefaults.standard.bool(forKey: backfillCompleteKey(for: userId))
    }

    private func markBackfillComplete(for userId: String) {
        UserDefaults.standard.set(true, forKey: backfillCompleteKey(for: userId))
    }

    // MARK: - Types

    struct SyncProgress {
        let current: Int
        let total: Int
        let phase: SyncPhase

        var percentage: Double {
            guard total > 0 else { return 0 }
            return Double(current) / Double(total)
        }

        var description: String {
            switch phase {
            case .fetchingData:
                return "Fetching health data..."
            case .syncingSleep:
                return "Syncing sleep data (\(current)/\(total))"
            case .syncingWorkouts:
                return "Syncing workouts (\(current)/\(total))"
            case .syncingDailyStats:
                return "Syncing daily stats (\(current)/\(total))"
            case .complete:
                return "Sync complete!"
            }
        }
    }

    enum SyncPhase {
        case fetchingData
        case syncingSleep
        case syncingWorkouts
        case syncingDailyStats
        case complete
    }

    struct SyncResult {
        let success: Bool
        let timestamp: Date
        let sleepDaysSynced: Int
        let workoutsSynced: Int
        let dailyStatsSynced: Int
        let error: String?

        var totalItems: Int {
            sleepDaysSynced + workoutsSynced + dailyStatsSynced
        }
    }

    // MARK: - Initialization

    private init() {
        self.healthKit = iOSHealthKitManager.shared
        self.convexClient = ConvexClient(
            deploymentURL: AppConfiguration.shared.convexURL,
            enableBackgroundUploads: true,
            backgroundSessionIdentifier: "com.jones.convex.background"
        )
    }

    // For testing
    init(healthKit: iOSHealthKitManager, convexClient: ConvexClient) {
        self.healthKit = healthKit
        self.convexClient = convexClient
    }

    // MARK: - Initial Backfill (during onboarding)

    /// Perform historic backfill and seed anchors when done
    /// Call this ONCE during onboarding after HealthKit authorization
    func performInitialBackfill(userId: String) async throws {
        self.currentUserId = userId

        // Fetch and sync 4 weeks of historic data
        let result = try await syncHistoricData(userId: userId, weeks: 4)
        print("[SyncService] Historic backfill complete: \(result.totalItems) items")

        // CRITICAL: Seed anchors AFTER backfill to prevent re-fetching same data
        await healthKit.seedAnchorsToNow()

        // Mark backfill complete so realtime handlers know to use "realtime" mode
        markBackfillComplete(for: userId)

        // Trigger Magic Moment analysis NOW - data is ready, no server delay needed
        await triggerMagicMomentAnalysis(userId: userId)
    }

    /// Trigger Magic Moment analysis after backfill completes
    /// Server applies 30s delay to ensure data consistency
    private func triggerMagicMomentAnalysis(userId: String) async {
        do {
            let _: TriggerMagicMomentResponse = try await convexClient.mutation(
                "src/magicMoment:triggerMagicMomentAnalysis",
                args: ["userId": userId]
            )
            print("[SyncService] Magic moment analysis triggered")
        } catch {
            // Non-fatal - Magic Moment is a nice-to-have during onboarding
            print("[SyncService] Failed to trigger magic moment analysis: \(error)")
        }
    }

    private struct TriggerMagicMomentResponse: Codable {
        let triggered: Bool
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
        // CRITICAL: HealthKit callbacks run on HealthKit's internal queue, NOT the main actor.
        // Since iOSSyncService is @MainActor, we must explicitly dispatch to main actor.
        healthKit.onNewSleepData = { [weak self] samples in
            print("[SyncService] onNewSleepData callback triggered with \(samples.count) samples")
            Task { @MainActor in
                self?.handleNewSleep(samples)
            }
        }

        healthKit.onNewWorkoutData = { [weak self] workouts in
            print("[SyncService] onNewWorkoutData callback triggered with \(workouts.count) workouts")
            Task { @MainActor in
                self?.handleNewWorkouts(workouts)
            }
        }

        healthKit.onNewHRVData = { [weak self] samples in
            print("[SyncService] onNewHRVData callback triggered with \(samples.count) samples")
            Task { @MainActor in
                self?.handleNewHRV(samples)
            }
        }

        healthKit.onNewRHRData = { [weak self] samples in
            print("[SyncService] onNewRHRData callback triggered with \(samples.count) samples")
            Task { @MainActor in
                self?.handleNewRHR(samples)
            }
        }

        healthKit.onNewStepsData = { [weak self] samples in
            print("[SyncService] onNewStepsData callback triggered with \(samples.count) samples")
            Task { @MainActor in
                self?.handleNewSteps(samples)
            }
        }

        healthKit.onNewCaloriesData = { [weak self] samples in
            print("[SyncService] onNewCaloriesData callback triggered with \(samples.count) samples")
            Task { @MainActor in
                self?.handleNewCalories(samples)
            }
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

    /// Stop real-time sync (call on logout)
    func stopRealtimeSync() {
        healthKit.stopObserving()
        isRealtimeSyncStarted = false
        pendingSnapshotTasks.values.forEach { $0.cancel() }
        pendingSnapshotTasks.removeAll()
        pendingSnapshots.removeAll()
        currentUserId = nil
        print("[SyncService] Stopped real-time sync")
    }

    // MARK: - Manual Sync (for Settings "Force Sync" button)

    /// Manually trigger sync - explicitly runs anchored queries to fetch any pending data
    func manualSync() async {
        // Explicitly trigger anchored queries for each data type
        // This is MORE reliable than stopping/starting observers
        await healthKit.fetchAllPendingData()

        await flushAllPendingSnapshots()

        // Also retry any queued mutations that failed to send
        await convexClient.retryPendingRequests()
    }

    // MARK: - Background Flush (BGProcessingTask)

    func performBackgroundFlush() async -> Bool {
        backgroundFlushTask?.cancel()
        backgroundFlushTask = Task { @MainActor in
            convexClient.scheduleBackgroundUploadsForPending()
            await flushAllPendingSnapshots()
            await convexClient.retryPendingRequests()
        }

        guard let task = backgroundFlushTask else { return false }
        await task.value
        return convexClient.pendingCount == 0
    }

    func cancelBackgroundFlush() {
        backgroundFlushTask?.cancel()
        backgroundFlushTask = nil
    }

    func prepareBackgroundSession() {
        convexClient.scheduleBackgroundUploadsForPending()
    }

    // MARK: - Handle New Data (with offline queue)

    /// Get the ingestion mode based on backfill state
    /// This prevents realtime handlers from triggering agent events before backfill completes
    private var currentIngestionMode: String {
        let mode = isBackfillComplete ? "realtime" : "backfill"
        print("[SyncService] currentIngestionMode: \(mode) (backfillComplete: \(isBackfillComplete), userId: \(currentUserId ?? "nil"))")
        return mode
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

    private func queueMutationAndSchedule(_ functionPath: String, args: [String: Any]) {
        convexClient.queueMutation(functionPath, args: args)
        BackgroundSyncScheduler.schedule()
    }

    private func handleNewSleep(_ samples: [HKCategorySample]) {
        guard let userId = currentUserId else {
            print("[SyncService] handleNewSleep: No currentUserId, skipping")
            return
        }
        print("[SyncService] handleNewSleep: Processing \(samples.count) samples for user \(userId)")

        Task {
            let sleepByNight = aggregateSleepByNight(samples)

            for (date, sleepData) in sleepByNight {
                var args: [String: Any] = [
                    "userId": userId,
                    "date": date,
                    "startTime": Int(sleepData.startTime.timeIntervalSince1970 * 1000),
                    "endTime": Int(sleepData.endTime.timeIntervalSince1970 * 1000),
                    "durationMinutes": sleepData.durationMinutes,
                    "source": "apple_health",
                    "ingestionMode": currentIngestionMode
                ]

                if let stages = sleepData.stages {
                    args["stages"] = stages
                }

                // queueMutation is SYNCHRONOUS - queues for later if offline
                queueMutationAndSchedule("src/healthIngestion:ingestSleep", args: args)
            }

            // Attempt to send queued mutations (serialized to prevent concurrent access)
            await serializedRetry()
        }
    }

    private func handleNewWorkouts(_ workouts: [HKWorkout]) {
        guard let userId = currentUserId else {
            print("[SyncService] handleNewWorkouts: No currentUserId, skipping")
            return
        }
        print("[SyncService] handleNewWorkouts: Processing \(workouts.count) workouts for user \(userId)")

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

                if let name = workoutData.name { args["name"] = name }

                // Build cardio object
                var cardio: [String: Any] = [:]
                if let distance = workoutData.distance {
                    cardio["distance"] = distance
                }
                if let calories = workoutData.calories {
                    cardio["calories"] = calories
                }
                if let avgHR = workoutData.avgHeartRate {
                    cardio["avgHeartRate"] = avgHR
                }
                if let maxHR = workoutData.maxHeartRate {
                    cardio["maxHeartRate"] = maxHR
                }
                if let zones = workoutData.heartRateZones {
                    cardio["heartRateZones"] = [
                        "zone1Seconds": zones.zone1Seconds,
                        "zone2Seconds": zones.zone2Seconds,
                        "zone3Seconds": zones.zone3Seconds,
                        "zone4Seconds": zones.zone4Seconds,
                        "zone5Seconds": zones.zone5Seconds,
                    ]
                }

                if !cardio.isEmpty {
                    args["cardio"] = cardio
                }

                print("[SyncService] Queueing ingestWorkout mutation for \(workoutData.date)")
                queueMutationAndSchedule("src/healthIngestion:ingestWorkout", args: args)
            }

            print("[SyncService] All workouts queued, triggering serializedRetry")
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
                updatePendingSnapshot(
                    userId: userId,
                    date: date,
                    ingestionMode: currentIngestionMode,
                    hrvAverage: avgValue
                )
            }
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
                updatePendingSnapshot(
                    userId: userId,
                    date: date,
                    ingestionMode: currentIngestionMode,
                    restingHeartRate: Int(value)
                )
            }
        }
    }

    private func handleNewSteps(_ samples: [HKQuantitySample]) {
        guard let userId = currentUserId else { return }

        Task {
            let stepsByDate = sumByDate(samples) { sample in
                sample.quantity.doubleValue(for: HKUnit.count())
            }

            for (date, total) in stepsByDate {
                updatePendingSnapshot(
                    userId: userId,
                    date: date,
                    ingestionMode: currentIngestionMode,
                    steps: Int(total)
                )
            }
        }
    }

    private func handleNewCalories(_ samples: [HKQuantitySample]) {
        guard let userId = currentUserId else { return }

        Task {
            let caloriesByDate = sumByDate(samples) { sample in
                sample.quantity.doubleValue(for: HKUnit.kilocalorie())
            }

            for (date, total) in caloriesByDate {
                updatePendingSnapshot(
                    userId: userId,
                    date: date,
                    ingestionMode: currentIngestionMode,
                    activeCalories: Int(total)
                )
            }
        }
    }

    private func updatePendingSnapshot(
        userId: String,
        date: String,
        ingestionMode: String,
        hrvAverage: Double? = nil,
        restingHeartRate: Int? = nil,
        steps: Int? = nil,
        activeCalories: Int? = nil
    ) {
        var snapshot = pendingSnapshots[date] ?? PendingSnapshot(
            date: date,
            ingestionMode: ingestionMode,
            hrvAverage: nil,
            restingHeartRate: nil,
            steps: nil,
            activeCalories: nil
        )

        if let hrvAverage { snapshot.hrvAverage = hrvAverage }
        if let restingHeartRate { snapshot.restingHeartRate = restingHeartRate }
        if let steps { snapshot.steps = steps }
        if let activeCalories { snapshot.activeCalories = activeCalories }
        snapshot.ingestionMode = ingestionMode

        pendingSnapshots[date] = snapshot
        scheduleSnapshotFlush(userId: userId, date: date)
    }

    private func scheduleSnapshotFlush(userId: String, date: String) {
        pendingSnapshotTasks[date]?.cancel()
        pendingSnapshotTasks[date] = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: snapshotFlushDelayNs)
            } catch {
                return
            }

            await flushSnapshot(userId: userId, date: date)
        }
    }

    private func flushAllPendingSnapshots() async {
        guard let userId = currentUserId else {
            pendingSnapshotTasks.values.forEach { $0.cancel() }
            pendingSnapshotTasks.removeAll()
            pendingSnapshots.removeAll()
            return
        }

        let dates = Array(pendingSnapshots.keys)
        for date in dates {
            await flushSnapshot(userId: userId, date: date)
        }
    }

    private func flushSnapshot(userId: String, date: String) async {
        guard let snapshot = pendingSnapshots.removeValue(forKey: date) else { return }

        pendingSnapshotTasks[date]?.cancel()
        pendingSnapshotTasks[date] = nil

        var args: [String: Any] = [
            "userId": userId,
            "date": snapshot.date,
            "ingestionMode": snapshot.ingestionMode
        ]

        if let hrvAverage = snapshot.hrvAverage { args["hrvAverage"] = hrvAverage }
        if let restingHeartRate = snapshot.restingHeartRate { args["restingHeartRate"] = restingHeartRate }
        if let steps = snapshot.steps { args["steps"] = steps }
        if let activeCalories = snapshot.activeCalories { args["activeCalories"] = activeCalories }

        guard args.count > 3 else {
            print("[SyncService] flushSnapshot: No metrics for \(snapshot.date), skipping")
            return
        }

        queueMutationAndSchedule("src/healthIngestion:ingestHeartRate", args: args)
        await serializedRetry()
    }

    // MARK: - Real-time Aggregation Helpers

    private func aggregateByDate(_ samples: [HKQuantitySample], _ extractor: (HKQuantitySample) -> Double) -> [(String, Double)] {
        var byDate: [String: [Double]] = [:]
        let formatter = ISO8601DateFormatter()

        for sample in samples {
            let date = String(formatter.string(from: sample.endDate).prefix(10))
            byDate[date, default: []].append(extractor(sample))
        }

        return byDate.map { ($0.key, $0.value.reduce(0, +) / Double($0.value.count)) }
    }

    private func sumByDate(_ samples: [HKQuantitySample], _ extractor: (HKQuantitySample) -> Double) -> [(String, Double)] {
        var byDate: [String: Double] = [:]
        let formatter = ISO8601DateFormatter()

        for sample in samples {
            let date = String(formatter.string(from: sample.endDate).prefix(10))
            byDate[date, default: 0] += extractor(sample)
        }

        return byDate.map { ($0.key, $0.value) }
    }

    private func latestByDate(_ samples: [HKQuantitySample], _ extractor: (HKQuantitySample) -> Double) -> [(String, Double)] {
        var byDate: [String: (Date, Double)] = [:]
        let formatter = ISO8601DateFormatter()

        for sample in samples {
            let date = String(formatter.string(from: sample.endDate).prefix(10))
            if byDate[date] == nil || sample.endDate > byDate[date]!.0 {
                byDate[date] = (sample.endDate, extractor(sample))
            }
        }

        return byDate.map { ($0.key, $0.value.1) }
    }

    // MARK: - Public API (Historic Sync)

    /// Sync historic health data to Convex
    /// - Parameters:
    ///   - userId: The user's Convex profile ID
    ///   - weeks: Number of weeks of historic data to sync (default: 4 for ~30 days)
    /// - Returns: SyncResult with details of what was synced
    func syncHistoricData(userId: String, weeks: Int = 4) async throws -> SyncResult {
        guard !isSyncing else {
            throw SyncError.alreadySyncing
        }

        isSyncing = true
        error = nil
        syncProgress = SyncProgress(current: 0, total: 0, phase: .fetchingData)

        print("[iOSSyncService] Starting historic sync for user \(userId), \(weeks) weeks")

        do {
            // 1. Fetch all historic data
            let historicData = await healthKit.fetchHistoricData(weeks: weeks)

            if historicData.isEmpty {
                print("[iOSSyncService] No historic data found")
                let result = SyncResult(
                    success: true,
                    timestamp: Date(),
                    sleepDaysSynced: 0,
                    workoutsSynced: 0,
                    dailyStatsSynced: 0,
                    error: nil
                )
                lastSyncResult = result
                isSyncing = false
                syncProgress = SyncProgress(current: 0, total: 0, phase: .complete)
                return result
            }

            // 2. Sync sleep data (grouped by night)
            let sleepByNight = aggregateSleepByNight(historicData.sleepSamples)
            syncProgress = SyncProgress(current: 0, total: sleepByNight.count, phase: .syncingSleep)

            var sleepDaysSynced = 0
            for (index, (date, sleepData)) in sleepByNight.enumerated() {
                do {
                    // Fetch overnight HRV for this sleep window
                    let overnightHRV = averageHRVInWindow(
                        samples: historicData.hrvSamples,
                        start: sleepData.startTime,
                        end: sleepData.endTime
                    )

                    try await syncSleep(
                        userId: userId,
                        data: sleepData,
                        overnightHRV: overnightHRV
                    )
                    sleepDaysSynced += 1
                    syncProgress = SyncProgress(current: index + 1, total: sleepByNight.count, phase: .syncingSleep)
                } catch {
                    print("[iOSSyncService] Failed to sync sleep for \(date): \(error)")
                }
            }

            // 3. Sync workouts
            syncProgress = SyncProgress(current: 0, total: historicData.workoutSamples.count, phase: .syncingWorkouts)

            var workoutsSynced = 0
            for (index, workout) in historicData.workoutSamples.enumerated() {
                do {
                    let workoutData = await transformWorkout(workout)
                    try await syncWorkout(userId: userId, data: workoutData)
                    workoutsSynced += 1
                    syncProgress = SyncProgress(current: index + 1, total: historicData.workoutSamples.count, phase: .syncingWorkouts)
                } catch {
                    print("[iOSSyncService] Failed to sync workout: \(error)")
                }
            }

            // 4. Sync daily health snapshots (HRV, RHR, steps, calories by day)
            let dailyStats = aggregateDailyStats(
                hrvSamples: historicData.hrvSamples,
                rhrSamples: historicData.rhrSamples,
                stepsSamples: historicData.stepsSamples,
                caloriesSamples: historicData.caloriesSamples
            )
            syncProgress = SyncProgress(current: 0, total: dailyStats.count, phase: .syncingDailyStats)

            var dailyStatsSynced = 0
            for (index, (date, stats)) in dailyStats.enumerated() {
                do {
                    try await syncHealthSnapshot(userId: userId, date: date, stats: stats)
                    dailyStatsSynced += 1
                    syncProgress = SyncProgress(current: index + 1, total: dailyStats.count, phase: .syncingDailyStats)
                } catch {
                    print("[iOSSyncService] Failed to sync daily stats for \(date): \(error)")
                }
            }

            // 5. Success!
            syncProgress = SyncProgress(current: 1, total: 1, phase: .complete)

            let result = SyncResult(
                success: true,
                timestamp: Date(),
                sleepDaysSynced: sleepDaysSynced,
                workoutsSynced: workoutsSynced,
                dailyStatsSynced: dailyStatsSynced,
                error: nil
            )

            print("[iOSSyncService] Sync complete: \(result.totalItems) items synced")
            lastSyncResult = result
            isSyncing = false
            return result

        } catch {
            print("[iOSSyncService] Sync failed: \(error)")
            self.error = error.localizedDescription
            let result = SyncResult(
                success: false,
                timestamp: Date(),
                sleepDaysSynced: 0,
                workoutsSynced: 0,
                dailyStatsSynced: 0,
                error: error.localizedDescription
            )
            lastSyncResult = result
            isSyncing = false
            throw error
        }
    }

    // MARK: - Data Transformation

    /// Aggregate sleep samples into nights (grouped by wake-up date)
    private func aggregateSleepByNight(_ samples: [HKCategorySample]) -> [(String, SleepData)] {
        print("[iOSSyncService] aggregateSleepByNight: received \(samples.count) raw samples")

        // Separate samples by type
        var inBedSamples: [HKCategorySample] = []
        var actualSleepSamples: [HKCategorySample] = []

        // Log and categorize sample types
        if #available(iOS 16.0, *) {
            var typeCounts: [String: Int] = [:]
            for sample in samples {
                let value = HKCategoryValueSleepAnalysis(rawValue: sample.value)
                let typeName: String
                switch value {
                case .inBed:
                    typeName = "inBed"
                    inBedSamples.append(sample)
                case .asleepUnspecified:
                    typeName = "asleepUnspecified"
                    actualSleepSamples.append(sample)
                case .awake:
                    typeName = "awake"
                    actualSleepSamples.append(sample)
                case .asleepCore:
                    typeName = "asleepCore"
                    actualSleepSamples.append(sample)
                case .asleepDeep:
                    typeName = "asleepDeep"
                    actualSleepSamples.append(sample)
                case .asleepREM:
                    typeName = "asleepREM"
                    actualSleepSamples.append(sample)
                default:
                    typeName = "unknown(\(sample.value))"
                    // Include unknown types as actual sleep (conservative)
                    actualSleepSamples.append(sample)
                }
                typeCounts[typeName, default: 0] += 1
            }
            print("[iOSSyncService] Sleep sample types: \(typeCounts)")
        } else {
            // Pre-iOS 16 handling
            for sample in samples {
                if sample.value == HKCategoryValueSleepAnalysis.inBed.rawValue {
                    inBedSamples.append(sample)
                } else {
                    actualSleepSamples.append(sample)
                }
            }
        }

        print("[iOSSyncService] Actual sleep samples: \(actualSleepSamples.count), inBed samples: \(inBedSamples.count)")

        // Determine which samples to use:
        // - Prefer actual sleep samples (stages)
        // - Fall back to inBed if no actual sleep data exists for a night
        let calendar = Calendar.current

        // Use LOCAL timezone for date formatting (consistent with hour filtering)
        let localDateFormatter = DateFormatter()
        localDateFormatter.dateFormat = "yyyy-MM-dd"
        localDateFormatter.timeZone = calendar.timeZone

        // Helper: Determine the "wake date" for a sleep sample
        // - Samples ending 6pm-midnight: assign to NEXT day (this is going-to-bed time)
        // - Samples ending midnight-6pm: assign to CURRENT day (this is wake-up time)
        func wakeDate(for sample: HKCategorySample) -> String {
            let hour = calendar.component(.hour, from: sample.endDate)

            if hour >= 18 {
                // 6pm-midnight: This is "going to bed" - assign to tomorrow
                let tomorrow = calendar.date(byAdding: .day, value: 1, to: sample.endDate)!
                return localDateFormatter.string(from: tomorrow)
            } else {
                // Midnight-6pm: This is "waking up" - assign to today (local date)
                return localDateFormatter.string(from: sample.endDate)
            }
        }

        // Group actual sleep samples by wake-up date (LOCAL timezone)
        // Samples ending in evening (6pm-midnight) are assigned to next day
        var sleepByDate: [String: [HKCategorySample]] = [:]
        for sample in actualSleepSamples {
            let date = wakeDate(for: sample)
            let hour = calendar.component(.hour, from: sample.endDate)
            let originalDate = localDateFormatter.string(from: sample.endDate)
            if date != originalDate {
                print("[iOSSyncService] Reassigning sample from \(originalDate) to \(date) (ends at hour \(hour) local)")
            }
            sleepByDate[date, default: []].append(sample)
        }

        // Group inBed samples by wake-up date (for fallback)
        var inBedByDate: [String: [HKCategorySample]] = [:]
        for sample in inBedSamples {
            let date = wakeDate(for: sample)
            inBedByDate[date, default: []].append(sample)
        }

        // Get all unique dates from both
        let allDates = Set(sleepByDate.keys).union(inBedByDate.keys).sorted()
        print("[iOSSyncService] Found sleep data for dates: \(allDates)")

        // Aggregate each night
        var result: [(String, SleepData)] = []
        for date in allDates {
            // Prefer actual sleep samples, fall back to inBed
            if let sleepSamples = sleepByDate[date], !sleepSamples.isEmpty {
                if let aggregated = aggregateSleepSamples(sleepSamples, date: date) {
                    result.append((date, aggregated))
                    print("[iOSSyncService] Night \(date): \(sleepSamples.count) actual sleep samples → \(aggregated.durationMinutes) minutes")
                }
            } else if let inBed = inBedByDate[date], !inBed.isEmpty {
                // Fallback to inBed - create sleep data without stages
                if let aggregated = aggregateInBedSamples(inBed, date: date) {
                    result.append((date, aggregated))
                    print("[iOSSyncService] Night \(date): \(inBed.count) inBed samples (fallback) → \(aggregated.durationMinutes) minutes")
                }
            }
        }

        print("[iOSSyncService] Total nights aggregated: \(result.count)")
        return result
    }

    /// Aggregate inBed samples when no actual sleep data exists (fallback)
    private func aggregateInBedSamples(_ samples: [HKCategorySample], date: String) -> SleepData? {
        guard !samples.isEmpty else { return nil }

        // Deduplicate overlapping samples
        let deduplicatedSamples = deduplicateOverlappingSamples(samples)

        let sortedSamples = deduplicatedSamples.sorted { $0.startDate < $1.startDate }
        let startTime = sortedSamples.first!.startDate
        let endTime = sortedSamples.last!.endDate
        let totalMinutes = deduplicatedSamples.reduce(0) { $0 + Int($1.endDate.timeIntervalSince($1.startDate) / 60) }

        // No stage data available for inBed samples
        return SleepData(
            date: date,
            startTime: startTime,
            endTime: endTime,
            durationMinutes: totalMinutes,
            stages: nil
        )
    }

    /// Aggregate multiple sleep samples for a single night
    private func aggregateSleepSamples(_ samples: [HKCategorySample], date: String) -> SleepData? {
        guard !samples.isEmpty else { return nil }

        // Deduplicate overlapping samples - prefer smaller (stage-level) samples over aggregate ones
        let deduplicatedSamples = deduplicateOverlappingSamples(samples)
        print("[iOSSyncService] Deduplication: \(samples.count) → \(deduplicatedSamples.count) samples for \(date)")

        let sortedSamples = deduplicatedSamples.sorted { $0.startDate < $1.startDate }
        let startTime = sortedSamples.first!.startDate
        let endTime = sortedSamples.last!.endDate
        let totalMinutes = deduplicatedSamples.reduce(0) { $0 + Int($1.endDate.timeIntervalSince($1.startDate) / 60) }

        // Calculate sleep stages if available
        var stages: [String: Int]? = nil
        if #available(iOS 16.0, *) {
            var awake = 0, light = 0, deep = 0, rem = 0

            for sample in deduplicatedSamples {
                let duration = Int(sample.endDate.timeIntervalSince(sample.startDate) / 60)
                switch HKCategoryValueSleepAnalysis(rawValue: sample.value) {
                case .awake:
                    awake += duration
                case .asleepCore:
                    light += duration
                case .asleepDeep:
                    deep += duration
                case .asleepREM:
                    rem += duration
                default:
                    break
                }
            }

            stages = ["awake": awake, "light": light, "deep": deep, "rem": rem]
        }

        return SleepData(
            date: date,
            startTime: startTime,
            endTime: endTime,
            durationMinutes: totalMinutes,
            stages: stages
        )
    }

    /// Remove overlapping sleep samples to prevent double-counting
    /// HealthKit can return both aggregate samples AND individual stage samples that overlap
    /// We prefer smaller (stage-level) samples as they have more detail
    private func deduplicateOverlappingSamples(_ samples: [HKCategorySample]) -> [HKCategorySample] {
        guard samples.count > 1 else { return samples }

        // Sort by duration (smallest first) - we prefer stage-level samples over aggregates
        let sortedByDuration = samples.sorted {
            $0.endDate.timeIntervalSince($0.startDate) < $1.endDate.timeIntervalSince($1.startDate)
        }

        var result: [HKCategorySample] = []
        var coveredRanges: [(start: Date, end: Date)] = []

        for sample in sortedByDuration {
            let sampleStart = sample.startDate
            let sampleEnd = sample.endDate

            // Check if this sample overlaps significantly with already-added samples
            var isOverlapping = false
            for range in coveredRanges {
                // Calculate overlap
                let overlapStart = max(sampleStart, range.start)
                let overlapEnd = min(sampleEnd, range.end)

                if overlapStart < overlapEnd {
                    let overlapDuration = overlapEnd.timeIntervalSince(overlapStart)
                    let sampleDuration = sampleEnd.timeIntervalSince(sampleStart)

                    // If >50% of this sample overlaps with existing coverage, skip it
                    if overlapDuration / sampleDuration > 0.5 {
                        isOverlapping = true
                        break
                    }
                }
            }

            if !isOverlapping {
                result.append(sample)
                coveredRanges.append((start: sampleStart, end: sampleEnd))
            }
        }

        return result
    }

    /// Transform a HealthKit workout to our data model
    private func transformWorkout(_ workout: HKWorkout) async -> WorkoutData {
        let dateFormatter = ISO8601DateFormatter()
        let date = String(dateFormatter.string(from: workout.endDate).prefix(10))

        let type = mapWorkoutType(workout.workoutActivityType)
        let name = workout.workoutActivityType.displayName

        var distance: Double? = nil
        var calories: Double? = nil

        if let dist = workout.totalDistance?.doubleValue(for: .meter()) {
            distance = dist
        }
        if let cal = workout.totalEnergyBurned?.doubleValue(for: .kilocalorie()) {
            calories = cal
        }

        // Fetch heart rate during workout for avg/max and zones
        let hrSamples = await healthKit.fetchHeartRateInRange(start: workout.startDate, end: workout.endDate)
        var avgHeartRate: Double? = nil
        var maxHeartRate: Double? = nil
        var zones: HeartRateZones? = nil

        if !hrSamples.isEmpty {
            let bpmUnit = HKUnit.count().unitDivided(by: .minute())
            let hrValues = hrSamples.map { $0.quantity.doubleValue(for: bpmUnit) }
            avgHeartRate = hrValues.reduce(0, +) / Double(hrValues.count)
            maxHeartRate = hrValues.max()

            // Calculate zones using estimated max HR (220 - age, default 190)
            zones = calculateHeartRateZones(samples: hrSamples, maxHR: 190)
        }

        return WorkoutData(
            date: date,
            startTime: workout.startDate,
            endTime: workout.endDate,
            durationMinutes: Int(workout.duration / 60),
            type: type,
            name: name,
            distance: distance,
            calories: calories,
            avgHeartRate: avgHeartRate,
            maxHeartRate: maxHeartRate,
            heartRateZones: zones
        )
    }

    /// Calculate time spent in each heart rate zone
    private func calculateHeartRateZones(samples: [HKQuantitySample], maxHR: Double) -> HeartRateZones {
        var zone1 = 0, zone2 = 0, zone3 = 0, zone4 = 0, zone5 = 0
        let bpmUnit = HKUnit.count().unitDivided(by: .minute())

        for i in 0..<samples.count {
            let sample = samples[i]
            let hr = sample.quantity.doubleValue(for: bpmUnit)
            let hrPercent = hr / maxHR

            // Calculate duration until next sample
            let duration: TimeInterval
            if i + 1 < samples.count {
                duration = samples[i + 1].startDate.timeIntervalSince(sample.startDate)
            } else {
                duration = sample.endDate.timeIntervalSince(sample.startDate)
            }
            let seconds = Int(min(duration, 60)) // Cap at 60s

            switch hrPercent {
            case ..<0.6:
                zone1 += seconds
            case 0.6..<0.7:
                zone2 += seconds
            case 0.7..<0.8:
                zone3 += seconds
            case 0.8..<0.9:
                zone4 += seconds
            default:
                zone5 += seconds
            }
        }

        return HeartRateZones(
            zone1Seconds: zone1,
            zone2Seconds: zone2,
            zone3Seconds: zone3,
            zone4Seconds: zone4,
            zone5Seconds: zone5
        )
    }

    /// Aggregate daily stats (HRV, RHR, steps, calories) by date
    private func aggregateDailyStats(
        hrvSamples: [HKQuantitySample],
        rhrSamples: [HKQuantitySample],
        stepsSamples: [HKQuantitySample],
        caloriesSamples: [HKQuantitySample]
    ) -> [(String, DailyStats)] {
        var statsByDate: [String: DailyStats] = [:]
        let dateFormatter = ISO8601DateFormatter()

        // Aggregate HRV by date (average)
        var hrvByDate: [String: [Double]] = [:]
        for sample in hrvSamples {
            let date = String(dateFormatter.string(from: sample.endDate).prefix(10))
            let value = sample.quantity.doubleValue(for: HKUnit.secondUnit(with: .milli))
            hrvByDate[date, default: []].append(value)
        }

        // Aggregate RHR by date (use most recent)
        var rhrByDate: [String: Double] = [:]
        for sample in rhrSamples {
            let date = String(dateFormatter.string(from: sample.endDate).prefix(10))
            let value = sample.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
            rhrByDate[date] = value // Last one wins (most recent)
        }

        // Aggregate steps by date (sum)
        var stepsByDate: [String: Double] = [:]
        for sample in stepsSamples {
            let date = String(dateFormatter.string(from: sample.endDate).prefix(10))
            let value = sample.quantity.doubleValue(for: HKUnit.count())
            stepsByDate[date, default: 0] += value
        }

        // Aggregate calories by date (sum)
        var caloriesByDate: [String: Double] = [:]
        for sample in caloriesSamples {
            let date = String(dateFormatter.string(from: sample.endDate).prefix(10))
            let value = sample.quantity.doubleValue(for: HKUnit.kilocalorie())
            caloriesByDate[date, default: 0] += value
        }

        // Combine all dates
        let allDates = Set(hrvByDate.keys)
            .union(rhrByDate.keys)
            .union(stepsByDate.keys)
            .union(caloriesByDate.keys)

        for date in allDates {
            let hrvValues = hrvByDate[date] ?? []
            let avgHRV = hrvValues.isEmpty ? nil : hrvValues.reduce(0, +) / Double(hrvValues.count)

            statsByDate[date] = DailyStats(
                hrvAverage: avgHRV,
                restingHeartRate: rhrByDate[date],
                steps: stepsByDate[date].map { Int($0) },
                activeCalories: caloriesByDate[date]
            )
        }

        return statsByDate.sorted { $0.key < $1.key }
    }

    /// Get average HRV in a time window (for overnight HRV calculation)
    private func averageHRVInWindow(samples: [HKQuantitySample], start: Date, end: Date) -> Double? {
        let windowSamples = samples.filter { $0.startDate >= start && $0.endDate <= end }
        guard !windowSamples.isEmpty else { return nil }

        let msUnit = HKUnit.secondUnit(with: .milli)
        let values = windowSamples.map { $0.quantity.doubleValue(for: msUnit) }
        return values.reduce(0, +) / Double(values.count)
    }

    /// Map HealthKit workout type to our type string
    private func mapWorkoutType(_ activityType: HKWorkoutActivityType) -> String {
        switch activityType {
        case .traditionalStrengthTraining, .functionalStrengthTraining:
            return "strength"
        case .running, .cycling, .swimming, .rowing, .elliptical, .stairClimbing:
            return "cardio"
        case .highIntensityIntervalTraining, .crossTraining:
            return "hiit"
        case .yoga, .pilates, .flexibility:
            return "flexibility"
        case .soccer, .basketball, .tennis, .golf, .hiking, .climbing:
            return "sport"
        default:
            return "other"
        }
    }

    // MARK: - Convex Sync

    /// Sync a sleep record to Convex
    private func syncSleep(userId: String, data: SleepData, overnightHRV: Double?) async throws {
        var args: [String: Any] = [
            "userId": userId,
            "date": data.date,
            "startTime": Int(data.startTime.timeIntervalSince1970 * 1000),
            "endTime": Int(data.endTime.timeIntervalSince1970 * 1000),
            "durationMinutes": data.durationMinutes,
            "source": "apple_health",
            "ingestionMode": "backfill"
        ]

        if let stages = data.stages {
            args["stages"] = stages
        }
        if let hrv = overnightHRV {
            args["hrvOvernight"] = hrv
        }

        try await convexClient.mutation("src/healthIngestion:ingestSleep", args: args)
    }

    /// Sync a workout to Convex
    private func syncWorkout(userId: String, data: WorkoutData) async throws {
        var args: [String: Any] = [
            "userId": userId,
            "date": data.date,
            "startTime": Int(data.startTime.timeIntervalSince1970 * 1000),
            "endTime": Int(data.endTime.timeIntervalSince1970 * 1000),
            "durationMinutes": data.durationMinutes,
            "type": data.type,
            "source": "apple_health",
            "ingestionMode": "backfill"
        ]

        if let name = data.name {
            args["name"] = name
        }

        // Build cardio object
        var cardio: [String: Any] = [:]
        if let distance = data.distance {
            cardio["distance"] = distance
        }
        if let calories = data.calories {
            cardio["calories"] = calories
        }
        if let avgHR = data.avgHeartRate {
            cardio["avgHeartRate"] = avgHR
        }
        if let maxHR = data.maxHeartRate {
            cardio["maxHeartRate"] = maxHR
        }
        if let zones = data.heartRateZones {
            cardio["heartRateZones"] = [
                "zone1Seconds": zones.zone1Seconds,
                "zone2Seconds": zones.zone2Seconds,
                "zone3Seconds": zones.zone3Seconds,
                "zone4Seconds": zones.zone4Seconds,
                "zone5Seconds": zones.zone5Seconds,
            ]
        }

        if !cardio.isEmpty {
            args["cardio"] = cardio
        }

        try await convexClient.mutation("src/healthIngestion:ingestWorkout", args: args)
    }

    /// Sync daily health snapshot to Convex
    private func syncHealthSnapshot(userId: String, date: String, stats: DailyStats) async throws {
        var args: [String: Any] = [
            "userId": userId,
            "date": date,
            "ingestionMode": "backfill"
        ]

        if let hrv = stats.hrvAverage {
            args["hrvAverage"] = hrv
        }
        if let rhr = stats.restingHeartRate {
            args["restingHeartRate"] = rhr
        }
        if let steps = stats.steps {
            args["steps"] = steps
        }
        if let calories = stats.activeCalories {
            args["activeCalories"] = calories
        }

        // Only sync if we have at least one value
        guard args.count > 3 else { return }

        try await convexClient.mutation("src/healthIngestion:ingestHeartRate", args: args)
    }
}

// MARK: - Data Models

struct SleepData {
    let date: String
    let startTime: Date
    let endTime: Date
    let durationMinutes: Int
    let stages: [String: Int]?
}

struct WorkoutData {
    let date: String
    let startTime: Date
    let endTime: Date
    let durationMinutes: Int
    let type: String
    let name: String?
    let distance: Double?
    let calories: Double?
    let avgHeartRate: Double?
    let maxHeartRate: Double?
    let heartRateZones: HeartRateZones?
}

struct HeartRateZones {
    let zone1Seconds: Int  // Recovery (<60% max HR)
    let zone2Seconds: Int  // Aerobic (60-70%)
    let zone3Seconds: Int  // Tempo (70-80%)
    let zone4Seconds: Int  // Threshold (80-90%)
    let zone5Seconds: Int  // VO2max (90%+)
}

struct DailyStats {
    let hrvAverage: Double?
    let restingHeartRate: Double?
    let steps: Int?
    let activeCalories: Double?
}

enum SyncError: Error {
    case alreadySyncing
    case noHealthData
    case networkError(String)
}

// MARK: - HKWorkoutActivityType Extension

extension HKWorkoutActivityType {
    var displayName: String {
        switch self {
        case .running: return "Run"
        case .cycling: return "Bike"
        case .swimming: return "Swim"
        case .traditionalStrengthTraining: return "Strength Training"
        case .functionalStrengthTraining: return "Functional Training"
        case .highIntensityIntervalTraining: return "HIIT"
        case .yoga: return "Yoga"
        case .pilates: return "Pilates"
        case .rowing: return "Row"
        case .elliptical: return "Elliptical"
        case .stairClimbing: return "Stairs"
        case .hiking: return "Hike"
        case .crossTraining: return "Cross Training"
        default: return "Workout"
        }
    }
}
