import ScriptoriKit
import SwiftUI
import UIKit

/// One swipe card showing 1–3 verses with inline superscript verse numbers. Only the verses
/// live on the card: the note and the action bar sit in `VerseDock`, which stays still while
/// cards swipe past. Double-tap marks the card's verses for the end-of-chapter reflection.
struct VerseCardView: View {
    let chapter: BibleChapter
    let verses: [BibleVerse]
    let typeface: Typeface
    let palette: Palette
    var isMarked = false
    var onToggleMark: () -> Void = {}
    /// Space kept clear at the bottom for the dock.
    var bottomInset: CGFloat = 170

    private var fontSize: CGFloat {
        Typography.verseSize(forCharacterCount: verses.reduce(0) { $0 + $1.text.count })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VerseText(verses: verses, typeface: typeface, size: fontSize, palette: palette)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            HStack(spacing: 8) {
                Text(chapter.reference(for: verses))
                if isMarked {
                    Image(systemName: "bookmark.fill")
                        .foregroundStyle(palette.accent)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .tracking(1.5)
            .foregroundStyle(palette.secondaryForeground)
        }
        .contentShape(.rect)
        .onTapGesture(count: 2) { withAnimation(.spring(duration: 0.3)) { onToggleMark() } }
        // Verses centred in the space between the feed header and the dock.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.top, 150)
        .padding(.bottom, bottomInset)
        .sensoryFeedback(.impact(weight: .light), trigger: isMarked)
        .accessibilityElement(children: .contain)
    }
}

/// The notes under today's verses, like the comments under a post: every note on these verses
/// (from this time through the chapter and earlier ones) above a box for writing a new one,
/// with the bookmark beside it and the rest of the card's actions tucked behind a button that
/// pops them out. It belongs to the feed, not a card, so it stays put while the verses swipe;
/// what it shows follows the card in focus.
///
/// The box always starts empty, so a reader going through a chapter again (the same day after
/// finishing it, or months later) adds new notes rather than writing over old ones. A note in
/// the thread can be edited, which loads it into the box, or deleted.
struct VerseDock: View {
    /// The focused card; a note written in the box is posted when this changes.
    let pageID: Int
    /// The verse a new note is written on: the card's first.
    let verse: Int
    let palette: Palette
    let typeface: Typeface
    let isMarked: Bool
    let isSpeaking: Bool
    let ambientSound: AmbientSound
    let narration: NarrationMode
    let versesPerCard: Int
    /// Every note on these verses, newest first.
    let thread: [VerseNotes.Note]
    /// The name on the reader's notes.
    let authorName: String
    let onPost: (_ verse: Int, _ text: String) -> Void
    let onEdit: (VerseNotes.Note, String) -> Void
    let onDelete: (VerseNotes.Note) -> Void
    let onToggleMark: () -> Void
    let onShare: () -> Void
    /// Listen cycles Off → Gentle → Conversational → Off. `nil` turns it off.
    let onListen: (NarrationMode?) -> Void
    let onSelectAmbient: (AmbientSound) -> Void
    let onToggleTypeface: () -> Void
    let onCycleVersesPerCard: () -> Void
    /// The dock's height while no note is being typed, so cards can keep their verses clear of it.
    var onRestingHeight: (CGFloat) -> Void = { _ in }

    @State private var noteDraft = ""
    /// The verse the text in the box was begun on, so it's posted there even after a swipe.
    @State private var draftVerse: Int?
    /// The note being edited in the box, if any.
    @State private var editing: VerseNotes.Note?
    @State private var deleting: VerseNotes.Note?
    @FocusState private var isEditingNote: Bool
    @State private var isShowingOptions = false
    @State private var isShowingThread = false
    /// Top of the keyboard in screen coordinates, so the note can sit just above it.
    @State private var keyboardTop: CGFloat = 0
    /// The note's place on screen before it is lifted.
    @State private var noteBottom: CGFloat = 0

    private var canSend: Bool { !noteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || editing != nil }

