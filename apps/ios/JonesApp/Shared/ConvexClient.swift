import Foundation

/// Convex HTTP Client for calling mutations/queries directly
/// Used by both iOS app and watchOS app
public class ConvexClient: NSObject, URLSessionDelegate, URLSessionTaskDelegate, URLSessionDataDelegate {

    // MARK: - Configuration

    private let baseURL: URL
    private let session: URLSession
    private let enableBackgroundUploads: Bool
    private let backgroundSessionIdentifier: String
    private let authToken: String?
    private let pendingQueue = DispatchQueue(label: "com.jones.convex.pending")
    private lazy var backgroundSession: URLSession? = {
        guard enableBackgroundUploads else { return nil }
        let config = URLSessionConfiguration.background(withIdentifier: backgroundSessionIdentifier)
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        config.waitsForConnectivity = true
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    private var backgroundTaskData: [Int: Data] = [:]
    private var activeBackgroundTaskIds: Set<String> = []

    /// Queue for offline sync - stores failed requests for retry
    private var pendingRequests: [PendingRequest] = []
    private let pendingRequestsKey = "convex_pending_requests"

    // MARK: - Types

    public struct ConvexError: Error {
        let message: String
        let code: String?
    }

    private struct PendingRequest: Codable {
        let id: String
        let functionPath: String
        let args: Data
        let timestamp: Date
        var retryCount: Int

        init(functionPath: String, args: Data, timestamp: Date, retryCount: Int, id: String = UUID().uuidString) {
            self.id = id
            self.functionPath = functionPath
            self.args = args
            self.timestamp = timestamp
            self.retryCount = retryCount
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
            self.functionPath = try container.decode(String.self, forKey: .functionPath)
            self.args = try container.decode(Data.self, forKey: .args)
            self.timestamp = try container.decode(Date.self, forKey: .timestamp)
            self.retryCount = try container.decode(Int.self, forKey: .retryCount)
        }
    }

    // MARK: - Initialization

    public init(deploymentURL: String, enableBackgroundUploads: Bool = false, backgroundSessionIdentifier: String = "com.jones.convex.background", authToken: String? = nil) {
        guard let url = URL(string: deploymentURL) else {
            fatalError("Invalid Convex deployment URL: \(deploymentURL)")
        }
        self.baseURL = url
        self.enableBackgroundUploads = enableBackgroundUploads
        self.backgroundSessionIdentifier = backgroundSessionIdentifier
        self.authToken = authToken

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.waitsForConnectivity = true
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        self.session = URLSession(configuration: config)

        super.init()

        // Load pending requests from storage
        loadPendingRequests()
    }

    // MARK: - Public API

    /// Call a Convex mutation
    /// - Parameters:
    ///   - functionPath: The mutation path (e.g., "src/healthIngestion:ingestSleep")
    ///   - args: Dictionary of arguments
    /// - Returns: The mutation result decoded as type T
    public func mutation<T: Decodable>(
        _ functionPath: String,
        args: [String: Any]
    ) async throws -> T {
        let url = baseURL.appendingPathComponent("api/mutation")
        return try await callFunction(url: url, functionPath: functionPath, args: args)
    }

    /// Call a Convex mutation with no return value
    public func mutation(
        _ functionPath: String,
        args: [String: Any]
    ) async throws {
        let _: EmptyResponse = try await mutation(functionPath, args: args)
    }

    /// Call a Convex query
    public func query<T: Decodable>(
        _ functionPath: String,
        args: [String: Any]
    ) async throws -> T {
        let url = baseURL.appendingPathComponent("api/query")
        return try await callFunction(url: url, functionPath: functionPath, args: args)
    }

    /// Call a Convex query that may return null
    public func queryOptional<T: Decodable>(
        _ functionPath: String,
        args: [String: Any]
    ) async throws -> T? {
        let url = baseURL.appendingPathComponent("api/query")
        return try await callFunctionOptional(url: url, functionPath: functionPath, args: args)
    }

    /// Queue a mutation for later (offline mode)
    public func queueMutation(_ functionPath: String, args: [String: Any]) {
        guard let argsData = try? JSONSerialization.data(withJSONObject: args) else {
            print("[ConvexClient] Failed to serialize args for queuing")
            return
        }

        let request = PendingRequest(
            functionPath: functionPath,
            args: argsData,
            timestamp: Date(),
            retryCount: 0
        )

        pendingQueue.sync {
            pendingRequests.append(request)
            savePendingRequests()
        }
        print("[ConvexClient] Queued mutation for later: \(functionPath)")

        // If background uploads enabled, try to schedule upload now.
        if enableBackgroundUploads {
            scheduleBackgroundUpload(for: request)
        }
    }

    /// Retry all pending requests
    public func retryPendingRequests() async {
        let snapshot = pendingQueue.sync { pendingRequests }
        guard !snapshot.isEmpty else { return }

        print("[ConvexClient] Retrying \(snapshot.count) pending requests")

        var successfulIds: [String] = []

        for request in snapshot {
            do {
                guard let args = try? JSONSerialization.jsonObject(with: request.args) as? [String: Any] else {
                    successfulIds.append(request.id) // Remove malformed requests
                    continue
                }

                try await mutation(request.functionPath, args: args)
                successfulIds.append(request.id)
                print("[ConvexClient] Successfully synced: \(request.functionPath)")

            } catch {
                print("[ConvexClient] Retry failed for \(request.functionPath): \(error)")
                pendingQueue.sync {
                    if let idx = pendingRequests.firstIndex(where: { $0.id == request.id }) {
                        pendingRequests[idx].retryCount += 1
                    }
                }

                // Remove if too many retries
                let shouldDrop = pendingQueue.sync {
                    guard let idx = pendingRequests.firstIndex(where: { $0.id == request.id }) else {
                        return false
                    }
                    return pendingRequests[idx].retryCount >= 5
                }
                if shouldDrop {
                    successfulIds.append(request.id)
                    print("[ConvexClient] Dropping request after 5 retries: \(request.functionPath)")
                }
            }
        }

        if !successfulIds.isEmpty {
            pendingQueue.sync {
                pendingRequests.removeAll { successfulIds.contains($0.id) }
                savePendingRequests()
            }
        }
    }

    /// Schedule background uploads for all pending requests (best-effort).
    public func scheduleBackgroundUploadsForPending() {
        guard enableBackgroundUploads else { return }
        let snapshot = pendingQueue.sync { pendingRequests }
        for request in snapshot {
            scheduleBackgroundUpload(for: request)
        }
    }

    /// Number of pending requests waiting to sync
    public var pendingCount: Int {
        pendingRequests.count
    }

    // MARK: - Private Implementation

    private func callFunction<T: Decodable>(
        url: URL,
        functionPath: String,
        args: [String: Any]
    ) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        if let token = authToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "path": functionPath,
            "args": args,
            "format": "json"
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ConvexError(message: "Invalid response", code: nil)
        }

