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

/// The note under today's verses, with the bookmark beside it and the rest of the card's
/// actions tucked behind a button that pops them out. It belongs to the feed, not a card, so
/// it stays put while the verses swipe; what it shows follows the card in focus.
struct VerseDock: View {
    /// The focused card; its note is loaded whenever this changes.
    let pageID: Int
    let palette: Palette
    let typeface: Typeface
    let isMarked: Bool
    let isSpeaking: Bool
    let ambientSound: AmbientSound
    let versesPerCard: Int
    /// The reader's note on this card, and notes on its verses written when cards were grouped differently.
    let note: String
    let otherNotes: [(verse: Int, text: String)]
    /// Notes on these verses from earlier times through the chapter, newest first.
    var earlierNotes: [VerseNotes.EarlierNote] = []
    let onNoteChange: (String) -> Void
    let onToggleMark: () -> Void
    let onShare: () -> Void
    let onListen: () -> Void
    let onSelectAmbient: (AmbientSound) -> Void
    let onToggleTypeface: () -> Void
    let onCycleVersesPerCard: () -> Void
    /// The dock's height while no note is being typed, so cards can keep their verses clear of it.
    var onRestingHeight: (CGFloat) -> Void = { _ in }

    @State private var noteDraft = ""
    @FocusState private var isEditingNote: Bool
    @State private var isShowingOptions = false
    @State private var isShowingEarlier = false
    /// Top of the keyboard in screen coordinates, so the note can sit just above it.
    @State private var keyboardTop: CGFloat = 0
    /// The note's place on screen before it is lifted.
    @State private var noteBottom: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            if isEditingNote || isShowingOptions {
                // Any tap off the field or the options closes them.
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture {
                        isEditingNote = false
                        withAnimation(.spring(duration: 0.25)) { isShowingOptions = false }
                    }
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
        .onAppear { noteDraft = note }
        .onChange(of: pageID) {
            noteDraft = note
            isShowingEarlier = false
        }
        .onChange(of: note) { _, saved in if !isEditingNote { noteDraft = saved } }
        .onChange(of: isEditingNote) { _, editing in
            if editing { withAnimation(.spring(duration: 0.25)) { isShowingOptions = false } }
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
    let versesPerCard: Int
    let onListen: () -> Void
    let onSelectAmbient: (AmbientSound) -> Void
    let onShare: () -> Void
    let onToggleTypeface: () -> Void
    let onCycleVersesPerCard: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onListen) {
                row(isSpeaking ? "Stop listening" : "Listen") {
                    Image(systemName: isSpeaking ? "stop.circle.fill" : "speaker.wave.2")
                        .foregroundStyle(isSpeaking ? palette.accent : palette.foreground)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.pulse, isActive: isSpeaking)
                }
            }
            .accessibilityLabel(isSpeaking ? "Stop reading aloud" : "Listen")
            Menu {
                Picker("Ambient sound", selection: Binding(get: { ambientSound }, set: onSelectAmbient)) {
                    ForEach(AmbientSound.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                }
            } label: {
                row(ambientSound == .off ? "Ambient sound" : ambientSound.label) {
                    Image(systemName: ambientSound == .off ? "cloud" : ambientSound.symbol)
                        .foregroundStyle(ambientSound == .off ? palette.foreground : palette.accent)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .accessibilityLabel("Ambient sound: \(ambientSound.label)")
            Button(action: onShare) {
                row("Share") { Image(systemName: "square.and.arrow.up") }
            }
            divider
            Button(action: onToggleTypeface) {
                row(typeface == .serif ? "Switch to sans" : "Switch to serif") {
                    Text("Aa").font(.system(size: 17, weight: .semibold, design: typeface == .serif ? .default : .serif))
                }
            }
            .accessibilityLabel("Switch to \(typeface == .serif ? "sans-serif" : "serif") font")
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

    private func row<Icon: View>(_ label: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 12) {
            icon()
                .font(.system(size: 17, weight: .medium))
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
