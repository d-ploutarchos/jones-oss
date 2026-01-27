import SwiftUI

/// Welcome carousel with 4 slides
/// Matches design-preview/src/components/screens/onboarding/ONB01Welcome.tsx
struct ONB01WelcomeView: View {
    @EnvironmentObject var viewModel: OnboardingViewModel
    @State private var currentSlide = 0

    private let slides: [WelcomeSlide] = [
        WelcomeSlide(
            icon: "message.fill",
            headline: "Ask me anything",
            subtext: "Training, nutrition, sleep, recovery, injuries — I give expert answers tailored to your body, not generic advice."
        ),
        WelcomeSlide(
            icon: "brain.head.profile",
            headline: "Always in sync",
            subtext: "Your wearable data flows to me automatically. I'm always up to date on how your body is doing."
        ),
        WelcomeSlide(
            icon: "sparkles",
            headline: "I grow with you",
            subtext: "Every conversation makes me smarter. Like a trainer who's known you for years — except I never forget."
        ),
    ]

    @State private var showDebugAlert = false

    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color(hex: "#F8F9FA"), Color(hex: "#ECEEF0")],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // DEBUG: Reset button (top-right, only in debug builds)
                #if DEBUG
                HStack {
                    Spacer()
                    Button(action: { showDebugAlert = true }) {
                        Text("DEBUG")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.red.opacity(0.8))
                            .cornerRadius(4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                #endif

                Spacer()

                // Slide content
                TabView(selection: $currentSlide) {
                    ForEach(slides.indices, id: \.self) { index in
                        slideView(slides[index])
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(maxWidth: .infinity)

                // Pagination dots
                paginationDots
                    .padding(.top, 24)

                Spacer(minLength: 40)

                // Bottom CTA
                VStack(spacing: JSpacing.sm) {
                    JButton(
                        title: currentSlide == slides.count - 1 ? "Get Started" : "Continue",
                        action: handleNext
                    )
                }
                .padding(.horizontal, JSpacing.screenHorizontal)
                .padding(.bottom, JSpacing.screenBottom)
            }
        }
        #if DEBUG
        .alert("Debug Options", isPresented: $showDebugAlert) {
            Button("Reset All Local State", role: .destructive) {
                DebugHelper.resetAllLocalState()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears all local auth & onboarding state. Restart the app after to see Apple Sign In.")
        }
        #endif
    }

    @ViewBuilder
    private func slideView(_ slide: WelcomeSlide) -> some View {
        VStack(spacing: 0) {
            if slide.isWelcome {
                // Welcome slide with logo
                jonesLogo
                    .padding(.bottom, 32)

                Text(slide.headline)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .tracking(-0.5)
                    .lineSpacing(4)
            } else {
                // Value prop slide with icon
                if let icon = slide.icon {
                    iconContainer(icon: icon)
                        .padding(.bottom, 28)
                }

                Text(slide.headline)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(JColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .tracking(-0.5)
                    .padding(.bottom, 12)

                if let subtext = slide.subtext {
                    Text(subtext)
                        .font(JTypography.bodyLarge)
                        .foregroundColor(JColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .frame(maxWidth: 300)
                }
            }
        }
        .padding(.horizontal, 32)
    }

    private var jonesLogo: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20)
                .fill(JColors.textPrimary)
                .frame(width: 80, height: 80)

            Text("J")
                .font(.system(size: 42, weight: .bold))
                .foregroundColor(.white)
                .tracking(-1)
        }
    }

    private func iconContainer(icon: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.white)
                .frame(width: 72, height: 72)
                .shadow(color: .black.opacity(0.08), radius: 16, x: 0, y: 4)

            Image(systemName: icon)
                .font(.system(size: 32))
                .foregroundColor(JColors.textPrimary)
        }
    }

    private var paginationDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<slides.count, id: \.self) { index in
                Capsule()
                    .fill(currentSlide == index ? JColors.textPrimary : Color(hex: "#D0D0D0"))
                    .frame(width: currentSlide == index ? 24 : 8, height: 8)
                    .animation(.easeInOut(duration: 0.3), value: currentSlide)
                    .onTapGesture {
                        withAnimation {
                            currentSlide = index
                        }
                    }
            }
        }
    }

    private func handleNext() {
        if currentSlide < slides.count - 1 {
            withAnimation {
                currentSlide += 1
            }
        } else {
            viewModel.navigateNext()
        }
    }
}

// MARK: - Slide Model

private struct WelcomeSlide {
    var isWelcome: Bool = false
    var icon: String?
    var headline: String
    var subtext: String?
}

// MARK: - Preview

#Preview {
    ONB01WelcomeView()
        .environmentObject(OnboardingViewModel())
}
