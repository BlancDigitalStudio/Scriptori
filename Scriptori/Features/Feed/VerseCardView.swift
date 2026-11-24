import ScriptoriKit
import SwiftUI
import UIKit

/// One swipe card showing 1–3 verses with inline superscript verse numbers.
/// Double-tap (or the bookmark) marks the card's verses for the end-of-chapter reflection.
struct VerseCardView: View {
    let chapter: BibleChapter
    let verses: [BibleVerse]
    let typeface: Typeface
    let palette: Palette
    var isMarked = false
    var isSpeaking = false
    var ambientSound: AmbientSound = .off
    var onToggleMark: () -> Void = {}
    var onShare: () -> Void = {}
    var onListen: () -> Void = {}
    var onSelectAmbient: (AmbientSound) -> Void = { _ in }
    var onToggleTypeface: () -> Void = {}
    /// The reader's note under this card, and notes on its verses written when cards were
    /// grouped differently.
    var note = ""
    var otherNotes: [(verse: Int, text: String)] = []
    var onNoteChange: (String) -> Void = { _ in }

    @State private var noteDraft = ""
    @FocusState private var isEditingNote: Bool
    /// Top of the keyboard in screen coordinates, so the note can sit just above it.
    @State private var keyboardTop: CGFloat = 0
    /// The note's place on screen before it is lifted, and its height while it is not being edited.
    @State private var noteBottom: CGFloat = 0
    @State private var restingNoteHeight: CGFloat = 0

    private var fontSize: CGFloat {
        Typography.verseSize(forCharacterCount: verses.reduce(0) { $0 + $1.text.count })
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if isEditingNote {
                // Any tap off the field (empty space, the verses) closes it and brings the side buttons back.
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { isEditingNote = false }
            }
            VStack(alignment: .leading, spacing: 0) {
                // Verses centred in the space above; the note sits low, clear of the 1–3 picker.
                Spacer(minLength: 0)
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
                .overlay {
                    // Only while typing, so the double-tap that marks a verse stays immediate.
                    if isEditingNote {
                        Color.clear.contentShape(.rect).onTapGesture { isEditingNote = false }
                    }
                }
                Spacer(minLength: 36)

                // Outside the double-tap area, so a tap goes straight into the field.
                noteBox
                    .fixedSize(horizontal: false, vertical: true)
                    .background {
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: NoteMetricsKey.self,
                                value: NoteMetrics(bottom: proxy.frame(in: .global).maxY, height: proxy.size.height)
                            )
                        }
                    }
                    // While typing, the layout keeps the height the note had before the keyboard
                    // appeared, so the verses never move. Extra lines draw upward from the bottom.
                    .frame(
                        minHeight: locksNoteHeight ? restingNoteHeight : nil,
                        maxHeight: locksNoteHeight ? restingNoteHeight : nil,
                        alignment: .bottom
                    )
                    // The feed ignores the keyboard, so only the note rises, and only far enough
                    // to clear it.
                    .offset(y: -noteLift)
                    .animation(.easeOut(duration: 0.25), value: noteLift)
                    .zIndex(1)
            }
            .padding(.trailing, 44)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 28)
            // Keeps text clear of the feed header above and the grouping picker / tab bar below.
            .padding(.top, 150)
            .padding(.bottom, 104)

            CardActionRail(foreground: palette.foreground, accent: palette.accent, typeface: typeface, isMarked: isMarked, isSpeaking: isSpeaking, ambientSound: ambientSound, onToggleMark: onToggleMark, onShare: onShare, onListen: onListen, onSelectAmbient: onSelectAmbient, onToggleTypeface: onToggleTypeface)
                .padding(.trailing, 14)
                .padding(.bottom, 150)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isMarked)
        .accessibilityElement(children: .contain)
        .onAppear { noteDraft = note }
        .onChange(of: note) { _, saved in if !isEditingNote { noteDraft = saved } }
        .onDisappear { if noteDraft != note { onNoteChange(noteDraft) } }
        .onPreferenceChange(NoteMetricsKey.self) { metrics in
            noteBottom = metrics.bottom
            if !isEditingNote { restingNoteHeight = metrics.height }
        }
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

    /// Holds the note's layout still while it is being edited, so growing it can't shift the verses.
    private var locksNoteHeight: Bool { isEditingNote && restingNoteHeight > 0 }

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
            HStack(alignment: .bottom, spacing: 10) {
                Image(systemName: noteDraft.isEmpty ? "text.bubble" : "text.bubble.fill")
                    .foregroundStyle(noteDraft.isEmpty ? palette.secondaryForeground : palette.accent)
                    .padding(.bottom, 2)
                TextField("Add a note…", text: $noteDraft, axis: .vertical)
                    .focused($isEditingNote)
                    .lineLimit(1...5)
                    .font(.subheadline)
                    .tint(palette.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(palette.foreground.opacity(isEditingNote ? 0.16 : 0.1), in: .rect(cornerRadius: 22))
            .onChange(of: isEditingNote) { _, editing in
                if !editing { onNoteChange(noteDraft) }
            }
        }
        .foregroundStyle(palette.foreground)
    }
}

