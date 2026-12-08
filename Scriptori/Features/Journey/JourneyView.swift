import ScriptoriKit
import SwiftUI

/// Where a row in Journey leads.
enum JourneyRoute: Hashable {
    /// A book's chapters.
    case book(String)
    /// A chapter with a reflection, note or saved verse: its Journal, Notes and Bookmarks.
    case chapter(String)
    /// One reflection, from a chapter reflected on more than once.
    case entry(UUID)
    /// Just the chapter's verses, to read.
    case read(String)
}

/// What the reader has left in one chapter: saved verses, notes and reflections (a reflection
/// counts once it's begun, finished or not).
struct ChapterActivity {
    var savedVerses = 0
    var notes = 0
    var reflections = 0
    /// The last time any of it changed.
    var lastActive: Date?

    var hasBookmarks: Bool { savedVerses > 0 }
    var hasNotes: Bool { notes > 0 }
    var hasReflection: Bool { reflections > 0 }

    /// What the chapter opens on: its reflection if it has one, else its notes, else its saved verses.
    var firstSection: AppModel.StudySection {
        hasReflection ? .journal : hasNotes ? .notes : .bookmarks
    }
}

extension AppModel {
    /// Every chapter with a saved verse, a note or a reflection begun, keyed by chapter ID.
    var journeyActivity: [String: ChapterActivity] {
        var result: [String: ChapterActivity] = [:]
        func record(_ chapterID: String, at date: Date, _ change: (inout ChapterActivity) -> Void) {
            var activity = result[chapterID] ?? ChapterActivity()
            change(&activity)
            if date > .distantPast { activity.lastActive = max(activity.lastActive ?? date, date) }
            result[chapterID] = activity
        }
        for chapter in bookmarks.chapters {
            record(chapter.chapterID, at: chapter.savedAt) { $0.savedVerses = chapter.verses.count }
        }
        for chapter in verseNotes.chapters {
            record(chapter.chapterID, at: chapter.writtenAt) { $0.notes = chapter.notes.count }
        }
        for entry in reflections {
            record(entry.chapterID, at: entry.createdAt) { $0.reflections += 1 }
        }
        for draft in startedReflections {
            record(draft.chapterID, at: draft.lastModified) { $0.reflections += 1 }
        }
        // Today's chapter was last opened whenever the reader last moved in it.
        if let progress = today?.session.progress, result[progress.chapterID] != nil, let at = progress.updatedAt {
            record(progress.chapterID, at: at) { _ in }
        }
        return result
    }

    /// A chapter's reflections: one still being written first, then the finished ones, the most
    /// recently finished first.
    func journalEntries(in chapterID: String) -> [JournalItem] {
        let begun = startedReflections.filter { $0.chapterID == chapterID }.map { JournalItem(entry: $0, isFinished: false) }
        let finished = reflections.filter { $0.chapterID == chapterID }
            .sorted { $0.createdAt > $1.createdAt }
            .map { JournalItem(entry: $0, isFinished: true) }
        return begun + finished
    }

    /// Books with at least one chapter begun, in the order Progress lists "Your books": the
    /// book being read, then by most recent check-in, then books begun without one.
    func journeyStartedBookIDs(activity: [String: ChapterActivity]) -> [String] {
        let plan = profile?.plan
        let history = history
        let active = activity
            .sorted { ($0.value.lastActive ?? .distantPast) > ($1.value.lastActive ?? .distantPast) }
            .compactMap { ChapterID.parse($0.key)?.bookID }
        let begun = Array((plan?.startedBookIDs ?? []).reversed())
        var current: [String] = []
        if let bookID = plan?.bookID {
            let isReading = today.map { $0.chapter.bookID == bookID && $0.session.progress.furthestVerse > 0 } ?? false
            if isReading || (plan?.position ?? 0) > 0 || history.startedBookIDs.contains(bookID) || begun.contains(bookID) || active.contains(bookID) {
                current = [bookID]
            }
        }
        return (current + history.startedBookIDs + begun + active).reduce(into: [String]()) {
            if !$0.contains($1) { $0.append($1) }
        }
    }
}

/// "01", "12", "150".
enum JourneyNumber {
    static func padded(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }
}

/// "December 6", with the year only when it isn't this one.
enum JourneyDate {
    static func text(_ date: Date) -> String {
        let sameYear = Calendar.current.isDate(date, equalTo: AppClock.now, toGranularity: .year)
        return sameYear
            ? date.formatted(.dateTime.month(.wide).day())
            : date.formatted(.dateTime.month(.wide).day().year())
    }
}

/// The big serif title at the top of each Journey page, its line underneath, and a rule.
struct JourneyHeading: View {
    @Environment(\.appTheme) private var theme
    let title: String
    var subtitle: String?
    var italicSubtitle = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 52, weight: .regular, design: .serif))
                .foregroundStyle(theme.tint)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let subtitle {
                Text(subtitle)
                    .font(italicSubtitle ? .system(.subheadline, design: .serif).italic() : .subheadline)
                    .foregroundStyle(.secondary)
            }
            Rectangle()
                .fill(theme.tint.opacity(0.45))
                .frame(height: 1)
                .padding(.top, 14)
        }
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct JourneyDivider: View {
    var body: some View {
        Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 0.5)
    }
}

