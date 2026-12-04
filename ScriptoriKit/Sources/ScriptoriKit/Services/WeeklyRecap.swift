import Foundation

/// The reader's week so far, shown on its last day (Saturday, matching the Sunday-to-Saturday
/// week on Profile). Shown before the day's chapter is read, it's a nudge to finish the week:
/// what they read, how they felt, what they saved, and what today's chapter would add.
public struct WeeklyRecap: Equatable, Sendable {
    public struct SavedVerse: Equatable, Hashable, Sendable {
        public let chapterID: String
        public let verse: Int
    }

    /// Sunday of this week.
    public let weekStart: DayKey
    public let today: DayKey
    /// Days this week with a check-in, in order.
    public let daysRead: [DayKey]
    /// Check-ins this week (a second chapter on one day counts too).
    public let chaptersRead: Int
    /// The feeling picked most often this week; ties go to the most recent.
    public let topFeeling: String?
    /// Up to three takeaways picked most often this week.
    public let topTakeaways: [String]
    /// Verses marked in this week's check-ins, newest first.
    public let savedVerses: [SavedVerse]
    /// Words written in this week's answers.
    public let wordsWritten: Int

    public var isTodayRead: Bool { daysRead.contains(today) }
    public var weekDays: [DayKey] { (0..<7).map { weekStart.adding(days: $0) } }

    /// Whether `day` is the last day of its week, when the recap is shown.
    public static func isRecapDay(_ day: DayKey, calendar: Calendar = .current) -> Bool {
        calendar.component(.weekday, from: day.startDate(in: calendar)) == 7
    }

    public init(entries: [ReflectionEntry], recentDays: [DayKey], today: DayKey, calendar: Calendar = .current) {
        // Gregorian weekday is 1 for Sunday, whichever day the locale starts its week on.
        let sunday = today.adding(days: 1 - calendar.component(.weekday, from: today.startDate(in: calendar)), calendar: calendar)
        let week = Set((0..<7).map { sunday.adding(days: $0, calendar: calendar) })
        let thisWeek = entries.filter { week.contains($0.day) }.sorted { $0.createdAt > $1.createdAt }

        weekStart = sunday
        self.today = today
        daysRead = week.filter { day in recentDays.contains(day) || thisWeek.contains { $0.day == day } }.sorted()
        chaptersRead = thisWeek.count

        let feelings = thisWeek.compactMap(\.feelingLabel)
        var feelingCounts: [String: Int] = [:]
        for feeling in feelings { feelingCounts[feeling.lowercased(), default: 0] += 1 }
        let best = feelingCounts.values.max() ?? 0
        topFeeling = feelings.first { feelingCounts[$0.lowercased()] == best }

        var takeawayCounts: [String: Int] = [:]
        for takeaway in thisWeek.flatMap(\.takeaways) { takeawayCounts[takeaway, default: 0] += 1 }
        topTakeaways = takeawayCounts
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(3)
            .map(\.key)

        savedVerses = thisWeek.flatMap { entry in entry.highlights.map { SavedVerse(chapterID: entry.chapterID, verse: $0) } }
        wordsWritten = thisWeek
            .flatMap(\.answers)
            .reduce(0) { $0 + $1.text.split(whereSeparator: \.isWhitespace).count }
    }
}