    var body: some View {
        ZStack(alignment: .bottom) {
            if isEditingNote || isShowingOptions || isShowingThread {
                // Any tap off the field, the options or the open thread closes them.
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture {
                        isEditingNote = false
                        withAnimation(.spring(duration: 0.25)) {
                            isShowingOptions = false
                            isShowingThread = false
                        }
                    }
            }
            VStack(spacing: 10) {
                if !thread.isEmpty {
                    NoteThread(
                        notes: thread,
                        authorName: authorName,
                        palette: palette,
                        editingID: editing?.id,
                        isExpanded: $isShowingThread,
                        onEdit: beginEditing,
                        onDelete: { deleting = $0 }
                    )
                }
                if let editing {
                    HStack(spacing: 6) {
                        Image(systemName: "pencil")
                        Text("Editing your note on v.\(editing.verse)")
                        Spacer()
                        Button("Cancel") { cancelEditing() }
                            .fontWeight(.semibold)
                    }
                    .font(.caption)
                    .foregroundStyle(palette.secondaryForeground)
                    .padding(.horizontal, 6)
                    .transition(.opacity)
                }
                HStack(alignment: .center, spacing: 8) {
                    optionsButton
                    noteField
                    markButton
                }
                .zIndex(1)
            }
            .padding(.horizontal, 12)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { noteBottom = $0 }
            // The feed ignores the keyboard, so only the note rises, and only far enough to clear it.
            .offset(y: -noteLift)
            .animation(.easeOut(duration: 0.25), value: noteLift)
            .padding(.horizontal, 4)
            .padding(.bottom, 14)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                if !isEditingNote { onRestingHeight(height) }
            }
        }
        .foregroundStyle(palette.foreground)
        .animation(.spring(duration: 0.3), value: editing?.id)
        .onChange(of: pageID) {
            // Swiped on with something in the box: it's kept, on the card it was written under.
            commitDraft()
            isShowingThread = false
        }
        .onChange(of: noteDraft) { _, text in
            if draftVerse == nil, editing == nil, !text.isEmpty { draftVerse = verse }
        }
        .onChange(of: isEditingNote) { _, focused in
            if focused { withAnimation(.spring(duration: 0.25)) { isShowingOptions = false } }
        }
        .onDisappear { commitDraft() }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
            guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            keyboardTop = frame.minY
        }
        .confirmationDialog("Delete this note?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete note", role: .destructive) {
                if let deleting {
                    if editing?.id == deleting.id { cancelEditing() }
                    onDelete(deleting)
                }
                deleting = nil
            }
        } message: {
            Text("It's removed from this chapter in your Journey too.")
        }
    }

    /// Posts what's in the box (or saves the note being edited), then empties it.
    private func send() {
        let text = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if let editing {
            if text != editing.text { onEdit(editing, text) }
        } else if !text.isEmpty {
            onPost(draftVerse ?? verse, text)
        }
        // The keyboard goes first: a text view still being typed in can keep its old text
        // when it's emptied underneath it (autocorrect puts it back).
        isEditingNote = false
        clearBox()
        withAnimation(.spring(duration: 0.3)) {
            self.editing = nil
            if !text.isEmpty, thread.count > 0 { isShowingThread = true }
        }
    }

    private func clearBox() {
        noteDraft = ""
        draftVerse = nil
        // Once more after the text view has let go, in case it wrote its text back on the way.
        Task { @MainActor in
            noteDraft = ""
            draftVerse = nil
        }
    }

    /// Leaving the card or the feed keeps whatever was written.
    private func commitDraft() {
        let text = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if let editing {
            // An edit emptied by mistake isn't taken as a delete: that has its own button.
            if !text.isEmpty, text != editing.text { onEdit(editing, text) }
        } else if !text.isEmpty {
            onPost(draftVerse ?? verse, text)
        }
        isEditingNote = false
        editing = nil
        clearBox()
    }

    private func beginEditing(_ note: VerseNotes.Note) {
        commitDraft()
        // After the box has finished emptying (see `clearBox`).
        Task { @MainActor in
            editing = note
            noteDraft = note.text
            isEditingNote = true
        }
    }

    private func cancelEditing() {
        isEditingNote = false
        editing = nil
        clearBox()
    }

    /// How far the note has to rise to clear the keyboard. Zero when it already does.
    private var noteLift: CGFloat {
        guard isEditingNote, keyboardTop > 0 else { return 0 }
        return max(0, noteBottom - keyboardTop + 12)
    }

    /// The box for a new note, like the comment box under a post. It grows to a few lines, then
    /// scrolls; the arrow posts it. Notes come back in the reflection next to the verses that
    /// were marked, and in Journey.
    private var noteField: some View {
        // The icon stays centred against the box as a note grows to several lines.
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: editing == nil ? "text.bubble" : "pencil")
                .foregroundStyle(editing == nil ? palette.secondaryForeground : palette.accent)
            TextField(editing == nil ? (thread.isEmpty ? "Add a note…" : "Add another note…") : "Edit your note…", text: $noteDraft, axis: .vertical)
                .focused($isEditingNote)
                .lineLimit(1...5)
                .font(.subheadline)
                .tint(palette.accent)
            if canSend {
                Button(action: send) {
                    Image(systemName: editing == nil ? "arrow.up.circle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(palette.accent)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(editing == nil ? "Post note" : "Save note")
            }
        }
        .animation(.spring(duration: 0.25), value: canSend)
        .padding(.leading, 14)
        .padding(.trailing, canSend ? 6 : 14)
        .padding(.vertical, canSend ? 6 : 10)
        .frame(minHeight: 40)
        .background(palette.foreground.opacity(isEditingNote ? 0.16 : 0.1), in: .rect(cornerRadius: 22))
    }

    private var markButton: some View {
        Button {
            withAnimation(.spring(duration: 0.3)) { onToggleMark() }
        } label: {
            Image(systemName: isMarked ? "bookmark.fill" : "bookmark")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(isMarked ? palette.accent : palette.foreground)
                .symbolEffect(.bounce, value: isMarked)
                .frame(width: 40, height: 40)
                .background(palette.foreground.opacity(0.1), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isMarked ? "Unmark these verses" : "Mark these verses for your reflection")
    }

    private var optionsButton: some View {
        Button {
            isEditingNote = false
            withAnimation(.spring(duration: 0.25)) { isShowingOptions.toggle() }
        } label: {
            Image(systemName: isShowingOptions ? "xmark" : "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isSpeaking || ambientSound != .off ? palette.accent : palette.foreground)
                .frame(width: 40, height: 40)
                .background(palette.foreground.opacity(isShowingOptions ? 0.2 : 0.1), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isShowingOptions ? "Close options" : "More options")
        .accessibilityHint("Listen, ambient sound, share, font and verses per card")
        // Rises out of the button, above the note, without changing the dock's height.
        .overlay(alignment: .bottomLeading) {
            if isShowingOptions {
                DockOptions(
                    palette: palette,
                    typeface: typeface,
                    isSpeaking: isSpeaking,
                    ambientSound: ambientSound,
                    narration: narration,
                    versesPerCard: versesPerCard,
                    onListen: onListen,
                    onSelectAmbient: onSelectAmbient,
                    onShare: {
                        withAnimation(.spring(duration: 0.25)) { isShowingOptions = false }
                        onShare()
                    },
                    onToggleTypeface: onToggleTypeface,
                    onCycleVersesPerCard: onCycleVersesPerCard
                )
                .fixedSize()
                .offset(y: -52)
                .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isShowingOptions)
    }
}

/// The card's other actions, popped out of the dock's options button: one per row, each with
/// its icon and what it does.
private struct DockOptions: View {
    let palette: Palette
    let typeface: Typeface
    let isSpeaking: Bool
    let ambientSound: AmbientSound
    let narration: NarrationMode
    let versesPerCard: Int
    /// Listen cycles Off → Gentle → Conversational → Off. `nil` turns it off.
    let onListen: (NarrationMode?) -> Void
    let onSelectAmbient: (AmbientSound) -> Void
    let onShare: () -> Void
    let onToggleTypeface: () -> Void
    let onCycleVersesPerCard: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Listen: Off, then Gentle, then Conversational, then Off again.
            Button { onListen(nextListen) } label: {
                row(listenTitle, isActive: isSpeaking) {
                    Image(systemName: isSpeaking ? "speaker.wave.2" : "speaker.slash")
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.pulse, isActive: isSpeaking)
                }
            }
            .accessibilityLabel(listenTitle)
            .accessibilityHint(nextListen.map { "Switches to the \($0.label.lowercased()) voice" } ?? "Turns listening off")
            // Ambient sound: Off, Soft rain, Waves, Wind, then Off again.
            Button { onSelectAmbient(ambientSound.next) } label: {
                row("Ambient sound: \(ambientSound.label)", isActive: ambientSound != .off) {
                    Image(systemName: ambientSound == .off ? "cloud" : ambientSound.symbol)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .accessibilityLabel("Ambient sound: \(ambientSound.label)")
            .accessibilityHint("Switches to \(ambientSound.next.label.lowercased())")
            Button(action: onShare) {
                row("Share") { Image(systemName: "square.and.arrow.up") }
            }
            divider
            Button(action: onToggleTypeface) {
                row("Font: \(typeface.label)") {
                    Text("Aa")
                        .font(Typography.verse(17, typeface).weight(.semibold))
                        .fontDesign(typeface.design)
                }
            }
            .accessibilityLabel("Font: \(typeface.label). Switch to \(typeface.next.label)")
            Button {
                withAnimation(.spring(duration: 0.35)) { onCycleVersesPerCard() }
            } label: {
                row(versesPerCard == 1 ? "1 verse per card" : "\(versesPerCard) verses per card") {
                    Text("\(versesPerCard)")
                        .font(.system(size: 18, weight: .semibold).monospacedDigit())
                        .contentTransition(.numericText())
                }
            }
            .accessibilityLabel("\(versesPerCard) verse\(versesPerCard == 1 ? "" : "s") per card")
            .accessibilityHint("Changes how many verses each card shows")
        }
        .buttonStyle(.plain)
        .foregroundStyle(palette.foreground)
        .padding(.vertical, 6)
        .frame(width: 220)
        .background {
            // Opaque enough that the verses behind don't show through the labels.
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.regularMaterial)
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.colors[0].opacity(0.75))
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(palette.foreground.opacity(0.12))
        }
        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
        .sensoryFeedback(.selection, trigger: versesPerCard)
        .sensoryFeedback(.selection, trigger: typeface)
    }

    private var divider: some View {
        Rectangle()
            .fill(palette.foreground.opacity(0.12))
            .frame(height: 0.5)
            .padding(.vertical, 4)
            .padding(.horizontal, 14)
    }

    /// "Listen: Off", or "Listen: Gentle" / "Listen: Conversational" for the voice in use.
    private var listenTitle: String {
        "Listen: \(isSpeaking ? narration.label : "Off")"
    }

    /// The state a tap moves Listen to: Off starts Gentle, Gentle moves to Conversational, and
    /// Conversational turns Listen off.
    private var nextListen: NarrationMode? {
        guard isSpeaking else { return .gentle }
        return narration == .gentle ? .conversational : nil
    }

    /// Every icon is the same colour unless what it controls is on, when it takes the accent.
    private func row<Icon: View>(_ label: String, isActive: Bool = false, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 12) {
            icon()
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(isActive ? palette.accent : palette.foreground.opacity(0.75))
                .frame(width: 26, height: 24)
            Text(label)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(.rect)
    }
}

