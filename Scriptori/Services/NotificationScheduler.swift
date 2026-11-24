import Foundation
import ScriptoriKit
import UserNotifications

/// Local reminders: the daily "Morning Scriptori" nudge, an evening streak rescue,
/// a Streak Repair countdown when yesterday was missed, and a trial-ending heads-up.
@MainActor
final class NotificationScheduler {
    private enum ID {
        /// The old repeating reminder; removed so it can't fire alongside the per-day ones.
        static let daily = "scriptori.daily"
        /// One reminder per day, e.g. `scriptori.daily.2026-11-20`, so a finished day can be skipped.
        static let dailyPrefix = "scriptori.daily."
        static let streakRescue = "scriptori.streak.rescue"
        static let streakRepair = "scriptori.streak.repair"
        static let trialEnding = "scriptori.trial.ending"
        /// Fires when another account's cancelled plan ends, so a new account can be created.
        static let planAvailable = "scriptori.plan.available"
    }

    private var center: UNUserNotificationCenter { .current() }

    /// iOS drops notifications that arrive while the app is open unless something asks for them
    /// to be shown. Only the "you can create your account" reminder is, since that one is
    /// usually waited for on screen; the daily nudges stay quiet when the app is already open.
    private final class ForegroundPresenter: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
            notification.request.identifier == ID.planAvailable ? [.banner, .list, .sound] : []
        }
    }

    private let foregroundPresenter = ForegroundPresenter()

    init() {
        UNUserNotificationCenter.current().delegate = foregroundPresenter
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// How many days of daily reminders are queued ahead. Re-planned every time the app opens or a
    /// chapter is completed, so this only matters for someone who stops opening the app.
    private static let dailyDaysAhead = 14

    private var latestRefresh: Task<Void, Never>?

    /// Re-plans all streak-related reminders from the current profile state.
    ///
    /// Runs one at a time, in the order asked: each one clears and re-adds the queue across
    /// several awaits, so an older one (say from opening the app, before a chapter was finished)
    /// finishing last would put back the reminders the newer one removed.
    func refresh(for profile: UserProfile, engine: StreakEngine, now: Date = AppClock.now) async {
        let previous = latestRefresh
        let refresh = Task {
            await previous?.value
            await plan(for: profile, engine: engine, now: now)
        }
        latestRefresh = refresh
        await refresh.value
    }

    private func plan(for profile: UserProfile, engine: StreakEngine, now: Date) async {
        let pendingDaily = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(ID.dailyPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pendingDaily + [ID.daily, ID.streakRescue, ID.streakRepair])
        let prefs = profile.preferences
        guard prefs.remindersEnabled else {
            #if DEBUG
            print("[Notifications] Daily reminder is off in Profile, so nothing is planned.")
            #endif
            return
        }

        await scheduleDailyReminders(for: profile, now: now)

        let status = engine.status(of: profile.streak, now: now)
        #if DEBUG
        print("[Notifications] Day offset: \(AppClock.dayOffset). App's today: \(DayKey(now)). Last chapter done: \(profile.streak.lastCompletedDay.map(\.description) ?? "never"). \(Self.describe(status))")
        #endif
        switch status {
        case .active(let deadline):
            await scheduleOneOff(
                id: ID.streakRescue,
                title: "Keep your \(profile.streak.current)-day streak 🔥",
                body: "Your chapter is waiting — it only takes a few swipes.",
                at: min(deadline.addingTimeInterval(-3 * 3600), Self.today(atHour: 20, from: now))
            )
        case .repairable(let deadline):
            await scheduleOneOff(
                id: ID.streakRepair,
                title: "Streak Repair is open ⏳",
                body: "Finish today's chapter to save your \(profile.streak.current)-day streak.",
                at: max(now.addingTimeInterval(60), deadline.addingTimeInterval(-4 * 3600))
            )
        case .notStarted, .completedToday, .broken:
            break
        }

        #if DEBUG
        await logQueue(reason: "Planned reminders")
        #endif
    }

    #if DEBUG
    /// Prints what iOS has queued. Everything here is a debug aid for missing notifications.
    private func logQueue(reason: String) async {
        let settings = await center.notificationSettings()
        let authorization: String
        switch settings.authorizationStatus {
        case .notDetermined: authorization = "not asked yet"
        case .denied: authorization = "DENIED in iOS Settings"
        case .authorized, .provisional, .ephemeral: authorization = "allowed"
        @unknown default: authorization = "unknown"
        }
        let pending = await center.pendingNotificationRequests().map(\.identifier).sorted()
        let delay = Self.debugDelay.map { "\($0) seconds" } ?? "off"
        print("[Notifications] \(reason). Permission: \(authorization). Debug delay: \(delay). Queued: \(pending)")
    }

    private static func describe(_ status: StreakStatus) -> String {
        switch status {
        case .active: "Streak is due today, so the streak rescue is planned."
        case .repairable: "Yesterday was missed, so the Streak Repair reminder is planned."
        case .completedToday: "Today's chapter is already done (or done on a later day than this offset), so no streak reminder."
        case .broken: "The streak is broken, so no streak reminder."
        case .notStarted: "No streak yet, so no streak reminder."
        }
    }
    #endif

    /// A reminder at the chosen time on each upcoming day, except today once today's chapter
    /// has been checked in on.
    private func scheduleDailyReminders(for profile: UserProfile, now: Date) async {
        let prefs = profile.preferences
        let body = profile.onboarding?.cue.map { "\($0): trade a few minutes of scrolling for today's chapter." }
            ?? "Trade a few minutes of scrolling for today's chapter."
        let today = DayKey(now)
        let doneToday = profile.streak.lastCompletedDay == today || profile.plan.lastCompletedDay == today
        for offset in (doneToday ? 1 : 0)..<Self.dailyDaysAhead {
            let day = today.adding(days: offset)
            guard let fireDate = Calendar.current.date(bySettingHour: prefs.reminderHour, minute: prefs.reminderMinute, second: 0, of: day.startDate()) else { continue }
            await schedule(id: ID.dailyPrefix + day.description, title: "Morning Scriptori 🌿", body: body, at: fireDate)
        }
    }

    /// One reminder for someone who can't create an account yet because another account's
    /// cancelled plan is still running. It asks for permission and replaces any earlier one.
    /// - Parameter hasAccount: the reader is already signed in to an account that can subscribe
    ///   once the plan ends, rather than needing to create one.
    func schedulePlanAvailableReminder(endingAt date: Date, hasAccount: Bool) async -> Bool {
        // A few seconds after the plan really ends. A timer is used because calendar triggers
        // only fire at the start of a minute, which can be well before the plan is over.
        let fireDate = date.addingTimeInterval(10)
        guard fireDate > .now, await requestAuthorization() else { return false }
        center.removePendingNotificationRequests(withIdentifiers: [ID.planAvailable])
        await add(
            id: ID.planAvailable,
            title: hasAccount ? "You can subscribe to Scriptori" : "You can create your Scriptori account",
            body: hasAccount
                ? "The other account's plan has ended. Subscribe from this account whenever you're ready."
                : "The other account's plan has ended. Create yours whenever you're ready.",
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: fireDate.timeIntervalSinceNow, repeats: false)
        )
        return true
    }

    func planAvailableReminderIsScheduled() async -> Bool {
        await center.pendingNotificationRequests().contains { $0.identifier == ID.planAvailable }
    }

    func scheduleTrialEndingReminder(expiresAt: Date?) async {
        center.removePendingNotificationRequests(withIdentifiers: [ID.trialEnding])
        guard let expiresAt else { return }
        await scheduleOneOff(
            id: ID.trialEnding,
            title: "Your free trial ends tomorrow",
            body: "No surprises: manage or cancel anytime in Settings.",
            at: expiresAt.addingTimeInterval(-24 * 3600)
        )
    }

    #if DEBUG
    static let debugDelayArgument = "-notification-delay"

    /// Seconds from the `-notification-delay N` launch argument, or nil when it's absent.
    /// With it, the one-off reminders (trial ending, streak rescue, streak repair) arrive N seconds
    /// after they are planned, whatever time they were planned for, so they can be tested without
    /// waiting or moving the clock. The daily reminders are left alone. Put the app in the
    /// background straight away: nothing is shown while it's in the foreground.
    static let debugDelay: TimeInterval? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: debugDelayArgument), arguments.indices.contains(index + 1),
              let seconds = TimeInterval(arguments[index + 1]), seconds > 0 else { return nil }
        return seconds
    }()
    #endif

    /// For reminders that happen once: the trial ending, the streak rescue and the streak repair.
    private func scheduleOneOff(id: String, title: String, body: String, at date: Date) async {
        #if DEBUG
        if let delay = Self.debugDelay {
            await add(id: id, title: title, body: body, trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false))
            return
        }
        #endif
        await schedule(id: id, title: title, body: body, at: date)
    }

    private func schedule(id: String, title: String, body: String, at date: Date) async {
        guard date > .now else { return }
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        await add(id: id, title: title, body: body, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
    }

    private func add(id: String, title: String, body: String, trigger: UNNotificationTrigger) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        } catch {
            #if DEBUG
            print("[Notifications] \(id) was not queued: \(error)")
            #endif
        }
    }

    private static func today(atHour hour: Int, from now: Date) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: now) ?? now
    }
}