        if httpResponse.statusCode != 200 {
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw ConvexError(message: errorMessage, code: "\(httpResponse.statusCode)")
        }

        // Convex returns { "status": "success", "value": ... } or { "status": "error", "errorMessage": ... }
        let decoder = JSONDecoder()
        let wrapper = try decoder.decode(ConvexResponse<T>.self, from: data)

        switch wrapper.status {
        case "success":
            guard let value = wrapper.value else {
                // For void mutations, return empty response
                if T.self == EmptyResponse.self {
                    return EmptyResponse() as! T
                }
                throw ConvexError(message: "No value in response", code: nil)
            }
            return value
        case "error":
            throw ConvexError(message: wrapper.errorMessage ?? "Unknown error", code: nil)
        default:
            throw ConvexError(message: "Unknown status: \(wrapper.status)", code: nil)
        }
    }

    private func callFunctionOptional<T: Decodable>(
        url: URL,
        functionPath: String,
        args: [String: Any]
    ) async throws -> T? {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        if let token = authToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "path": functionPath,
            "args": args,
            "format": "json"
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ConvexError(message: "Invalid response", code: nil)
        }

        if httpResponse.statusCode != 200 {
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw ConvexError(message: errorMessage, code: "\(httpResponse.statusCode)")
        }

        let decoder = JSONDecoder()
        let wrapper = try decoder.decode(ConvexResponse<T>.self, from: data)

        switch wrapper.status {
        case "success":
            // For optional queries, null is a valid response
            return wrapper.value
        case "error":
            throw ConvexError(message: wrapper.errorMessage ?? "Unknown error", code: nil)
        default:
            throw ConvexError(message: "Unknown status: \(wrapper.status)", code: nil)
        }
    }

    private func loadPendingRequests() {
        guard let data = UserDefaults.standard.data(forKey: pendingRequestsKey),
              let requests = try? JSONDecoder().decode([PendingRequest].self, from: data) else {
            return
        }
        pendingRequests = requests
    }

    private func savePendingRequests() {
        guard let data = try? JSONEncoder().encode(pendingRequests) else { return }
        UserDefaults.standard.set(data, forKey: pendingRequestsKey)
    }

    private func backgroundUploadFileURL(for id: String) -> URL? {
        let fm = FileManager.default
        guard let dir = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return dir.appendingPathComponent("convex_bg_\(id).json")
    }

    private func scheduleBackgroundUpload(for request: PendingRequest) {
        guard let backgroundSession else { return }
        let shouldSchedule = pendingQueue.sync { !activeBackgroundTaskIds.contains(request.id) }
        guard shouldSchedule else { return }

        guard let argsObject = try? JSONSerialization.jsonObject(with: request.args) else {
            return
        }

        let body: [String: Any] = [
            "path": request.functionPath,
            "args": argsObject,
            "format": "json"
        ]

        guard let bodyData = try? JSONSerialization.data(withJSONObject: body),
              let fileURL = backgroundUploadFileURL(for: request.id) else {
            return
        }

        do {
            try bodyData.write(to: fileURL, options: .atomic)
        } catch {
            return
        }

        let url = baseURL.appendingPathComponent("api/mutation")
        var uploadRequest = URLRequest(url: url)
        uploadRequest.httpMethod = "POST"
        uploadRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let task = backgroundSession.uploadTask(with: uploadRequest, fromFile: fileURL)
        task.taskDescription = request.id
        pendingQueue.sync {
            activeBackgroundTaskIds.insert(request.id)
        }
        task.resume()
    }

    private func removePendingRequest(withId id: String) {
        pendingQueue.sync {
            if let index = pendingRequests.firstIndex(where: { $0.id == id }) {
                pendingRequests.remove(at: index)
                savePendingRequests()
            }
        }
    }

    // MARK: - URLSession Delegate (Background Uploads)

    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        pendingQueue.sync {
            let current = backgroundTaskData[dataTask.taskIdentifier] ?? Data()
            var combined = current
            combined.append(data)
            backgroundTaskData[dataTask.taskIdentifier] = combined
        }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard session == backgroundSession else { return }
        let requestId = task.taskDescription

        defer {
            pendingQueue.sync {
                if let requestId {
                    activeBackgroundTaskIds.remove(requestId)
                }
                backgroundTaskData.removeValue(forKey: task.taskIdentifier)
            }
        }

        if let error = error {
            print("[ConvexClient] Background upload failed: \(error)")
            return
        }

        guard let httpResponse = task.response as? HTTPURLResponse else { return }
        guard let requestId = requestId else { return }

        if httpResponse.statusCode == 200 {
            // Attempt to parse response status if available
            let responseData = pendingQueue.sync { backgroundTaskData[task.taskIdentifier] }
            if let data = responseData,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let status = json["status"] as? String,
               status == "error" {
                print("[ConvexClient] Background upload returned error status for \(requestId)")
                return
            }

            removePendingRequest(withId: requestId)
            if let fileURL = backgroundUploadFileURL(for: requestId) {
                try? FileManager.default.removeItem(at: fileURL)
            }
            print("[ConvexClient] Background upload succeeded for request \(requestId)")
        }
    }

    public func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        BackgroundSessionCompletionHandler.shared.completeIfNeeded()
    }
}

/// Stores the system completion handler for background URLSession events.
final class BackgroundSessionCompletionHandler {
    static let shared = BackgroundSessionCompletionHandler()
    private var completionHandler: (() -> Void)?

    private init() {}

    func set(_ handler: @escaping () -> Void) {
        completionHandler = handler
    }

    func completeIfNeeded() {
        completionHandler?()
        completionHandler = nil
    }
}

// MARK: - Response Types

private struct ConvexResponse<T: Decodable>: Decodable {
    let status: String
    let value: T?
    let errorMessage: String?
}

private struct EmptyResponse: Decodable {}
