import ScriptoriKit
import SwiftUI
import UIKit

/// What the "⋯" on a verse card pops out: Listen (and its voice), ambient sound, share, font
/// and verses per card.
struct CardOptions {
    let typeface: Typeface
    let isSpeaking: Bool
    let ambientSound: AmbientSound
    let narration: NarrationMode
    let versesPerCard: Int
    /// Listen cycles Off → Gentle → Conversational → Off. `nil` turns it off.
    let onListen: (NarrationMode?) -> Void
    /// Moves ambient sound on: Off, Soft rain, Waves, Wind, then Off again.
    let onSelectAmbient: (AmbientSound) -> Void
    let onShare: () -> Void
    let onToggleTypeface: () -> Void
    let onCycleVersesPerCard: () -> Void
}

/// One swipe card showing 1–3 verses with inline superscript verse numbers. Only the verses
/// live on the card: the note and the bookmark sit in `VerseDock`, which stays still while
/// cards swipe past. Double-tap marks the card's verses for the end-of-chapter reflection.
struct VerseCardView: View {
    let chapter: BibleChapter
    let verses: [BibleVerse]
    let typeface: Typeface
    let palette: Palette
    var isMarked = false
    var onToggleMark: () -> Void = {}
    var options: CardOptions?
    /// Space kept clear at the bottom for the dock.
    var bottomInset: CGFloat = 170

    @State private var isShowingOptions = false

