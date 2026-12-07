import Foundation
import Testing
@testable import ScriptoriKit

private func entry(_ chapterID: String, on day: DayKey, hour: Int = 9, highlights: [Int] = [], notes: [Int: String] = [:], feeling: String? = nil, takeaways: [String] = [], answer: String = "") -> ReflectionEntry {
    let parsed = ChapterID.parse(chapterID)!
    let chapter = BibleChapter(id: chapterID, book: parsed.bookID, number: parsed.number, translation: "KJV", title: nil, palette: "dawn", verses: [], reflection: ReflectionGuide(questions: [ReflectionQuestion(id: "q", prompt: "?")], takeaways: []))
    var entry = ReflectionEntry(chapter: chapter, day: day, createdAt: day.startDate(in: utc).addingTimeInterval(Double(hour) * 3600), feeling: feeling, takeaways: takeaways, highlights: highlights, verseNotes: notes)
    entry.answers[0].text = answer
    return entry
}

struct VerseNotesTests {
    let day = DayKey(year: 2026, month: 11, day: 16)

    @Test func collectsNotesNewestChapterFirstAndSkipsBlanks() {
        let notes = VerseNotes(entries: [
            entry("GEN.1", on: day, notes: [3: "Light first", 5: "  "]),
            entry("GEN.2", on: day.adding(days: 1, calendar: utc), notes: [7: "Breath of life"]),
            entry("JHN.1", on: day.adding(days: 2, calendar: utc)),
        ], current: nil)
        #expect(notes.chapters.map(\.chapterID) == ["GEN.2", "GEN.1"])
        #expect(notes.notes(in: "GEN.1").map(\.text) == ["Light first"])
        #expect(notes.bookIDs == ["GEN"])
        #expect(notes.noteCount == 2)
    }

    @Test func aRereadKeepsEveryReadingsNoteOnAVerse() {
        let notes = VerseNotes(entries: [
            entry("GEN.1", on: day, notes: [3: "First time"]),
            entry("GEN.1", on: day.adding(days: 30, calendar: utc), notes: [3: "Second time"]),
        ], current: nil)
        #expect(notes.notes(in: "GEN.1").map(\.text) == ["First time", "Second time"])
        #expect(notes.thread(in: "GEN.1", verses: 1...5).map(\.text) == ["Second time", "First time"])
    }

    @Test func aVerseCanHoldManyPostedNotes() {
        var first = entry("GEN.1", on: day)
        first.postedNotes = [
            PostedNote(verse: 3, text: "One", writtenAt: day.startDate(in: utc).addingTimeInterval(60)),
            PostedNote(verse: 3, text: "Two", writtenAt: day.startDate(in: utc).addingTimeInterval(120)),
        ]
        let notes = VerseNotes(entries: [first], current: nil)
        #expect(notes.notes(in: "GEN.1").map(\.text) == ["One", "Two"])
        #expect(notes.notes(in: "GEN.1").allSatisfy { $0.entryID == first.id && !$0.isLive && $0.postedID != nil })
    }

    @Test func notesPostedAfterCheckingInAreCountedOnce() {
        let today = day.adding(days: 1, calendar: utc)
        let shared = PostedNote(verse: 2, text: "Before check-in", writtenAt: today.startDate(in: utc))
        var edited = shared
        edited.text = "Edited after"
        edited.editedAt = today.startDate(in: utc).addingTimeInterval(600)
        let later = PostedNote(verse: 2, text: "Read it again", writtenAt: today.startDate(in: utc).addingTimeInterval(900))
        var checkIn = entry("GEN.2", on: today)
        checkIn.postedNotes = [edited, later]
        let progress = ChapterProgress(chapterID: "GEN.2", day: today, completedAt: today.startDate(in: utc), postedNotes: [shared, later])
        let notes = VerseNotes(entries: [checkIn], current: progress)
        #expect(notes.notes(in: "GEN.2").map(\.text) == ["Edited after", "Read it again"])
        #expect(notes.notes(in: "GEN.2").allSatisfy { $0.isLive && $0.entryID == checkIn.id })
    }

    @Test func theChapterOnTodayUsesItsLiveNotes() {
        let today = day.adding(days: 1, calendar: utc)
        let progress = ChapterProgress(chapterID: "GEN.2", day: today, verseNotes: [4: "Edited"], updatedAt: today.startDate(in: utc))
        let notes = VerseNotes(entries: [entry("GEN.2", on: today, notes: [4: "Original", 9: "Removed"])], current: progress)
        #expect(notes.notes(in: "GEN.2").map(\.text) == ["Edited"])
    }

