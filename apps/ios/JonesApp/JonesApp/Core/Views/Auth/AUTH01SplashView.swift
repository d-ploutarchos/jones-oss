import SwiftUI

/// Splash screen with animated logo
struct AUTH01SplashView: View {
    @EnvironmentObject private var authService: AuthService
    @State private var logoOpacity: Double = 0
    @State private var logoScale: Double = 0.8
    @State private var isAnimationComplete = false

    var onAnimationComplete: () -> Void = {}

    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color(hex: "#F8FAFC"), Color.white],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // Logo
            ZStack {
                RoundedRectangle(cornerRadius: 24)
                    .fill(JColors.textPrimary)
                    .frame(width: 100, height: 100)

                Text("J")
                    .font(.system(size: 52, weight: .bold))
                    .foregroundColor(.white)
            }
            .opacity(logoOpacity)
            .scaleEffect(logoScale)

            debugControls
        }
        .onAppear {
            startAnimation()
        }
    }

    private func startAnimation() {
        // Fade in and scale up
        withAnimation(.easeOut(duration: 0.6)) {
            logoOpacity = 1.0
            logoScale = 1.0
        }

        // Hold for a moment, then complete
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            isAnimationComplete = true
            onAnimationComplete()
        }
    }

    private var debugControls: some View {
        #if DEBUG
        return VStack {
            Spacer()
            Button("Clear Session") {
                Task {
                    await authService.clearSessionForDebug()
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(Color(hex: "#6B6B6B"))
            .padding(.bottom, 16)
        }
        #else
        return EmptyView()
        #endif
    }
}

#Preview {
    AUTH01SplashView()
}
