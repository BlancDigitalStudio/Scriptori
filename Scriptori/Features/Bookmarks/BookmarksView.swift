import ScriptoriKit
import SwiftUI

/// Every verse saved with the bookmark, grouped like the Chapters tab: books, most recently
/// saved in first, then their chapters. Opening a chapter lists its saved verses.
struct BookmarksView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let bookmarks = model.bookmarks
        NavigationStack {
            Group {
                if bookmarks.chapters.isEmpty {
                    ContentUnavailableView(
                        "No saved verses yet",
                        systemImage: "bookmark",
                        description: Text("Tap the bookmark on a verse card while you read, and the verse is kept here.")
                    )
                } else {
                    List(bookmarks.bookIDs, id: \.self) { bookID in
                        let chapters = bookmarks.chapters.filter { $0.bookID == bookID }
                        Section {
                            ForEach(chapters) { saved in
                                NavigationLink(value: saved) {
                                    BookmarkChapterRow(saved: saved, bookName: model.book(id: bookID)?.name ?? bookID)
                                }
                            }
                        } header: {
                            BookmarkBookHeader(book: model.book(id: bookID), bookID: bookID, count: chapters.reduce(0) { $0 + $1.verses.count })
                        }
                    }
                    .navigationDestination(for: Bookmarks.Chapter.self) { BookmarkedChapterView(chapterID: $0.chapterID) }
                    .navigationDestination(for: String.self) { ChapterReaderView(chapterID: $0) }
                }
            }
            .navigationTitle("Bookmarks")
        }
    }
}

private struct BookmarkChapterRow: View {
    let saved: Bookmarks.Chapter
    let bookName: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bookmark.fill").foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(bookName) \(saved.number)").font(.headline)
                Text("\(saved.verses.count) saved verse\(saved.verses.count == 1 ? "" : "s")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// The saved verses of one chapter, in reading order, with a way to read the whole chapter.
private struct BookmarkedChapterView: View {
    @Environment(AppModel.self) private var model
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
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Text(verse.text).font(.system(.body, design: .serif))
                    }
                    .padding(.vertical, 4)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(title)
        .toolbar {
            NavigationLink(value: chapterID) { Text("Read chapter") }
        }
        .task { chapter = await model.chapter(id: chapterID) }
    }
}

private struct BookmarkBookHeader: View {
    let book: BibleBook?
    let bookID: String
    let count: Int

    var body: some View {
        HStack(spacing: 10) {
            if let book { BookCover(book: book, size: 28) }
            Text(book?.name ?? bookID).font(.headline).foregroundStyle(.primary)
            Spacer()
            Text("\(count) saved verse\(count == 1 ? "" : "s")")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .textCase(nil)
        .padding(.bottom, 4)
    }
}
