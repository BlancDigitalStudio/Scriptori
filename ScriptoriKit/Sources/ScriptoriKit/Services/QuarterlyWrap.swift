import Foundation

/// Three calendar months: January–March, April–June, July–September or October–December.
public struct Quarter: Hashable, Comparable, Sendable {
    public let year: Int
    /// 0 for January–March through 3 for October–December.
    public let index: Int

    public init(year: Int, index: Int) {
        self.year = year + Int((Double(index) / 4).rounded(.down))
        self.index = ((index % 4) + 4) % 4
    }

    public init(containing day: DayKey) {
        self.init(year: day.year, index: (day.month - 1) / 3)
    }

    public var firstMonth: Int { index * 3 + 1 }
    public var start: DayKey { DayKey(year: year, month: firstMonth, day: 1) }
    public var next: Quarter { Quarter(year: year, index: index + 1) }
    public var previous: Quarter { Quarter(year: year, index: index - 1) }

    /// The quarter's last day.
    public func end(calendar: Calendar = .current) -> DayKey {
        next.start.adding(days: -1, calendar: calendar)
    }

    public func contains(_ day: DayKey) -> Bool {
        Quarter(containing: day) == self
    }

    public func dayCount(calendar: Calendar = .current) -> Int {
        start.days(until: next.start, calendar: calendar)
    }

    public static func < (lhs: Quarter, rhs: Quarter) -> Bool {
        (lhs.year, lhs.index) < (rhs.year, rhs.index)
    }
}

/// How much happened on each day, for the monthly grid on Progress: the darker the square,
/// the more the reader did that day.
public struct ActivityLog: Equatable, Sendable {
    public struct Day: Equatable, Sendable {
        /// Chapters checked in on that day, in the order they were read.
        public var chapterIDs: [String] = []
        public var savedVerses = 0
        public var notes = 0
        public var wordsWritten = 0
        /// A streak day with no journal entry on this device yet (e.g. not synced).
        public var countedForStreak = false

        /// 0 (nothing) to `ActivityLog.maxLevel`: a chapter is 1, a second chapter 2, saving
        /// a verse or writing a note adds 1, and a written reflection of 20+ words adds 1.
        public var level: Int {
            if chapterIDs.isEmpty { return countedForStreak ? 1 : 0 }
            var level = min(chapterIDs.count, 2)
            if savedVerses > 0 || notes > 0 { level += 1 }
            if wordsWritten >= 20 { level += 1 }
            return min(level, ActivityLog.maxLevel)
        }
    }

    public static let maxLevel = 4

    public let days: [DayKey: Day]

    public init(entries: [ReflectionEntry], recentDays: [DayKey]) {
        var days: [DayKey: Day] = [:]
        for entry in entries.sorted(by: { $0.createdAt < $1.createdAt }) {
            var day = days[entry.day] ?? Day()
            day.chapterIDs.append(entry.chapterID)
            day.savedVerses += entry.highlights.count
            day.notes += entry.verseNotes.values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count + entry.postedNotes.count
            day.wordsWritten += entry.answers.reduce(0) { $0 + $1.text.split(whereSeparator: \.isWhitespace).count }
            days[entry.day] = day
        }
        for streakDay in recentDays where days[streakDay] == nil {
            var day = Day()
            day.countedForStreak = true
            days[streakDay] = day
        }
        self.days = days
    }

    public func level(on day: DayKey) -> Int { days[day]?.level ?? 0 }

    /// Days with any activity in the given year and month.
    public func activeDays(year: Int, month: Int) -> Int {
        days.filter { $0.key.year == year && $0.key.month == month && $0.value.level > 0 }.count
    }
}

/// A Spotify Wrapped–style look back at one quarter: how often the reader showed up, what
/// they read, how they felt, what stood out to them and when they like to read.
public struct QuarterlyWrap: Equatable, Identifiable, Sendable {
    public struct BookCount: Equatable, Sendable {
        public let bookID: String
        public let chapters: Int
    }

    public struct FeelingCount: Equatable, Sendable {
        public let label: String
        public let count: Int
    }

    public enum ReadingTime: String, Sendable {
        case morning, afternoon, evening, night

        init(hour: Int) {
            switch hour {
            case 5..<12: self = .morning
            case 12..<17: self = .afternoon
            case 17..<22: self = .evening
            default: self = .night
            }
        }
    }

