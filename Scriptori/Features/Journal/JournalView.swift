import ScriptoriKit
import SwiftUI

/// Journal entries as boxes: one per book, most recently reflected on first. A book opens its
/// chapter boxes, and a chapter box opens its entry.
struct JournalBoards: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.reflections.isEmpty {
            StudyEmptyState(section: .journal).padding(.top, 60)
        } else {
            let groups = JournalBookGroup.groups(from: model.reflections)
            BoardGrid(items: groups) { group in
                let book = model.book(id: group.bookID)
                NavigationLink(value: StudyRoute.book(.journal, group.bookID)) {
                    BookBox(
                        name: book?.name ?? group.chapters[0].reference,
                        lines: [countLabel(group.entryCount, "entry", "entries")],
                        seed: "journal\(group.bookID)"
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A book's journal entries as numbered boxes, in chapter order. Each box opens its entry; a
/// chapter journaled more than once gets a box per entry, told apart by date.
struct JournalChapterBoards: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let bookID: String

    var body: some View {
        let chapters = (JournalBookGroup.groups(from: model.reflections).first { $0.bookID == bookID }?.chapters ?? [])
            .sorted { $0.number < $1.number }
        let name = model.book(id: bookID)?.name ?? bookID
        let boxes = chapters.flatMap { chapter in
            chapter.entries.reversed().map { JournalBox(entry: $0, number: chapter.number, isReread: chapter.entries.count > 1) }
        }
        ScrollView {
            BoardGrid(items: boxes, columns: 4) { box in
                NavigationLink(value: StudyRoute.entry(box.entry.id)) {
                    ChapterBox(
                        number: box.number,
                        caption: box.isReread ? box.entry.createdAt.formatted(.dateTime.month(.abbreviated).day()) : nil,
                        seed: "journal\(box.entry.chapterID)",
                        accessibilityTitle: "\(box.entry.chapterReference) entry, \(box.entry.createdAt.formatted(date: .abbreviated, time: .omitted))"
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .themedBackground(theme)
        .navigationTitle(name)
        .overlay { if chapters.isEmpty { StudyEmptyState(section: .journal) } }
    }
}

/// One entry's box on a book's journal page.
private struct JournalBox: Identifiable {
    let entry: ReflectionEntry
    let number: Int
    /// The chapter has other entries, so this box also shows its date.
    let isReread: Bool
    var id: UUID { entry.id }
}

/// A chapter's journal entries, newest first: more than one when the chapter was read again.
struct JournalChapterGroup: Identifiable {
    let chapterID: String
    let reference: String
    let entries: [ReflectionEntry]

    var id: String { chapterID }
    var number: Int { ChapterID.parse(chapterID)?.number ?? 0 }
}

struct JournalBookGroup: Identifiable {
    let bookID: String
    let chapters: [JournalChapterGroup]

    var id: String { bookID }
    var entryCount: Int { chapters.reduce(0) { $0 + $1.entries.count } }

    /// The most recently reflected-on book first; within it, chapters by their latest entry.
    static func groups(from reflections: [ReflectionEntry]) -> [JournalBookGroup] {
        let sorted = reflections.sorted { $0.createdAt > $1.createdAt }
        var bookOrder: [String] = []
        var chapterOrder: [String: [String]] = [:]
        var entries: [String: [ReflectionEntry]] = [:]
        for entry in sorted {
            let bookID = ChapterID.parse(entry.chapterID)?.bookID ?? entry.chapterID
            if chapterOrder[bookID] == nil { bookOrder.append(bookID) }
            if entries[entry.chapterID] == nil { chapterOrder[bookID, default: []].append(entry.chapterID) }
            entries[entry.chapterID, default: []].append(entry)
        }
        return bookOrder.map { bookID in
            JournalBookGroup(bookID: bookID, chapters: (chapterOrder[bookID] ?? []).compactMap { chapterID in
                guard let list = entries[chapterID], let first = list.first else { return nil }
                return JournalChapterGroup(chapterID: chapterID, reference: first.chapterReference, entries: list)
            })
        }
    }
}

/// A takeaway on its own line, with a small mark before it.
private struct TakeawayLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            configuration.icon.font(.caption2).foregroundStyle(.tint)
            configuration.title
        }
    }
}

struct JournalDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let entryID: UUID

    @State private var chapter: BibleChapter?
    @State private var isEditing = false

    private var entry: ReflectionEntry? { model.reflections.first { $0.id == entryID } }

    var body: some View {
        if let entry {
            List {
                Section {
                    if let feeling = entry.feelingLabel {
                        // A plain row: a `Label` inside `LabeledContent` left a large empty gap here.
                        HStack(spacing: 8) {
                            Text("Feeling").bold().foregroundStyle(.tint)
                            Spacer()
                            Image(systemName: entry.feelingSymbol ?? "heart.text.square").foregroundStyle(.tint)
                            Text(feeling).foregroundStyle(.secondary)
                        }
                    }
                    if !entry.takeaways.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Key takeaways").bold().foregroundStyle(.tint)
                            // One per line, so each reads on its own.
                            ForEach(entry.takeaways, id: \.self) { takeaway in
                                Label(takeaway, systemImage: "sparkle")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .labelStyle(TakeawayLabelStyle())
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    if let updatedAt = entry.updatedAt {
                        LabeledContent("Edited", value: updatedAt.formatted(date: .abbreviated, time: .shortened))
                    }
                }
                ForEach(entry.answers.filter(\.isAnswered), id: \.questionID) { answer in
                    Section {
                        if let choice = answer.choice {
                            // The picked option, drawn like the selected chip in the reflection.
                            Text(choice)
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(.tint, in: .capsule)
                                .foregroundStyle(.white)
                        }
                        if !answer.text.isEmpty {
                            Text(answer.text)
                        }
                    } header: {
                        // The question, in the palette's colour like the labels above.
                        Text(answer.prompt)
                            .font(.headline)
                            .foregroundStyle(.tint)
                            .textCase(nil)
                    }
                }
            }
            .themedBackground(theme)
            .navigationTitle(entry.chapterReference)
            .toolbar {
                Button("Edit") { isEditing = true }
                    .disabled(chapter == nil)
            }
            .sheet(isPresented: $isEditing) {
                if let chapter {
                    ReflectionView(editing: entry, chapter: chapter, palette: theme.palette)
                }
            }
            .task { chapter = await model.chapter(id: entry.chapterID) }
        } else {
            ContentUnavailableView("Entry not found", systemImage: "book.closed")
        }
    }
}
