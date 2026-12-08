import ScriptoriKit
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    /// The welcome slideshow, once per install (see `WelcomeGate`).
    @State private var showsWelcome = WelcomeGate.isDue && !ProcessInfo.processInfo.arguments.contains("-demo")

    var body: some View {
        ZStack {
            if showsWelcome {
                WelcomeView { withAnimation(.easeInOut(duration: 0.4)) { showsWelcome = false } }
                    .transition(.opacity)
                    .zIndex(1)
            } else {
                phaseView
            }
        }
        .animation(.easeInOut(duration: 0.4), value: model.phase)
        .environment(\.appTheme, model.theme)
        .tint(model.theme.tint)
        // Every screen reads in the Journey tab's typeface (New York, the system serif); the
        // verses themselves follow the reader's choice under Aa.
        .fontDesign(.serif)
        .preferredColorScheme(model.appearance.colorScheme)
        .alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var phaseView: some View {
        ZStack {
            switch model.phase {
            case .launching:
                LaunchView()
            case .signIn:
                SignInView()
            case .verifyEmail:
                VerifyEmailView()
            case .onboarding:
                OnboardingView()
            case .subscriptionLocked:
                SubscriptionLockedView()
            case .paywall:
                PaywallView(isDismissible: false)
            case .main:
                MainTabView()
            }
        }
    }
}

struct LaunchView: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        ZStack {
            PaletteBackground(palette: theme.palette)
            VStack(spacing: 12) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 44))
                    .symbolEffect(.pulse)
                Text("Scriptori")
                    .font(Typography.display(36))
            }
            .foregroundStyle(theme.palette.foreground)
        }
    }
}

struct MainTabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.selectedTab) {
            ScriptoriFeedView()
                .tabItem { Label("Today", systemImage: "leaf") }
                .tag(AppModel.Tab.today)
            JourneyView()
                .tabItem { Label("Journey", systemImage: "map") }
                .tag(AppModel.Tab.journey)
            FootprintView()
                .tabItem { Label("Progress", systemImage: "chart.bar.xaxis") }
                .tag(AppModel.Tab.progress)
            ProfileView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppModel.Tab.settings)
        }
        // The feed's own foreground reads on its backdrop; every other tab uses the theme's tint.
        .tint(model.selectedTab == .today ? model.theme.palette.foreground : model.theme.tint)
        .sheet(isPresented: $model.isWeeklyRecapDue) {
            WeeklyRecapView()
                .onAppear { model.weeklyRecapSeen() }
        }
    }
}
