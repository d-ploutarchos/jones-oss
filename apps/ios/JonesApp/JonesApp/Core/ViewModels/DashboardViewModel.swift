import SwiftUI

/// ViewModel for the dashboard screen
@MainActor
class DashboardViewModel: ObservableObject {
    @Published var recoveryScore: Int = 0
    @Published var sleepScore: Int = 0
    @Published var strainScore: Int = 0
    @Published var isLoading: Bool = false
    @Published var lastSyncTime: Date?
    @Published var hasData: Bool = false
    @Published var error: String?

    // HRV metrics
    @Published var hrv: Int = 0
    @Published var restingHeartRate: Int = 0
    @Published var sleepHours: Double = 0

    // Strain factors
    @Published var activityMinutes: Int = 0
    @Published var peakHeartRate: Int = 0
    @Published var caloriesBurned: Int = 0

    // Sleep factors
    @Published var sleepDuration: String = "0h 0m"
    @Published var remSleep: String = "0h 0m"
    @Published var deepSleep: String = "0h 0m"

    // Trends
    @Published var recoveryTrend: Int = 0
    @Published var sleepTrend: Int = 0
    @Published var strainTrend: Int = 0

    // Recent activities
    @Published var recentActivities: [RecentActivity] = []

    // Training recommendation
    @Published var trainingRecommendation: String = "normal"
    @Published var syncStatus: SyncStatus = .idle

    // Private
    private let convexClient: ConvexClient
    private var userId: String?
    private var refreshTask: Task<Void, Never>?
    private var refreshGeneration: Int = 0
    private var syncStatusTask: Task<Void, Never>?

    init() {
        self.convexClient = ConvexClient(deploymentURL: AppConfiguration.shared.convexURL)
        // Load demo data initially
        loadDemoData()
    }

    /// Set the user ID for fetching data
    func setUserId(_ id: String) {
        self.userId = id
    }

    /// Load demo data for preview purposes
    func loadDemoData() {
        recoveryScore = 72
        sleepScore = 68
        strainScore = 45

        hrv = 48
        restingHeartRate = 62
        sleepHours = 7.2

        activityMinutes = 45
        peakHeartRate = 165
        caloriesBurned = 2150

        sleepDuration = "7h 15m"
        remSleep = "1h 45m"
        deepSleep = "1h 20m"

        recoveryTrend = 5
        sleepTrend = 2
        strainTrend = -8

        recentActivities = [
            RecentActivity(
                icon: "figure.strengthtraining.traditional",
                title: "Strength Training",
                subtitle: "Yesterday, 45 min",
                strain: 12.4
            ),
            RecentActivity(
                icon: "figure.run",
                title: "Running",
                subtitle: "2 days ago, 32 min",
                strain: 8.2
            )
        ]

        lastSyncTime = Date()
        hasData = false
    }

    /// Refresh data from backend (also triggers HealthKit sync)
    func refresh() async {
        guard let userId = userId else {
            print("[DashboardViewModel] refresh() - No userId set, returning early")
            return
        }

        refreshTask?.cancel()
        setSyncStatus(.syncing)
        refreshGeneration += 1
        let generation = refreshGeneration
        let task = Task { [weak self] in
            guard let self else { return }

            // First, sync any pending HealthKit data to Convex
            print("[DashboardViewModel] Triggering HealthKit manual sync...")
            await iOSSyncService.shared.manualSync()

            // Then fetch fresh data from backend
            await self.performRefresh(userId: userId, generation: generation)
        }
        refreshTask = task
        await task.value
    }

    private func performRefresh(userId: String, generation: Int) async {
        print("[DashboardViewModel] refresh() - Starting refresh for userId: \(userId)")
        isLoading = true
        error = nil
        defer {
            if generation == refreshGeneration {
                isLoading = false
                print("[DashboardViewModel] refresh() complete")
            }
        }

        do {
            // Fetch today's status (three rings)
            print("[DashboardViewModel] Fetching getTodayStatus...")
            let todayStatus: TodayStatusResponse = try await convexClient.query(
                "src/metrics:getTodayStatus",
                args: ["userId": userId]
            )
            print("[DashboardViewModel] getTodayStatus received - rings: \(todayStatus.rings != nil)")

            // Fetch overnight summary (HRV, RHR, sleep)
            print("[DashboardViewModel] Fetching getOvernightSummary...")
            let overnightSummary: OvernightSummaryResponse = try await convexClient.query(
                "src/metrics:getOvernightSummary",
                args: ["userId": userId]
            )
            print("[DashboardViewModel] getOvernightSummary received - hrv: \(overnightSummary.hrvMs ?? -1)")

            // Fetch recent activity
            print("[DashboardViewModel] Fetching getRecentActivity...")
            let recentActivity: RecentActivityResponse = try await convexClient.query(
                "src/metrics:getRecentActivity",
                args: ["userId": userId, "days": 7]
            )
            print("[DashboardViewModel] getRecentActivity received - \(recentActivity.workouts.count) workouts")

            // Update UI with real data
            print("[DashboardViewModel] Updating UI with fetched data...")
            guard generation == refreshGeneration else {
                print("[DashboardViewModel] refresh() - Skipping stale update")
                return
            }
            updateFromBackend(
                todayStatus: todayStatus,
                overnightSummary: overnightSummary,
                recentActivity: recentActivity
            )
            print("[DashboardViewModel] UI updated - recoveryScore: \(recoveryScore), strainScore: \(strainScore)")

            hasData = true
            lastSyncTime = Date()
            setSyncStatus(.synced(Date()), autoHideAfter: 2.5)

        } catch {
            if isCancellation(error) {
                print("[DashboardViewModel] refresh() cancelled")
                if generation == refreshGeneration {
                    setSyncStatus(.idle)
                }
                return
            }
            guard generation == refreshGeneration else { return }
            print("[DashboardViewModel] Error fetching data: \(error)")
            self.error = error.localizedDescription
            setSyncStatus(.failed(error.localizedDescription), autoHideAfter: 2.5)
            // Keep existing data on error
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError {
            return true
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return true
        }
        return false
    }

    private func setSyncStatus(_ status: SyncStatus, autoHideAfter seconds: Double? = nil) {
        syncStatusTask?.cancel()
        syncStatus = status
        guard let seconds else { return }
        let nanoseconds = UInt64(seconds * 1_000_000_000)
        syncStatusTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard let self else { return }
            if case .syncing = self.syncStatus {
                return
            }
            self.syncStatus = .idle
        }
    }

