import ScriptoriKit
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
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
        .animation(.easeInOut(duration: 0.4), value: model.phase)
        .environment(\.appTheme, model.theme)
        .tint(model.theme.tint)
        .preferredColorScheme(model.appearance.colorScheme)
        .alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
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
            ChaptersView()
                .tabItem { Label("Chapters", systemImage: "book.pages") }
                .tag(AppModel.Tab.chapters)
            JourneyView()
                .tabItem { Label("My Journey", systemImage: "map") }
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
