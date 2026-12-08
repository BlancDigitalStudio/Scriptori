import Foundation
import Observation
import ScriptoriKit
import StoreKit

/// Today's chapter, its feed session, and where it sits in the plan.
struct TodayContext {
    let assignment: DailyAssignment
    let chapter: BibleChapter
    let session: ChapterSession
}

/// How often the reading position and an unfinished check-in are sent to the cloud while the
/// reader keeps changing them (see `AppModel.progressPush`).
private let pushInterval = Duration.seconds(30)

@Observable
@MainActor
final class AppModel {
    enum Phase: Equatable {
        case launching, signIn, verifyEmail, onboarding, subscriptionLocked, paywall, main
    }

    let auth = AuthService()
    let subscriptions = SubscriptionService()
    let audio = AmbientAudioService()
    let notifications = NotificationScheduler()
    @ObservationIgnored private let store = LocalStore()
    @ObservationIgnored private let sync: ProfileSyncing = SyncFactory.make()
    @ObservationIgnored private let completion = ChapterCompletionService()
    @ObservationIgnored private var content: BibleContentProviding?
    @ObservationIgnored private var draftWrite: Task<Void, Never>?
    /// The reading position and the unfinished check-in change with every card and keystroke
    /// but are sent to the cloud at most once per `pushInterval`, and at once on leaving the
    /// app. The copy on this device is saved on every change regardless.
    private struct UnsentProgress: Sendable {
        let progress: ChapterProgress
        let userID: String
    }
    private struct UnsentDraft: Sendable {
        let draft: ReflectionEntry
        let userID: String
    }
    @ObservationIgnored private var progressPush: PushThrottle<UnsentProgress>!
    @ObservationIgnored private var draftPush: PushThrottle<UnsentDraft>!
    /// Listens for reading done on the account's other devices while this one is open.
    @ObservationIgnored private var cloudReadingUpdates: (userID: String, task: Task<Void, Never>)?
    /// The same for journal entries added or edited on the account's other devices.
    @ObservationIgnored private var cloudJournalUpdates: Task<Void, Never>?
    /// `updatedAt` of the last cloud position acted on, so one that can't be used here isn't
    /// reconsidered every time the account's document changes.
    @ObservationIgnored private var handledCloudProgressAt: Date?

    init() {
        progressPush = PushThrottle(interval: pushInterval) { [weak self] unsent in
            try? await self?.sync.push(progress: unsent.progress, userID: unsent.userID)
        }
        draftPush = PushThrottle(interval: pushInterval) { [weak self] unsent in
            try? await self?.sync.push(draft: unsent.draft, userID: unsent.userID)
        }
    }

    private(set) var isLaunching = true
    private(set) var profile: UserProfile?
    private(set) var reflections: [ReflectionEntry] = []
    private(set) var today: TodayContext?
    /// Set when there's no chapter to serve until the reader picks a book.
    private(set) var bookChoice: BookChoice?
    /// A check-in for today's chapter that was closed before completing.
    private(set) var reflectionDraft: ReflectionEntry?
    /// One-off encouragement shown over the Today feed.
    var banner: Banner?