    public let quarter: Quarter
    /// Days with a check-in (or a streak day), in order.
    public let daysRead: [DayKey]
    /// Check-ins (a chapter read again counts again).
    public let chaptersRead: Int
    /// Books read in, most chapters first.
    public let books: [BookCount]
    /// The longest run of days in a row inside the quarter.
    public let longestRun: Int
    /// Most-picked first; ties go to the most recent.
    public let feelings: [FeelingCount]
    /// Up to five takeaways, most-picked first.
    public let topTakeaways: [String]
    /// Newest first.
    public let savedVerses: [WeeklyRecap.SavedVerse]
    public let notesWritten: Int
    public let wordsWritten: Int
    /// When in the day the reader checks in most often.
    public let readingTime: ReadingTime?
    /// The weekday (1 = Sunday) with the most days read.
    public let favoriteWeekday: Int?

    public var id: Quarter { quarter }
    public var hasActivity: Bool { !daysRead.isEmpty }
    public var topFeeling: String? { feelings.first?.label }

    /// The wrap is "ready" once the quarter is over; before that it's a sneak peek.
    public func isFinal(today: DayKey) -> Bool { today >= quarter.next.start }

    public init(quarter: Quarter, entries: [ReflectionEntry], recentDays: [DayKey], calendar: Calendar = .current) {
        self.quarter = quarter
        let inQuarter = entries.filter { quarter.contains($0.day) }.sorted { $0.createdAt > $1.createdAt }

        let days = Set(inQuarter.map(\.day)).union(recentDays.filter { quarter.contains($0) })
        daysRead = days.sorted()
        chaptersRead = inQuarter.count

        var run = 0, best = 0
        var previous: DayKey?
        for day in daysRead {
            run = (previous.map { $0.adding(days: 1, calendar: calendar) == day } ?? false) ? run + 1 : 1
            best = max(best, run)
            previous = day
        }
        longestRun = best

        var bookCounts: [String: Int] = [:]
        var bookOrder: [String] = []
        for entry in inQuarter {
            let bookID = ChapterID.parse(entry.chapterID)?.bookID ?? entry.chapterID
            if bookCounts[bookID] == nil { bookOrder.append(bookID) }
            bookCounts[bookID, default: 0] += 1
        }
        books = bookOrder
            .enumerated()
            .sorted { bookCounts[$0.element]! != bookCounts[$1.element]! ? bookCounts[$0.element]! > bookCounts[$1.element]! : $0.offset < $1.offset }
            .map { BookCount(bookID: $0.element, chapters: bookCounts[$0.element]!) }

        var feelingCounts: [String: (label: String, count: Int, order: Int)] = [:]
        for (order, label) in inQuarter.compactMap(\.feelingLabel).enumerated() {
            let key = label.lowercased()
            let existing = feelingCounts[key]
            feelingCounts[key] = (existing?.label ?? label, (existing?.count ?? 0) + 1, existing?.order ?? order)
        }
        feelings = feelingCounts.values
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.order < $1.order }
            .map { FeelingCount(label: $0.label, count: $0.count) }

        var takeawayCounts: [String: Int] = [:]
        for takeaway in inQuarter.flatMap(\.takeaways) { takeawayCounts[takeaway, default: 0] += 1 }
        topTakeaways = takeawayCounts
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(5)
            .map(\.key)

        savedVerses = inQuarter.flatMap { entry in entry.highlights.map { WeeklyRecap.SavedVerse(chapterID: entry.chapterID, verse: $0) } }
        notesWritten = inQuarter.reduce(0) { total, entry in
            total + entry.verseNotes.values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count + entry.postedNotes.count
        }
        wordsWritten = inQuarter
            .flatMap(\.answers)
            .reduce(0) { $0 + $1.text.split(whereSeparator: \.isWhitespace).count }

        var times: [ReadingTime: Int] = [:]
        for entry in inQuarter { times[ReadingTime(hour: calendar.component(.hour, from: entry.createdAt)), default: 0] += 1 }
        readingTime = times.max { $0.value != $1.value ? $0.value < $1.value : $0.key.rawValue > $1.key.rawValue }?.key

        var weekdays: [Int: Int] = [:]
        for day in daysRead { weekdays[calendar.component(.weekday, from: day.startDate(in: calendar)), default: 0] += 1 }
        favoriteWeekday = weekdays.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key
    }
}
