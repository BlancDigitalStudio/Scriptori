import ScriptoriKit
import SwiftUI

/// One chapter's notes in reading order, each with the verse it was written on: the Notes part
/// of a chapter in My Journey.
struct NotesChapterSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let chapterID: String
    @State private var chapter: BibleChapter?

    var body: some View {
        let notes = model.verseNotes.notes(in: chapterID)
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
        .overlay { if notes.isEmpty { StudyEmptyState(section: .notes) } }
        .task(id: chapterID) { chapter = await model.chapter(id: chapterID) }
    }
}
