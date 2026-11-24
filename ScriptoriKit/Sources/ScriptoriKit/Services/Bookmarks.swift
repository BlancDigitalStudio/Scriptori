import Foundation

/// Verses the reader saved with the bookmark while reading, across every chapter. Built from
/// the journal, where each check-in keeps the verses marked in it, plus the marks on the
/// chapter being read now, which only reach the journal once it's checked in on.
public struct Bookmarks: Equatable, Sendable {
    public struct Chapter: Hashable, Identifiable, Sendable {
        public let chapterID: String
        public let bookID: String
        public let number: Int
        /// Saved verse numbers, in reading order.
        public let verses: [Int]
        /// The most recent time a verse in this chapter was saved.
        public let savedAt: Date
        public var id: String { chapterID }
    }

    /// Newest first, one per chapter with at least one saved verse.
    public let chapters: [Chapter]

    /// - Parameter current: progress in the chapter on Today. Its marks are the live ones: the
    ///   reader can still change them, even after checking in, so they replace that check-in's.
    public init(entries: [ReflectionEntry], current: ChapterProgress?) {
        var verses: [String: Set<Int>] = [:]
        var savedAt: [String: Date] = [:]
        for entry in entries where !entry.highlights.isEmpty {
            if let current, entry.chapterID == current.chapterID, entry.day == current.day { continue }
            verses[entry.chapterID, default: []].formUnion(entry.highlights)
            savedAt[entry.chapterID] = max(savedAt[entry.chapterID] ?? .distantPast, entry.createdAt)
        }
        if let current, !current.markedVerses.isEmpty {
            verses[current.chapterID, default: []].formUnion(current.markedVerses)
            savedAt[current.chapterID] = max(savedAt[current.chapterID] ?? .distantPast, current.updatedAt ?? .distantPast)
        }
        chapters = verses
            .compactMap { chapterID, numbers -> Chapter? in
                guard let parsed = ChapterID.parse(chapterID), !numbers.isEmpty else { return nil }
                return Chapter(chapterID: chapterID, bookID: parsed.bookID, number: parsed.number, verses: numbers.sorted(), savedAt: savedAt[chapterID] ?? .distantPast)
            }
            .sorted { $0.savedAt != $1.savedAt ? $0.savedAt > $1.savedAt : $0.chapterID < $1.chapterID }
    }

    /// Books with a saved verse, most recently saved first.
    public var bookIDs: [String] {
        var seen = Set<String>()
        return chapters.compactMap { seen.insert($0.bookID).inserted ? $0.bookID : nil }
    }

    public func verses(in chapterID: String) -> Set<Int> {
        Set(chapters.first { $0.chapterID == chapterID }?.verses ?? [])
    }

    public var verseCount: Int { chapters.reduce(0) { $0 + $1.verses.count } }
}
