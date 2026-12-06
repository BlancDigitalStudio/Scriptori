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

/// The note and the action bar under today's verses. It belongs to the feed, not a card, so it
/// stays put while the verses swipe; what it shows follows the card in focus.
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
    /// Top of the keyboard in screen coordinates, so the note can sit just above it.
    @State private var keyboardTop: CGFloat = 0
    /// The note's place on screen before it is lifted.
    @State private var noteBottom: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            if isEditingNote {
                // Any tap off the field closes it and brings the action bar back.
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { isEditingNote = false }
            }
            VStack(spacing: 14) {
                noteBox
                    .padding(.horizontal, 12)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { noteBottom = $0 }
                    // The feed ignores the keyboard, so only the note rises, and only far enough to clear it.
                    .offset(y: -noteLift)
                    .animation(.easeOut(duration: 0.25), value: noteLift)
                if !isEditingNote {
                    CardActionBar(foreground: palette.foreground, accent: palette.accent, typeface: typeface, isMarked: isMarked, isSpeaking: isSpeaking, ambientSound: ambientSound, versesPerCard: versesPerCard, onToggleMark: onToggleMark, onShare: onShare, onListen: onListen, onSelectAmbient: onSelectAmbient, onToggleTypeface: onToggleTypeface, onCycleVersesPerCard: onCycleVersesPerCard)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                if !isEditingNote { onRestingHeight(height) }
            }
        }
        .onAppear { noteDraft = note }
        .onChange(of: pageID) { noteDraft = note }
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
    private var noteBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(otherNotes, id: \.verse) { other in
                Label {
                    Text(other.text).lineLimit(2).truncationMode(.tail)
                } icon: {
                    Text("v.\(other.verse)").font(.caption2.weight(.bold)).foregroundStyle(palette.accent)
                }
                .font(.footnote)
                .foregroundStyle(palette.secondaryForeground)
            }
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
        .foregroundStyle(palette.foreground)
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

/// The card's actions in one row along the bottom, where the 1–3 picker used to float. The
/// last button shows how many verses each card holds and steps through 1, 2 and 3.
private struct CardActionBar: View {
    let foreground: Color
    let accent: Color
    let typeface: Typeface
    let isMarked: Bool
    let isSpeaking: Bool
    let ambientSound: AmbientSound
    let versesPerCard: Int
    let onToggleMark: () -> Void
    let onShare: () -> Void
    let onListen: () -> Void
    let onSelectAmbient: (AmbientSound) -> Void
    let onToggleTypeface: () -> Void
    let onCycleVersesPerCard: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button {
                withAnimation(.spring(duration: 0.3)) { onToggleMark() }
            } label: {
                item(isMarked ? "Marked" : "Mark") {
                    Image(systemName: isMarked ? "bookmark.fill" : "bookmark")
                        .foregroundStyle(isMarked ? accent : foreground)
                        .symbolEffect(.bounce, value: isMarked)
                }
            }
            .accessibilityLabel(isMarked ? "Unmark these verses" : "Mark these verses for your reflection")
            Button(action: onShare) {
                item("Share") { Image(systemName: "square.and.arrow.up") }
            }
            .accessibilityLabel("Share")
            Button(action: onListen) {
                item(isSpeaking ? "Stop" : "Listen") {
                    Image(systemName: isSpeaking ? "stop.circle.fill" : "speaker.wave.2")
                        .foregroundStyle(isSpeaking ? accent : foreground)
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
                item(ambientSound == .off ? "Ambient" : ambientSound.label) {
                    Image(systemName: ambientSound == .off ? "cloud" : ambientSound.symbol)
                        .foregroundStyle(ambientSound == .off ? foreground : accent)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .accessibilityLabel("Ambient sound: \(ambientSound.label)")
            Button(action: onToggleTypeface) {
                item(typeface == .serif ? "Sans" : "Serif") {
                    Text("Aa").font(.system(size: 18, weight: .semibold, design: typeface == .serif ? .default : .serif))
                }
            }
            .accessibilityLabel("Switch to \(typeface == .serif ? "sans-serif" : "serif") font")
            Button {
                withAnimation(.spring(duration: 0.35)) { onCycleVersesPerCard() }
            } label: {
                item(versesPerCard == 1 ? "Verse" : "Verses") {
                    // Just the number, like "Aa" beside it, with no box around it.
                    Text("\(versesPerCard)")
                        .font(.system(size: 20, weight: .semibold).monospacedDigit())
                        .contentTransition(.numericText())
                }
            }
            .accessibilityLabel("\(versesPerCard) verse\(versesPerCard == 1 ? "" : "s") per card")
            .accessibilityHint("Changes how many verses each card shows")
        }
        .foregroundStyle(foreground)
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: versesPerCard)
    }

    private func item<Icon: View>(_ label: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 4) {
            icon()
                .font(.system(size: 19, weight: .medium))
                .frame(height: 24)
            Text(label)
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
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
