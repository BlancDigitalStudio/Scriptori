import ScriptoriKit
import SwiftUI

/// One chapter's notes, from every time through it, newest first like a feed: each with the
/// verse it was written on and a menu to edit or delete it. A box at the bottom writes a new
/// note on a verse picked beside it. The Notes part of a chapter in Journey.
struct NotesChapterSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let chapterID: String

    @State private var chapter: BibleChapter?
    @State private var draft = ""
    @State private var verse = 1
    @State private var editing: VerseNotes.Note?
    @State private var deleting: VerseNotes.Note?
    @FocusState private var isComposing: Bool

    var body: some View {
        let notes = model.verseNotes.notes(in: chapterID)
            .sorted { $0.writtenAt != $1.writtenAt ? $0.writtenAt > $1.writtenAt : $0.verse < $1.verse }
        List {
            ForEach(notes) { note in
                post(note)
                    .listRowSeparatorTint(Color.primary.opacity(0.08))
                    .swipeActions(edge: .trailing) {
                        Button("Delete", systemImage: "trash", role: .destructive) { deleting = note }
                        Button("Edit", systemImage: "pencil") { beginEditing(note) }
                            .tint(theme.tint)
                    }
            }
        }
        .listStyle(.plain)
        .themedBackground(theme)
        .scrollDismissesKeyboard(.interactively)
        .overlay { if notes.isEmpty { StudyEmptyState(section: .notes) } }
        .safeAreaInset(edge: .bottom) {
            if model.canPostNote(in: chapterID) || editing != nil { composer }
        }
        .task(id: chapterID) { chapter = await model.chapter(id: chapterID) }
        .confirmationDialog("Delete this note?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete note", role: .destructive) {
                if let deleting {
                    if editing?.id == deleting.id { cancelEditing() }
                    Task { await model.deleteNote(deleting) }
                }
                deleting = nil
            }
        } message: {
            Text("This can't be undone.")
        }
    }

    // MARK: A note

    private func post(_ note: VerseNotes.Note) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(String(model.noteAuthorName.prefix(1)).uppercased())
                .font(.subheadline.weight(.bold))
                .frame(width: 36, height: 36)
                .background(theme.tint.opacity(0.18), in: .circle)
                .foregroundStyle(theme.tint)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Text(model.noteAuthorName).fontWeight(.semibold).foregroundStyle(.primary)
                    Text("·")
                    Text(NoteTime.short(note.writtenAt))
                    if note.wasEdited { Text("· edited") }
                    Spacer(minLength: 0)
                    menu(for: note)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                Text(note.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let verse = chapter?.verses.first(where: { $0.number == note.verse }) {
                    HStack(alignment: .top, spacing: 10) {
                        Capsule().fill(theme.tint).frame(width: 3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verse.text)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(4)
                            Text("VERSE \(verse.number)")
                                .font(.caption2.weight(.semibold))
                                .tracking(1.2)
                                .foregroundStyle(theme.tint)
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 8)
        .opacity(editing == nil || editing?.id == note.id ? 1 : 0.5)
        .listRowBackground(editing?.id == note.id ? theme.tint.opacity(0.08) : Color.clear)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { beginEditing(note) }
        .accessibilityAction(named: "Delete") { deleting = note }
    }

    private func menu(for note: VerseNotes.Note) -> some View {
        Menu {
            Button { beginEditing(note) } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { deleting = note } label: { Label("Delete", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 30, height: 22)
                .contentShape(.rect)
        }
        .accessibilityLabel("Note options")
    }

    // MARK: Writing

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let editing {
                HStack(spacing: 6) {
                    Image(systemName: "pencil")
                    Text("Editing your note on verse \(editing.verse)")
                    Spacer()
                    Button("Cancel", action: cancelEditing).fontWeight(.semibold)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: 8) {
                if editing == nil { versePicker }
                TextField(editing == nil ? "Write a note…" : "Edit your note…", text: $draft, axis: .vertical)
                    .focused($isComposing)
                    .lineLimit(1...6)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 20))
                Button(action: send) {
                    Image(systemName: editing == nil ? "arrow.up.circle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(canSend ? AnyShapeStyle(theme.tint) : AnyShapeStyle(.tertiary))
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .accessibilityLabel(editing == nil ? "Post note" : "Save note")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.bar)
        .animation(.spring(duration: 0.25), value: editing?.id)
    }

    /// Which verse a new note is written on.
    private var versePicker: some View {
        Menu {
            Picker("Verse", selection: $verse) {
                ForEach(chapter?.verses ?? []) { verse in
                    Text("Verse \(verse.number)").tag(verse.number)
                }
            }
        } label: {
            HStack(spacing: 3) {
                Text("v.\(verse)").monospacedDigit()
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(theme.tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(theme.tint.opacity(0.12), in: .capsule)
        }
        .accessibilityLabel("Verse \(verse)")
        .accessibilityHint("Choose the verse this note is on")
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let editing {
            if text != editing.text { Task { await model.editNote(editing, text: text) } }
        } else {
            let verse = verse
            Task { await model.postNote(text, verse: verse, in: chapterID) }
        }
        // The keyboard goes first: a text view still being typed in can keep its old text.
        isComposing = false
        editing = nil
        clearDraft()
    }

    private func clearDraft() {
        draft = ""
        Task { @MainActor in draft = "" }
    }

    private func beginEditing(_ note: VerseNotes.Note) {
        editing = note
        draft = note.text
        isComposing = true
    }

    private func cancelEditing() {
        isComposing = false
        editing = nil
        clearDraft()
    }
}
