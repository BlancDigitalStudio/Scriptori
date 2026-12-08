import ScriptoriKit
import SwiftUI

/// The Settings tab: the colour palette, reminders, the subscription and the account, with
/// sign out and delete at the bottom.
struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    @State private var showPaywall = false
    @State private var manageSubscriptionFailed = false
    @State private var restoreMessage: String?
    @State private var confirmDelete = false
    @State private var reauthProvider: AuthProvider?
    @State private var deleteError: String?

    static let supportEmail = "support@scriptori.app"

    var body: some View {
        NavigationStack {
            List {
                if let profile = model.profile {
                    header(profile)
                    appearanceSection
                    paletteSection
                    reminderSection(profile.preferences)
                    subscriptionSection(profile.subscription)
                    accountSection(profile)
                    signOutRow
                }
            }
            .themedBackground(theme)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showPaywall) { PaywallView(isDismissible: true) }
            .manageSubscriptionsFailureAlert(isPresented: $manageSubscriptionFailed)
            .alert("Restore purchases", isPresented: Binding(get: { restoreMessage != nil }, set: { if !$0 { restoreMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(restoreMessage ?? "")
            }
            .sheet(isPresented: Binding(get: { reauthProvider != nil }, set: { if !$0 { reauthProvider = nil } })) {
                if let reauthProvider {
                    ConfirmIdentitySheet(provider: reauthProvider) { Task { await deleteAccount() } }
                }
            }
            .alert("Couldn't delete your account", isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deleteError ?? "")
            }
        }
    }

    private func header(_ profile: UserProfile) -> some View {
        Section {
            HStack(spacing: 14) {
                let name = profile.displayName ?? profile.email ?? "Disciple"
                Text(String(name.prefix(1)).uppercased())
                    .font(.title2.weight(.semibold))
                    .frame(width: 56, height: 56)
                    .background(LinearGradient(colors: theme.coverColors(seed: name).colors, startPoint: .top, endPoint: .bottom), in: .circle)
                    .foregroundStyle(theme.coverColors(seed: name).foreground)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.displayName ?? "Disciple").font(.headline)
                    if let email = profile.email {
                        Text(email).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: Appearance

    private var appearanceSection: some View {
        @Bindable var model = model
        return Section {
            Picker("Appearance", selection: $model.appearance) {
                ForEach(Appearance.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } header: {
            sectionHeader("Appearance")
        } footer: {
            Text("Light or dark for the whole app, in any palette. System follows your iPhone's setting.")
        }
        .sensoryFeedback(.selection, trigger: model.appearance)
    }

    // MARK: Palette

    private var paletteSection: some View {
        Section {
            PaletteCarousel(selection: model.theme) { option in
                withAnimation(.smooth(duration: 0.3)) { model.theme = option }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } header: {
            sectionHeader("Color palette")
        } footer: {
            Text("Swipe to choose. Colors the whole app: your Today feed, the monthly grid on Progress, your Journey and your wrap.")
        }
        // A soft tap as the chosen card settles.
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.8), trigger: model.theme)
    }

    private func reminderSection(_ prefs: ReadingPreferences) -> some View {
        Section {
            Toggle("Daily reminder", isOn: binding(\.remindersEnabled))
            if prefs.remindersEnabled {
                DatePicker("Time", selection: reminderTime(prefs), displayedComponents: .hourAndMinute)
            }
        } header: {
            sectionHeader("Reminders")
        } footer: {
            Text("Missed a day? Complete the next day's chapter within 24 hours to repair your streak.")
        }
    }

    private func subscriptionSection(_ status: SubscriptionState) -> some View {
        Section {
            LabeledContent("Plan", value: planLabel(status))
            if let expires = status.expiresAt {
                LabeledContent(expiryLabel(status), value: expires.formatted(date: .abbreviated, time: .omitted))
            }
            if status.hasAccess {
                Button("Manage subscription") {
                    Task { await model.openManageSubscriptions(onFailure: { manageSubscriptionFailed = true }) }
                }
            } else {
                Button("Start free trial") { showPaywall = true }
            }
            Button("Restore purchases") { Task { await restore() } }
        } header: {
            sectionHeader("Subscription")
        } footer: {
            // Friendly and short: where to write if something about billing looks off.
            Text("Questions about a charge or your plan? We're happy to help — email us at [\(Self.supportEmail)](mailto:\(Self.supportEmail)).")
        }
    }

    private func accountSection(_ profile: UserProfile) -> some View {
        Section {
            if let email = profile.email { LabeledContent("Email", value: email) }
            LabeledContent("Signed in with", value: profile.authProvider.rawValue.capitalized)
        } header: {
            sectionHeader("Account")
        }
    }

    /// A section's title in the serif, as written rather than in capitals.
    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(Typography.heading(20))
            .foregroundStyle(Color.primary)
            .textCase(nil)
    }

    private func restore() async {
        do {
            try await model.subscriptions.restorePurchases()
            if !model.subscriptions.status.hasAccess { restoreMessage = "No active subscription found." }
        } catch {
            restoreMessage = error.localizedDescription
        }
    }

    private func planLabel(_ status: SubscriptionState) -> String {
        switch status.tier {
        case .free: "Free"
        case .monthly: status.isInTrial ? "Free Trial - Monthly" : "Monthly"
        case .annual: status.isInTrial ? "Free Trial - Annual" : "Annual"
        }
    }

    /// A trial ends rather than renews: the paid plan starts then, or access stops if it's cancelled.
    private func expiryLabel(_ status: SubscriptionState) -> String {
        if status.isInTrial { return "Trial ends" }
        return status.willAutoRenew ? "Renews" : "Expires"
    }

    /// Sign out and delete share one row at the bottom.
    private var signOutRow: some View {
        Section {
            HStack(spacing: 12) {
                Button { model.signOut() } label: {
                    Text("Sign out").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button(role: .destructive) { confirmDelete = true } label: {
                    Text("Delete account").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                // The app-wide palette tint would otherwise hide that this one is destructive.
                .tint(.red)
                // Attached to the button, not the whole list, so the dialog opens beside it.
                .confirmationDialog("Delete your account and all reflections?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    // Shown with any active plan, renewing or not: whether it renews is only as
                    // good as the store's last answer, and a cancelled plan can be resumed there.
                    if model.profile?.subscription.hasAccess == true {
                        Button("Manage subscription") {
                            Task { await model.openManageSubscriptions(onFailure: { manageSubscriptionFailed = true }) }
                        }
                    }
                    Button("Delete account", role: .destructive) { Task { await deleteAccount() } }
                } message: {
                    Text(deleteWarning(model.profile?.subscription ?? .free))
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

    private func deleteAccount() async {
        do {
            try await model.deleteAccount()
        } catch AuthError.requiresRecentLogin(let provider) {
            reauthProvider = provider
        } catch {
            deleteError = error.localizedDescription
        }
    }

    /// Deleting the account can't cancel an App Store subscription, so say what keeps billing.
    private func deleteWarning(_ status: SubscriptionState) -> String {
        let base = "This can't be undone."
        guard status.hasAccess else { return base }
        guard status.willAutoRenew else {
            return "\(base) Your subscription is already cancelled and won't renew."
        }
        return status.isInTrial
            ? "\(base) Deleting your account doesn't cancel your free trial: you'll be charged when it ends unless you cancel it with Apple first."
            : "\(base) Deleting your account doesn't cancel your subscription: it keeps renewing until you cancel it with Apple."
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<ReadingPreferences, Value>) -> Binding<Value> {
        Binding(
            get: { model.profile?.preferences[keyPath: keyPath] ?? ReadingPreferences()[keyPath: keyPath] },
            set: { newValue in model.updatePreferences { $0[keyPath: keyPath] = newValue } }
        )
    }

    private func reminderTime(_ prefs: ReadingPreferences) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: prefs.reminderHour, minute: prefs.reminderMinute, second: 0, of: .now) ?? .now },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                model.updatePreferences {
                    $0.reminderHour = parts.hour ?? 8
                    $0.reminderMinute = parts.minute ?? 0
                }
            }
        )
    }
}

/// The palettes side by side, one card centred at a time. Whichever card the swipe comes to
/// rest on is chosen; tapping a card at the side brings it to the middle and chooses it.
private struct PaletteCarousel: View {
    let selection: AppTheme
    let onSelect: (AppTheme) -> Void

    @State private var centred: AppTheme?

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 14) {
                ForEach(AppTheme.allCases) { option in
                    PaletteCard(theme: option, isSelected: option == (centred ?? selection))
                        .containerRelativeFrame(.horizontal) { width, _ in width * 0.62 }
                        .scrollTransition(.interactive, axis: .horizontal) { card, phase in
                            card
                                .scaleEffect(phase.isIdentity ? 1 : 0.9)
                                .opacity(phase.isIdentity ? 1 : 0.6)
                        }
                        .onTapGesture { withAnimation(.snappy) { centred = option } }
                        .id(option)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(option.name)
                        .accessibilityAddTraits(option == selection ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { withAnimation(.snappy) { centred = option } }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $centred, anchor: .center)
        .contentMargins(.horizontal, 64, for: .scrollContent)
        .scrollIndicators(.hidden)
        .padding(.vertical, 8)
        .onAppear { if centred == nil { centred = selection } }
        // The card in the middle is highlighted as the swipe comes to it, and chosen as soon as
        // the swipe has come to rest, not as cards pass the middle on the way.
        .modifier(ChooseWhenSettled(centred: centred) {
            guard let centred, centred != selection else { return }
            onSelect(centred)
        })
        .onChange(of: selection) { _, chosen in
            if centred != chosen { withAnimation(.snappy) { centred = chosen } }
        }
    }
}

/// Runs `choose` when the carousel stops moving: at once on iOS 18, which reports when a scroll
/// ends, and after a short pause on iOS 17, which doesn't.
private struct ChooseWhenSettled: ViewModifier {
    let centred: AppTheme?
    let choose: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { _, phase in
                if phase == .idle { choose() }
            }
        } else {
            content.task(id: centred) {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                choose()
            }
        }
    }
}

/// One palette in the carousel: its swatches as tall bars, like a paint card, with its name.
private struct PaletteCard: View {
    let theme: AppTheme
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                ForEach(Array(theme.swatches.enumerated()), id: \.offset) { _, color in
                    Rectangle().fill(color)
                }
            }
            .frame(height: 96)
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.primary.opacity(0.08)))
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(theme.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    HStack(spacing: 3) {
                        ForEach(theme.ramp.indices, id: \.self) { index in
                            RoundedRectangle(cornerRadius: 2).fill(theme.ramp[index]).frame(width: 10, height: 10)
                        }
                    }
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? AnyShapeStyle(theme.tint) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .padding(14)
        .background(.background.secondary, in: .rect(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(isSelected ? AnyShapeStyle(theme.tint) : AnyShapeStyle(.clear), lineWidth: 2)
        }
        .contentShape(.rect)
        // A small spring as a card lands in the middle, so choosing it feels like a snap.
        .scaleEffect(isSelected ? 1 : 0.97)
        .animation(.spring(duration: 0.35, bounce: 0.45), value: isSelected)
    }
}
