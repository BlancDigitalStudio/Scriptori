import ScriptoriKit
import SwiftUI
import UIKit

struct ChapterIntroCard: View {
    let chapter: BibleChapter
    let book: BibleBook?
    let palette: Palette

    /// The sentence under the title: the study guide's, else the book's own blurb.
    private var summary: String? {
        if let intro = chapter.intro, !intro.isEmpty { return intro }
        return book.flatMap { $0.blurb.isEmpty ? nil : $0.blurb }
    }

    /// The chapter's themes, as short chips (a book's own themes for a chapter with no study guide).
    private var chips: [String] {
        let themes = chapter.reflection.themes.map(\.title)
        return themes.isEmpty ? Array((book?.themes ?? []).prefix(ReflectionGuide.maxThemes)) : themes
    }

    /// A verse to give a taste of the chapter: its first theme's verse, else the first verse.
    private var sample: BibleVerse? {
        let number = chapter.reflection.themes.first(where: { $0.keyVerse != nil })?.keyVerse
        return chapter.verses.first { $0.number == number } ?? chapter.verses.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer(minLength: 0)
            Text("TODAY'S CHAPTER")
                .font(.caption.weight(.semibold))
                .tracking(2)
                .foregroundStyle(palette.secondaryForeground)
            VStack(alignment: .leading, spacing: 6) {
                Text(chapter.reference)
                    .font(Typography.title(44))
                    .minimumScaleFactor(0.7)
                    .lineLimit(2)
                if let book {
                    Text("\(book.testament.label) · \(book.category)")
                        .foregroundStyle(palette.secondaryForeground)
                }
                HStack(spacing: 16) {
                    if let book {
                        Label("\(book.chapterCount) chapter\(book.chapterCount == 1 ? "" : "s")", systemImage: "book.pages")
                    }
                    Label("\(chapter.verses.count) verses", systemImage: "text.alignleft")
                    Label(chapter.translation, systemImage: "book")
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(palette.secondaryForeground)
                .padding(.top, 2)
            }
            if let summary {
                Text(summary)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !chips.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(chips, id: \.self) { title in
                        Text(title)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(palette.foreground.opacity(0.12), in: .capsule)
                    }
                }
            }
            if let sample {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\u{201C}\(sample.text)\u{201D}")
                        .font(.body)
                        .lineLimit(4)
                    Text(chapter.reference(for: [sample]))
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .tracking(1.2)
                        .foregroundStyle(palette.secondaryForeground)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.foreground.opacity(0.1), in: .rect(cornerRadius: 20))
            }
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(palette.foreground)
                    .phaseAnimator([false, true]) { chevron, raised in
                        chevron
                            .opacity(raised ? 1 : 0.3)
                            .scaleEffect(raised ? 1.15 : 0.9)
                            .offset(y: raised ? -8 : 0)
                    } animation: { _ in .easeInOut(duration: 0.8) }
                Text("Swipe up to begin")
                    .font(.subheadline.weight(.medium))
            }
            .foregroundStyle(palette.secondaryForeground)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 80)
        }
        .foregroundStyle(palette.foreground)
        .padding(.horizontal, 28)
        .padding(.top, 100)
    }
}

/// Second card: the (at most three) big ideas to watch for before reading, each with the
/// verse it is about. A theme without a description is just its title; a theme about a verse
/// an earlier theme already quotes only points at the verse.
struct ChapterThemesCard: View {
    let chapter: BibleChapter
    let palette: Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                Text("IN THIS CHAPTER")
                    .font(.caption.weight(.semibold))
                    .tracking(2)
                    .foregroundStyle(palette.secondaryForeground)
                Text("Watch for these themes")
                    .font(Typography.title(30))
            }
            VStack(alignment: .leading, spacing: 18) {
                ForEach(chapter.reflection.themeRows) { row in
                    HStack(alignment: .top, spacing: 16) {
                        Image(systemName: row.theme.symbol)
                            .font(.title2)
                            .foregroundStyle(palette.accent)
                            .frame(width: 48, height: 48)
                            .background(palette.foreground.opacity(0.1), in: .circle)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(row.theme.title).font(.headline)
                                if let verse = row.verse {
                                    Text("v. \(verse)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.secondaryForeground)
                                }
                            }
                            if row.showsSummary, let summary = row.theme.summary {
                                Text(summary)
                                    .font(.subheadline)
                                    .foregroundStyle(palette.secondaryForeground)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Spacer()
            HStack {
                Spacer()
                Text("Swipe up to read")
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryForeground)
                Spacer()
            }
            .padding(.bottom, 80)
        }
        .foregroundStyle(palette.foreground)
        .padding(.horizontal, 28)
        .padding(.top, 100)
    }
}

