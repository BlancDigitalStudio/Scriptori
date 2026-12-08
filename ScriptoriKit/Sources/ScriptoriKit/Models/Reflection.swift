import Foundation

public enum Mood: String, Codable, CaseIterable, Identifiable, Sendable {
    case peaceful, grateful, hopeful, curious, weary, struggling

    public var id: String { rawValue }

    public var emoji: String {
        switch self {
        case .peaceful: "🕊️"
        case .grateful: "🙏"
        case .hopeful: "🌱"
        case .curious: "💭"
        case .weary: "🌧️"
        case .struggling: "🪨"
        }
    }

    /// SF Symbol shown for the mood across check-in, reflection and Journal.
    public var symbol: String {
        switch self {
        case .peaceful: "bird.fill"
        case .grateful: "hands.and.sparkles.fill"
        case .hopeful: "sunrise.fill"
        case .curious: "lightbulb.fill"
        case .weary: "cloud.drizzle.fill"
        case .struggling: "mountain.2.fill"
        }
    }

    public var label: String { rawValue.capitalized }

    /// The mood a feeling's label stands for, e.g. "Hopeful"; `nil` for a feeling of a chapter's own.
    public init?(label: String) {
        guard let mood = Self.allCases.first(where: { $0.label.caseInsensitiveCompare(label) == .orderedSame }) else { return nil }
        self = mood
    }
}

public struct ReflectionAnswer: Codable, Hashable, Sendable {
    public let questionID: String
    public let prompt: String
    public var choice: String?
    public var text: String

    public init(questionID: String, prompt: String, choice: String? = nil, text: String = "") {
        self.questionID = questionID
        self.prompt = prompt
        self.choice = choice
        self.text = text
    }

    public var isAnswered: Bool {
        choice != nil || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public enum SyncState: String, Codable, Sendable {
    case pending, synced
}

/// A note posted under a verse card, like a comment under a post: a verse can have any number.
public struct PostedNote: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    /// The verse it was written on.
    public let verse: Int
    public var text: String
    public let writtenAt: Date
    /// The last time it was changed; `nil` if never.
    public var editedAt: Date?

    public init(id: UUID = UUID(), verse: Int, text: String, writtenAt: Date = .now, editedAt: Date? = nil) {
        self.id = id
        self.verse = verse
        self.text = text
        self.writtenAt = writtenAt
        self.editedAt = editedAt
    }
}

public struct ReflectionEntry: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public let chapterID: String
    public let chapterReference: String
    public private(set) var day: DayKey
    public private(set) var createdAt: Date
    /// Entries from before chapters offered their own feelings; new ones use `feeling`.
    public var mood: Mood?
    /// How the reader felt, picked from the chapter's `feelingOptions`.
    public var feeling: String?
    public var takeaways: [String]
    public var answers: [ReflectionAnswer]
    /// Verses the reader marked while reading.
    public var highlights: [Int]
    /// Notes the reader wrote under verse cards, keyed by the verse each was written on.
    public var verseNotes: [Int: String]
    /// Notes posted under verse cards in this reading, oldest first, including any added after
    /// it was checked in on (reading the chapter again the same day, or from Journey).
    public var postedNotes: [PostedNote]
    public var syncState: SyncState
    /// Last edit after the entry was first saved; `nil` if never edited.
    public var updatedAt: Date?
    /// When the account's server last recorded a write of this entry, on the server's clock
    /// (not this device's, so a device with a wrong clock can't hide an edit from the others).
    /// `nil` until the entry has been read back from the account. Not about the content:
    /// `lastModified` decides which copy is newer; this only says how much of the journal a
    /// device has already seen. See `syncCursor(of:)`.
    public var modifiedAt: Date?

