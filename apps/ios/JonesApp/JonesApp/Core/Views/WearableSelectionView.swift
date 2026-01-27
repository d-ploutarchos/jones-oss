import SwiftUI
import HealthKit
import AuthenticationServices

/// Wearable Selection during Onboarding
/// Allows users to connect Apple Watch, Whoop, or skip
struct WearableSelectionView: View {

    // MARK: - State

    @StateObject private var viewModel = WearableSelectionViewModel()
    @Environment(\.dismiss) private var dismiss

    var onComplete: (WearableType) -> Void

    // MARK: - Body

    var body: some View {
        VStack(spacing: 24) {
            // Header
            VStack(spacing: 12) {
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.red)

                Text("Connect Your Wearable")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("Jones needs health data to coach you. What do you wear?")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .padding(.top, 40)

            Spacer()

            // Options
            VStack(spacing: 16) {
                // Apple Watch
                WearableOptionCard(
                    icon: "applewatch",
                    title: "Apple Watch",
                    subtitle: "Syncs sleep, HRV, workouts",
                    isLoading: viewModel.isConnectingAppleWatch,
                    isConnected: viewModel.appleWatchConnected
                ) {
                    Task {
                        await viewModel.connectAppleWatch()
                        if viewModel.appleWatchConnected {
                            onComplete(.appleWatch)
                        }
                    }
                }

                // Whoop
                WearableOptionCard(
                    icon: "waveform.path.ecg",
                    title: "Whoop",
                    subtitle: "Syncs sleep, strain, recovery",
                    isLoading: viewModel.isConnectingWhoop,
                    isConnected: viewModel.whoopConnected
                ) {
                    Task {
                        await viewModel.connectWhoop()
                        if viewModel.whoopConnected {
                            onComplete(.whoop)
                        }
                    }
                }

                // Note: "No wearable" option removed - wearable is required for MVP
            }
            .padding(.horizontal)

            Spacer()

            // Error message
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
                    .padding()
            }

            // Progress indicator for historic sync
            if viewModel.isSyncingHistoric {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Syncing historic data...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
            }
        }
        .navigationBarBackButtonHidden(viewModel.isConnectingAppleWatch || viewModel.isConnectingWhoop)
    }
}

// MARK: - Wearable Option Card

struct WearableOptionCard: View {
    let icon: String
    let title: String
    let subtitle: String
    let isLoading: Bool
    let isConnected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon)
                    .font(.title)
                    .foregroundColor(.blue)
                    .frame(width: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if isLoading {
                    ProgressView()
                } else if isConnected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                } else {
                    Image(systemName: "chevron.right")
                        .foregroundColor(.secondary)
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
        .disabled(isLoading || isConnected)
    }
}

// MARK: - View Model

@MainActor
class WearableSelectionViewModel: ObservableObject {
    @Published var isConnectingAppleWatch = false
    @Published var isConnectingWhoop = false
    @Published var isSyncingHistoric = false

    @Published var appleWatchConnected = false
    @Published var whoopConnected = false

    @Published var errorMessage: String?

    private let healthStore = HKHealthStore()

    // MARK: - Apple Watch Connection

    func connectAppleWatch() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            errorMessage = "HealthKit is not available on this device"
            return
        }

        isConnectingAppleWatch = true
        errorMessage = nil

        do {
            // Request HealthKit permissions
            let typesToRead = healthKitReadTypes()
            try await healthStore.requestAuthorization(toShare: [], read: typesToRead)

            // Check if authorization was granted
            let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
            let status = healthStore.authorizationStatus(for: sleepType)

            if status == .sharingAuthorized || status == .notDetermined {
                appleWatchConnected = true

                // Start historic sync
                await syncHistoricData()
            } else {
                errorMessage = "Please grant HealthKit access in Settings"
            }
        } catch {
            errorMessage = "Failed to connect: \(error.localizedDescription)"
        }

        isConnectingAppleWatch = false
    }

    private func healthKitReadTypes() -> Set<HKObjectType> {
        var types: Set<HKObjectType> = []

        if let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            types.insert(sleepType)
        }
        if let hrvType = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) {
            types.insert(hrvType)
        }
        if let rhrType = HKObjectType.quantityType(forIdentifier: .restingHeartRate) {
            types.insert(rhrType)
        }
        if let hrType = HKObjectType.quantityType(forIdentifier: .heartRate) {
            types.insert(hrType)
        }
        types.insert(HKObjectType.workoutType())

        return types
    }

    private func syncHistoricData() async {
        isSyncingHistoric = true

        // In a real implementation, this would call WatchSyncService.syncHistoricData()
        // For now, we simulate the sync
        try? await Task.sleep(nanoseconds: 2_000_000_000) // 2 seconds

        isSyncingHistoric = false
    }

    // MARK: - Whoop Connection

    func connectWhoop() async {
        isConnectingWhoop = true
        errorMessage = nil

        // In a real implementation, this would:
        // 1. Open ASWebAuthenticationSession with Whoop OAuth URL
        // 2. Handle callback with authorization code
        // 3. Exchange code for access/refresh tokens
        // 4. Store tokens via Convex mutation
        // 5. Trigger historic data pull

        // Simulated OAuth flow
        do {
            try await performWhoopOAuth()
            whoopConnected = true
        } catch {
            errorMessage = "Failed to connect Whoop: \(error.localizedDescription)"
        }

        isConnectingWhoop = false
    }

    private func performWhoopOAuth() async throws {
        // OAuth configuration
        let clientId = ProcessInfo.processInfo.environment["WHOOP_CLIENT_ID"] ?? ""
        let redirectUri = "jonesapp://whoop/callback"
        let scope = "read:recovery read:sleep read:workout read:profile"

        let authURL = URL(string: "https://api.prod.whoop.com/oauth/oauth2/auth")!
            .appending(queryItems: [
                URLQueryItem(name: "client_id", value: clientId),
                URLQueryItem(name: "redirect_uri", value: redirectUri),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "scope", value: scope),
            ])

        // In production, use ASWebAuthenticationSession
        // For now, throw an error indicating OAuth needs to be implemented
        throw WhoopError.oauthNotImplemented

        // After OAuth completes:
        // 1. Exchange code for tokens
        // 2. Call convex.mutation("src/whoopInternal:storeWhoopTokens", ...)
        // 3. Trigger webhook registration
    }
}

// MARK: - Types
// WearableType is defined in OnboardingState.swift

enum WhoopError: Error {
    case oauthNotImplemented
    case tokenExchangeFailed
    case userCancelled
}

// MARK: - Preview

#Preview {
    NavigationView {
        WearableSelectionView { wearable in
            print("Selected: \(wearable)")
        }
    }
}
