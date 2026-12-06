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
    /// The Bookmarks / Journal / Notes stack fanned out over the My Study tab.
    @State private var isStudyStackOpen = false

    var body: some View {
        @Bindable var model = model
        TabView(selection: tabSelection) {
            ScriptoriFeedView()
                .tabItem { Label("Today", systemImage: "leaf") }
                .tag(AppModel.Tab.today)
            ChaptersView()
                .tabItem { Label("Chapters", systemImage: "book.pages") }
                .tag(AppModel.Tab.chapters)
            MyStudyView()
                .tabItem { Label("My Study", systemImage: "square.stack.fill") }
                .tag(AppModel.Tab.study)
            FootprintView()
                .tabItem { Label("Progress", systemImage: "chart.bar.xaxis") }
                .tag(AppModel.Tab.progress)
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(AppModel.Tab.profile)
        }
        // The feed's own foreground reads on its backdrop; every other tab uses the theme's tint.
        .tint(model.selectedTab == .today && !isStudyStackOpen ? model.theme.palette.foreground : model.theme.tint)
        .overlay {
            StudyStack(isOpen: $isStudyStackOpen) { section in
                model.studySection = section
                model.selectedTab = .study
            }
        }
        .sheet(isPresented: $model.isWeeklyRecapDue) {
            WeeklyRecapView()
                .onAppear { model.weeklyRecapSeen() }
        }
    }

    /// Tapping My Study opens the stack instead of switching straight to it; the tab is
    /// selected once a collection is picked. Tapping it again while open closes the stack.
    private var tabSelection: Binding<AppModel.Tab> {
        Binding(
            get: { model.selectedTab },
            set: { tab in
                if tab == .study {
                    withAnimation(.easeOut(duration: 0.2)) { isStudyStackOpen.toggle() }
                } else {
                    isStudyStackOpen = false
                    model.selectedTab = tab
                }
            }
        )
    }
}