/// Third card: what the chapter is mainly saying, in the study guide's own words.
struct ChapterMainIdeasCard: View {
    let chapter: BibleChapter
    let palette: Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                Text("MAIN IDEAS")
                    .font(.caption.weight(.semibold))
                    .tracking(2)
                    .foregroundStyle(palette.secondaryForeground)
                Text("What \(chapter.reference) says")
                    .font(Typography.title(30))
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(chapter.mainIdeas.enumerated()), id: \.offset) { index, idea in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text("\(index + 1)")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.onForeground)
                            .frame(width: 28, height: 28)
                            .background(palette.accent, in: .circle)
                        Text(idea)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Spacer()
            HStack {
                Spacer()
                Text("Swipe up to read")
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryForeground)
                Spacer()
            }
            .padding(.bottom, 80)
        }
        .foregroundStyle(palette.foreground)
        .padding(.horizontal, 28)
        .padding(.top, 100)
    }
}

/// Pause card in long chapters: recaps the stretch just read and offers a quick note,
/// so there's something to come back to when it's time to reflect.
struct CheckpointCard: View {
    let chapter: BibleChapter
    let checkpoint: Checkpoint
    let markedVerses: [BibleVerse]
    let palette: Palette
    let note: String
    let onNoteChange: (String) -> Void

    @State private var draft = ""
    @FocusState private var isEditing: Bool
    /// Top of the keyboard in screen coordinates, and the bottom of the note box within the card
    /// (the card fills the screen from its top edge, so the two compare directly).
    @State private var keyboardTop: CGFloat = 0
    @State private var boxBottom: CGFloat = 0

    /// How far the card has to rise for the note box to clear the keyboard: none while it
    /// already does, a little more as the note grows. Never so far that the title leaves the screen.
    private var lift: CGFloat {
        guard isEditing, keyboardTop > 0 else { return 0 }
        return min(max(0, boxBottom - keyboardTop + 16), 120)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                Label("PAUSE & RECAP", systemImage: "pause.circle")
                    .font(.caption.weight(.semibold))
                    .tracking(2)
                    .foregroundStyle(palette.secondaryForeground)
                Text("So far: verses \(checkpoint.fromVerse)–\(checkpoint.throughVerse)")
                    .font(Typography.display(28))
            }
            if markedVerses.isEmpty {
                Text("Nothing marked in this stretch. Tap the bookmark on any card to save a verse for your reflection.")
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryForeground)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("You marked").font(.subheadline.weight(.semibold))
                    ForEach(markedVerses.prefix(3)) { verse in
                        Text("\(verse.number)  \(verse.text)")
                            .font(.system(.subheadline, design: .serif))
                            .lineLimit(2)
                    }
                    if markedVerses.count > 3 {
                        Text("+ \(markedVerses.count - 3) more")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryForeground)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("In a few words, what's happening?").font(.subheadline.weight(.semibold))
                // Wraps onto new lines as it's typed, up to a few, then scrolls.
                TextField("Optional note for later", text: $draft, axis: .vertical)
                    .focused($isEditing)
                    .lineLimit(1...5)
                    .padding(14)
                    .background(palette.foreground.opacity(0.1), in: .rect(cornerRadius: 16))
                    .tint(palette.accent)
                    .onChange(of: isEditing) { _, editing in
                        if !editing { onNoteChange(draft) }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("checkpointCard")).maxY } action: { boxBottom = $0 }
            }
            Spacer()
            HStack {
                Spacer()
                Text("Swipe up to keep reading")
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryForeground)
                Spacer()
            }
            .padding(.bottom, 80)
        }
        .foregroundStyle(palette.foreground)
        .contentShape(.rect)
        // Return starts a new line, so a tap anywhere off the field closes the keyboard.
        .onTapGesture { isEditing = false }
        .padding(.horizontal, 28)
        .padding(.top, 100)
        // Measured before the card is lifted, so the lift can't feed back into itself.
        .coordinateSpace(name: "checkpointCard")
        // The feed ignores the keyboard so card heights never change; lift this card instead.
        .offset(y: -lift)
        .animation(.snappy, value: lift)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
            guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            keyboardTop = frame.minY
        }
        .onAppear { draft = note }
        .onDisappear { if draft != note { onNoteChange(draft) } }
    }
}

