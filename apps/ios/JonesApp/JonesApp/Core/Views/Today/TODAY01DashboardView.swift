import SwiftUI

/// Main dashboard with three score rings - matches React design
struct TODAY01DashboardView: View {
    @EnvironmentObject var dashboardViewModel: DashboardViewModel
    @EnvironmentObject var settingsViewModel: SettingsViewModel
    @State private var scrollOffset: CGFloat = 0

    private let topBarHeight: CGFloat = 52
    private let topBarFadeHeight: CGFloat = 40

    var body: some View {
        ZStack(alignment: .top) {
            // Background
            Color.white
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    scrollOffsetReader
                    // Header - Date + Settings
                    headerSection
                        .padding(.top, topBarHeight + 8)

                    // Three Rings in card container
                    ringsSection
                        .padding(.horizontal, JSpacing.screenHorizontal)
                        .padding(.bottom, 16)

                    // Class recommendation card
                    classRecommendationCard
                        .padding(.horizontal, JSpacing.screenHorizontal)
                        .padding(.bottom, 16)

                    // Today's metrics
                    metricsSection
                        .padding(.horizontal, JSpacing.screenHorizontal)
                        .padding(.bottom, 16)

                    // Activity section
                    activitySection
                        .padding(.horizontal, JSpacing.screenHorizontal)
                        .padding(.bottom, 16)

                    // Messenger hint
                    messengerHint
                        .padding(.bottom, 60)
                }
            }
            .coordinateSpace(name: "dashboardScroll")
            .onPreferenceChange(ScrollOffsetKey.self) { scrollOffset = $0 }
            .refreshable {
                await dashboardViewModel.refresh()
            }

            topContentFadeOverlay

