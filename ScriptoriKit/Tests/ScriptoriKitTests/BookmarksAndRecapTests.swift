import Foundation
import Testing
@testable import ScriptoriKit

private func checkIn(_ chapterID: String, on day: DayKey, hour: Int = 9, highlights: [Int] = [], mood: Mood? = nil, takeaways: [String] = [], answer: String = "") -> ReflectionEntry {
    let parsed = ChapterID.parse(chapterID)!
    let chapter = BibleChapter(id: chapterID, book: parsed.bookID, number: parsed.number, translation: "KJV", title: nil, palette: "dawn", verses: [], reflection: ReflectionGuide(questions: [ReflectionQuestion(id: "q", prompt: "?")], takeaways: []))
    var entry = ReflectionEntry(chapter: chapter, day: day, createdAt: day.startDate(in: utc).addingTimeInterval(Double(hour) * 3600), mood: mood, takeaways: takeaways, highlights: highlights)
    entry.answers[0].text = answer
    return entry
}

struct BookmarksTests {
    let monday = DayKey(year: 2026, month: 11, day: 16)

    @Test func collectsSavedVersesNewestFirstAcrossCheckIns() {
        let bookmarks = Bookmarks(entries: [
            checkIn("PHP.1", on: monday, highlights: [6, 3]),
            checkIn("PHP.2", on: monday.adding(days: 1, calendar: utc), highlights: [5]),
            checkIn("PHP.1", on: monday.adding(days: 2, calendar: utc), highlights: [21]),
            checkIn("PHP.3", on: monday.adding(days: 3, calendar: utc)),
        ], current: nil)
        #expect(bookmarks.chapters.map(\.chapterID) == ["PHP.1", "PHP.2"])
        #expect(bookmarks.chapters[0].verses == [3, 6, 21])
        #expect(bookmarks.verseCount == 4)
        #expect(bookmarks.bookIDs == ["PHP"])
    }

    @Test func theChapterOnTodayUsesItsLiveMarks() {
        let today = monday.adding(days: 1, calendar: utc)
        let earlier = checkIn("PHP.1", on: monday, highlights: [2])
        let todays = checkIn("PHP.2", on: today, highlights: [4, 5])
        // Checked in today, then verse 5 unmarked on the card and verse 9 marked.
        let progress = ChapterProgress(chapterID: "PHP.2", day: today, markedVerses: [4, 9], updatedAt: today.startDate(in: utc).addingTimeInterval(12 * 3600))
        let bookmarks = Bookmarks(entries: [earlier, todays], current: progress)
        #expect(bookmarks.verses(in: "PHP.2") == [4, 9])
        #expect(bookmarks.verses(in: "PHP.1") == [2])
        #expect(bookmarks.chapters.first?.chapterID == "PHP.2")
    }

    @Test func marksInAChapterNotCheckedInOnYetCount() {
        let progress = ChapterProgress(chapterID: "GEN.1", day: monday, markedVerses: [1], updatedAt: .now)
        #expect(Bookmarks(entries: [], current: progress).verses(in: "GEN.1") == [1])
    }
}

struct WeeklyRecapTests {
    // Sunday Nov 15 to Saturday Nov 21, 2026.
    let sunday = DayKey(year: 2026, month: 11, day: 15)
    var saturday: DayKey { sunday.adding(days: 6, calendar: utc) }

    @Test func saturdayIsRecapDay() {
        #expect(WeeklyRecap.isRecapDay(saturday, calendar: utc))
        #expect(!WeeklyRecap.isRecapDay(sunday, calendar: utc))
    }

