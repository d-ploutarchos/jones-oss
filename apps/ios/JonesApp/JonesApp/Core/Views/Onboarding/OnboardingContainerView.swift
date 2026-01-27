import SwiftUI

/// Container view that manages onboarding navigation
struct OnboardingContainerView: View {
    @StateObject private var viewModel = OnboardingViewModel()
    @EnvironmentObject var profileService: ProfileService
    @State private var hasInitialized = false

    var body: some View {
        NavigationStack {
            currentStepView
                .navigationBarHidden(true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.white.ignoresSafeArea())
        .environmentObject(viewModel)
        .onAppear {
            // Inject ProfileService immediately (sync, not blocking)
            viewModel.profileService = profileService

            // Only restore from server once on initial load
            guard !hasInitialized else { return }
            hasInitialized = true

            Task.detached(priority: .background) {
                await viewModel.restoreProgressFromServer()
            }
        }
    }

    @ViewBuilder
    private var currentStepView: some View {
        switch viewModel.currentStep {
        case .welcome:
            ONB01WelcomeView()
        case .valueProposition:
            ONB02ValuePropositionView()
        case .firstName:
            ONB03FirstNameView()
        case .physicalBaseline:
            ONB04PhysicalBaselineView()
        case .unitPreference:
            ONB05UnitPreferenceView()
        case .bodyMetrics:
            ONB06BodyMetricsView()
        case .goals:
            ONB07GoalsView()
        case .trainingFrequency:
            ONB08TrainingFrequencyView()
        case .trainingModalities:
            ONB09TrainingModalitiesView()
        case .whereYouTrain:
            ONB10WhereYouTrainView()
        case .valueAdapts:
            ONB11ValueAdaptsView()
        case .healthPermission:
            ONB13HealthPermissionView()
        case .valueMinutes:
            ONB14ValueMinutesView()
        case .dataSync:
            ONB15DataSyncView()
        case .cliffhanger:
            ONB16CliffhangerView()
        case .magicMoment:
            ONB17MagicMomentView()
        case .scoreEducation:
            ONB18ScoreEducationView()
        case .connectCoach:
            ONB19MessengerSelectionView()  // Updated to Clawdbot-agnostic "Connect Coach" flow
        case .complete:
            ONB20CompleteView()
        }
    }
}

/// Reusable onboarding header with back button and progress bar
struct OnboardingHeader: View {
    @EnvironmentObject var viewModel: OnboardingViewModel

    var showBackButton: Bool = true
    var showProgress: Bool = true

    var body: some View {
        HStack {
            // Back button
            if showBackButton && viewModel.currentStep.showsBackButton {
                Button(action: { viewModel.navigateBack() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(JColors.textPrimary)
                        .frame(width: JSizes.backButtonSize, height: JSizes.backButtonSize)
                }
            } else {
                Spacer()
                    .frame(width: JSizes.backButtonSize)
            }

            // Progress bar
            if showProgress && viewModel.currentStep.showsProgressBar {
                JProgressBar(
                    current: viewModel.currentStep.progress.current,
                    total: viewModel.currentStep.progress.total
                )
            } else {
                Spacer()
            }

            // Spacer for balance
            Spacer()
                .frame(width: JSizes.backButtonSize)
        }
        .padding(.horizontal, JSpacing.headerPadding)
        .padding(.vertical, JSpacing.xxs)
    }
}

// MARK: - Preview

#Preview {
    OnboardingContainerView()
}