/// Where the note sits, measured before it is lifted over the keyboard.
private struct NoteMetrics: Equatable {
    var bottom: CGFloat = 0
    var height: CGFloat = 0
}

private struct NoteMetricsKey: PreferenceKey {
    static var defaultValue: NoteMetrics { NoteMetrics() }
    static func reduce(value: inout NoteMetrics, nextValue: () -> NoteMetrics) { value = nextValue() }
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

private struct CardActionRail: View {
    let foreground: Color
    let accent: Color
    let typeface: Typeface
    let isMarked: Bool
    let isSpeaking: Bool
    let ambientSound: AmbientSound
    let onToggleMark: () -> Void
    let onShare: () -> Void
    let onListen: () -> Void
    let onSelectAmbient: (AmbientSound) -> Void
    let onToggleTypeface: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            Button {
                withAnimation(.spring(duration: 0.3)) { onToggleMark() }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: isMarked ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(isMarked ? accent : foreground)
                        .symbolEffect(.bounce, value: isMarked)
                    Text(isMarked ? "Marked" : "Mark").font(.caption2)
                }
            }
            .accessibilityLabel(isMarked ? "Unmark these verses" : "Mark these verses for your reflection")
            railButton("square.and.arrow.up", label: "Share", action: onShare)
            Button(action: onListen) {
                VStack(spacing: 4) {
                    Image(systemName: isSpeaking ? "stop.circle.fill" : "speaker.wave.2")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(isSpeaking ? accent : foreground)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.pulse, isActive: isSpeaking)
                    Text(isSpeaking ? "Stop" : "Listen").font(.caption2)
                }
            }
            .accessibilityLabel(isSpeaking ? "Stop reading aloud" : "Listen")
            Menu {
                Picker("Ambient sound", selection: Binding(get: { ambientSound }, set: onSelectAmbient)) {
                    ForEach(AmbientSound.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: ambientSound == .off ? "cloud" : ambientSound.symbol)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(ambientSound == .off ? foreground : accent)
                        .contentTransition(.symbolEffect(.replace))
                    Text(ambientSound == .off ? "Ambient" : ambientSound.label).font(.caption2).lineLimit(1)
                }
            }
            .accessibilityLabel("Ambient sound: \(ambientSound.label)")
            Button(action: onToggleTypeface) {
                VStack(spacing: 4) {
                    Text("Aa")
                        .font(.system(size: 20, weight: .semibold, design: typeface == .serif ? .default : .serif))
                    Text(typeface == .serif ? "Sans" : "Serif").font(.caption2)
                }
            }
            .accessibilityLabel("Switch to \(typeface == .serif ? "sans-serif" : "serif") font")
        }
        .foregroundStyle(foreground)
        .buttonStyle(.plain)
    }

    private func railButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 22, weight: .medium))
                Text(label).font(.caption2)
            }
        }
        .accessibilityLabel(label)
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
