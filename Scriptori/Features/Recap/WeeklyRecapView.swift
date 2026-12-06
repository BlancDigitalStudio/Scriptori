import ScriptoriKit
import SwiftUI

/// The week so far, shown the first time the app is opened on the week's last day (and from
/// Profile anytime). It celebrates what was read, brings back a verse the reader saved, and
/// ends on what today's chapter would add, with the button that opens it.
struct WeeklyRecapView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @State private var featured: (verse: BibleVerse, reference: String)?

    private var palette: Palette { theme.palette }
    /// Fixed Sunday-to-Saturday columns, as on Profile.
    private static let dayLabels = ["S", "M", "T", "W", "Th", "F", "Sat"]

    var body: some View {
        let recap = model.weeklyRecap
        ZStack {
            PaletteBackground(palette: palette)
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header(recap)
                    weekRow(recap)
                    stats(recap)
                    if let feeling = recap.topFeeling { feelingRow(feeling) }
                    if !recap.topTakeaways.isEmpty { themes(recap.topTakeaways) }
                    if let featured { savedVerse(featured) }
                    nextStep(recap)
                }
                .padding(24)
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(palette.foreground)
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .frame(width: 32, height: 32)
                    .background(.ultraThinMaterial, in: .circle)
            }
            .foregroundStyle(palette.foreground)
            .padding(16)
            .accessibilityLabel("Close")
        }
        .presentationCornerRadius(32)
        .task { featured = await loadFeatured(recap) }
    }

    // MARK: Sections

    private func header(_ recap: WeeklyRecap) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("YOUR WEEK")
                .font(.caption.weight(.semibold))
                .tracking(2)
                .foregroundStyle(palette.accent)
            Text(headline(recap)).font(Typography.display(34))
            Text(dateRange(recap)).font(.subheadline).opacity(0.7)
        }
        .padding(.trailing, 40)
    }

    private func weekRow(_ recap: WeeklyRecap) -> some View {
        HStack {
            ForEach(Array(recap.weekDays.enumerated()), id: \.offset) { offset, day in
                let read = recap.daysRead.contains(day)
                VStack(spacing: 8) {
                    Text(Self.dayLabels[offset])
                        .font(.caption2.weight(day == recap.today ? .bold : .regular))
                        .opacity(day == recap.today ? 1 : 0.7)
                    ZStack {
                        Circle().fill(palette.foreground.opacity(read ? 0.18 : 0.06))
                        if read {
                            RippleDrop(size: 16)
                        } else if day == recap.today {
                            Circle().strokeBorder(palette.accent, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                        }
                    }
                    .frame(width: 36, height: 36)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Read on \(recap.daysRead.count) of 7 days this week")
    }

    private func stats(_ recap: WeeklyRecap) -> some View {
        HStack(spacing: 12) {
            tile("\(recap.chaptersRead)", recap.chaptersRead == 1 ? "chapter" : "chapters", "book.fill")
            tile("\(model.displayedStreak)", "day streak", "drop.fill")
            tile("\(recap.savedVerses.count)", recap.savedVerses.count == 1 ? "verse saved" : "verses saved", "bookmark.fill")
        }
    }

    private func tile(_ value: String, _ label: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).foregroundStyle(palette.accent)
            Text(value).font(.title.bold()).monospacedDigit()
            Text(label).font(.caption).opacity(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(palette.foreground.opacity(0.1), in: .rect(cornerRadius: 18))
    }

    private func feelingRow(_ feeling: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: Mood(label: feeling)?.symbol ?? "heart.text.square")
                .font(.title2)
                .foregroundStyle(palette.accent)
                .frame(width: 44, height: 44)
                .background(palette.foreground.opacity(0.1), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text("You felt mostly \(feeling.lowercased())").font(.headline)
                Text("Keep the thread going tomorrow.").font(.subheadline).opacity(0.75)
            }
        }
    }

    private func themes(_ takeaways: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What stood out").font(.headline)
            FlowLayout(spacing: 8) {
                ForEach(takeaways, id: \.self) { takeaway in
                    Text(takeaway)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(palette.foreground.opacity(0.14), in: .capsule)
                }
            }
        }
    }

    private func savedVerse(_ featured: (verse: BibleVerse, reference: String)) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("A verse you saved", systemImage: "bookmark.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.accent)
            Text(featured.verse.text).font(Typography.verse(20, .serif))
            Text(featured.reference.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.5)
                .opacity(0.7)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.foreground.opacity(0.1), in: .rect(cornerRadius: 22))
    }

    /// Ends on what to do now: today's chapter if it's still waiting, the next book if the last
    /// one is done, or tomorrow's chapter after a full day.
    @ViewBuilder
    private func nextStep(_ recap: WeeklyRecap) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let today = model.today, !today.assignment.isCompletedToday {
                Text("Finish the week strong").font(.title3.bold())
                Text("Read \(today.chapter.reference) today to make it \(recap.daysRead.count + 1) of 7 days.\(chaptersLeftLine.map { " \($0)" } ?? "")")
                    .opacity(0.8)
                Button("Read today's chapter") { open(.today) }
                    .buttonStyle(PrimaryButtonStyle(tint: palette.foreground, foreground: palette.onForeground))
            } else if model.bookChoice != nil {
                Text("Ready for a new book?").font(.title3.bold())
                Text("Pick what you'd like to read next and keep your streak going.").opacity(0.8)
                Button("Choose a book") { open(.today) }
                    .buttonStyle(PrimaryButtonStyle(tint: palette.foreground, foreground: palette.onForeground))
            } else {
                Text(recap.daysRead.count >= 7 ? "Every day this week" : "Today is done").font(.title3.bold())
                Text([upNextLine, chaptersLeftLine].compactMap { $0 }.joined(separator: " ")).opacity(0.8)
                Button("Done") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle(tint: palette.foreground, foreground: palette.onForeground))
            }
        }
        .padding(.top, 4)
    }

    // MARK: Copy

    private func headline(_ recap: WeeklyRecap) -> String {
        switch recap.daysRead.count {
        case 0: "A fresh start is one chapter away"
        case 7: "A perfect week"
        case 5...6: "What a week"
        default: "\(recap.daysRead.count) day\(recap.daysRead.count == 1 ? "" : "s") in the Word"
        }
    }

    private func dateRange(_ recap: WeeklyRecap) -> String {
        let start = recap.weekStart.startDate().formatted(.dateTime.month(.abbreviated).day())
        let end = recap.weekStart.adding(days: 6).startDate().formatted(.dateTime.month(.abbreviated).day())
        return "\(start) – \(end)"
    }

    private var upNextLine: String? {
        guard let next = model.today?.assignment.nextChapterID.flatMap(ChapterID.parse),
              let book = model.book(id: next.bookID) else { return nil }
        return "Up next tomorrow: \(book.name) \(next.number)."
    }

    private var chaptersLeftLine: String? {
        guard let plan = model.profile?.plan, let book = model.book(id: plan.bookID) else { return nil }
        let left = book.chapterCount - plan.position
        guard left > 0 else { return nil }
        return left == 1 ? "One chapter to go in \(book.name)." : "\(left) chapters to go in \(book.name)."
    }

    // MARK: Actions

    private func open(_ tab: AppModel.Tab) {
        model.selectedTab = tab
        dismiss()
    }

    /// The most recently saved verse this week, with its text.
    private func loadFeatured(_ recap: WeeklyRecap) async -> (verse: BibleVerse, reference: String)? {
        guard let saved = recap.savedVerses.first,
              let chapter = await model.chapter(id: saved.chapterID),
              let verse = chapter.verses.first(where: { $0.number == saved.verse }) else { return nil }
        return (verse, chapter.reference(for: [verse]))
    }
}
