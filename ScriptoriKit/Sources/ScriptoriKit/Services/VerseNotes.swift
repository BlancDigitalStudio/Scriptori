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
        public var id: String { "\(chapterID).\(verse)" }
    }

    public struct Chapter: Hashable, Identifiable, Sendable {
        public let chapterID: String
        public let bookID: String
        public let number: Int
        /// In reading order.
        public let notes: [Note]
        /// The most recent time a note in this chapter was written.
        public let writtenAt: Date
        public var id: String { chapterID }
    }

    /// Newest first, one per chapter with at least one note.
    public let chapters: [Chapter]

    /// - Parameter current: progress in the chapter on Today. Its notes are the live ones and
    ///   replace that day's check-in's, as with bookmarks.
    public init(entries: [ReflectionEntry], current: ChapterProgress?) {
        // A chapter read more than once can hold a note on the same verse each time: the newest wins.
        var byVerse: [String: [Int: Note]] = [:]
        func add(_ chapterID: String, _ verse: Int, _ text: String, _ at: Date) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            if let existing = byVerse[chapterID]?[verse], existing.writtenAt >= at { return }
            byVerse[chapterID, default: [:]][verse] = Note(chapterID: chapterID, verse: verse, text: trimmed, writtenAt: at)
        }
        for entry in entries where !entry.verseNotes.isEmpty {
            if let current, entry.chapterID == current.chapterID, entry.day == current.day { continue }
            for (verse, text) in entry.verseNotes { add(entry.chapterID, verse, text, entry.lastModified) }
        }
        if let current {
            let at = current.updatedAt ?? current.day.startDate()
            for (verse, text) in current.verseNotes { add(current.chapterID, verse, text, at) }
        }
        chapters = byVerse
            .compactMap { chapterID, notes -> Chapter? in
                guard let parsed = ChapterID.parse(chapterID), !notes.isEmpty else { return nil }
                let sorted = notes.values.sorted { $0.verse < $1.verse }
                return Chapter(chapterID: chapterID, bookID: parsed.bookID, number: parsed.number, notes: sorted, writtenAt: sorted.map(\.writtenAt).max() ?? .distantPast)
            }
            .sorted { $0.writtenAt != $1.writtenAt ? $0.writtenAt > $1.writtenAt : $0.chapterID < $1.chapterID }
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
        public var id: String { "\(entryID).\(verse)" }
    }

    /// Notes on `verses` of `chapterID` from every check-in except the one on `day` (the reading
    /// in progress, whose notes are the live ones), newest first.
    public static func earlier(in entries: [ReflectionEntry], chapterID: String, verses: ClosedRange<Int>, excluding day: DayKey) -> [EarlierNote] {
        entries
            .filter { $0.chapterID == chapterID && $0.day != day }
            .flatMap { entry in
                entry.verseNotes.compactMap { verse, text -> EarlierNote? in
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard verses.contains(verse), !trimmed.isEmpty else { return nil }
                    return EarlierNote(entryID: entry.id, verse: verse, text: trimmed, writtenAt: entry.createdAt)
                }
            }
            .sorted { $0.writtenAt != $1.writtenAt ? $0.writtenAt > $1.writtenAt : $0.verse < $1.verse }
    }
}
