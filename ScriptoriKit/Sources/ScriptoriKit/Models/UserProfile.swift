import Foundation

public enum AuthProvider: String, Codable, Sendable {
    case apple, google, email, guest
}

public enum SubscriptionTier: String, Codable, CaseIterable, Sendable {
    case free, monthly, annual

    public var isPremium: Bool { self != .free }
}

public struct SubscriptionState: Codable, Hashable, Sendable {
    public var tier: SubscriptionTier
    public var isInTrial: Bool
    public var expiresAt: Date?
    public var willAutoRenew: Bool

    public init(tier: SubscriptionTier = .free, isInTrial: Bool = false, expiresAt: Date? = nil, willAutoRenew: Bool = false) {
        self.tier = tier
        self.isInTrial = isInTrial
        self.expiresAt = expiresAt
        self.willAutoRenew = willAutoRenew
    }

    public static let free = SubscriptionState()

    public var hasAccess: Bool { tier.isPremium }
}

/// The verses' typeface, picked under Aa. `journey` is the face the rest of the app is set in
/// (New York, the system serif) and the default; it keeps the raw value `serif` that this face
/// was saved under before the choices were renamed, so readers keep what they had. `serif` is
/// a classic book face (Georgia); `sans` the system sans-serif.
public enum Typeface: String, Codable, CaseIterable, Sendable {
    case journey = "serif"
    case serif = "classic"
    case sans

    public static let `default` = Typeface.journey

    /// The next one Aa switches to: Journey, then Serif, then Sans, then back.
    public var next: Typeface {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    /// A choice this version doesn't know reads in the default.
    public init(from decoder: Decoder) throws {
        self = Typeface(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .default
    }
}

public enum AmbientSound: String, Codable, CaseIterable, Identifiable, Sendable {
    case off, rain, waves, wind

    public var id: String { rawValue }

    /// The sound a tap moves to: Off, Soft rain, Waves, Wind, then Off again.
    public var next: AmbientSound {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    /// Retired modes (lo-fi, voiceover) decode as `.off`.
    public init(from decoder: Decoder) throws {
        self = AmbientSound(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .off
    }

    public var label: String {
        switch self {
        case .off: "Off"
        case .rain: "Soft rain"
        case .waves: "Waves"
        case .wind: "Wind"
        }
    }

    public var symbol: String {
        switch self {
        case .off: "speaker.slash"
        case .rain: "cloud.rain"
        case .waves: "water.waves"
        case .wind: "wind"
        }
    }
}

/// How Listen reads the verses aloud: a voice, a pace and how long it rests between sentences.
public enum NarrationMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case gentle, conversational

    public var id: String { rawValue }

    /// An unknown saved value falls back to the default. Storyteller, retired for sounding the
    /// same as Conversational, decodes as Conversational.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = raw == "storyteller" ? .conversational : NarrationMode(rawValue: raw) ?? .gentle
    }

    public var label: String {
        switch self {
        case .gentle: "Gentle"
        case .conversational: "Conversational"
        }
    }

    /// One line on how it sounds.
    public var blurb: String {
        switch self {
        case .gentle: "Soft, slow and warm"
        case .conversational: "Natural, like a friend reading"
        }
    }

    public var symbol: String {
        switch self {
        case .gentle: "leaf"
        case .conversational: "bubble.left.and.text.bubble.right"
        }
    }
}

public struct ReadingPreferences: Codable, Hashable, Sendable {
    public static let versesPerCardRange = 1...3

    public var versesPerCard: Int {
        didSet { versesPerCard = versesPerCard.clamped(to: Self.versesPerCardRange) }
    }
    public var typeface: Typeface
    /// Which bundled Bible the verses are shown in.
    public var translation: BibleTranslation
    public var ambientSound: AmbientSound
    /// How Listen sounds.
    public var narration: NarrationMode
    public var remindersEnabled: Bool
    public var reminderHour: Int
    public var reminderMinute: Int

    public init(
        versesPerCard: Int = 2,
        typeface: Typeface = .default,
        translation: BibleTranslation = .default,
        ambientSound: AmbientSound = .off,
        narration: NarrationMode = .gentle,
        remindersEnabled: Bool = true,
        reminderHour: Int = 8,
        reminderMinute: Int = 0
    ) {
        self.versesPerCard = versesPerCard.clamped(to: Self.versesPerCardRange)
        self.typeface = typeface
        self.translation = translation
        self.ambientSound = ambientSound
        self.narration = narration
        self.remindersEnabled = remindersEnabled
        self.reminderHour = reminderHour
        self.reminderMinute = reminderMinute
    }

    /// Clamps `versesPerCard` saved under an older, wider range (`didSet` doesn't run while decoding).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = ReadingPreferences()
        self.init(
            versesPerCard: try container.decodeIfPresent(Int.self, forKey: .versesPerCard) ?? defaults.versesPerCard,
            typeface: try container.decodeIfPresent(Typeface.self, forKey: .typeface) ?? defaults.typeface,
            translation: try container.decodeIfPresent(BibleTranslation.self, forKey: .translation) ?? defaults.translation,
            ambientSound: try container.decodeIfPresent(AmbientSound.self, forKey: .ambientSound) ?? defaults.ambientSound,
            narration: try container.decodeIfPresent(NarrationMode.self, forKey: .narration) ?? defaults.narration,
            remindersEnabled: try container.decodeIfPresent(Bool.self, forKey: .remindersEnabled) ?? defaults.remindersEnabled,
            reminderHour: try container.decodeIfPresent(Int.self, forKey: .reminderHour) ?? defaults.reminderHour,
            reminderMinute: try container.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? defaults.reminderMinute
        )
    }
}

/// Where the user is in the book they chose: one chapter per day, in order.
public struct PlanProgress: Codable, Hashable, Sendable {
    public static let bookPlanID = "book"

