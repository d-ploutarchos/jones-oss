import BackgroundTasks
import Foundation

enum BackgroundSyncScheduler {
    static let taskIdentifier = "com.jones.healthsync"
    private static let lastScheduleKey = "jones_bg_last_schedule"
    private static let minScheduleInterval: TimeInterval = 30

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let processingTask = task as? BGProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }

            // Schedule the next run
            schedule()

            processingTask.expirationHandler = {
                iOSSyncService.shared.cancelBackgroundFlush()
            }

            Task {
                let success = await iOSSyncService.shared.performBackgroundFlush()
                processingTask.setTaskCompleted(success: success)
            }
        }
    }

    static func schedule() {
        let now = Date().timeIntervalSince1970
        let last = UserDefaults.standard.double(forKey: lastScheduleKey)
        if now - last < minScheduleInterval {
            return
        }

        let request = BGProcessingTaskRequest(identifier: taskIdentifier)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60)

        do {
            try BGTaskScheduler.shared.submit(request)
            UserDefaults.standard.set(now, forKey: lastScheduleKey)
        } catch {
            print("[BackgroundSync] Failed to schedule: \(error)")
        }
    }
}