    struct Banner: Equatable, Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }
    var errorMessage: String?

    enum Tab: Hashable {
        case today, journey, progress, settings
    }

    /// What a chapter in Journey holds, in the order its switcher shows them.
    enum StudySection: String, CaseIterable, Identifiable {
        case journal, notes, bookmarks

        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        var symbol: String {
            switch self {
            case .bookmarks: "bookmark.fill"
            case .journal: "book.closed.fill"
            case .notes: "note.text"
            }
        }
    }

    /// Chapters checked in on, derived from the journal.
    var history: ReadingHistory { ReadingHistory(entries: reflections) }

    /// Verses saved with the bookmark: the journal's, plus the live marks on today's chapter.
    var bookmarks: Bookmarks { Bookmarks(entries: reflections, current: today?.session.progress) }

    /// Notes written under verse cards: the journal's, plus the live ones on today's chapter.
    var verseNotes: VerseNotes { VerseNotes(entries: reflections, current: today?.session.progress) }

    /// What was done each day, for the monthly grid on Progress.
    var activity: ActivityLog { ActivityLog(entries: reflections, recentDays: profile?.streak.recentDays ?? []) }

    /// The look back at `quarter`, for the wrap.
    func wrap(for quarter: Quarter) -> QuarterlyWrap {
        QuarterlyWrap(quarter: quarter, entries: reflections, recentDays: profile?.streak.recentDays ?? [])
    }

    /// The week so far, for the recap shown on the week's last day.
    var weeklyRecap: WeeklyRecap {
        WeeklyRecap(entries: reflections, recentDays: profile?.streak.recentDays ?? [], today: DayKey(AppClock.now))
    }

    /// The first time the app is opened on the week's last day, the recap is shown over it.
    var isWeeklyRecapDue = false

    var selectedTab: Tab = .today

    /// Unfinished check-ins on chapters set aside for another book, so Journey can count
    /// a reflection as started before it's done.
    private(set) var setAsideDrafts: [String: ReflectionEntry] = [:]

    /// Check-ins begun (a feeling picked) but not yet finished: today's and those set aside.
    var startedReflections: [ReflectionEntry] {
        ([reflectionDraft].compactMap { $0 } + setAsideDrafts.values).filter { draft in
            draft.feelingLabel != nil && !reflections.contains { $0.id == draft.id }
        }
    }

    /// The colour palette picked on Profile; kept on this device.
    var theme: AppTheme = AppTheme(rawValue: UserDefaults.standard.string(forKey: AppTheme.storageKey) ?? "") ?? .default {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: AppTheme.storageKey) }
    }

    /// Light, dark, or whatever the system uses, picked on Profile. Saved on this device.
    var appearance: Appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: Appearance.storageKey) ?? "") ?? .system {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: Appearance.storageKey) }
    }

    enum BookChoice: Equatable {
        case firstBook
        case finished(BibleBook)
    }

    var books: [BibleBook] { content?.books ?? [] }

    func book(id: String?) -> BibleBook? {
        guard let id else { return nil }
        return content?.book(id: id)
    }

    func recommendedBooks(for answers: OnboardingAnswers? = nil, excluding excludedID: String? = nil) -> [BibleBook] {
        let answers = answers ?? profile?.onboarding
        // Books the reader has already finished aren't suggested again; they stay in the full list.
        let history = history
        return BookRecommender.recommend(
            from: books.filter { $0.id != excludedID && !history.hasFinished($0) },
            intent: answers?.intent,
            familiarity: answers?.familiarity
        )
    }

    func chapter(id: String) async -> BibleChapter? {
        // Today's copy can still be in the old translation for a moment after switching.
        if let today, today.chapter.id == id, today.chapter.translation == translation.code { return today.chapter }
        return try? await content?.chapter(id: id, translation: translation)
    }

    /// The Bible the reader reads in: the one they chose (the default until they do), except
    /// that a reader in the UK never gets the KJV (see `TranslationLicensing`).
    var translation: BibleTranslation {
        TranslationLicensing.resolve(profile?.preferences.translation ?? .default, kjvRestricted: isKJVRestricted)
    }

    /// The versions this reader may pick from.
    var availableTranslations: [BibleTranslation] {
        TranslationLicensing.available(kjvRestricted: isKJVRestricted)
    }

    /// What onboarding starts on.
    var defaultTranslation: BibleTranslation {
        TranslationLicensing.resolve(.default, kjvRestricted: isKJVRestricted)
    }

    /// The reader is in the UK, where the KJV can't be shown. Checked from the device at once,
    /// then again once the App Store says which country the account is in.
    private(set) var isKJVRestricted = TranslationLicensing.isKJVRestricted(storefrontCountry: nil) {
        didSet {
            guard isKJVRestricted != oldValue, let today, today.chapter.translation != translation.code else { return }
            showToday(in: translation)
        }
    }
    @ObservationIgnored private var storefrontUpdates: Task<Void, Never>?

    /// Follows the App Store account's country, which can change while the app is open.
    private func followStorefront() {
        storefrontUpdates?.cancel()
        storefrontUpdates = Task { [weak self] in
            let country = await TranslationLicensing.currentStorefrontCountry()
            self?.isKJVRestricted = TranslationLicensing.isKJVRestricted(storefrontCountry: country)
            for await storefront in Storefront.updates {
                guard !Task.isCancelled else { return }
                self?.isKJVRestricted = TranslationLicensing.isKJVRestricted(storefrontCountry: storefront.countryCode)
            }
        }
    }

    /// A verse from chapter 1 to preview a book: its first theme's key verse, else verse 1.
    func sampleVerse(for book: BibleBook) async -> (verse: BibleVerse, reference: String)? {
        guard let chapter = try? await content?.chapter(bookID: book.id, number: 1, translation: translation) else { return nil }
        let number = chapter.reflection.themes.first?.keyVerse ?? 1
        guard let verse = chapter.verses.first(where: { $0.number == number }) ?? chapter.verses.first else { return nil }
        return (verse, chapter.reference(for: [verse]))
    }

    /// Today's reflection, while it's still today.
    var todaysReflection: ReflectionEntry? {
        guard let today else { return nil }
        return reflections.first { $0.day == today.session.progress.day && $0.chapterID == today.chapter.id }
    }
    #if DEBUG
    var debugBypassPaywall = false
    #endif

    /// Keeps the paywall on screen for a beat after a purchase succeeds, so the reader sees
    /// the leaf finish its pulse instead of the screen vanishing the instant access flips on.
    var isHoldingPaywall = false

    var streakEngine: StreakEngine { completion.engine }

    var phase: Phase {
        if isLaunching { return .launching }
        guard auth.session != nil else { return .signIn }
        // An email account that hasn't confirmed its address gets nothing else until it does.
        if auth.isAwaitingEmailVerification { return .verifyEmail }
        guard let profile else { return .signIn }
        // A subscription locked to another account can't be used here, so a brand-new account
        // goes straight to that screen instead of answering onboarding it will never finish.
        // Only while it's still renewing: a cancelled plan is on its way out, so the reader
        // gets the paywall (with a note about when they can subscribe) instead of a dead end.
        if subscriptionOwnership == .other, otherAccountPlanEndsAt == nil { return .subscriptionLocked }
        if Self.needsOnboarding(profile) { return .onboarding }
        if isHoldingPaywall { return .paywall }
        if hasPremiumAccess { return .main }
        return .paywall
    }

    /// Onboarding follows the account, not the device: a profile that has neither answered
    /// the questions nor picked a book goes through it, whichever sign-in button created it.
    private static func needsOnboarding(_ profile: UserProfile) -> Bool {
        profile.onboarding == nil && profile.plan.bookID == nil
    }

    var hasPremiumAccess: Bool {
        #if DEBUG
        if debugBypassPaywall { return true }
        #endif
        return subscriptions.status.hasAccess && subscriptionOwnership == .mine
    }

    /// `appAccountToken`s of accounts deleted on this device while they held a subscription.
    /// Their purchases are open to any account here (see `SubscriptionOwnership`).
    private(set) var releasedPurchasers = Set(
        (UserDefaults.standard.stringArray(forKey: AppModel.releasedPurchasersKey) ?? []).compactMap(UUID.init(uuidString:))
    )
    private static let releasedPurchasersKey = "scriptori.releasedSubscriptionPurchasers"

    /// Whether the Apple ID's subscription belongs to the signed-in account. It is locked to
    /// the account that bought it, so a second account on the same Apple ID gets `.other`.
    var subscriptionOwnership: SubscriptionOwnership {
        guard let profile else { return .none }
        return .resolve(
            entitlement: subscriptions.entitlement,
            userToken: SubscriptionService.appAccountToken(for: profile.id),
            releasedPurchasers: releasedPurchasers
        )
    }

    /// When another account's cancelled plan on this Apple ID runs out, or `nil` if there is no
    /// such plan. It still has paid time left, so it can't be bought again from this account yet.
    var otherAccountPlanEndsAt: Date? {
        guard subscriptionOwnership == .other, !subscriptions.status.willAutoRenew else { return nil }
        return subscriptions.status.expiresAt
    }

    /// Checked before a new account is created: `true` when the Apple ID has a trial or
    /// subscription that belongs to an existing account, so a new one could never use it.
    func subscriptionBlocksNewAccounts() async -> Bool {
        await subscriptions.refreshEntitlements()
        return SubscriptionOwnership.isLocked(subscriptions.entitlement, releasedPurchasers: releasedPurchasers)
    }

    /// When the plan that blocks new accounts runs out, if its owner has cancelled it, or `nil`
    /// while it is still renewing. Read right after `subscriptionBlocksNewAccounts()`: a cancelled
    /// plan gets the paywall with its banner, a renewing one the "Premium is on another account" screen.
    var blockingPlanEndsAt: Date? {
        subscriptions.status.willAutoRenew ? nil : subscriptions.status.expiresAt
    }

    /// What the signed-in account is entitled to: the store's status, unless the
    /// subscription belongs to another account.
    private var ownedSubscription: SubscriptionState {
        subscriptionOwnership == .mine ? subscriptions.status : .free
    }

    /// Copies the subscription this account owns onto its profile.
    private func mirrorSubscription() async {
        guard var profile else { return }
        let status = ownedSubscription
        guard status != profile.subscription else { return }
        let startedTrial = status.isInTrial && !profile.subscription.isInTrial
        profile.subscription = status
        // Not a change to the profile itself: it is what the store says on this device, so it
        // neither counts as the newest copy nor sends the rest of the profile anywhere.
        self.profile = profile
        try? await store.save(profile, for: .profile, namespace: profile.id)
        try? await sync.push(subscription: status, userID: profile.id)
        if startedTrial { await notifications.scheduleTrialEndingReminder(expiresAt: status.expiresAt) }
    }

    var streakStatus: StreakStatus {
        guard let profile else { return .notStarted }
        return streakEngine.status(of: profile.streak, now: AppClock.now)
    }

    var displayedStreak: Int {
        guard let profile else { return 0 }
        return streakEngine.displayedStreak(profile.streak, now: AppClock.now)
    }

    // MARK: Lifecycle

    func bootstrap() async {
        defer { isLaunching = false }
        do {
            content = try BundledContentLibrary()
        } catch {
            errorMessage = "Couldn't load today's reading. Please reinstall the app."
        }
        if !AuthService.isFirebaseConfigured {
            // Without GoogleService-Info.plist in the bundle, Sign in with Apple still works but
            // only on this device, and nothing reaches Firestore: deleting the app loses it all.
            syncLog.fault("Firebase is not configured: GoogleService-Info.plist is missing from the app bundle. Accounts and data are local only.")
            #if DEBUG
            errorMessage = "Firebase isn't configured (GoogleService-Info.plist is missing), so nothing is saved to your account. Deleting the app will erase all data."
            #endif
        }
        subscriptions.onStatusChange = { [weak self] status in self?.subscriptionChanged(status) }
        followStorefront()
        await subscriptions.start()

        #if DEBUG
        // `-demo` jumps straight into the feed as a guest; `-demo-paywall` stops at the paywall.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-demo") || arguments.contains("-demo-paywall") {
            if let data = try? JSONEncoder().encode(OnboardingAnswers(bookID: "PHP")) {
                UserDefaults.standard.set(data, forKey: PendingKey.answers)
            }
            debugBypassPaywall = arguments.contains("-demo")
            _ = auth.signInAsGuest()
        }        #endif

        if let session = await auth.restoreSession(), !auth.isAwaitingEmailVerification {
            await loadProfile(for: session)
        }    }

    func handleBecameActive() async {
        // Someone who confirmed the address in the mail app comes back here: continue at once.
        if auth.isAwaitingEmailVerification { _ = try? await confirmEmailVerified() }
        audio.resumeIfNeeded()
        // The region or time zone may have changed while the app was away.
        let country = await TranslationLicensing.currentStorefrontCountry()
        isKJVRestricted = TranslationLicensing.isKJVRestricted(storefrontCountry: country)
        await subscriptions.refreshEntitlements()
        guard let profile else { return }
        if let today, today.session.progress.day != DayKey(AppClock.now) {
            await loadToday()
        }
        checkWeeklyRecap()
        // Nothing is fetched here: the listeners (see `followCloudReading`) are still attached
        // and catch up on their own when the app resumes, sending only what changed meanwhile.
        await notifications.refresh(for: profile, engine: streakEngine)
    }

    /// Leaving the app is when another device is most likely to be picked up next, so what
    /// is waiting for its turn to be sent goes now.
    func handleEnteredBackground() async {
        await progressPush.flush()
        await draftPush.flush()
    }

    func completeOnboarding(answers: OnboardingAnswers, remindersEnabled: Bool, reminderTime: Date, versesPerCard: Int, translation: BibleTranslation = .default) async {
        if remindersEnabled { await notifications.requestAuthorization() }
        guard var profile else { return }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        profile.preferences.versesPerCard = versesPerCard
        profile.preferences.translation = translation
        profile.preferences.remindersEnabled = remindersEnabled
        profile.preferences.reminderHour = parts.hour ?? 8
        profile.preferences.reminderMinute = parts.minute ?? 0
        profile.onboarding = answers
        if let bookID = answers.bookID, let book = content?.book(id: bookID) {
            profile.plan.start(bookID: bookID, chapterCount: book.chapterCount)
        }
        profile.updatedAt = .now
        self.profile = profile
        await persistProfile()
        await loadToday()
        await notifications.refresh(for: profile, engine: streakEngine)
    }

    /// Opens the next chapter of the current book today, for a reader who finished one and wants
    /// another. Today's check-in stays counted, so the streak doesn't grow a second time.
    func continueToNextChapter() async {
        guard var profile, let today, today.assignment.isCompletedToday,
              !today.assignment.isBookFinished, today.assignment.nextChapterID != nil else { return }
        // With no chapter recorded for today, the next one is served instead of holding this one.
        profile.plan.lastCompletedChapterID = nil
        profile.updatedAt = .now
        self.profile = profile
        audio.stopListening()
        await persistProfile()
        await loadToday()
    }

    /// Switches to a book and opens it on the Today tab, ready to read now: from where the
    /// reader left off, or chapter 1.
    func chooseBook(_ bookID: String) async {
        guard var profile, let book = content?.book(id: bookID) else { return }
        let finishedToday = profile.plan.lastCompletedDay == DayKey(AppClock.now) && profile.plan.bookID != bookID
            ? profile.plan.lastCompletedChapterID.flatMap(ChapterID.parse)
            : nil
        // Leaving a chapter the reader was midway through still counts that book as started.
        if let left = today?.session.progress, left.furthestVerse > 0, let leftBook = ChapterID.parse(left.chapterID)?.bookID {
            profile.plan.markStarted(leftBook)
        }
        profile.plan.start(bookID: bookID, chapterCount: book.chapterCount)
        profile.updatedAt = .now
        self.profile = profile
        await persistProfile()
        await loadToday()
        // Returning to a chapter that was set aside changes nothing in it, and other devices
        // only look at the profile when the reading position moves: tell them where this is.
        today?.session.markOpened()
        selectedTab = .today

        if let finishedToday, let today {
            let finishedName = content?.book(id: finishedToday.bookID)?.name ?? finishedToday.bookID
            banner = Banner(
                title: "Going the extra mile",
                message: "You already finished \(finishedName) \(finishedToday.number) today. \(today.chapter.reference) is a bonus. Your streak is safe either way."
            )
        }
    }

    /// Keeps an unfinished check-in as it is filled in, so the reader's picks and answers
    /// survive however the sheet goes away: closed, replaced by the paywall, or the app quit.
    func saveReflectionDraft(_ entry: ReflectionEntry) {
        guard let profile, let today, entry.chapterID == today.chapter.id,
              !today.session.progress.isCompleted else { return }
        // `updatedAt` is this method's own stamp (newest draft wins across devices), so it
        // is left out when checking whether anything the reader entered has changed.
        var entry = entry
        entry.updatedAt = reflectionDraft?.updatedAt
        guard entry != reflectionDraft else { return }
        entry.updatedAt = .now
        reflectionDraft = entry
        let store = store
        let userID = profile.id
        let saved = entry
        writeDraft { try? await store.save(saved, for: .reflectionDraft, namespace: userID) }
        draftPush.queue(UnsentDraft(draft: entry, userID: userID))
    }

    // MARK: Check-in sheet left open

    private static func openCheckInKey(_ userID: String) -> String { "scriptori.openCheckIn.\(userID)" }

    /// Records that the check-in sheet for `chapterID` is on screen, so a relaunch can reopen it.
    /// Closing the sheet (or leaving the screen it sits on) clears this; quitting doesn't.
    func checkInSheetChanged(isOpen: Bool, chapterID: String) {
        guard let profile else { return }
        let key = Self.openCheckInKey(profile.id)
        if isOpen {
            UserDefaults.standard.set(chapterID, forKey: key)
        } else if UserDefaults.standard.string(forKey: key) == chapterID {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    /// The unfinished check-in to reopen: the reader had its sheet open when the app was quit.
    func checkInToResume() -> ReflectionEntry? {
        guard let profile, let today, !today.session.progress.isCompleted,
              UserDefaults.standard.string(forKey: Self.openCheckInKey(profile.id)) == today.chapter.id,
              let draft = reflectionDraft, draft.chapterID == today.chapter.id, draft.feelingLabel != nil else { return nil }
        return draft
    }

    /// Forgets the unfinished check-in on this device. Removing it from the account is left to
    /// the caller, who has other changes to send with it.
    private func clearReflectionDraft(userID: String) async {
        reflectionDraft = nil
        draftPush.drop()
        let store = store
        await writeDraft { await store.remove(.reflectionDraft, namespace: userID) }.value
    }

    /// Draft writes run one after another, in the order they were made; a save per keystroke
    /// must never land after a newer one, or after the draft was cleared.
    @discardableResult
    private func writeDraft(_ write: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
        let task = Task { [previous = draftWrite] in
            await previous?.value
            await write()
        }
        draftWrite = task
        return task
    }

    func didSignIn(_ session: AuthSession) async {
        // Which account owns the subscription is decided as soon as the profile loads; make
        // sure that isn't judged on a subscription that has since expired.
        await subscriptions.refreshEntitlements()
        // An unconfirmed email account waits on the verification screen; its profile loads once
        // the address is confirmed (see `confirmEmailVerified`).
        guard !auth.isAwaitingEmailVerification else { return }
        await loadProfile(for: session)
    }

    /// Checks with Firebase whether the address has been confirmed. Once it has, the account
    /// loads and the reader carries on. Returns `false` while it's still waiting.
    func confirmEmailVerified() async throws -> Bool {
        guard try await auth.refreshEmailVerification(), let session = auth.session else { return false }
        await loadProfile(for: session)
        return true
    }

    func signOut() {
        audio.reset()
        stopFollowingCloudReading()
        progressPush.drop()
        draftPush.drop()
        auth.signOut()
        profile = nil
        today = nil
        bookChoice = nil
        reflectionDraft = nil
        setAsideDrafts = [:]
        banner = nil
        selectedTab = .today
        reflections = []
        isWeeklyRecapDue = false
    }

    /// Deletes the reader's synced data and their sign-in account. Throws
    /// `AuthError.requiresRecentLogin` if they need to confirm their identity first, in which
    /// case nothing local is removed and they stay signed in to retry.
    func deleteAccount() async throws {
        guard let profile else { return }
        try auth.requireRecentSignIn()
        let token = SubscriptionService.appAccountToken(for: profile.id)
        let heldSubscription = subscriptions.entitlement?.purchaserToken == token
        // A position or draft sent after the delete would bring the account's document back.
        stopFollowingCloudReading()
        progressPush.drop()
        draftPush.drop()
        // Remote data must go while still signed in; Firestore rules only allow the owner.
        try? await sync.deleteAll(userID: profile.id)
        try await auth.deleteAccount()
        try? await store.removeAll(namespace: profile.id)
        // The subscription keeps billing after the account is gone, so don't leave it locked
        // to an account nobody can sign in to.
        if heldSubscription {
            releasedPurchasers.insert(token)
            UserDefaults.standard.set(releasedPurchasers.map(\.uuidString), forKey: Self.releasedPurchasersKey)
        }
        signOut()
    }

    // MARK: Profile & today

    /// `fetched` is the account's document when the caller has just received it (a change from
    /// another device), so it isn't read again.
    private func loadProfile(for session: AuthSession, fetched: CloudAccount? = nil) async {
        let local = await store.load(UserProfile.self, for: .profile, namespace: session.userID)
        // One read of the account's document gives the profile and the reading position both.
        let account: CloudAccount?
        if let fetched {
            account = fetched
        } else {
            account = await fetchAccount(userID: session.userID)
        }
        let remote = account?.profile
        // Without a copy on this device (a fresh install), a blank profile may only be made
        // once the account is known to have none. A read that failed, or a document that
        // couldn't be decoded, would otherwise be overwritten with an empty profile.
        if local == nil, remote == nil, account?.exists != false, session.provider != .guest {
            syncLog.error("Sign-in stopped: the account's profile couldn't be read (fetched: \(account != nil, privacy: .public))")
            signOut()
            errorMessage = "We couldn't load your account just now, so nothing was changed. Check your connection and sign in again."
            return
        }
        // Answers saved before sign-in: the `-demo` launch arguments, or onboarding finished on a
        // build where it came first.
        let pendingAnswers = Self.consumePending(OnboardingAnswers.self, key: PendingKey.answers)
        var resolved = UserProfile.resolving(local, remote)
            ?? UserProfile(
                id: session.userID,
                displayName: session.displayName,
                email: session.email,
                authProvider: session.provider,
                plan: PlanProgress()
            )
        if let pendingAnswers {
            // They only fill gaps; an account that already onboarded keeps its own answers and book.
            if resolved.onboarding == nil {
                resolved.onboarding = pendingAnswers
                resolved.updatedAt = .now
            }
            if resolved.plan.bookID == nil, let bookID = pendingAnswers.bookID, let book = content?.book(id: bookID) {
                resolved.plan.start(bookID: bookID, chapterCount: book.chapterCount)
                resolved.updatedAt = .now
            }
        }
        profile = resolved
        // Needs `profile` set: ownership depends on who is signed in.
        resolved.subscription = ownedSubscription
        profile = resolved

        let localEntries = await store.load([ReflectionEntry].self, for: .reflections, namespace: session.userID) ?? []
        // Only what changed since this device last looked, unless it never has.
        let remoteEntries = (try? await sync.fetchReflections(userID: session.userID, since: ReflectionEntry.syncCursor(of: localEntries))) ?? []
        reflections = ReflectionEntry.merge(localEntries, remoteEntries)
        // Kept, so the next launch starts from here: what was fetched is not fetched again.
        if reflections != localEntries {
            try? await store.save(reflections, for: .reflections, namespace: session.userID)
        }
        if let books = content?.books {
            var plan = resolved.plan
            plan.reconcile(with: history, books: books)
            if plan != resolved.plan {
                resolved.plan = plan
                resolved.updatedAt = .now
                profile = resolved
            }
        }

        // The account's copy is already this one most launches: sending it back is a wasted write.
        // Only when the account's copy was read (or is known not to exist): one that couldn't
        // be read may be newer than this device's, and pushing would overwrite it.
        await persistProfile(pushing: remote.map { profile != $0 } ?? (account?.exists == false))
        audio.setSound(resolved.preferences.ambientSound)
        audio.setNarration(resolved.preferences.narration)
        await loadToday(cloud: account.map { Cloud.fetched($0.reading) } ?? .unavailable)
        followCloudReading(userID: session.userID)
        checkWeeklyRecap()
        await notifications.refresh(for: resolved, engine: streakEngine)
        await retryPendingSync()
    }

    /// The account's document, tried twice: on a fresh install it is the only copy there is.
    /// `nil` when it couldn't be read.
    private func fetchAccount(userID: String) async -> CloudAccount? {
        for attempt in 0..<2 {
            if attempt > 0 { try? await Task.sleep(for: .seconds(1)) }
            if let account = try? await sync.fetchAccount(userID: userID) { return account }
        }
        return nil
    }

    // MARK: Weekly recap

    private static func weeklyRecapKey(_ userID: String) -> String { "scriptori.weeklyRecapShown.\(userID)" }

    /// Due on the week's last day until it's been seen once that day. Not for someone who has
    /// never read a chapter (there's nothing to recap), and not while a check-in is being
    /// reopened after a quit: that sheet goes first, and the recap waits for the next return.
    private func checkWeeklyRecap() {
        guard let profile, !isWeeklyRecapDue, !reflections.isEmpty || !profile.streak.recentDays.isEmpty else { return }
        let today = DayKey(AppClock.now)
        guard WeeklyRecap.isRecapDay(today),
              UserDefaults.standard.string(forKey: Self.weeklyRecapKey(profile.id)) != today.description,
              checkInToResume() == nil else { return }
        // Over the Today tab, before the day's reading starts.
        selectedTab = .today
        isWeeklyRecapDue = true
    }

    /// The recap was seen today, so it isn't shown again until next week.
    func weeklyRecapSeen() {
        // The flag stays on until the sheet is dismissed: it is the sheet's own binding.
        guard let profile else { return }
        UserDefaults.standard.set(DayKey(AppClock.now).description, forKey: Self.weeklyRecapKey(profile.id))
    }

    // MARK: Reading position and unfinished check-in across devices

    /// What the account holds for the chapter in progress, or `.unavailable` when it couldn't
    /// be read (offline), which must not be mistaken for "nothing saved yet".
    private enum Cloud {
        case unavailable
        case fetched(CloudReading)
    }

    /// Picks between this device's saved position and the account's for `chapterID`: whichever
    /// was changed last. Progress for any other chapter is never adopted, so it can't replace
    /// where the reader is on this device. If this device is ahead, the account is updated.
    private func settleProgress(local: ChapterProgress?, cloud: Cloud, chapterID: String, userID: String) async -> ChapterProgress? {
        guard case .fetched(let reading) = cloud else { return local }
        let remote = reading.progress
        let localIsCurrent = local?.chapterID == chapterID
        if let remote, remote.chapterID == chapterID, !localIsCurrent || remote.isNewer(than: local!) {
            handledCloudProgressAt = remote.updatedAt
            try? await store.save(remote, for: .chapterProgress, namespace: userID)
            return remote
        }
        if let local, localIsCurrent, remote.map({ $0.chapterID != chapterID || local.isNewer(than: $0) }) ?? true {
            try? await sync.push(progress: local, userID: userID)
        }
        return local
    }

    /// The same choice for an unfinished check-in on `chapterID`: the copy changed last wins.
    private func settleDraft(local: ReflectionEntry?, cloud: Cloud, chapterID: String, userID: String) async -> ReflectionEntry? {
        guard case .fetched(let reading) = cloud else { return local }
        let remote = reading.draft
        let localIsCurrent = local?.chapterID == chapterID
        if let remote, remote.chapterID == chapterID, !localIsCurrent || remote.isNewer(than: local!) {
            let store = store
            await writeDraft { try? await store.save(remote, for: .reflectionDraft, namespace: userID) }.value
            return remote
        }
        if let local, localIsCurrent, remote.map({ $0.chapterID != chapterID || local.isNewer(than: $0) }) ?? true {
            try? await sync.push(draft: local, userID: userID)
        }
        return local
    }

    /// A book counts as started once the reader gets past a chapter's intro, even if they never
    /// finish the chapter, so Profile lists it. Only the first time is news.
    private func noteBookStarted(by progress: ChapterProgress) {
        guard progress.furthestVerse > 0, var profile, let bookID = ChapterID.parse(progress.chapterID)?.bookID,
              profile.plan.markStarted(bookID) else { return }
        profile.updatedAt = .now
        self.profile = profile
        Task { await persistProfile() }
    }

    /// Keeps this device in step with the account's other devices while the app is open,
    /// so reading on one shows up on the other without relaunching.
    private func followCloudReading(userID: String) {
        guard cloudReadingUpdates?.userID != userID else { return }
        stopFollowingCloudReading()
        let updates = sync.accountUpdates(userID: userID)
        let task = Task { [weak self] in
            for await account in updates {
                await self?.applyCloudReading(account, userID: userID)
            }
        }
        cloudReadingUpdates = (userID, task)
        // Only entries that change from here on, so what is already on this device isn't read
        // again. The listeners also pick up after the app has been in the background.
        let journal = sync.reflectionUpdates(userID: userID, since: ReflectionEntry.syncCursor(of: reflections))
        cloudJournalUpdates = Task { [weak self] in
            for await entries in journal {
                await self?.applyCloudJournal(entries, userID: userID)
            }
        }
    }

    private func stopFollowingCloudReading() {
        cloudReadingUpdates?.task.cancel()
        cloudReadingUpdates = nil
        cloudJournalUpdates?.cancel()
        cloudJournalUpdates = nil
    }

    /// Takes the account's copy of each journal entry it is given when it was edited more
    /// recently than the one here. Entries only on this device (not sent yet) are kept, as
    /// are those it isn't given: it holds only what changed.
    private func applyCloudJournal(_ entries: [ReflectionEntry], userID: String) async {
        guard let profile, profile.id == userID else { return }
        let merged = ReflectionEntry.merge(reflections, entries)
        guard merged != reflections else { return }
        reflections = merged
        try? await store.save(merged, for: .reflections, namespace: userID)
    }

    /// A position or check-in still waiting its turn to be sent is not sent once the account
    /// holds a newer one: it would overwrite it. The copy on this device is kept regardless.
    private func dropUnsentOlder(than reading: CloudReading) {
        progressPush.dropPending { unsent in reading.progress?.isNewer(than: unsent.progress) ?? false }
        draftPush.dropPending { unsent in reading.draft?.isNewer(than: unsent.draft) ?? false }
    }

    /// Takes what another device saved to the account when it is newer than what's here.
    private func applyCloudReading(_ account: CloudAccount, userID: String) async {
        guard let profile, profile.id == userID, let session = auth.session else { return }
        let reading = account.reading
        dropUnsentOlder(than: reading)

        guard let current = today else {
            // No chapter open here: this device is waiting on the book picker. Reading that
            // started elsewhere since means a book was picked there, so follow it.
            guard let remote = reading.progress, remote.updatedAt != handledCloudProgressAt, !remote.isCompleted else { return }
            let local = await store.load(ChapterProgress.self, for: .chapterProgress, namespace: userID)
            guard local.map({ remote.isNewer(than: $0) }) ?? true else { return }
            handledCloudProgressAt = remote.updatedAt
            await loadProfile(for: session, fetched: account)
            return
        }

        if let remote = reading.progress, remote.updatedAt != handledCloudProgressAt,
           remote.isNewer(than: current.session.progress) {
            handledCloudProgressAt = remote.updatedAt
            guard remote.chapterID == current.chapter.id, !remote.isCompleted else {
                // The other device finished this chapter or moved to another: that is in the
                // profile, which came with the position.
                await loadProfile(for: session, fetched: account)
                return
            }
            current.session.adopt(remote)
            try? await store.save(current.session.progress, for: .chapterProgress, namespace: userID)
        }

        // Same place in the chapter; the check-in may still have moved on elsewhere.
        guard !current.session.progress.isCompleted else { return }
        let settled = await settleDraft(local: reflectionDraft, cloud: .fetched(reading), chapterID: current.chapter.id, userID: profile.id)
        let draft = settled?.carried(to: current.session.progress.day)
        if draft != reflectionDraft { reflectionDraft = draft }
    }

    func loadToday() async {
        await loadToday(cloud: .unavailable)
    }

    /// There is one "current chapter" record, and the next book's reading replaces it. So
    /// before that happens, an unfinished chapter other than `currentChapterID` is set aside
    /// here, to be picked up when the reader comes back to its book, on any device.
    private func pausedChapters(keeping local: ChapterProgress?, cloud: Cloud, currentChapterID: String, userID: String) async -> [String: ChapterProgress] {
        let stored = await store.load([String: ChapterProgress].self, for: .pausedChapters, namespace: userID) ?? [:]
        var paused = stored
        var inCloud: [String: ChapterProgress]?
        if case .fetched(let reading) = cloud {
            inCloud = reading.paused
            for (id, remote) in reading.paused where paused[id].map({ remote.isNewer(than: $0) }) ?? true {
                paused[id] = remote
            }
        }
        if let local, local.chapterID != currentChapterID, !local.isCompleted, local.hasStarted,
           paused[local.chapterID].map({ local.isNewer(than: $0) }) ?? true {
            paused[local.chapterID] = local
        }
        // A chapter checked in on since it was set aside is done with.
        paused = paused.filter { id, progress in
            !reflections.contains { $0.chapterID == id && $0.createdAt > (progress.updatedAt ?? .distantPast) }
        }
        if paused != stored {
            try? await store.save(paused, for: .pausedChapters, namespace: userID)
        }
        // Compared by which copy is newer, not for equality: times lose precision in storage.
        if let inCloud, Set(inCloud.keys) != Set(paused.keys) || paused.contains(where: { $0.value.isNewer(than: inCloud[$0.key]!) }) {
            try? await sync.push(paused: paused, userID: userID)
        }
        return paused
    }

    /// Drops `chapterID` from what was set aside on this device. Returns what is left of each
    /// set that changed, for the caller to send (`nil`: unchanged, nothing to send).
    private func forgetPausedChapter(_ chapterID: String, userID: String) async -> (paused: [String: ChapterProgress]?, drafts: [String: ReflectionEntry]?) {
        var changed: (paused: [String: ChapterProgress]?, drafts: [String: ReflectionEntry]?) = (nil, nil)
        var paused = await store.load([String: ChapterProgress].self, for: .pausedChapters, namespace: userID) ?? [:]
        if paused.removeValue(forKey: chapterID) != nil {
            try? await store.save(paused, for: .pausedChapters, namespace: userID)
            changed.paused = paused
        }
        var drafts = await store.load([String: ReflectionEntry].self, for: .pausedDrafts, namespace: userID) ?? [:]
        if drafts.removeValue(forKey: chapterID) != nil {
            try? await store.save(drafts, for: .pausedDrafts, namespace: userID)
            changed.drafts = drafts
            setAsideDrafts = drafts
        }
        return changed
    }

    /// The same for an unfinished check-in: there is one "current draft", which a check-in
    /// started in another book replaces, so a draft for any other chapter is set aside first.
    private func pausedDrafts(keeping local: ReflectionEntry?, cloud: Cloud, currentChapterID: String, userID: String) async -> [String: ReflectionEntry] {
        let stored = await store.load([String: ReflectionEntry].self, for: .pausedDrafts, namespace: userID) ?? [:]
        var paused = stored
        var inCloud: [String: ReflectionEntry]?
        if case .fetched(let reading) = cloud {
            inCloud = reading.pausedDrafts
            for (id, remote) in reading.pausedDrafts where paused[id].map({ remote.isNewer(than: $0) }) ?? true {
                paused[id] = remote
            }
        }
        if let local, local.chapterID != currentChapterID,
           paused[local.chapterID].map({ local.isNewer(than: $0) }) ?? true {
            paused[local.chapterID] = local
        }
        // A draft that was completed is in the journal under the same ID.
        let journal = Set(reflections.map(\.id))
        paused = paused.filter { !journal.contains($0.value.id) }
        if paused != stored {
            try? await store.save(paused, for: .pausedDrafts, namespace: userID)
        }
        // Compared by which copy is newer, not for equality: times lose precision in storage.
        if let inCloud, Set(inCloud.keys) != Set(paused.keys) || paused.contains(where: { $0.value.isNewer(than: inCloud[$0.key]!) }) {
            try? await sync.push(pausedDrafts: paused, userID: userID)
        }
        setAsideDrafts = paused
        return paused
    }

    private func loadToday(cloud: Cloud) async {
        guard let profile, let content else { return }
        let day = DayKey(AppClock.now)
        let assignment: DailyAssignment
        switch DailyReadingResolver.reading(progress: profile.plan, books: content.books, today: day) {
        case .needsBook:
            today = nil
            bookChoice = .firstBook
            return
        case .bookFinished(let bookID):
            today = nil
            bookChoice = content.book(id: bookID).map(BookChoice.finished) ?? .firstBook
            return
        case .chapter(let next):
            assignment = next
            bookChoice = nil
        }
        do {
            let chapter = try await content.chapter(id: assignment.chapterID, translation: translation)
            let local = await store.load(ChapterProgress.self, for: .chapterProgress, namespace: profile.id)
            let paused = await pausedChapters(keeping: local, cloud: cloud, currentChapterID: chapter.id, userID: profile.id)
            var saved = await settleProgress(local: local, cloud: cloud, chapterID: chapter.id, userID: profile.id)
            // Back in a book that was switched away from: carry on where it was left.
            if saved?.chapterID != chapter.id, let resumed = paused[chapter.id] { saved = resumed }
            // Marked finished today, yet the plan never counted it: a check-in that went wrong.
            // Left alone it blocks the check-in and stops its draft from being saved, so the
            // mark is dropped (here and for the other devices) and the place and marks kept.
            if !assignment.isCompletedToday, var finished = saved, finished.chapterID == chapter.id, finished.isCompleted {
                if reflections.contains(where: { $0.chapterID == chapter.id && $0.day == finished.day }) {
                    // Read before and checked in on: this is the book being read again, so the
                    // earlier round's record is history and the chapter starts from its intro.
                    let fresh = ChapterProgress(chapterID: chapter.id, day: day, updatedAt: .now)
                    saved = fresh
                    try? await store.save(fresh, for: .chapterProgress, namespace: profile.id)
                    try? await sync.push(progress: fresh, userID: profile.id)
                } else if finished.day == day {
                    finished.completedAt = nil
                    finished.updatedAt = .now
                    saved = finished
                    try? await store.save(finished, for: .chapterProgress, namespace: profile.id)
                    try? await sync.push(progress: finished, userID: profile.id)
                }
            }
            // Finished today according to the plan, but the reading record for it isn't here
            // (it was finished on another device): rebuild it from the journal entry, so Today
            // opens on the finished last card with the verses that were marked.
            if assignment.isCompletedToday, !(saved?.chapterID == chapter.id && saved?.isCompleted == true) {
                let entry = reflections.first { $0.chapterID == chapter.id && $0.day == day }
                    ?? reflections.first { $0.chapterID == chapter.id }
                saved = .completed(chapter: chapter, day: day, at: entry?.createdAt ?? .now, markedVerses: entry?.highlights ?? [])
            }
            let session = ChapterSession(chapter: chapter, day: day, versesPerCard: profile.preferences.versesPerCard, restoring: saved)
            let store = store
            let userID = profile.id
            session.onProgressChange = { [weak self] progress in
                Task { try? await store.save(progress, for: .chapterProgress, namespace: userID) }
                self?.progressPush.queue(UnsentProgress(progress: progress, userID: userID))
                self?.noteBookStarted(by: progress)
            }
            today = TodayContext(assignment: assignment, chapter: chapter, session: session)
            let localDraft = await store.load(ReflectionEntry.self, for: .reflectionDraft, namespace: profile.id)
            let pausedDrafts = await pausedDrafts(keeping: localDraft, cloud: cloud, currentChapterID: chapter.id, userID: profile.id)
            // Like the reading position, an unfinished check-in carries over to a later day.
            if session.progress.isCompleted {
                reflectionDraft = nil
            } else {
                var draft = await settleDraft(local: localDraft, cloud: cloud, chapterID: chapter.id, userID: profile.id)
                // Back in a book that was switched away from: its check-in is where it was left.
                if draft?.chapterID != chapter.id { draft = pausedDrafts[chapter.id] }
                reflectionDraft = draft.flatMap { $0.chapterID == chapter.id ? $0.carried(to: day) : nil }
            }
        } catch {
            errorMessage = "Couldn't open \(assignment.chapterID)."
        }
    }

    // MARK: Completion

    /// Validates and records the end-of-chapter reflection, returning what to celebrate.
    @discardableResult
    func submitReflection(_ entry: ReflectionEntry) async throws(CompletionError) -> CompletionResult? {
        // The chapter on Today can change under an open check-in (another device moved on);
        // an entry for one chapter must never complete a different one.
        guard let profile, let today, entry.chapterID == today.chapter.id else { return nil }
        // A check-in resumed from a draft carries the draft's save time; a new entry has no edits.
        var entry = entry
        entry.updatedAt = nil
        let result = try completion.complete(
            chapter: today.chapter,
            progress: today.session.progress,
            reflection: entry,
            profile: profile,
            now: AppClock.now
        )
        self.profile = result.profile
        // The day counted comes from `AppClock`; which copy of the profile is newer never does.
        self.profile?.updatedAt = .now
        reflections.insert(result.entry, at: 0)
        today.session.markCompleted(at: result.progress.completedAt ?? AppClock.now)
        var assignment = today.assignment.markingCompleted()
        if let content, case .chapter(let resolved) = DailyReadingResolver.reading(progress: result.profile.plan, books: content.books, today: result.progress.day) {
            assignment = resolved
        }
        self.today = TodayContext(assignment: assignment, chapter: today.chapter, session: today.session)

        if result.streak.milestone != nil { Haptics.milestone() } else { Haptics.chapterComplete() }

        await persistProfile(pushing: false)
        await clearReflectionDraft(userID: result.profile.id)
        let setAside = await forgetPausedChapter(today.chapter.id, userID: result.profile.id)
        try? await store.save(reflections, for: .reflections, namespace: result.profile.id)
        // The profile, the finished position, the check-in's draft and the set-aside chapters
        // are all fields of the one document: sent as a single write, not one for each. The
        // position queued by `markCompleted` is in it, so it needn't go on its own as well.
        progressPush.drop()
        try? await sync.push(
            AccountChanges(
                profile: self.profile ?? result.profile,
                progress: today.session.progress,
                removesDraft: true,
                paused: setAside.paused,
                pausedDrafts: setAside.drafts
            ),
            userID: result.profile.id
        )
        await notifications.refresh(for: result.profile, engine: streakEngine)
        Task { await pushReflection(result.entry, userID: result.profile.id) }
        return result
    }

    /// Saves edits to an existing journal entry. Streak, totals and plan are untouched.
    func updateReflection(_ entry: ReflectionEntry) async {
        guard let profile, let index = reflections.firstIndex(where: { $0.id == entry.id }) else { return }
        var edited = entry
        edited.updatedAt = .now
        edited.syncState = .pending
        reflections[index] = edited
        try? await store.save(reflections, for: .reflections, namespace: profile.id)
        Task { await pushReflection(edited, userID: profile.id) }
    }

    // MARK: Preferences

    func updatePreferences(_ change: (inout ReadingPreferences) -> Void) {
        guard var profile else { return }
        let before = profile.preferences
        change(&profile.preferences)
        guard profile.preferences != before else { return }
        profile.updatedAt = .now
        self.profile = profile

        let prefs = profile.preferences
        if prefs.versesPerCard != before.versesPerCard {
            today?.session.setVersesPerCard(prefs.versesPerCard)
        }
        if prefs.ambientSound != before.ambientSound {
            audio.setSound(prefs.ambientSound)
        }
        if prefs.narration != before.narration {
            audio.setNarration(prefs.narration)
        }
        if prefs.translation != before.translation {
            showToday(in: translation)
        }
        Task {
            await persistProfile()
            if prefs.remindersEnabled != before.remindersEnabled || prefs.reminderHour != before.reminderHour || prefs.reminderMinute != before.reminderMinute {
                if prefs.remindersEnabled { await notifications.requestAuthorization() }
                await notifications.refresh(for: profile, engine: streakEngine)
            }
        }
    }

    /// Shows the chapter on Today in another translation, in place: the reader stays on the
    /// card they were on, with their marks and notes.
    private func showToday(in translation: BibleTranslation) {
        guard let today, let content else { return }
        let session = today.session
        Task {
            guard let chapter = try? await content.chapter(id: today.chapter.id, translation: translation),
                  let current = self.today, current.chapter.id == chapter.id, self.translation == translation else { return }
            session.replaceText(with: chapter)
            self.today = TodayContext(assignment: current.assignment, chapter: chapter, session: session)
        }
    }

    // MARK: Private

    private func subscriptionChanged(_ status: SubscriptionState) {
        Task { await mirrorSubscription() }
    }

    /// Saves the profile on this device, and sends it to the account unless the caller is
    /// sending it some other way or knows the account already has it.
    private func persistProfile(pushing: Bool = true) async {
        guard let profile else { return }
        try? await store.save(profile, for: .profile, namespace: profile.id)
        if pushing { try? await sync.push(profile: profile) }
    }

    private func pushReflection(_ entry: ReflectionEntry, userID: String) async {
        do {
            try await sync.push(reflection: entry, userID: userID)
            // A newer edit may have landed while this push was in flight; leave it pending.
            guard let index = reflections.firstIndex(where: { $0.id == entry.id }),
                  reflections[index].lastModified == entry.lastModified else { return }
            reflections[index].syncState = .synced
            try? await store.save(reflections, for: .reflections, namespace: userID)
        } catch {
            // Left as `.pending`; `retryPendingSync()` picks it up on next sign-in.
        }
    }

    func retryPendingSync() async {
        guard let profile else { return }
        for entry in reflections where entry.syncState == .pending {
            await pushReflection(entry, userID: profile.id)
        }
    }

    private enum PendingKey {
        static let answers = "scriptori.pendingOnboarding"
    }

    private static func consumePending<Value: Decodable>(_ type: Value.Type, key: String) -> Value? {
        defer { UserDefaults.standard.removeObject(forKey: key) }
        return UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }
}
