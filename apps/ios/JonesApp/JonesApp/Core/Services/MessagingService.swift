import Foundation
#if os(iOS)
import UIKit
#endif

/// Manages messenger linking (Telegram/WhatsApp) with Convex backend
@MainActor
final class MessagingService: ObservableObject {

    // MARK: - Published State

    @Published private(set) var isLinking = false
    @Published private(set) var currentToken: String?
    @Published private(set) var linkStatus: LinkStatus = .idle
    @Published private(set) var error: String?

    enum LinkStatus: Equatable {
        case idle
        case pending
        case success
        case expired
        case failed(String)
    }

    // MARK: - Private

    private let convexClient: ConvexClient
    private let configuration: AppConfiguration
    private var pollingTask: Task<Void, Never>?

    // MARK: - Types

    struct GenerateLinkTokenResult: Codable {
        let token: String
    }

    struct LinkTokenStatus: Codable {
        let status: String
        let usedAt: Double?
        let expiresAt: Double?
    }

    // MARK: - Init

    init(convexClient: ConvexClient? = nil, configuration: AppConfiguration = .shared) {
        self.configuration = configuration
        self.convexClient = convexClient ?? ConvexClient(deploymentURL: configuration.convexURL)
    }

    // MARK: - Public Methods

    /// Connect Telegram account for a user
    /// Generates a link token, opens Telegram, and polls for completion
    func connectTelegram(userId: String) async {
        await connect(userId: userId, platform: .telegram)
    }

    /// Connect WhatsApp account for a user
    func connectWhatsApp(userId: String) async {
        await connect(userId: userId, platform: .whatsapp)
    }

    /// Cancel any ongoing linking process
    func cancelLinking() {
        pollingTask?.cancel()
        pollingTask = nil
        currentToken = nil
        linkStatus = .idle
        isLinking = false
    }

    /// Unlink a messenger account from the user's profile
    /// Returns true if successful, false otherwise
    func unlinkMessenger(userId: String, platform: String) async -> Bool {
        do {
            let result: UnlinkResult = try await convexClient.mutation(
                "src/messaging:unlinkMessenger",
                args: [
                    "userId": userId,
                    "platform": platform
                ]
            )
            print("[MessagingService] Unlink result: \(result.success)")
            return result.success
        } catch {
            print("[MessagingService] Error unlinking messenger: \(error)")
            return false
        }
    }

    struct UnlinkResult: Codable {
        let success: Bool
        let error: String?
    }

    // MARK: - Private Methods

    private func connect(userId: String, platform: Platform) async {
        isLinking = true
        linkStatus = .pending
        error = nil

        do {
            // 1. Generate link token from Convex
            let result: GenerateLinkTokenResult = try await convexClient.mutation(
                "src/messaging:generateLinkToken",
                args: [
                    "userId": userId,
                    "platform": platform.rawValue
                ]
            )

            currentToken = result.token
            print("[MessagingService] Generated link token: \(result.token)")

            // 2. Open the appropriate deep link
            switch platform {
            case .telegram:
                openTelegramDeepLink(token: result.token)
            case .whatsapp:
                // WhatsApp linking would require different flow (QR code or phone number)
                print("[MessagingService] WhatsApp linking not yet implemented")
            }

            // 3. Start polling for link completion
            startPolling(token: result.token)

        } catch {
            print("[MessagingService] Error generating link token: \(error)")
            self.error = error.localizedDescription
            linkStatus = .failed(error.localizedDescription)
            isLinking = false
        }
    }

    private func openTelegramDeepLink(token: String) {
        #if os(iOS)
        let botUsername = configuration.telegramBotUsername.replacingOccurrences(of: "@", with: "")

        // Try tg:// scheme first (opens Telegram app directly)
        if let tgURL = URL(string: "tg://resolve?domain=\(botUsername)&start=\(token)") {
            UIApplication.shared.open(tgURL) { success in
                if !success {
                    // Fallback to https:// (opens in browser/app store)
                    if let webURL = URL(string: "https://t.me/\(botUsername)?start=\(token)") {
                        UIApplication.shared.open(webURL)
                    }
                }
            }
        }
        #endif
    }

    private func startPolling(token: String) {
        pollingTask?.cancel()

        pollingTask = Task {
            var attempts = 0
            let maxAttempts = 60 // Poll for ~2 minutes (2s intervals)

            while !Task.isCancelled && attempts < maxAttempts {
                do {
                    let status: LinkTokenStatus = try await convexClient.query(
                        "src/messaging:getLinkTokenStatus",
                        args: ["token": token]
                    )

                    switch status.status {
                    case "used":
                        await MainActor.run {
                            self.linkStatus = .success
                            self.isLinking = false
                            self.currentToken = nil
                        }
                        print("[MessagingService] Link successful!")
                        return

                    case "expired":
                        await MainActor.run {
                            self.linkStatus = .expired
                            self.isLinking = false
                            self.currentToken = nil
                        }
                        print("[MessagingService] Link token expired")
                        return

                    case "pending":
                        // Continue polling
                        break

                    default:
                        await MainActor.run {
                            self.linkStatus = .failed("Token not found")
                            self.isLinking = false
                            self.currentToken = nil
                        }
                        return
                    }

                } catch {
                    print("[MessagingService] Polling error: \(error)")
                    // Continue polling on transient errors
                }

                attempts += 1
                try? await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds
            }

            // Timed out
            await MainActor.run {
                if self.linkStatus == .pending {
                    self.linkStatus = .expired
                    self.isLinking = false
                    self.currentToken = nil
                }
            }
        }
    }

    // MARK: - Types

    enum Platform: String {
        case telegram
        case whatsapp
    }
}
