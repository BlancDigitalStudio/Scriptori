import ScriptoriKit
import SwiftUI

/// The Progress tab: the wrap, this month's grid, the four headline numbers and the books
/// being read.
struct FootprintView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    @State private var streakInfo: StreakInfoSheet.Kind?
    @State private var openWrap: QuarterlyWrap?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let profile = model.profile {
                    VStack(alignment: .leading, spacing: 18) {
                        WrapBanner { openWrap = $0 }
                        card { MonthGrid() }
                            // A thin border in the palette's colour round the whole calendar.
                            .overlay {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .strokeBorder(theme.tint.opacity(0.35), lineWidth: 1)
                            }
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Your stats").font(.headline).padding(.leading, 4)
                            stats(profile)
                        }
                        books(profile.plan)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
            .themedBackground(theme)
            .navigationTitle("Your Spiritual Footprint")
            .navigationBarTitleDisplayMode(.large)
            .sheet(item: $streakInfo) { kind in
                StreakInfoSheet(kind: kind, current: model.displayedStreak, longest: model.profile?.streak.longest ?? 0, days: model.weeklyRecap.daysRead)
            }
            .fullScreenCover(item: $openWrap) { wrap in
                WrapView(wrap: wrap)
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
    }

    // MARK: Stats

    private func stats(_ profile: UserProfile) -> some View {
        let chapters = model.history.chapters.reduce(0) { $0 + $1.checkInCount }
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            stat(model.displayedStreak, "Current streak", unit: "days") {
                RippleDrop(size: 22, isActive: model.displayedStreak > 0)
            } action: { streakInfo = .current }
            stat(profile.streak.longest, "Longest streak", unit: "days") {
                ShiningTrophy(size: 22, tint: theme.tint)
            } action: { streakInfo = .longest }
            // Every chapter read, a chapter read again included: the same count the completion screen gives.
            stat(chapters, "Chapters", unit: "read") {
                OpeningBook(size: 22, tint: theme.tint)
            } action: { model.selectedTab = .chapters }
            stat(model.reflections.count, "Reflections", unit: "written") {
                TypingBubble(size: 22, tint: theme.tint)
            } action: {
                model.studySection = .journal
                model.selectedTab = .study
            }
        }
    }

    private func stat<Icon: View>(_ value: Int, _ label: String, unit: String, @ViewBuilder icon: () -> Icon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // Compact: the icon beside the number, the label under it.
            HStack(spacing: 10) {
                icon().frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        StatNumber(value: value)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                        Text(unit).font(.caption2).foregroundStyle(.secondary)
                    }
                    Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(theme.surface, in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Books

    /// The current book first, then every other book with a check-in (most recent first), then
    /// books that were begun but have no check-in yet.
    private func books(_ plan: PlanProgress) -> some View {
        let history = model.history
        let begun = Array(plan.startedBookIDs.reversed())
        let started = ([plan.bookID].compactMap { $0 } + history.startedBookIDs + begun).reduce(into: [String]()) {
            if !$0.contains($1) { $0.append($1) }
        }
        return VStack(alignment: .leading, spacing: 10) {
            Text(started.count > 1 ? "Your books" : "Your book").font(.headline).padding(.leading, 4)
            card {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(started, id: \.self) { bookID in
                        if let book = model.book(id: bookID) {
                            let isCurrent = bookID == plan.bookID
                            Button {
                                if !isCurrent { Task { await model.chooseBook(bookID) } } else { model.selectedTab = .today }
                            } label: {
                                StartedBookRow(
                                    book: book,
                                    progress: history.progress(in: bookID, chapterCount: book.chapterCount, plan: plan),
                                    isCurrent: isCurrent,
                                    isBegun: plan.startedBookIDs.contains(bookID)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(isCurrent ? "Open today's chapter" : "Switch to \(book.name)")
                            Divider()
                        }
                    }
                    NavigationLink {
                        ChangeBookScreen()
                    } label: {
                        Label(started.isEmpty ? "Choose a book" : "Browse all books", systemImage: "books.vertical")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
        }
    }
}

/// A stat that counts up from zero the first time it's shown, and to its new value after.
private struct StatNumber: View {
    let value: Int
    @State private var shown = 0.0

    var body: some View {
        CountingNumber(value: shown)
            .onAppear { withAnimation(.easeOut(duration: 1.1)) { shown = Double(value) } }
            .onChange(of: value) { _, new in withAnimation(.easeOut(duration: 0.6)) { shown = Double(new) } }
    }
}

private struct StartedBookRow: View {
    let book: BibleBook
    /// Progress in the round being read: after a book is finished and started again, it counts
    /// up from zero again.
    let progress: ReadingHistory.BookProgress
    let isCurrent: Bool
    /// The reader got into a chapter of this book (so it's listed), even if none is finished.
    let isBegun: Bool

    private var summary: String {
        var text = "\(progress.read) of \(book.chapterCount) chapters read"
        if isBegun, progress.read == 0, !progress.isRereading { text = "Started · " + text }
        if progress.isRereading {
            text += " · reading again"
        } else if progress.isComplete, progress.round > 1 {
            text += " · read \(progress.round) times"
        }
        return text
    }

    var body: some View {
        HStack(spacing: 12) {
            BookCover(book: book, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(book.name)
                    if isCurrent {
                        Text("Reading")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.tint.opacity(0.15), in: .capsule)
                            .foregroundStyle(.tint)
                    }
                }
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ProgressView(value: Double(min(progress.read, book.chapterCount)), total: Double(book.chapterCount))
            }
            if !isCurrent {
                Text("Switch")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
            }
        }
        .contentShape(.rect)
    }
}

/// Explains whichever streak number was tapped on the Progress tab, and only that one.
private struct StreakInfoSheet: View {
    enum Kind: String, Identifiable {
        case current, longest
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    let kind: Kind
    let current: Int
    let longest: Int
    let days: [DayKey]

    var body: some View {
        NavigationStack {
            List {
                switch kind {
                case .current:
                    Section {
                        explainer("drop.fill", Color(hex: 0x4E9FC0), "Current streak", "\(current) day\(current == 1 ? "" : "s")",
                                  "Days in a row, up to today, with at least one chapter checked in. Miss a day and it starts over, unless you finish the next day's chapter within 24 hours.")
                    }
                    Section("This week") { WeekStrip(days: days) }
                    Section {
                        Text("Checking in on more than one chapter in a day counts toward Chapters, but adds one day to your streak.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                case .longest:
                    Section {
                        explainer("trophy.fill", .yellow, "Longest streak", "\(longest) day\(longest == 1 ? "" : "s")",
                                  "Your best run ever. It never goes down, so it's the number to beat.")
                    }
                }
            }
            .navigationTitle(kind == .current ? "Current streak" : "Longest streak")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func explainer(_ symbol: String, _ tint: Color, _ title: String, _ value: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(tint).font(.title3).frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).font(.headline)
                    Spacer()
                    Text(value).font(.headline.monospacedDigit())
                }
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct WeekStrip: View {
    let days: [DayKey]

    /// Fixed Sunday-to-Saturday columns. "Th" and "Sat" stay distinct from Tuesday and Sunday.
    private static let labels = ["S", "M", "T", "W", "Th", "F", "Sat"]

    var body: some View {
        let today = DayKey(AppClock.now)
        // Gregorian weekday is 1 for Sunday, whichever day the locale treats as the start of the week.
        let sunday = today.adding(days: 1 - Calendar.current.component(.weekday, from: today.startDate()))
        HStack {
            ForEach(0..<7, id: \.self) { offset in
                let day = sunday.adding(days: offset)
                let done = days.contains(day)
                VStack(spacing: 6) {
                    Text(Self.labels[offset])
                        .font(.caption2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(day == today ? .primary : .secondary)
                    Group {
                        if done {
                            RippleDrop(size: 18)
                        } else {
                            Image(systemName: "circle")
                                .foregroundStyle(Color.secondary.opacity(0.4))
                                .font(.title3)
                        }
                    }
                    .frame(height: 26)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 4)
    }
}