    public init(
        id: UUID = UUID(),
        chapter: BibleChapter,
        day: DayKey,
        createdAt: Date = .now,
        mood: Mood? = nil,
        feeling: String? = nil,
        takeaways: [String] = [],
        answers: [ReflectionAnswer]? = nil,
        highlights: [Int] = [],
        verseNotes: [Int: String] = [:],
        postedNotes: [PostedNote] = [],
        syncState: SyncState = .pending,
        updatedAt: Date? = nil,
        modifiedAt: Date? = nil
    ) {
        self.verseNotes = verseNotes
        self.postedNotes = postedNotes
        self.id = id
        self.chapterID = chapter.id
        self.chapterReference = chapter.reference
        self.day = day
        self.createdAt = createdAt
        self.mood = mood
        self.feeling = feeling
        self.takeaways = takeaways
        self.answers = answers ?? chapter.reflection.questions.map {
            ReflectionAnswer(questionID: $0.id, prompt: $0.prompt)
        }
        self.highlights = highlights
        self.syncState = syncState
        self.updatedAt = updatedAt
        self.modifiedAt = modifiedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        chapterID = try container.decode(String.self, forKey: .chapterID)
        chapterReference = try container.decode(String.self, forKey: .chapterReference)
        day = try container.decode(DayKey.self, forKey: .day)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        mood = try container.decodeIfPresent(Mood.self, forKey: .mood)
        feeling = try container.decodeIfPresent(String.self, forKey: .feeling)
        takeaways = try container.decodeIfPresent([String].self, forKey: .takeaways) ?? []
        answers = try container.decodeIfPresent([ReflectionAnswer].self, forKey: .answers) ?? []
        highlights = try container.decodeIfPresent([Int].self, forKey: .highlights) ?? []
        verseNotes = try container.decodeIfPresent([Int: String].self, forKey: .verseNotes) ?? [:]
        postedNotes = (try? container.decodeIfPresent([PostedNote].self, forKey: .postedNotes)) ?? []
        syncState = try container.decodeIfPresent(SyncState.self, forKey: .syncState) ?? .pending
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
        modifiedAt = try container.decodeIfPresent(Date.self, forKey: .modifiedAt)
    }

    /// An unfinished check-in picked up on a later day: the reader's picks and answers, dated
    /// `day` so the entry lands in the journal on the day it is actually finished.
    public func carried(to day: DayKey, at date: Date = .now) -> ReflectionEntry {
        guard day != self.day else { return self }
        var entry = self
        entry.day = day
        entry.createdAt = date
        return entry
    }

    /// When the entry last changed, for picking the newest copy during sync.
    public var lastModified: Date { updatedAt ?? createdAt }

    /// Whether this copy was changed more recently than `other`, ignoring differences under a
    /// millisecond (see `ChapterProgress.isNewer(than:)`). Used for unfinished check-ins.
    public func isNewer(than other: ReflectionEntry) -> Bool {
        lastModified.timeIntervalSince(other.lastModified) > 0.001
    }

    /// Merges two copies of the same journal, keeping the most recently edited version
    /// of each entry. Newest entries first. A tie goes to the first copy seen, the remote
    /// one: it is the same entry, and it is the one that carries `modifiedAt`. Whichever copy
    /// wins, the latest `modifiedAt` of the two is kept, so what this device has seen only
    /// moves forward.
    public static func merge(_ local: [ReflectionEntry], _ remote: [ReflectionEntry]) -> [ReflectionEntry] {
        var byID: [UUID: ReflectionEntry] = [:]
        for entry in remote + local {
            guard let existing = byID[entry.id] else {
                byID[entry.id] = entry
                continue
            }
            var winner = entry.isNewer(than: existing) ? entry : existing
            winner.modifiedAt = [existing.modifiedAt, entry.modifiedAt].compactMap { $0 }.max()
            byID[entry.id] = winner
        }
        return byID.values.sorted { $0.createdAt > $1.createdAt }
    }

    /// How far into the account's journal this device has read: the latest `modifiedAt` among
    /// `entries`, or `nil` when none has one (a journal from before the field existed, or a
    /// new device), which means everything must be fetched. Journal entries are never
    /// deleted one at a time, so "changed since this" is all there is to find.
    public static func syncCursor(of entries: [ReflectionEntry]) -> Date? {
        entries.compactMap(\.modifiedAt).max()
    }

    /// How the reader felt: the feeling they picked, or the mood of an older entry.
    public var feelingLabel: String? { feeling ?? mood?.label }

    /// An SF Symbol for the feeling: the mood's own when the feeling is one of the moods, else a general one.
    public var feelingSymbol: String? {
        guard let label = feelingLabel else { return nil }
        return (mood ?? Mood(label: label))?.symbol ?? "heart.text.square"
    }

    /// A reflection "passes" once the user has checked in how they feel and engaged
    /// with at least one guided question (quick choice or written answer).
    public var isSubmittable: Bool {
        feelingLabel != nil && answers.contains(where: \.isAnswered)
    }
}