/// Final card in the feed: a one-tap feeling check-in that opens the guided reflection.
struct ReflectionPromptCard: View {
    let chapter: BibleChapter
    let isCompleted: Bool
    let streak: Int
    let palette: Palette
    var todaysEntry: ReflectionEntry?
    /// An unfinished check-in, whose picks are shown so the reader can carry on.
    var draft: ReflectionEntry?
    /// e.g. "Philippians 3", shown once today is complete.
    var upNext: String?
    var isBookFinished = false
    let onFeelingSelected: (String) -> Void
    var onEdit: (ReflectionEntry) -> Void = { _ in }
    /// Reads the next chapter today. Offered small: one chapter a day is the point.
    var onContinue: () -> Void = {}

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            if isCompleted {
                completed
            } else {
                checkIn
            }
            Spacer()
        }
        .foregroundStyle(palette.foreground)
        .padding(.horizontal, 28)
        .multilineTextAlignment(.center)
    }

    private var checkIn: some View {
        VStack(spacing: 24) {
            Image(systemName: "sparkles")
                .font(.system(size: 36))
                .foregroundStyle(palette.accent)
            Text("You finished \(chapter.reference)")
                .font(Typography.display(30))
            Text("How are you feeling after today's reading?")
                .font(.body)
                .foregroundStyle(palette.secondaryForeground)
            FlowLayout(spacing: 10) {
                ForEach(chapter.reflection.feelings, id: \.self) { feeling in
                    let isSelected = draft?.feelingLabel?.caseInsensitiveCompare(feeling) == .orderedSame
                    Button { onFeelingSelected(feeling) } label: {
                        HStack(spacing: 6) {
                            if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(palette.accent) }
                            Text(feeling).font(.subheadline.weight(isSelected ? .bold : .medium))
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(palette.foreground.opacity(isSelected ? 0.28 : 0.1), in: .capsule)
                        .overlay {
                            if isSelected { Capsule().strokeBorder(palette.accent, lineWidth: 2) }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .frame(maxWidth: .infinity)
            if let draft, let feeling = draft.feelingLabel {
                draftSummary(draft, feeling: feeling)
            } else {
                Text("Reflect to complete today and grow your streak")
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryForeground)
            }
        }
    }

    private func draftSummary(_ draft: ReflectionEntry, feeling: String) -> some View {
        VStack(spacing: 12) {
            if !draft.takeaways.isEmpty {
                Text(draft.takeaways.joined(separator: " · "))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(palette.secondaryForeground)
            }
            if let answer = draft.answers.first(where: { !$0.text.isEmpty }) {
                Text(answer.text)
                    .font(.system(.footnote, design: .serif))
                    .lineLimit(2)
                    .foregroundStyle(palette.secondaryForeground)
            }
            Button("Continue your reflection", systemImage: "arrow.right") { onFeelingSelected(feeling) }
                .buttonStyle(PrimaryButtonStyle(tint: palette.foreground, foreground: palette.onForeground))
        }
    }

    private var completed: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 54))
                .foregroundStyle(palette.accent)
                .symbolEffect(.bounce, value: isCompleted)
            Text("Today is complete")
                .font(Typography.display(30))
            StreakBadge(count: streak)
            if let todaysEntry {
                entryPreview(todaysEntry)
            }
            if isBookFinished {
                // Not a button: the next book is chosen tomorrow, when this book is no longer on screen.
                Text("Choose your next book tomorrow.")
                    .font(.body)
                    .foregroundStyle(palette.secondaryForeground)
            } else if let upNext {
                Text("Up next tomorrow: \(upNext)")
                    .font(.body)
                    .foregroundStyle(palette.secondaryForeground)
                Button("Read it now", action: onContinue)
                    .font(.footnote)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .tint(palette.foreground)
            } else {
                Text("A new chapter blooms tomorrow. Your reflection is saved in your Journal.")
                    .font(.body)
                    .foregroundStyle(palette.secondaryForeground)
            }
        }
    }

    private func entryPreview(_ entry: ReflectionEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if let feeling = entry.feelingLabel {
                    Label(feeling, systemImage: entry.feelingSymbol ?? "heart.text.square")
                        .font(.subheadline.weight(.semibold))
                }
                Spacer()
                Button("Edit", systemImage: "pencil") { onEdit(entry) }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.accent)
            }
            if !entry.takeaways.isEmpty {
                Text(entry.takeaways.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryForeground)
            }
            if let firstAnswer = entry.answers.first(where: { !$0.text.isEmpty }) {
                Text(firstAnswer.text)
                    .font(.system(.subheadline, design: .serif))
                    .lineLimit(2)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.foreground.opacity(0.1), in: .rect(cornerRadius: 20))
    }
}