    private func updateFromBackend(
        todayStatus: TodayStatusResponse,
        overnightSummary: OvernightSummaryResponse,
        recentActivity: RecentActivityResponse
    ) {
        // Update three rings
        if let rings = todayStatus.rings {
            recoveryScore = rings.recovery.score
            sleepScore = rings.sleep.score
            strainScore = rings.strain.score
        }

        // Update training recommendation
        trainingRecommendation = todayStatus.recommendation

        // Update HRV and RHR (convert from Double to Int for display)
        if let hrvMs = overnightSummary.hrvMs {
            hrv = Int(hrvMs.rounded())
        }
        if let rhrBpm = overnightSummary.rhrBpm {
            restingHeartRate = Int(rhrBpm.rounded())
        }
        if let hours = overnightSummary.sleepHours {
            sleepHours = hours
            sleepDuration = formatHours(hours)
        }

        // Update activity metrics from strain components or recent activity
        activityMinutes = Int(recentActivity.workouts.totalMinutes) / max(1, recentActivity.workouts.count)

        // Update recent activities
        recentActivities = recentActivity.workouts.list.prefix(3).map { workout in
            RecentActivity(
                icon: iconForWorkoutType(workout.type),
                title: workout.name ?? workout.type.capitalized,
                subtitle: "\(workout.date), \(workout.durationMinutes) min",
                strain: Double(workout.strainContribution ?? 0)
            )
        }
    }

    private func formatHours(_ hours: Double) -> String {
        let h = Int(hours)
        let m = Int((hours - Double(h)) * 60)
        return "\(h)h \(m)m"
    }

    private func iconForWorkoutType(_ type: String) -> String {
        switch type.lowercased() {
        case "strength": return "figure.strengthtraining.traditional"
        case "cardio": return "figure.run"
        case "hiit": return "flame.fill"
        case "flexibility": return "figure.yoga"
        case "sport": return "sportscourt.fill"
        default: return "figure.walk"
        }
    }
}

enum SyncStatus: Equatable {
    case idle
    case syncing
    case synced(Date)
    case failed(String)
}

// MARK: - Response Types

struct TodayStatusResponse: Codable {
    let date: String
    let rings: RingsData?
    let recommendation: String
    let workout: WorkoutStatus?
    let ghostPlan: GhostPlanData?

    struct RingsData: Codable {
        let recovery: RingScore
        let sleep: RingScore
        let strain: RingScore
    }

    struct RingScore: Codable {
        let score: Int
        let label: String
    }

    struct WorkoutStatus: Codable {
        let completed: Bool
        let type: String?
        let name: String?
        let durationMinutes: Int?
        let suggestion: String?
    }

    struct GhostPlanData: Codable {
        let source: String
        let reasoning: String
    }
}

struct OvernightSummaryResponse: Codable {
    let date: String
    let sleepHours: Double?
    let sleepQuality: String?
    let hrvMs: Double?
    let hrvDeltaPct: Double?
    let hrvBaseline: Double?
    let rhrBpm: Double?
    let rhrStatus: String?
    let rhrBaseline: Double?
    let dataCompleteness: String
    let recoveryScore: Int?
    let trainingRecommendation: String?
}

struct RecentActivityResponse: Codable {
    let period: PeriodData
    let workouts: WorkoutsData
    let sleep: SleepData

    struct PeriodData: Codable {
        let days: Int
        let startDate: String
    }

    struct WorkoutsData: Codable {
        let count: Int
        let totalMinutes: Double
        let byType: [String: Double]
        let list: [WorkoutItem]
    }

    struct WorkoutItem: Codable {
        let date: String
        let type: String
        let name: String?
        let durationMinutes: Int
        let strainContribution: Int?
    }

    struct SleepData: Codable {
        let logsCount: Int
        let avgDurationMinutes: Double?
        let avgDurationHours: Double?
    }
}

/// Model for recent activity
struct RecentActivity: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let subtitle: String
    let strain: Double
}
