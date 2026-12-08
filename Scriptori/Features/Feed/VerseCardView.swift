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

/// The note under today's verses, with the bookmark beside it. It belongs to the feed, not a
/// card, so it stays put while the verses swipe; what it shows follows the card in focus.
struct VerseDock: View {
    /// The focused card; its note is loaded whenever this changes.
    let pageID: Int
    let palette: Palette
    let isMarked: Bool
    /// The reader's note on this card, and notes on its verses written when cards were grouped differently.
    let note: String
    let otherNotes: [(verse: Int, text: String)]
    /// Notes on these verses from earlier times through the chapter, newest first.
    var earlierNotes: [VerseNotes.EarlierNote] = []
    let onNoteChange: (String) -> Void
    let onToggleMark: () -> Void
    /// The dock's height while no note is being typed, so cards can keep their verses clear of it.
    var onRestingHeight: (CGFloat) -> Void = { _ in }

    @State private var noteDraft = ""
    @FocusState private var isEditingNote: Bool
    @State private var isShowingEarlier = false
    /// Top of the keyboard in screen coordinates, so the note can sit just above it.
    @State private var keyboardTop: CGFloat = 0
    /// The note's place on screen before it is lifted.
    @State private var noteBottom: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            if isEditingNote {
                // Any tap off the field closes it.
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { isEditingNote = false }
            }
            VStack(spacing: 10) {
                if !earlierNotes.isEmpty {
                    EarlierNotesThread(notes: earlierNotes, palette: palette, isExpanded: $isShowingEarlier)
                }
                ForEach(otherNotes, id: \.verse) { other in
                    Label {
                        Text(other.text).lineLimit(2).truncationMode(.tail)
                    } icon: {
                        Text("v.\(other.verse)").font(.caption2.weight(.bold)).foregroundStyle(palette.accent)
                    }
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryForeground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(alignment: .center, spacing: 8) {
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
        .onAppear { noteDraft = note }
        .onChange(of: pageID) {
            noteDraft = note
            isShowingEarlier = false
        }
        .onChange(of: note) { _, saved in if !isEditingNote { noteDraft = saved } }
        .onChange(of: isEditingNote) { _, editing in
            if !editing, noteDraft != note { onNoteChange(noteDraft) }
        }
        .onDisappear { if noteDraft != note { onNoteChange(noteDraft) } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
            guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            keyboardTop = frame.minY
        }
    }

    /// How far the note has to rise to clear the keyboard. Zero when it already does.
    private var noteLift: CGFloat {
        guard isEditingNote, keyboardTop > 0 else { return 0 }
        return max(0, noteBottom - keyboardTop + 12)
    }

    /// A note under the verses, like a comment under a post. It grows to a few lines, then
    /// scrolls, and comes back in the reflection next to the verses that were marked.
    private var noteField: some View {
        // The icon stays centred against the box as a note grows to several lines.
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: noteDraft.isEmpty ? "text.bubble" : "text.bubble.fill")
                .foregroundStyle(noteDraft.isEmpty ? palette.secondaryForeground : palette.accent)
            TextField("Add a note…", text: $noteDraft, axis: .vertical)
                .focused($isEditingNote)
                .lineLimit(1...5)
                .font(.subheadline)
                .tint(palette.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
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

/// Notes from earlier times through the chapter, like the comments under a post: folded into
/// one line until tapped, then listed newest first with when each was written.
private struct EarlierNotesThread: View {
    let notes: [VerseNotes.EarlierNote]
    let palette: Palette
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.spring(duration: 0.3)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "clock.arrow.circlepath")
                    Text(isExpanded ? "Hide earlier notes" : notes.count == 1 ? "View 1 earlier note" : "View \(notes.count) earlier notes")
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(palette.secondaryForeground)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if isExpanded {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(notes) { note in
                            comment(note)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 170)
                .fixedSize(horizontal: false, vertical: true)
                .scrollIndicators(.hidden)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private func comment(_ note: VerseNotes.EarlierNote) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Capsule().fill(palette.accent.opacity(0.7)).frame(width: 2.5)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(note.writtenAt, format: .dateTime.month(.abbreviated).day().year())
                    Text("·")
                    Text("v.\(note.verse)").foregroundStyle(palette.accent)
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.secondaryForeground)
                Text(note.text)
                    .font(.footnote)
                    .foregroundStyle(palette.foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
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