    public var planID: String
    /// Book being read. `nil` until the reader picks one (including profiles created
    /// before books could be chosen).
    public var bookID: String?
    /// Number of chapters of `bookID` completed, i.e. the 0-based index of the next chapter.
    public var position: Int
    public var lastCompletedDay: DayKey?
    /// Chapter finished on `lastCompletedDay`; it stays on screen as "complete" until tomorrow.
    /// Cleared when the reader switches books so the new book can be started right away.
    public var lastCompletedChapterID: String?
    /// Where the reader left off in books they switched away from, so switching back resumes.
    public var savedPositions: [String: Int]
    /// When the reader last picked a book. A check-in after this makes that check-in's book
    /// the current one (see `reconcile(with:books:)`).
    public var bookChosenAt: Date?
    /// Books the reader got into (past the intro of a chapter) without checking in on any chapter
    /// yet, oldest first. They still count as started: Profile lists them with the rest.
    public var startedBookIDs: [String]

    public init(
        planID: String = PlanProgress.bookPlanID,
        bookID: String? = nil,
        position: Int = 0,
        lastCompletedDay: DayKey? = nil,
        lastCompletedChapterID: String? = nil,
        savedPositions: [String: Int] = [:],
        bookChosenAt: Date? = nil,
        startedBookIDs: [String] = []
    ) {
        self.startedBookIDs = startedBookIDs
        self.planID = planID
        self.bookID = bookID
        self.position = position
        self.lastCompletedDay = lastCompletedDay
        self.lastCompletedChapterID = lastCompletedChapterID
        self.savedPositions = savedPositions
        self.bookChosenAt = bookChosenAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            planID: try container.decodeIfPresent(String.self, forKey: .planID) ?? Self.bookPlanID,
            bookID: try container.decodeIfPresent(String.self, forKey: .bookID),
            position: try container.decodeIfPresent(Int.self, forKey: .position) ?? 0,
            lastCompletedDay: try container.decodeIfPresent(DayKey.self, forKey: .lastCompletedDay),
            lastCompletedChapterID: try container.decodeIfPresent(String.self, forKey: .lastCompletedChapterID),
            savedPositions: try container.decodeIfPresent([String: Int].self, forKey: .savedPositions) ?? [:],
            bookChosenAt: try container.decodeIfPresent(Date.self, forKey: .bookChosenAt),
            startedBookIDs: try container.decodeIfPresent([String].self, forKey: .startedBookIDs) ?? []
        )
    }

    /// Notes that the reader got into `bookID`. Returns whether that was news.
    @discardableResult
    public mutating func markStarted(_ bookID: String) -> Bool {
        guard !startedBookIDs.contains(bookID) else { return false }
        startedBookIDs.append(bookID)
        return true
    }

    /// Chapters already read in `bookID`, if the reader started it before and didn't finish.
    public func resumePosition(for bookID: String, chapterCount: Int) -> Int? {
        let saved = bookID == self.bookID ? position : savedPositions[bookID]
        guard let saved, saved > 0, saved < chapterCount else { return nil }
        return saved
    }

