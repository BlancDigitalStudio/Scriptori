import ScriptoriKit
import SwiftUI

/// Notes written under verse cards, as boxes: one per book, then one per chapter, then the
/// chapter's notes with the verse each was written on.
struct NoteBoards: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let notes = model.verseNotes
        if notes.chapters.isEmpty {
            StudyEmptyState(section: .notes).padding(.top, 60)
        } else {
            BoardGrid(items: notes.bookIDs.map(BookBoardID.init)) { item in
                let chapters = notes.chapters.filter { $0.bookID == item.id }
                let count = chapters.reduce(0) { $0 + $1.notes.count }
                let book = model.book(id: item.id)
                NavigationLink(value: StudyRoute.book(.notes, item.id)) {
                    BookBox(
                        name: book?.name ?? item.id,
                        lines: [countLabel(count, "note"), countLabel(chapters.count, "chapter")],
                        seed: "notes\(item.id)"
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A book's chapters with notes, each a box with its number.
struct NoteChapterBoards: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let bookID: String

    var body: some View {
        let chapters = model.verseNotes.chapters.filter { $0.bookID == bookID }.sorted { $0.number < $1.number }
        let name = model.book(id: bookID)?.name ?? bookID
        ScrollView {
            BoardGrid(items: chapters, columns: 4) { chapter in
                NavigationLink(value: StudyRoute.chapter(.notes, chapter.chapterID)) {
                    ChapterBox(number: chapter.number, seed: "notes\(chapter.chapterID)", accessibilityTitle: "\(name) \(chapter.number), \(countLabel(chapter.notes.count, "note"))")
                }
                .buttonStyle(.plain)
            }
        }
        .themedBackground(theme)
        .navigationTitle(name)
        .overlay { if chapters.isEmpty { StudyEmptyState(section: .notes) } }
    }
}

/// One chapter's notes in reading order, each with the verse it was written on.
struct NotesChapterView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let chapterID: String
    @State private var chapter: BibleChapter?

    var body: some View {
        let notes = model.verseNotes.notes(in: chapterID)
        let parsed = ChapterID.parse(chapterID)
        let title = parsed.map { "\(model.book(id: $0.bookID)?.name ?? $0.bookID) \($0.number)" } ?? chapterID
        List {
            ForEach(notes) { note in
                VStack(alignment: .leading, spacing: 10) {
                    Text(note.text)
                    if let verse = chapter?.verses.first(where: { $0.number == note.verse }) {
                        HStack(alignment: .top, spacing: 10) {
                            Capsule().fill(.tint).frame(width: 3)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verse.text)
                                    .font(.system(.subheadline, design: .serif))
                                    .foregroundStyle(.secondary)
                                Text("VERSE \(verse.number)")
                                    .font(.caption2.weight(.semibold))
                                    .tracking(1.2)
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                    Text(note.writtenAt, format: .dateTime.month().day().year())
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }
        }
        .themedBackground(theme)
        .navigationTitle(title)
        .toolbar {
            NavigationLink(value: StudyRoute.read(chapterID)) { Text("Read chapter") }
        }
        .overlay { if notes.isEmpty { StudyEmptyState(section: .notes) } }
        .task { chapter = await model.chapter(id: chapterID) }
    }
}