/// The notes on a card's verses, like the comments under a post: the newest shows in full,
/// the rest fold behind "View all", and each can be edited or deleted from its menu.
private struct NoteThread: View {
    let notes: [VerseNotes.Note]
    let authorName: String
    let palette: Palette
    let editingID: String?
    @Binding var isExpanded: Bool
    let onEdit: (VerseNotes.Note) -> Void
    let onDelete: (VerseNotes.Note) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if notes.count > 1 {
                Button {
                    withAnimation(.spring(duration: 0.3)) { isExpanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text(isExpanded ? "Hide notes" : "View all \(notes.count) notes")
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.secondaryForeground)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if isExpanded {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(notes) { post($0, lineLimit: nil) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 240)
                .fixedSize(horizontal: false, vertical: true)
                .scrollIndicators(.hidden)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if let newest = notes.first {
                post(newest, lineLimit: 2)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private func post(_ note: VerseNotes.Note, lineLimit: Int?) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(String(authorName.prefix(1)).uppercased())
                .font(.caption.weight(.bold))
                .frame(width: 28, height: 28)
                .background(palette.accent.opacity(0.85), in: .circle)
                .foregroundStyle(palette.colors[0])
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(authorName).fontWeight(.bold).foregroundStyle(palette.foreground)
                    Text("v.\(note.verse)").foregroundStyle(palette.accent)
                    Text("·")
                    Text(NoteTime.short(note.writtenAt))
                    if note.wasEdited { Text("· edited") }
                    if !note.isLive { Text("· earlier reading") }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.secondaryForeground)
                .lineLimit(1)
                Text(note.text)
                    .font(.footnote)
                    .foregroundStyle(palette.foreground)
                    .lineLimit(lineLimit)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Menu {
                Button { onEdit(note) } label: { Label("Edit", systemImage: "pencil") }
                Button(role: .destructive) { onDelete(note) } label: { Label("Delete", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.secondaryForeground)
                    .frame(width: 28, height: 28)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Note options")
        }
        .opacity(editingID == nil || editingID == note.id ? 1 : 0.5)
        .contextMenu {
            Button { onEdit(note) } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { onDelete(note) } label: { Label("Delete", systemImage: "trash") }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(authorName), verse \(note.verse), \(NoteTime.short(note.writtenAt)): \(note.text)")
        .accessibilityAction(named: "Edit") { onEdit(note) }
        .accessibilityAction(named: "Delete") { onDelete(note) }
    }
}

/// Verse text that shrinks to fit when 3 long verses share a small screen.
struct VerseText: View {
    let verses: [BibleVerse]
    let typeface: Typeface
    let size: CGFloat
    let palette: Palette

    var body: some View {
        Text(attributed)
            .font(Typography.verse(size, typeface))
            // The app is set in the serif; Sans must override it.
            .fontDesign(typeface.design)
            .lineSpacing(size * 0.32)
            .minimumScaleFactor(0.6)
            .foregroundStyle(palette.foreground)
            .contentTransition(.opacity)
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        for (index, verse) in verses.enumerated() {
            if verses.count > 1 || verse.number > 1 {
                var number = AttributedString("\(verse.number)\u{2009}")
                number.font = .system(size: size * 0.45, weight: .semibold, design: typeface.design)
                number.baselineOffset = size * 0.38
                number.foregroundColor = palette.accent
                result += number
            }
            result += AttributedString(verse.text)
            if index < verses.count - 1 { result += AttributedString(" ") }
        }
        return result
    }
}

/// Floating 1–3 "verses per card" control.
struct VerseGroupingPicker: View {
    let selection: Int
    let foreground: Color
    let onSelect: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "text.line.first.and.arrowtriangle.forward")
                .font(.caption)
                .padding(.horizontal, 6)
                .opacity(0.7)
            ForEach(ReadingPreferences.versesPerCardRange, id: \.self) { count in
                Button { onSelect(count) } label: {
                    Text("\(count)")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 32, height: 32)
                        .background {
                            if selection == count {
                                Circle().fill(foreground).matchedGeometryEffect(id: "selection", in: namespace)
                            }
                        }
                        .foregroundStyle(selection == count ? Color.black : foreground)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(count) verse\(count == 1 ? "" : "s") per card")
                .accessibilityAddTraits(selection == count ? .isSelected : [])
            }
        }
        .padding(4)
        .foregroundStyle(foreground)
        .background(.ultraThinMaterial, in: .capsule)
        .sensoryFeedback(.selection, trigger: selection)
    }

    @Namespace private var namespace
}
