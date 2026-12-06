import ScriptoriKit
import SwiftUI

/// Every book the reader has started, as boxes like the ones in My Study: the book read most
/// recently first, with how far through it they are. Opening a book shows its timeline: its
/// chapters in order, each with its one-line intro and when it was read, ending on today's
/// chapter while it's still waiting. Opening a chapter shows its verses to reread.
struct ChaptersView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme

    /// A book's timeline, pushed from its box.
    private struct BookRoute: Hashable { let bookID: String }

    var body: some View {
        NavigationStack {
            Group {
                if bookIDs.isEmpty {
                    ContentUnavailableView(
                        "No chapters yet",
                        systemImage: "book.pages",
                        description: Text("Chapters you finish and check in on will appear here.")
                    )
                } else {
                    ScrollView {
                        BoardGrid(items: bookIDs.map(BookBoardID.init)) { item in
                            NavigationLink(value: BookRoute(bookID: item.id)) {
                                BookBox(name: model.book(id: item.id)?.name ?? item.id, lines: [progressText(item.id)], seed: item.id)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .themedBackground(theme)
            .navigationTitle("Chapters")
            .navigationDestination(for: BookRoute.self) { route in
                ScrollView {
                    bookTimeline(route.bookID, chapters: chapters(in: route.bookID))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                }
                .themedBackground(theme)
                // The timeline's own header names the book.
                .navigationBarTitleDisplayMode(.inline)
            }
            .navigationDestination(for: String.self) { ChapterReaderView(chapterID: $0) }
        }
    }

    /// Books with a chapter read, most recent first, plus the book being read now even before
    /// its first chapter is done.
    private var bookIDs: [String] {
        var ids = model.history.startedBookIDs
        if let current = model.profile?.plan.bookID, !ids.contains(current) { ids.insert(current, at: 0) }
        return ids
    }

    private func chapters(in bookID: String) -> [ReadingHistory.CompletedChapter] {
        model.history.chapters.filter { $0.bookID == bookID }.sorted { $0.number < $1.number }
    }

    /// "3 of 16 chapters".
    private func progressText(_ bookID: String) -> String {
        let read = chapters(in: bookID).count
        guard let total = model.book(id: bookID)?.chapterCount else { return countLabel(read, "chapter") }
        return "\(min(read, total)) of \(total) chapters"
    }

    private func bookTimeline(_ bookID: String, chapters: [ReadingHistory.CompletedChapter]) -> some View {
        let book = model.book(id: bookID)
        let name = book?.name ?? bookID
        let isCurrent = model.profile?.plan.bookID == bookID
        // Today's chapter, while it's still to be read, closes the current book's timeline.
        let upNext = model.today.flatMap { today -> BibleChapter? in
            guard isCurrent, today.chapter.bookID == bookID, !today.assignment.isCompletedToday else { return nil }
            return today.chapter
        }
        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(isCurrent ? "YOUR BOOK · \(name.uppercased())" : name.uppercased())
                    .font(.caption.weight(.medium))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                Text(name).font(Typography.display(28))
                if let book {
                    HStack(spacing: 10) {
                        ProgressView(value: Double(min(chapters.count, book.chapterCount)), total: Double(book.chapterCount))
                        Text("\(chapters.count) of \(book.chapterCount)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(chapters.enumerated()), id: \.element.id) { offset, chapter in
                    NavigationLink(value: chapter.chapterID) {
                        TimelineRow(
                            title: "\(name) \(chapter.number)",
                            chapterID: chapter.chapterID,
                            detail: lastReadText(chapter),
                            marker: .done,
                            isLast: offset == chapters.count - 1 && upNext == nil
                        )
                    }
                    .buttonStyle(.plain)
                }
                if let upNext {
                    Button { model.selectedTab = .today } label: {
                        TimelineRow(
                            title: upNext.reference,
                            chapterID: upNext.id,
                            intro: upNext.intro,
                            detail: "Today's chapter",
                            marker: .next(upNext.number),
                            isLast: true
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens Today")
                }
            }
        }
    }

    /// The most recent time it was read, and how many times if it's been read again.
    private func lastReadText(_ chapter: ReadingHistory.CompletedChapter) -> String {
        let date = chapter.completedAt.formatted(.dateTime.weekday(.wide).month().day())
        return chapter.checkInCount > 1 ? "\(date) · read \(chapter.checkInCount) times" : date
    }
}

/// One chapter on the timeline: a marker on the line, the chapter's name, its intro, and a
/// small line under it (when it was read).
private struct TimelineRow: View {
    enum Marker {
        case done
        case next(Int)
    }

    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme

    let title: String
    let chapterID: String
    /// Given for today's chapter; loaded for the rest.
    var intro: String?
    let detail: String
    let marker: Marker
    let isLast: Bool

    @State private var loadedIntro: String?

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 0) {
                markerView
                if !isLast {
                    Rectangle()
                        .fill(theme.tint.opacity(0.3))
                        .frame(width: 1.5)
                        .frame(maxHeight: .infinity)
                }
            }
            .frame(width: 30)
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                if let text = intro ?? loadedIntro {
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, isLast ? 0 : 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(.rect)
        .task(id: chapterID) {
            guard intro == nil, loadedIntro == nil else { return }
            loadedIntro = await model.chapter(id: chapterID)?.intro
        }
    }

    @ViewBuilder
    private var markerView: some View {
        switch marker {
        case .done:
            Image(systemName: "checkmark")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(theme.ramp[2], in: .circle)
        case .next(let number):
            Text("\(number)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.background)
                .frame(width: 30, height: 30)
                .background(.primary, in: .circle)
        }
    }
}