    private var fontSize: CGFloat {
        Typography.verseSize(forCharacterCount: verses.reduce(0) { $0 + $1.text.count })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VerseText(verses: verses, typeface: typeface, size: fontSize, palette: palette)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            // The reference, and the "⋯" for the card's other actions at the end of the same line.
            HStack(spacing: 8) {
                Text(chapter.reference(for: verses))
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .tracking(1.5)
                if isMarked {
                    Image(systemName: "bookmark.fill")
                        .foregroundStyle(palette.accent)
                        .transition(.scale.combined(with: .opacity))
                }
                Spacer(minLength: 8)
                if let options { optionsButton(options) }
            }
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

    private func optionsButton(_ options: CardOptions) -> some View {
        Button { isShowingOptions = true } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(options.isSpeaking || options.ambientSound != .off ? palette.accent : palette.foreground)
                .frame(width: 40, height: 32)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("More options")
        .accessibilityHint("Listen, voice, ambient sound, share, font and verses per card")
        // A popover even on iPhone, so it opens right at the button.
        .popover(isPresented: $isShowingOptions, attachmentAnchor: .point(.top), arrowEdge: .bottom) {
            CardOptionsList(options: options, accent: palette.accent) { isShowingOptions = false }
                .presentationCompactAdaptation(.popover)
                .presentationBackground(.thickMaterial)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isShowingOptions)
    }
}

/// The card's other actions, one per row with its icon and what it does.
private struct CardOptionsList: View {
    let options: CardOptions
    let accent: Color
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { options.onListen(nextListen) } label: {
                row(listenTitle, isActive: options.isSpeaking) {
                    Image(systemName: options.isSpeaking ? "speaker.wave.2" : "speaker.slash")
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.pulse, isActive: options.isSpeaking)
                }
            }
            .accessibilityLabel(listenTitle)
            .accessibilityHint(nextListen.map { "Switches to the \($0.label.lowercased()) voice" } ?? "Turns listening off")
            Button { options.onSelectAmbient(options.ambientSound.next) } label: {
                row("Ambient sound: \(options.ambientSound.label)", isActive: options.ambientSound != .off) {
                    Image(systemName: options.ambientSound == .off ? "cloud" : options.ambientSound.symbol)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .accessibilityLabel("Ambient sound: \(options.ambientSound.label)")
            .accessibilityHint("Switches to \(options.ambientSound.next.label.lowercased())")
            Button {
                close()
                options.onShare()
            } label: {
                row("Share") { Image(systemName: "square.and.arrow.up") }
            }
            divider
            Button(action: options.onToggleTypeface) {
                row(options.typeface == .serif ? "Switch to sans" : "Switch to serif") {
                    Text("Aa").font(.system(size: 19, weight: .regular, design: options.typeface == .serif ? .default : .serif))
                }
            }
            .accessibilityLabel("Switch to \(options.typeface == .serif ? "sans-serif" : "serif") font")
            Button {
                withAnimation(.spring(duration: 0.35)) { options.onCycleVersesPerCard() }
            } label: {
                row(options.versesPerCard == 1 ? "1 verse per card" : "\(options.versesPerCard) verses per card") {
                    Text("\(options.versesPerCard)")
                        .font(.system(size: 18, weight: .semibold).monospacedDigit())
                        .contentTransition(.numericText())
                }
            }
            .accessibilityLabel("\(options.versesPerCard) verse\(options.versesPerCard == 1 ? "" : "s") per card")
            .accessibilityHint("Changes how many verses each card shows")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .padding(.vertical, 6)
        .frame(width: 270)
        .sensoryFeedback(.selection, trigger: options.versesPerCard)
        .sensoryFeedback(.selection, trigger: options.typeface)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.12))
            .frame(height: 0.5)
            .padding(.vertical, 4)
            .padding(.horizontal, 14)
    }

    /// "Listen: Off", or "Listen: Gentle" / "Listen: Conversational" for the voice in use.
    private var listenTitle: String {
        "Listen: \(options.isSpeaking ? options.narration.label : "Off")"
    }

    /// The state a tap moves Listen to: Off starts Gentle, Gentle moves to Conversational, and
    /// Conversational turns Listen off.
    private var nextListen: NarrationMode? {
        guard options.isSpeaking else { return .gentle }
        return options.narration == .gentle ? .conversational : nil
    }

    /// Every icon is the same colour unless what it controls is on, when it takes the accent.
    private func row<Icon: View>(_ label: String, isActive: Bool = false, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 12) {
            icon()
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(isActive ? accent : Color.primary.opacity(0.75))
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

/// The notes under today's verses, like the comments under a post: every note on these verses
/// (from this time through the chapter and earlier ones) above a box for writing a new one,
/// with the bookmark beside it. It belongs to the feed, not a card, so it stays put while the
/// verses swipe; what it shows follows the card in focus.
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
    let isMarked: Bool
    /// Every note on these verses, newest first.
    let thread: [VerseNotes.Note]
    /// The name on the reader's notes.
    let authorName: String
    let onPost: (_ verse: Int, _ text: String) -> Void
    let onEdit: (VerseNotes.Note, String) -> Void
    let onDelete: (VerseNotes.Note) -> Void
    let onToggleMark: () -> Void
    /// The dock's height while no note is being typed, so cards can keep their verses clear of it.
    var onRestingHeight: (CGFloat) -> Void = { _ in }

    @State private var noteDraft = ""
    /// The verse the text in the box was begun on, so it's posted there even after a swipe.
    @State private var draftVerse: Int?
    /// The note being edited in the box, if any.
    @State private var editing: VerseNotes.Note?
    @State private var deleting: VerseNotes.Note?
    @FocusState private var isEditingNote: Bool
    @State private var isShowingThread = false
    /// Top of the keyboard in screen coordinates, so the note can sit just above it.
    @State private var keyboardTop: CGFloat = 0
    /// The note's place on screen before it is lifted.
    @State private var noteBottom: CGFloat = 0

    private var canSend: Bool { !noteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || editing != nil }

    var body: some View {
        ZStack(alignment: .bottom) {
            if isEditingNote || isShowingThread {
                // Any tap off the field or the open thread closes it.
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture {
                        isEditingNote = false
                        withAnimation(.spring(duration: 0.25)) {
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
                        isTyping: isEditingNote,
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
                    noteField
                    markButton
                }
                .zIndex(1)
            }
            // In line with the verses above: the same 28 in from each side.
            .padding(.horizontal, 24)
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
        .onChange(of: isEditingNote) { _, typing in
            if typing { isShowingThread = false }
        }
        .onChange(of: noteDraft) { _, text in
            if draftVerse == nil, editing == nil, !text.isEmpty { draftVerse = verse }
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
}

/// The notes on a card's verses, like the comments under a post. At rest it's the newest note,
/// cut to two lines. Tapping that note (when it's cut short, or there are older ones), or "View
/// all", opens every note in full in a panel that floats over the verses, so the dock keeps
/// its height and the card behind doesn't move. Each note can be edited or deleted from its menu.
private struct NoteThread: View {
    let notes: [VerseNotes.Note]
    let authorName: String
    let palette: Palette
    let editingID: String?
    /// Something is being typed in the box below. The note steps aside and "View all" drops down
    /// onto the box, in a pill of its own so it stays readable over whatever is behind it.
    let isTyping: Bool
    @Binding var isExpanded: Bool
    let onEdit: (VerseNotes.Note) -> Void
    let onDelete: (VerseNotes.Note) -> Void

    /// The resting note's whole height, which "View all" drops by while typing.
    @State private var restingNoteHeight: CGFloat = 0
    /// The newest note's height as shown (two lines at most) and in full, to tell whether it's
    /// cut short.
    @State private var shownHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0
    private var isCutShort: Bool { fullHeight > shownHeight + 1 }
    /// There's more to see: older notes, or the rest of the one note.
    private var canOpen: Bool { notes.count > 1 || isCutShort }

    var body: some View {
        resting
            .opacity(isExpanded ? 0 : 1)
            .allowsHitTesting(!isExpanded)
            .accessibilityHidden(isExpanded)
            .overlay(alignment: .bottom) {
                if isExpanded {
                    opened.transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
                }
            }
            .animation(.smooth(duration: 0.3), value: isExpanded)
            .animation(.smooth(duration: 0.25), value: isTyping)
    }

    private var resting: some View {
        VStack(alignment: .leading, spacing: 10) {
            if notes.count > 1 {
                header(isOpen: false)
                    // While typing, down to sit just above the box, where the note was.
                    .offset(y: isTyping ? restingNoteHeight + 10 : 0)
            }
            if let newest = notes.first {
                post(newest, lineLimit: 2, measuring: true, onTap: canOpen ? { isExpanded = true } : nil)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { restingNoteHeight = $0 }
                    .opacity(isTyping ? 0 : 1)
                    .allowsHitTesting(!isTyping)
                    .accessibilityHidden(isTyping)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Every note in full, newest first. One note closes on a tap, since it has no "Hide notes".
    private var opened: some View {
        VStack(alignment: .leading, spacing: 10) {
            if notes.count > 1 { header(isOpen: true) }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(notes) { post($0, lineLimit: nil, onTap: notes.count == 1 ? { isExpanded = false } : nil) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 240)
            .fixedSize(horizontal: false, vertical: true)
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // Opaque enough that the verses behind don't show through the notes.
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.regularMaterial)
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.colors[0].opacity(0.75))
            }
        }
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(palette.foreground.opacity(0.12)) }
        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
        // The text lines up with the verses and the box; the panel reaches out around it.
        .padding(.horizontal, -12)
    }

    private func header(isOpen: Bool) -> some View {
        Button { isExpanded.toggle() } label: {
            HStack(spacing: 6) {
                Text(isOpen ? "Hide notes" : "View all \(notes.count) notes")
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(palette.secondaryForeground)
            .contentShape(.rect)
            .background {
                // A pill behind it while typing, reaching out around the text without moving it.
                ZStack {
                    Capsule().fill(.regularMaterial)
                    Capsule().fill(palette.colors[0].opacity(0.75))
                }
                .padding(.horizontal, -12)
                .padding(.vertical, -6)
                .opacity(isTyping && !isOpen ? 1 : 0)
            }
        }
        .buttonStyle(.plain)
    }

    private func post(_ note: VerseNotes.Note, lineLimit: Int?, measuring: Bool = false, onTap: (() -> Void)? = nil) -> some View {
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
                    .background(alignment: .topLeading) {
                        if measuring {
                            // The same text without a limit, unseen, to tell if two lines cut it short.
                            Text(note.text)
                                .font(.footnote)
                                .fixedSize(horizontal: false, vertical: true)
                                .hidden()
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if measuring { shownHeight = $0 } }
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
        .contentShape(.rect)
        .onTapGesture { onTap?() }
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
