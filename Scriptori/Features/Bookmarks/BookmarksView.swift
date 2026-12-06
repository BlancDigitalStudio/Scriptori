import ScriptoriKit
import SwiftUI

/// Saved verses as boxes: one per book, most recently saved in first. A book opens its
/// chapter boxes, and a chapter lists its saved verses.
struct BookmarkBoards: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let bookmarks = model.bookmarks
        if bookmarks.chapters.isEmpty {
            StudyEmptyState(section: .bookmarks).padding(.top, 60)
        } else {
            BoardGrid(items: bookmarks.bookIDs.map(BookBoardID.init)) { item in
                let chapters = bookmarks.chapters.filter { $0.bookID == item.id }
                let count = chapters.reduce(0) { $0 + $1.verses.count }
                let book = model.book(id: item.id)
                NavigationLink(value: StudyRoute.book(.bookmarks, item.id)) {
                    BookBox(
                        name: book?.name ?? item.id,
                        lines: [countLabel(count, "saved verse"), countLabel(chapters.count, "chapter")],
                        seed: item.id
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A book's chapters with saved verses, each a box with its number.
struct BookmarkChapterBoards: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let bookID: String

    var body: some View {
        let chapters = model.bookmarks.chapters.filter { $0.bookID == bookID }.sorted { $0.number < $1.number }
        let name = model.book(id: bookID)?.name ?? bookID
        ScrollView {
            BoardGrid(items: chapters, columns: 4) { saved in
                NavigationLink(value: StudyRoute.chapter(.bookmarks, saved.chapterID)) {
                    ChapterBox(number: saved.number, seed: saved.chapterID, accessibilityTitle: "\(name) \(saved.number), \(countLabel(saved.verses.count, "saved verse"))")
                }
                .buttonStyle(.plain)
            }
        }
        .themedBackground(theme)
        .navigationTitle(name)
        .overlay { if chapters.isEmpty { StudyEmptyState(section: .bookmarks) } }
    }
}

/// The saved verses of one chapter, in reading order, with a way to read the whole chapter.
struct BookmarkedChapterView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let chapterID: String
    @State private var chapter: BibleChapter?

    var body: some View {
        // Read live, so a verse unmarked on Today disappears here too.
        let numbers = model.bookmarks.verses(in: chapterID)
        let parsed = ChapterID.parse(chapterID)
        let title = parsed.map { "\(model.book(id: $0.bookID)?.name ?? $0.bookID) \($0.number)" } ?? chapterID
        List {
            if let chapter {
                ForEach(chapter.verses.filter { numbers.contains($0.number) }) { verse in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(verse.number)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                            .monospacedDigit()
                        Text(verse.text).font(.system(.body, design: .serif))
                    }
                    .padding(.vertical, 4)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .themedBackground(theme)
        .navigationTitle(title)
        .toolbar {
            NavigationLink(value: StudyRoute.read(chapterID)) { Text("Read chapter") }
        }
        .task { chapter = await model.chapter(id: chapterID) }
    }
}

/// A book ID made `Identifiable` for the board grid.
struct BookBoardID: Identifiable, Hashable {
    let id: String
}