    @Test func summarisesOnlyThisWeek() {
        let entries = [
            checkIn("PHP.1", on: sunday.adding(days: -1, calendar: utc), highlights: [1], mood: .weary),
            checkIn("PHP.2", on: sunday, highlights: [3], mood: .hopeful, takeaways: ["Joy", "Peace"], answer: "Rejoice always"),
            checkIn("PHP.3", on: sunday.adding(days: 2, calendar: utc), highlights: [7, 8], mood: .grateful, takeaways: ["Joy"]),
            checkIn("PHP.4", on: sunday.adding(days: 2, calendar: utc), hour: 20, mood: .hopeful, takeaways: ["Joy"], answer: "One two three"),
        ]
        let recap = WeeklyRecap(entries: entries, recentDays: [], today: saturday, calendar: utc)
        #expect(recap.weekStart == sunday)
        #expect(recap.daysRead == [sunday, sunday.adding(days: 2, calendar: utc)])
        #expect(recap.chaptersRead == 3)
        #expect(recap.topFeeling == "Hopeful")
        #expect(recap.topTakeaways == ["Joy", "Peace"])
        #expect(recap.savedVerses.count == 3)
        #expect(recap.savedVerses.first == .init(chapterID: "PHP.3", verse: 7))
        #expect(recap.wordsWritten == 5)
        #expect(!recap.isTodayRead)
    }

    @Test func streakDaysCountAsRead() {
        let recap = WeeklyRecap(entries: [], recentDays: [saturday], today: saturday, calendar: utc)
        #expect(recap.isTodayRead)
        #expect(recap.daysRead == [saturday])
    }
}

@MainActor
struct VerseNoteTests {
    let day = DayKey(year: 2026, month: 11, day: 11)

    @Test func notesStayWithTheirVerseWhenCardsRegroup() throws {
        let session = ChapterSession(chapter: makeChapter(), day: day, versesPerCard: 1)
        let fourth = try #require(session.pages.first { $0.firstVerse == 4 })
        session.setVerseNote("So good", for: fourth)
        #expect(session.verseNote(for: fourth) == "So good")

        session.setVersesPerCard(3)
        let wide = try #require(session.pages.first { $0.contains(verse: 4) })
        #expect(session.verseNote(for: wide) == "So good")
        session.setVerseNote("", for: wide)
        #expect(session.progress.verseNotes.isEmpty)
        #expect(session.progress.orderedVerseNotes.isEmpty)
    }

    @Test func notesSurviveEncoding() throws {
        var progress = ChapterProgress(chapterID: "TST.1", day: day)
        progress.verseNotes = [3: "Hope"]
        let decoded = try JSONDecoder().decode(ChapterProgress.self, from: JSONEncoder().encode(progress))
        #expect(decoded.verseNotes == [3: "Hope"])
        #expect(decoded.hasStarted)
    }

    @Test func aCardTakesManyNotesThatCanBeEditedAndDeleted() throws {
        let session = ChapterSession(chapter: makeChapter(), day: day, versesPerCard: 2)
        let page = try #require(session.pages.first)
        let first = try #require(session.postNote("First", verse: page.firstVerse))
        session.postNote("Second", verse: page.firstVerse)
        #expect(session.postNote("   ", verse: page.firstVerse) == nil)
        #expect(session.postedNotes(on: page).map(\.text) == ["First", "Second"])

        session.editPostedNote(id: first.id, text: "First, edited")
        #expect(session.postedNotes(on: page).first?.text == "First, edited")
        #expect(session.postedNotes(on: page).first?.editedAt != nil)

        session.deletePostedNote(id: first.id)
        #expect(session.postedNotes(on: page).map(\.text) == ["Second"])

        let decoded = try JSONDecoder().decode(ChapterProgress.self, from: JSONEncoder().encode(session.progress))
        #expect(decoded.postedNotes.map(\.text) == ["Second"])
        #expect(decoded.hasStarted)
    }

    @Test func progressSavedBeforePostedNotesStillDecodes() throws {
        let json = #"{"chapterID":"TST.1","day":"\#(day)","anchorVerse":0,"furthestVerse":0,"reachedReflection":false}"#
        let decoded = try JSONDecoder().decode(ChapterProgress.self, from: Data(json.utf8))
        #expect(decoded.postedNotes.isEmpty)
    }
}