/// The Journey tab: every book of the Bible. Books with a chapter begun come first, most
/// recently started first; the rest follow in the Bible's order. A book is faded until one
/// of its chapters has a bookmark, a note or a reflection.
struct JourneyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                let activity = model.journeyActivity
                let started = model.journeyStartedBookIDs(activity: activity)
                let startedSet = Set(started)
                let rest = model.books.map(\.id).filter { !startedSet.contains($0) }
                // A book is shown in full only once one of its chapters holds a reflection, a
                // note or a saved verse.
                let marked = Set(activity.keys.compactMap { ChapterID.parse($0)?.bookID })
                VStack(alignment: .leading, spacing: 0) {
                    JourneyHeading(title: "Journey", subtitle: "A life in the Word.", italicSubtitle: true)
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array((started + rest).enumerated()), id: \.element) { index, bookID in
                            NavigationLink(value: JourneyRoute.book(bookID)) {
                                row(index: index, bookID: bookID, hasMarks: marked.contains(bookID))
                            }
                            .buttonStyle(.plain)
                            JourneyDivider()
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .themedBackground(theme)
            .navigationTitle("Journey")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: JourneyRoute.self) { route in
                switch route {
                case .book(let bookID): JourneyBookView(bookID: bookID)
                case .chapter(let chapterID): JourneyChapterView(chapterID: chapterID)
                case .entry(let id): JournalDetailView(entryID: id)
                case .read(let chapterID): ChapterReaderView(chapterID: chapterID)
                }
            }
        }
    }

    private func row(index: Int, bookID: String, hasMarks: Bool) -> some View {
        let name = model.book(id: bookID)?.name ?? bookID
        return HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(JourneyNumber.padded(index + 1))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .leading)
            Text(name)
                .font(.system(size: 22, design: .serif))
                .foregroundStyle(hasMarks ? Color.primary : Color.primary.opacity(0.3))
            Spacer()
        }
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hasMarks ? name : "\(name), nothing saved yet")
    }
}

/// A book's chapters in order. A chapter with a reflection, note or saved verse shows when it
/// was last opened and an icon for each; the rest are faded and open straight to the verses.
struct JourneyBookView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let bookID: String

    var body: some View {
        let name = model.book(id: bookID)?.name ?? bookID
        let count = model.book(id: bookID)?.chapterCount ?? 0
        let all = model.journeyActivity
        let activity = Dictionary(uniqueKeysWithValues: (0..<count).compactMap { offset -> (Int, ChapterActivity)? in
            let number = offset + 1
            return all[ChapterID.make(bookID: bookID, number: number)].map { (number, $0) }
        })
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                JourneyHeading(
                    title: "\(name).",
                    subtitle: activity.isEmpty ? "Not started yet" : "\(activity.count) of \(countLabel(count, "chapter")) with your marks"
                )
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<count, id: \.self) { offset in
                        let number = offset + 1
                        let chapterID = ChapterID.make(bookID: bookID, number: number)
                        NavigationLink(value: activity[number] == nil ? JourneyRoute.read(chapterID) : .chapter(chapterID)) {
                            row(number: number, activity: activity[number])
                        }
                        .buttonStyle(.plain)
                        JourneyDivider()
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .themedBackground(theme)
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        // The heading names the book; the title only labels the back button on the next page.
        .toolbar { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) } }
    }

    private func row(number: Int, activity: ChapterActivity?) -> some View {
        HStack(alignment: .center, spacing: 18) {
            Text(JourneyNumber.padded(number))
                .font(.system(size: 46, weight: .regular, design: .serif))
                .foregroundStyle(theme.tint.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 84, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text("CHAPTER \(number)")
                    .font(.subheadline.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(.primary)
                if let activity {
                    if let date = activity.lastActive {
                        Text(JourneyDate.text(date))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 10) {
                        // Always in this order: reflection, notes, bookmark.
                        if activity.hasReflection { Image(systemName: AppModel.StudySection.journal.symbol) }
                        if activity.hasNotes { Image(systemName: AppModel.StudySection.notes.symbol) }
                        if activity.hasBookmarks { Image(systemName: AppModel.StudySection.bookmarks.symbol) }
                    }
                    .font(.caption)
                    .foregroundStyle(theme.tint)
                    .padding(.top, 2)
                }
            }
            Spacer()
            Image(systemName: "arrow.up.right")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 16)
        .opacity(activity == nil ? 0.4 : 1)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(number: number, activity: activity))
    }

    private func accessibilityText(number: Int, activity: ChapterActivity?) -> String {
        guard let activity else { return "Chapter \(number), nothing saved" }
        var parts = ["Chapter \(number)"]
        if let date = activity.lastActive { parts.append(JourneyDate.text(date)) }
        if activity.hasReflection { parts.append(countLabel(activity.reflections, "reflection")) }
        if activity.hasNotes { parts.append(countLabel(activity.notes, "note")) }
        if activity.hasBookmarks { parts.append(countLabel(activity.savedVerses, "saved verse")) }
        return parts.joined(separator: ", ")
    }
}

/// A chapter with something in it: Journal, Notes and Bookmarks under a switcher. It opens on
/// the reflection if there is one, else the notes, else the saved verses.
struct JourneyChapterView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let chapterID: String

    @State private var section: AppModel.StudySection?

    var body: some View {
        let shown = section ?? model.journeyActivity[chapterID]?.firstSection ?? .journal
        VStack(spacing: 0) {
            Picker("Show", selection: Binding(get: { shown }, set: { section = $0 })) {
                ForEach(AppModel.StudySection.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            Group {
                switch shown {
                case .journal: JournalChapterSection(chapterID: chapterID)
                case .notes: NotesChapterSection(chapterID: chapterID)
                case .bookmarks: BookmarkedChapterSection(chapterID: chapterID)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: JourneyRoute.read(chapterID)) {
                    Label("Read chapter", systemImage: "book")
                }
            }
        }
        // Fixed on arrival, so it doesn't jump if something is added elsewhere meanwhile.
        .onAppear { if section == nil { section = shown } }
    }

    private var title: String {
        guard let parsed = ChapterID.parse(chapterID) else { return chapterID }
        return "\(model.book(id: parsed.bookID)?.name ?? parsed.bookID) \(parsed.number)"
    }
}
