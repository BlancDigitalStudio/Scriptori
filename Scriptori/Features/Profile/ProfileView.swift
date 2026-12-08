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
            .navigationTitle("Settings")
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
            ForEach(AppTheme.allCases) { option in
                Button {
                    withAnimation(.easeInOut(duration: 0.35)) { model.theme = option }
                } label: {
                    PaletteRow(theme: option, isSelected: option == model.theme)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == model.theme ? .isSelected : [])
            }
        } header: {
            sectionHeader("Color palette")
        } footer: {
            Text("Colors the whole app: your Today feed, the monthly grid on Progress, your study boards and your wrap.")
        }
        .sensoryFeedback(.selection, trigger: model.theme)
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

/// One palette on Profile: its swatches as pills, like a colour card, with its name.
private struct PaletteRow: View {
    let theme: AppTheme
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 4) {
                ForEach(Array(theme.swatches.enumerated()), id: \.offset) { _, color in
                    Capsule()
                        .fill(color)
                        .overlay(Capsule().strokeBorder(.primary.opacity(0.08)))
                        .frame(width: 16, height: 38)
                }
            }
            // Room for five swatches, so every palette's name lines up.
            .frame(width: 96, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(theme.name).font(.headline)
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
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }
}