    /// Switches to `bookID` and makes its next chapter available today: from where the
    /// reader left off, or chapter 1 if it's new or was finished. The streak is unaffected.
    /// Choosing the book already being read changes nothing, unless it's finished: then it
    /// is read again from chapter 1.
    public mutating func start(bookID: String, chapterCount: Int, at date: Date = .now) {
        guard bookID != self.bookID else {
            guard chapterCount > 0, position >= chapterCount else { return }
            bookChosenAt = date
            position = 0
            lastCompletedChapterID = nil
            return
        }
        bookChosenAt = date
        if let current = self.bookID { savedPositions[current] = position }
        let saved = savedPositions.removeValue(forKey: bookID) ?? 0
        planID = Self.bookPlanID
        self.bookID = bookID
        position = saved < chapterCount ? saved : 0
        lastCompletedChapterID = nil
    }
}

public struct UserProfile: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var displayName: String?
    public var email: String?
    public var authProvider: AuthProvider
    public let createdAt: Date
    public var streak: StreakState
    public var totalChaptersRead: Int
    public var reflectionCount: Int
    public var subscription: SubscriptionState
    public var preferences: ReadingPreferences
    public var plan: PlanProgress
    public var onboarding: OnboardingAnswers?
    public var updatedAt: Date

    public init(
        id: String,
        displayName: String? = nil,
        email: String? = nil,
        authProvider: AuthProvider,
        createdAt: Date = .now,
        streak: StreakState = StreakState(),
        totalChaptersRead: Int = 0,
        reflectionCount: Int = 0,
        subscription: SubscriptionState = .free,
        preferences: ReadingPreferences = ReadingPreferences(),
        plan: PlanProgress,
        onboarding: OnboardingAnswers? = nil,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.displayName = displayName
        self.email = email
        self.authProvider = authProvider
        self.createdAt = createdAt
        self.streak = streak
        self.totalChaptersRead = totalChaptersRead
        self.reflectionCount = reflectionCount
        self.subscription = subscription
        self.preferences = preferences
        self.plan = plan
        self.onboarding = onboarding
        self.updatedAt = updatedAt
    }

    /// Only `id` is required. Everything else falls back to its default when it is missing or
    /// can't be read (a field added later, an enum case this build doesn't know): an account
    /// that fails to decode looks like no account at all, and must never be replaced by a blank one.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys) -> T? { (try? container.decodeIfPresent(T.self, forKey: key)) ?? nil }
        self.init(
            id: try container.decode(String.self, forKey: .id),
            displayName: value(.displayName),
            email: value(.email),
            authProvider: value(.authProvider) ?? .email,
            createdAt: value(.createdAt) ?? .distantPast,
            streak: value(.streak) ?? StreakState(),
            totalChaptersRead: value(.totalChaptersRead) ?? 0,
            reflectionCount: value(.reflectionCount) ?? 0,
            subscription: value(.subscription) ?? .free,
            preferences: value(.preferences) ?? ReadingPreferences(),
            plan: value(.plan) ?? PlanProgress(),
            onboarding: value(.onboarding),
            updatedAt: value(.updatedAt) ?? .distantPast
        )
    }
}

extension UserProfile {
    /// Chooses between this device's copy of the profile and the account's. The copy changed
    /// last wins, except that reading is never lost to it: a device that hasn't caught up yet
    /// can hold the later change (a setting, say) while the other holds a finished chapter.
    /// In that case the streak, totals and last finished chapter come from the copy with
    /// more chapters read, and the result counts as a new change so it reaches both.
    public static func resolving(_ local: UserProfile?, _ remote: UserProfile?, now: Date = .now) -> UserProfile? {
        guard let local, let remote else { return local ?? remote }
        let localIsNewest = local.updatedAt >= remote.updatedAt
        var newest = localIsNewest ? local : remote
        let other = localIsNewest ? remote : local
        guard other.totalChaptersRead > newest.totalChaptersRead else { return newest }

        newest.streak = other.streak
        newest.totalChaptersRead = other.totalChaptersRead
        newest.reflectionCount = max(newest.reflectionCount, other.reflectionCount)
        if let finished = other.plan.lastCompletedDay, newest.plan.lastCompletedDay.map({ finished > $0 }) ?? true {
            newest.plan.lastCompletedDay = finished
            newest.plan.lastCompletedChapterID = other.plan.lastCompletedChapterID
        }
        newest.updatedAt = now
        return newest
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