    @Test func earlierReadingsShowTheirNotesOnTheSameVersesNewestFirst() {
        let reread = day.adding(days: 60, calendar: utc)
        let entries = [
            entry("GEN.1", on: day, notes: [3: "First time", 9: "Out of range"]),
            entry("GEN.1", on: day.adding(days: 30, calendar: utc), notes: [4: "Second time", 2: "  "]),
            entry("GEN.1", on: reread, notes: [3: "Today's own"]),
            entry("GEN.2", on: day, notes: [3: "Another chapter"]),
        ]
        let earlier = VerseNotes.earlier(in: entries, chapterID: "GEN.1", verses: 2...4, excluding: reread)
        #expect(earlier.map(\.text) == ["Second time", "First time"])
        #expect(earlier.map(\.verse) == [4, 3])
    }
}

struct QuarterlyWrapTests {
    @Test func quartersRollOverYears() {
        let q4 = Quarter(containing: DayKey(year: 2026, month: 12, day: 5))
        #expect(q4.index == 3)
        #expect(q4.next == Quarter(year: 2027, index: 0))
        #expect(Quarter(year: 2027, index: 0).previous == q4)
        #expect(q4.end(calendar: utc) == DayKey(year: 2026, month: 12, day: 31))
        #expect(q4.dayCount(calendar: utc) == 92)
    }

    @Test func summarisesOnlyTheQuarter() {
        let oct1 = DayKey(year: 2026, month: 10, day: 1)
        let entries = [
            entry("GEN.1", on: DayKey(year: 2026, month: 9, day: 30), feeling: "Weary"),
            entry("GEN.2", on: oct1, hour: 7, highlights: [1, 2], feeling: "Hopeful", takeaways: ["Rest"], answer: "one two three"),
            entry("GEN.3", on: oct1.adding(days: 1, calendar: utc), hour: 8, notes: [4: "note"], feeling: "Hopeful", takeaways: ["Rest", "Trust"]),
            entry("JHN.1", on: oct1.adding(days: 2, calendar: utc), hour: 21, feeling: "Peaceful", takeaways: ["Trust", "Rest"]),
            entry("GEN.4", on: oct1.adding(days: 10, calendar: utc), hour: 6),
        ]
        let wrap = QuarterlyWrap(quarter: Quarter(containing: oct1), entries: entries, recentDays: [], calendar: utc)
        #expect(wrap.daysRead.count == 4)
        #expect(wrap.chaptersRead == 4)
        #expect(wrap.longestRun == 3)
        #expect(wrap.books.map(\.bookID) == ["GEN", "JHN"])
        #expect(wrap.books.first?.chapters == 3)
        #expect(wrap.topFeeling == "Hopeful")
        #expect(wrap.topTakeaways.prefix(2) == ["Rest", "Trust"])
        #expect(wrap.savedVerses.count == 2)
        #expect(wrap.notesWritten == 1)
        #expect(wrap.wordsWritten == 3)
        #expect(wrap.readingTime == .morning)
        #expect(!wrap.isFinal(today: oct1.adding(days: 20, calendar: utc)))
        #expect(wrap.isFinal(today: DayKey(year: 2027, month: 1, day: 1)))
    }

    @Test func activityLevelsGrowWithWhatWasDone() {
        let day = DayKey(year: 2026, month: 12, day: 1)
        let log = ActivityLog(entries: [
            entry("GEN.1", on: day),
            entry("GEN.2", on: day.adding(days: 1, calendar: utc), highlights: [3]),
            entry("GEN.3", on: day.adding(days: 2, calendar: utc), highlights: [3], answer: String(repeating: "word ", count: 25)),
            entry("GEN.4", on: day.adding(days: 2, calendar: utc)),
        ], recentDays: [day.adding(days: 5, calendar: utc)])
        #expect(log.level(on: day) == 1)
        #expect(log.level(on: day.adding(days: 1, calendar: utc)) == 2)
        #expect(log.level(on: day.adding(days: 2, calendar: utc)) == 4)
        #expect(log.level(on: day.adding(days: 3, calendar: utc)) == 0)
        #expect(log.level(on: day.adding(days: 5, calendar: utc)) == 1)
        #expect(log.activeDays(year: 2026, month: 12) == 4)
    }
}
