import Foundation

/// Notes the reader wrote under verse cards, across every chapter. Built like `Bookmarks`:
/// from the journal, where each check-in keeps the notes written in it, plus the notes on the
/// chapter being read now, which only reach the journal once it's checked in on.
public struct VerseNotes: Equatable, Sendable {
    public struct Note: Hashable, Identifiable, Sendable {
        public let chapterID: String
        /// The verse the note was written on.
        public let verse: Int
        public let text: String
        public let writtenAt: Date
        /// When it was last changed, if it has been. Only posted notes record this.
        public let editedAt: Date?
        /// A posted note's own ID; `nil` for the one-per-verse notes of earlier versions, which
        /// are known by their verse.
        public let postedID: UUID?
        /// The check-in that holds it, if the reading it was written in was checked in on.
        public let entryID: UUID?
        /// Written in the reading of the chapter that's on Today now (checked in on or not).
        public let isLive: Bool

        public var id: String {
            if let postedID { return "\(chapterID).\(postedID.uuidString)" }
            return "\(chapterID).v\(verse).\(entryID?.uuidString ?? "live")"
        }

        public var wasEdited: Bool { editedAt != nil }
    }

    public struct Chapter: Hashable, Identifiable, Sendable {
        public let chapterID: String
        public let bookID: String
        public let number: Int
        /// In reading order; notes on the same verse oldest first.
        public let notes: [Note]
        /// The most recent time a note in this chapter was written.
        public let writtenAt: Date
        public var id: String { chapterID }
    }

    /// Newest first, one per chapter with at least one note.
    public let chapters: [Chapter]

    /// Every note from every reading of every chapter: a chapter read more than once keeps the
    /// notes of each time through.
    ///
    /// - Parameter current: progress in the chapter on Today. Its notes are the live ones. Once
    ///   it's checked in on, its check-in holds the same notes: then the live one-per-verse notes
    ///   stand in for that check-in's, and posted notes are counted once, the most recently
    ///   changed copy winning.
    public init(entries: [ReflectionEntry], current: ChapterProgress?) {
        var byChapter: [String: [Note]] = [:]
        func add(_ chapterID: String, _ note: Note) {
            guard !note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            byChapter[chapterID, default: []].append(note)
        }
        func posted(_ chapterID: String, _ note: PostedNote, entryID: UUID?, isLive: Bool) -> Note {
            Note(chapterID: chapterID, verse: note.verse, text: note.text, writtenAt: note.writtenAt, editedAt: note.editedAt,
                 postedID: note.id, entryID: entryID, isLive: isLive)
        }
        let currentEntry = current.flatMap { current in
            entries.first { $0.chapterID == current.chapterID && $0.day == current.day }
        }
        for entry in entries {
            if entry.id == currentEntry?.id { continue }
            for (verse, text) in entry.verseNotes {
                add(entry.chapterID, Note(chapterID: entry.chapterID, verse: verse, text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                                          writtenAt: entry.lastModified, editedAt: nil, postedID: nil, entryID: entry.id, isLive: false))
            }
            for note in entry.postedNotes {
                add(entry.chapterID, posted(entry.chapterID, note, entryID: entry.id, isLive: false))
            }
        }
        if let current {
            let at = current.updatedAt ?? current.day.startDate()
            for (verse, text) in current.verseNotes {
                add(current.chapterID, Note(chapterID: current.chapterID, verse: verse, text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                                            writtenAt: at, editedAt: nil, postedID: nil, entryID: currentEntry?.id, isLive: true))
            }
            var postedByID: [UUID: PostedNote] = [:]
            var order: [UUID] = []
            for note in (currentEntry?.postedNotes ?? []) + current.postedNotes {
                if let existing = postedByID[note.id] {
                    if (note.editedAt ?? note.writtenAt) > (existing.editedAt ?? existing.writtenAt) { postedByID[note.id] = note }
                } else {
                    postedByID[note.id] = note
                    order.append(note.id)
                }
            }
            for id in order {
                if let note = postedByID[id] { add(current.chapterID, posted(current.chapterID, note, entryID: currentEntry?.id, isLive: true)) }
            }
        }
        chapters = byChapter
            .compactMap { chapterID, notes -> Chapter? in
                guard let parsed = ChapterID.parse(chapterID), !notes.isEmpty else { return nil }
                let sorted = notes.sorted { $0.verse != $1.verse ? $0.verse < $1.verse : $0.writtenAt < $1.writtenAt }
                return Chapter(chapterID: chapterID, bookID: parsed.bookID, number: parsed.number, notes: sorted, writtenAt: sorted.map(\.writtenAt).max() ?? .distantPast)
            }
            .sorted { $0.writtenAt != $1.writtenAt ? $0.writtenAt > $1.writtenAt : $0.chapterID < $1.chapterID }
    }

    /// Every note on `verses` of `chapterID`, from every reading, newest first: the thread
    /// under a verse card.
    public func thread(in chapterID: String, verses: ClosedRange<Int>) -> [Note] {
        notes(in: chapterID)
            .filter { verses.contains($0.verse) }
            .sorted { $0.writtenAt != $1.writtenAt ? $0.writtenAt > $1.writtenAt : $0.verse < $1.verse }
    }

    /// Books with a note, most recently written in first.
    public var bookIDs: [String] {
        var seen = Set<String>()
        return chapters.compactMap { seen.insert($0.bookID).inserted ? $0.bookID : nil }
    }

    public func notes(in chapterID: String) -> [Note] {
        chapters.first { $0.chapterID == chapterID }?.notes ?? []
    }

    public var noteCount: Int { chapters.reduce(0) { $0 + $1.notes.count } }

    /// A note left on an earlier reading of a chapter, shown under the same verses when the
    /// chapter is read again.
    public struct EarlierNote: Hashable, Identifiable, Sendable {
        public let entryID: UUID
        public let verse: Int
        public let text: String
        /// When that reading was checked in on.
        public let writtenAt: Date
        public var id: String { "\(entryID).\(verse).\(writtenAt.timeIntervalSinceReferenceDate)" }
    }

    /// Notes on `verses` of `chapterID` from every check-in except the one on `day` (the reading
    /// in progress, whose notes are the live ones), newest first.
    public static func earlier(in entries: [ReflectionEntry], chapterID: String, verses: ClosedRange<Int>, excluding day: DayKey) -> [EarlierNote] {
        var result: [EarlierNote] = []
        for entry in entries where entry.chapterID == chapterID && entry.day != day {
            for (verse, text) in entry.verseNotes {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard verses.contains(verse), !trimmed.isEmpty else { continue }
                result.append(EarlierNote(entryID: entry.id, verse: verse, text: trimmed, writtenAt: entry.createdAt))
            }
            for note in entry.postedNotes where verses.contains(note.verse) {
                result.append(EarlierNote(entryID: entry.id, verse: note.verse, text: note.text, writtenAt: note.writtenAt))
            }
        }
        return result.sorted { $0.writtenAt != $1.writtenAt ? $0.writtenAt > $1.writtenAt : $0.verse < $1.verse }
    }
}