            // Loading overlay
            if dashboardViewModel.isLoading && !dashboardViewModel.hasData {
                Color.white.opacity(0.8)
                    .ignoresSafeArea()
                ProgressView()
                    .scaleEffect(1.5)
            }
        }
        .navigationBarHidden(true)
        .overlay(alignment: .top) {
            topBarOverlay
        }
    }

    // MARK: - Header (Date + Settings)

    private var headerSection: some View {
        HStack {
            Text(formattedDate)
                .font(.system(size: 23, weight: .semibold))
                .foregroundColor(JColors.textPrimary)

            Spacer()
        }
        .padding(.horizontal, JSpacing.screenHorizontal)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMMM d"  // US order: Friday, January 10
        return formatter.string(from: Date())
    }

    // MARK: - Rings Section

    private var ringsSection: some View {
        VStack {
            JTripleScoreRing(
                recoveryScore: dashboardViewModel.recoveryScore,
                sleepScore: dashboardViewModel.sleepScore,
                strainScore: dashboardViewModel.strainScore
            )
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity)
        .background(Color(hex: "#FAFAFC"))
        .cornerRadius(16)
        .dashboardCardShadow()
    }

    // MARK: - Class Recommendation Card

    private var classRecommendationCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("RECOMMENDED FOR YOU")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(JColors.recovery)
                .kerning(0.6)
                .padding(.bottom, 10)

            Text("HIIT Blast — 7:00 AM")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(JColors.textPrimary)
                .padding(.bottom, 2)

            Text("with Sarah · 45 min · 3 spots left")
                .font(.system(size: 14))
                .foregroundColor(Color(hex: "#5F5F5F"))
                .padding(.bottom, 12)

            HStack(spacing: 10) {
                // Book button - glassmorphism style
                Button(action: {}) {
                    Text("Book")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(JColors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(.ultraThinMaterial)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.black.opacity(0.1), lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(.plain)
                .shadow(color: .black.opacity(0.06), radius: 4, x: 0, y: 2)

                // Schedule button
                Button(action: {}) {
                    Text("Schedule")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color(hex: "#4D4D4D"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.black.opacity(0.04))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.black.opacity(0.06), lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(Color(hex: "#FAFAFC"))
        .cornerRadius(14)
        .dashboardCardShadow()
    }

    // MARK: - Metrics Section

    private var metricsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Recovery")

            HStack(spacing: 8) {
                MetricCard(
                    title: "HRV",
                    value: dashboardViewModel.hrv > 0 ? "\(dashboardViewModel.hrv)ms" : "—",
                    change: dashboardViewModel.hasData ? "baseline" : "",
                    isPositive: true
                )
                MetricCard(
                    title: "RHR",
                    value: dashboardViewModel.restingHeartRate > 0 ? "\(dashboardViewModel.restingHeartRate)" : "—",
                    change: dashboardViewModel.hasData ? "bpm" : "",
                    isPositive: false
                )
                MetricCard(
                    title: "Sleep",
                    value: dashboardViewModel.sleepHours > 0 ? dashboardViewModel.sleepDuration : "—",
                    change: "",
                    isPositive: true
                )
            }
        }
    }

    // MARK: - Activity Section

    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Activity")

            if dashboardViewModel.recentActivities.isEmpty {
                // Empty state
                Text("No recent activity")
                    .font(.system(size: 15))
                    .foregroundColor(Color(hex: "#7F7F7F"))
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: "#FAFAFC"))
                    .cornerRadius(12)
                    .dashboardCardShadow()
            } else {
                // Show recent activities
                ForEach(dashboardViewModel.recentActivities.prefix(2)) { activity in
                    HStack {
                        Image(systemName: activity.icon)
                            .font(.system(size: 16))
                            .foregroundColor(JColors.strain)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(activity.title)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(JColors.textPrimary)
                            Text(activity.subtitle)
                                .font(.system(size: 13))
                                .foregroundColor(Color(hex: "#5F5F5F"))
                        }
                        Spacer()
                        Text("+\(Int(activity.strain))")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(JColors.strain)
                    }
                    .padding(14)
                    .background(Color(hex: "#FAFAFC"))
                    .cornerRadius(12)
                    .dashboardCardShadow()
                }
            }
        }
    }

    // MARK: - Messenger Hint

    private var messengerHint: some View {
        let messenger = settingsViewModel.connectedMessenger?.displayName ?? "Telegram"
        return Text("Chat with me on \(messenger) anytime")
            .font(.system(size: 13))
            .foregroundColor(Color(hex: "#9A9A9A"))
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
    }

    // MARK: - Top Bar

    private var topBar: some View {
        ZStack {
            SyncStatusPill(status: dashboardViewModel.syncStatus)
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.trailing, 44)
                .opacity(dashboardViewModel.syncStatus == .idle ? 0 : 1)
                .animation(.easeOut(duration: 0.25), value: dashboardViewModel.syncStatus)

            HStack {
                Spacer()
                NavigationLink(destination: SET01SettingsHomeView().environmentObject(settingsViewModel)) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 22))
                        .foregroundColor(Color(hex: "#6B6B6B"))
                        .frame(width: 40, height: 40)
                }
            }
            .padding(.horizontal, JSpacing.screenHorizontal)
        }
        .frame(height: topBarHeight)
    }

    private var topBarOverlay: some View {
        GeometryReader { proxy in
            let topInset = proxy.safeAreaInsets.top
            let fadeHeight = topBarFadeHeight * topBarProgress
            let backgroundHeight = topInset + topBarHeight + fadeHeight
            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    topBarBackground(height: backgroundHeight)
                    topBar
                        .padding(.top, topInset)
                }
                .frame(height: backgroundHeight)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea(edges: .top)
        }
    }

    private func topBarBackground(height: CGFloat) -> some View {
        let progress = topBarProgress
        let materialOpacity = 0.0 + (0.38 * progress)
        let gradientOpacity = 0.0 + (0.5 * progress)

        return ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .opacity(materialOpacity)

            LinearGradient(
                colors: [
                    Color.white.opacity(0.9),
                    Color.white.opacity(0.5),
                    Color.white.opacity(0.15),
                    Color.white.opacity(0.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .opacity(gradientOpacity)
        }
        .frame(height: height)
    }

    private var topBarProgress: CGFloat {
        let normalized = max(0, min(1, (-scrollOffset - 12) / 80))
        return normalized
    }

    private var scrollOffsetReader: some View {
        GeometryReader { proxy in
            Color.clear
                .preference(key: ScrollOffsetKey.self, value: proxy.frame(in: .named("dashboardScroll")).minY)
        }
        .frame(height: 0)
    }

    private var topContentFadeOverlay: some View {
        GeometryReader { proxy in
            let topInset = proxy.safeAreaInsets.top
            let overlayHeight = topInset + topBarHeight + (topBarFadeHeight * topBarProgress)
            let overlayOpacity = 0.0 + (0.9 * topBarProgress)
            LinearGradient(
                colors: [
                    Color.white.opacity(0.9),
                    Color.white.opacity(0.6),
                    Color.white.opacity(0.12),
                    Color.white.opacity(0.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: overlayHeight)
            .frame(maxWidth: .infinity, alignment: .top)
            .opacity(overlayOpacity)
            .allowsHitTesting(false)
        }
        .ignoresSafeArea(edges: .top)
    }

}

// MARK: - Metric Card Component

private struct MetricCard: View {
    let title: String
    let value: String
    let change: String
    let isPositive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Color(hex: "#7F7F7F"))

            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(JColors.textPrimary)

            Text(change)
                .font(.system(size: 11))
                .foregroundColor(isPositive ? JColors.recovery : Color(hex: "#7F7F7F"))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "#FAFAFC"))
        .cornerRadius(12)
        .dashboardCardShadow()
    }
}

private struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(Color(hex: "#2F2F2F"))
            .padding(.bottom, 2)
    }
}

private struct ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private extension View {
    func dashboardCardShadow() -> some View {
        shadow(color: .black.opacity(0.08), radius: 10, x: 0, y: 4)
            .shadow(color: .black.opacity(0.04), radius: 2, x: 0, y: 1)
    }
}

private struct SyncStatusPill: View {
    let status: SyncStatus
    @State private var isSpinning = false

    var body: some View {
        HStack(spacing: 8) {
            statusIcon
            Text(statusText)
                .lineLimit(1)
        }
        .font(.system(size: 12, weight: .semibold))
        .kerning(0.2)
        .foregroundColor(Color(hex: "#7A888C"))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(pillBackground)
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.06), radius: 10, x: 0, y: 2)
        .onAppear {
            if isSyncing {
                isSpinning = true
            }
        }
        .onChange(of: isSyncing) { _, syncing in
            isSpinning = syncing
        }
    }

    private var isSyncing: Bool {
        if case .syncing = status { return true }
        return false
    }

    private var statusIcon: some View {
        Group {
            switch status {
            case .syncing:
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: "#7A888C"))
                    .rotationEffect(.degrees(isSpinning ? 360 : 0))
                    .animation(.linear(duration: 1.1).repeatForever(autoreverses: false), value: isSpinning)
            case .synced:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: "#6BC2A1"))
            case .failed:
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: "#E3B66A"))
            case .idle:
                EmptyView()
            }
        }
    }

    private var statusText: String {
        switch status {
        case .syncing:
            return "Syncing data..."
        case .synced(let date):
            return "Synced at \(timeFormatter.string(from: date)) on \(dateFormatter.string(from: date))"
        case .failed:
            return "Sync failed"
        case .idle:
            return ""
        }
    }

    private var pillBackground: some View {
        Capsule()
            .fill(Color.white.opacity(0.86))
            .overlay(
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: "#E6FAF5"),
                                Color(hex: "#E9F1FF")
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .opacity(0.45)
            )
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.7), lineWidth: 1)
            )
    }

    private var timeFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "HH:mm"
        return formatter
    }

    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "dd/MM/yyyy"
        return formatter
    }
}

#Preview {
    NavigationStack {
        TODAY01DashboardView()
            .environmentObject(DashboardViewModel())
            .environmentObject(SettingsViewModel())
    }
}
