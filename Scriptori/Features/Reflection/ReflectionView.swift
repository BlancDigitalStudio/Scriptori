import ScriptoriKit
import SwiftUI

/// End-of-chapter flow: feeling + key takeaway (both required) → guided questions → celebration.
/// Also used to edit a saved entry from the Journal or the Today tab.
struct ReflectionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    enum Mode {
        case new
        case edit
    }

    let chapter: BibleChapter
    let palette: Palette
    private let mode: Mode
    /// Quick notes from checkpoint cards, shown alongside marked verses while writing.
    private let notes: [(throughVerse: Int, text: String)]

    @State private var entry: ReflectionEntry
    @State private var step = 0
    @State private var isSubmitting = false
    @State private var errorText: String?
    @State private var result: CompletionResult?
    @State private var showReread = false
    @FocusState private var isEditing: Bool
    /// A quote or note waiting to be placed at the cursor in an answer's text box.
    @State private var pendingInsert: PendingInsert?

    /// Starts a check-in, picking up an unfinished `draft` for this chapter if there is one.
    /// `resuming` reopens it on the question the reader had reached, instead of the first step.
    init(chapter: BibleChapter, session: ChapterSession, draft: ReflectionEntry?, initialFeeling: String?, palette: Palette, resuming: Bool = false) {
        self.chapter = chapter
        self.palette = palette
        self.mode = .new
        self.notes = session.progress.orderedNotes
        var entry = ReflectionEntry(chapter: chapter, day: session.progress.day, feeling: initialFeeling)
        var startStep = 0
        if let draft, draft.chapterID == chapter.id, draft.day == session.progress.day {
            entry = draft
            if let initialFeeling { entry.feeling = initialFeeling }
            if resuming { startStep = Self.resumeStep(for: entry, in: chapter) }
        }
        entry.highlights = session.progress.markedVerses
        entry.verseNotes = session.progress.verseNotes
        entry.postedNotes = session.progress.postedNotes
        _entry = State(initialValue: entry)
        _step = State(initialValue: startStep)
    }

    /// Where a reader who left mid-check-in picks up: the first question still unanswered once
    /// they had got past the check-in step, otherwise the start.
    private static func resumeStep(for entry: ReflectionEntry, in chapter: BibleChapter) -> Int {
        guard entry.feelingLabel != nil else { return 0 }
        let answered = entry.answers.map { isAnswered($0, in: chapter) }
        guard answered.contains(true) || !entry.takeaways.isEmpty else { return 0 }
        return (answered.firstIndex(of: false) ?? entry.answers.count - 1) + 1
    }

    /// A chip question needs a chip picked; a written question needs some text (whitespace alone
    /// doesn't count).
    private static func isAnswered(_ answer: ReflectionAnswer, in chapter: BibleChapter) -> Bool {
        guard let question = chapter.reflection.questions.first(where: { $0.id == answer.questionID }) else {
            // An older entry whose question is no longer in the guide: any answer will do.
            return answer.isAnswered
        }
        return question.choices.isEmpty
            ? !answer.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            : answer.choice != nil
    }

    init(editing existing: ReflectionEntry, chapter: BibleChapter, palette: Palette) {
        self.chapter = chapter
        self.palette = palette
        self.mode = .edit
        self.notes = []
        _entry = State(initialValue: existing)
    }

    /// A new check-in that isn't being submitted or celebrated on this device.
    private var isLeftBehind: Bool { mode == .new && result == nil && !isSubmitting }

    private var questionCount: Int { entry.answers.count }
    private var totalSteps: Int { questionCount + 1 }
    private var isLastStep: Bool { step == totalSteps - 1 }
    private var highlightedVerses: [BibleVerse] { chapter.verses.filter { entry.highlights.contains($0.number) } }

    var body: some View {
        ZStack {
            PaletteBackground(palette: palette)
            if let result {
                CompletionCelebrationView(result: result, palette: palette) { dismiss() }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                flow
            }
        }
        .foregroundStyle(palette.foreground)
        .interactiveDismissDisabled(isSubmitting || result != nil)
        .presentationDetents([.large])
        .presentationCornerRadius(32)
        // Saved as it changes, not only on close: the sheet can also go away with the app
        // (quit, or re-run from Xcode) or with the screen behind it (the paywall taking over).
        .onChange(of: entry) {
            if mode == .new, result == nil { model.saveReflectionDraft(entry) }
        }
        // The same check-in being filled in on another device: show what was entered there.
        // Without this the sheet would keep its own older copy and save it over the newer one
        // when it closes. This device's own saves come back here unchanged and are ignored.
        .onChange(of: model.reflectionDraft) { _, draft in
            guard mode == .new, result == nil, !isSubmitting, var incoming = draft, incoming.chapterID == entry.chapterID else { return }
            incoming.highlights = entry.highlights
            incoming.verseNotes = entry.verseNotes
            incoming.postedNotes = entry.postedNotes
            var current = entry
            current.updatedAt = incoming.updatedAt
            if incoming != current { entry = incoming }
        }
        // A check-in belongs to the chapter it was opened on. When Today moves on underneath it
        // (another device switched books or finished this chapter), it closes, instead of
        // staying open over a chapter it isn't for. Finishing it here is not that: the
        // celebration is showing by then.
        .onChange(of: model.today?.chapter.id) { _, chapterID in
            if isLeftBehind, chapterID != entry.chapterID { dismiss() }
        }
        .onChange(of: model.today?.session.progress.isCompleted) { _, isCompleted in
            if isLeftBehind, isCompleted == true { dismiss() }
        }
        .onAppear {
            // So that quitting with this sheet open reopens it, on the same question, next launch.
            guard mode == .new else { return }
            model.saveReflectionDraft(entry)
            model.checkInSheetChanged(isOpen: true, chapterID: chapter.id)
        }
        .onDisappear {
            guard mode == .new else { return }
            if result == nil { model.saveReflectionDraft(entry) }
            model.checkInSheetChanged(isOpen: false, chapterID: chapter.id)
        }
        .sheet(isPresented: $showReread) {
            RereadSheet(chapter: chapter, highlights: entry.highlights, palette: palette) { verse in
                insertQuote(verse)
                showReread = false
            }
        }
    }

    private var flow: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                Group {
                    if step == 0 {
                        checkInStep
                    } else {
                        questionStep(index: step - 1)
                    }
                }
                .padding(24)
                .id(step)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
    }

    private var header: some View {
        HStack {
            Button {
                if step > 0 { withAnimation(.snappy) { step -= 1 } } else { dismiss() }
            } label: {
                Image(systemName: step > 0 ? "chevron.left" : "xmark")
                    .font(.headline)
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: .circle)
            }
            .accessibilityLabel(step > 0 ? "Back" : "Close")
            Spacer()
            HStack(spacing: 6) {
                ForEach(0..<totalSteps, id: \.self) { index in
                    Capsule()
                        .fill(palette.foreground.opacity(index <= step ? 0.95 : 0.25))
                        .frame(width: index == step ? 22 : 8, height: 8)
                }
            }
            .animation(.snappy, value: step)
            Spacer()
            Button { showReread = true } label: {
                Image(systemName: "book")
                    .font(.headline)
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: .circle)
            }
            .accessibilityLabel("Re-read \(chapter.reference)")
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }

    // MARK: Step 1 – micro check-in

    private var checkInStep: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                Text(mode == .edit ? "Edit reflection" : "Check in")
                    .font(Typography.display(30))
                Text(mode == .edit ? "\(entry.chapterReference) · \(entry.day.startDate().formatted(date: .abbreviated, time: .omitted))" : "Pick a feeling and a takeaway, then one short question.")
                    .foregroundStyle(palette.secondaryForeground)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("How do you feel?").font(.headline)
                FlowLayout(spacing: 8) {
                    ForEach(feelingOptions, id: \.self) { feeling in
                        Chip(title: feeling, isSelected: entry.feelingLabel?.caseInsensitiveCompare(feeling) == .orderedSame, tint: palette.foreground) {
                            entry.feeling = feeling
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Key takeaway").font(.headline)
                Text("Pick up to 2 themes that stood out.")
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryForeground)
                FlowLayout(spacing: 8) {
                    ForEach(takeawayOptions, id: \.self) { tag in
                        Chip(title: tag, isSelected: entry.takeaways.contains(tag), tint: palette.foreground) {
                            toggleTakeaway(tag)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The chapter's feelings, plus the one saved earlier if it is no longer offered.
    private var feelingOptions: [String] {
        let options = chapter.reflection.feelings
        guard let saved = entry.feelingLabel,
              !options.contains(where: { $0.caseInsensitiveCompare(saved) == .orderedSame }) else { return options }
        return options + [saved]
    }

    /// The chapter's options, plus anything saved earlier that's no longer offered.
    private var takeawayOptions: [String] {
        let options = chapter.reflection.takeawayOptions
        return options + entry.takeaways.filter { !options.contains($0) }
    }

    // MARK: Guided questions

    private func questionStep(index: Int) -> some View {
        let answer = entry.answers[index]
        let choices = chapter.reflection.questions.first { $0.id == answer.questionID }?.choices ?? []
        let cited = chapter.citedVerses(in: answer.prompt)
        return VStack(alignment: .leading, spacing: 20) {
            Text(answer.prompt)
                .font(Typography.display(26))
                .fixedSize(horizontal: false, vertical: true)

            if !cited.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(cited) { verse in
                        Text("\(verse.number)  \(verse.text)")
                            .font(.system(.subheadline, design: .serif))
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.foreground.opacity(0.08), in: .rect(cornerRadius: 16))
                .overlay(alignment: .leading) {
                    Capsule().fill(palette.accent).frame(width: 3).padding(.vertical, 10)
                }
            }

            if !choices.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(choices, id: \.self) { choice in
                        Chip(title: choice, isSelected: entry.answers[index].choice == choice, tint: palette.foreground) {
                            entry.answers[index].choice = entry.answers[index].choice == choice ? nil : choice
                        }
                    }
                }
            }

            // A text editor rather than a text field, so Return starts a new line.
            AnswerEditor(text: $entry.answers[index].text, index: index, pending: $pendingInsert, focus: $isEditing)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 96, maxHeight: 220)
                .overlay(alignment: .topLeading) {
                    if entry.answers[index].text.isEmpty {
                        Text(choices.isEmpty ? "Write a few words…" : "Add a thought (optional)")
                            .foregroundStyle(palette.secondaryForeground)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
                .padding(11)
                .background(palette.foreground.opacity(0.1), in: .rect(cornerRadius: 18))
                .tint(palette.accent)

            notesSection
            memoryAids
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Notes written under verse cards, in reading order.
    private var verseNotes: [(id: String, verse: Int, text: String)] {
        let legacy = entry.verseNotes
            .filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { (id: "v\($0.key)", verse: $0.key, text: $0.value) }
        let posted = entry.postedNotes.map { (id: $0.id.uuidString, verse: $0.verse, text: $0.text) }
        return (legacy + posted).sorted { $0.verse < $1.verse }
    }

    /// Everything the reader jotted while reading: notes under verse cards and on pause cards.
    @ViewBuilder
    private var notesSection: some View {
        if !verseNotes.isEmpty || !notes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Notes").font(.subheadline.weight(.semibold))
                Text("Tap one to add it to your answer.")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryForeground)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(verseNotes, id: \.id) { note in
                            aidCard(label: "Note · v. \(note.verse)", text: note.text, symbol: "text.bubble.fill", lines: 3) { insert(note.text) }
                        }
                        ForEach(notes, id: \.throughVerse) { note in
                            aidCard(label: "Note · to v. \(note.throughVerse)", text: note.text, symbol: "pencil", lines: 3) { insert(note.text) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .padding(.top, 4)
        }
    }

    /// The verses the reader marked while reading, so long chapters are easy to recall.
    @ViewBuilder
    private var memoryAids: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(highlightedVerses.isEmpty ? "Need a reminder?" : "Your highlights")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    showReread = true
                } label: {
                    Label("Re-read", systemImage: "book")
                        .font(.subheadline.weight(.medium))
                }
            }
            if !highlightedVerses.isEmpty {
                Text("Tap one to quote it in your answer.")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryForeground)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(highlightedVerses) { verse in
                            aidCard(label: "v. \(verse.number)", text: verse.text, symbol: "bookmark.fill") { insertQuote(verse) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(.top, 4)
    }

    private func aidCard(label: String, text: String, symbol: String, lines: Int = 4, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Label(label, systemImage: symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                Text(text)
                    .font(.system(.footnote, design: .serif))
                    .lineLimit(lines)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(width: 200, alignment: .topLeading)
            .background(palette.foreground.opacity(0.1), in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 10) {
            if let errorText {
                Text(errorText)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            Button {
                advance()
            } label: {
                if isSubmitting {
                    ProgressView().tint(.black)
                } else {
                    Text(isLastStep ? (mode == .edit ? "Save changes" : "Complete today") : "Continue")
                }
            }
            .buttonStyle(PrimaryButtonStyle(tint: palette.foreground, foreground: palette.onForeground))
            .disabled(!canAdvance || isSubmitting)
            .opacity(canAdvance ? 1 : 0.5)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }

    /// The check-in needs a feeling and a takeaway; each question must be answered before moving on: a chip question needs a chip picked,
    /// a written question needs some text (whitespace alone doesn't count).
    private var canAdvance: Bool {
        if step == 0 { return entry.feelingLabel != nil && !entry.takeaways.isEmpty }
        let index = step - 1
        guard entry.answers.indices.contains(index) else { return false }
        return Self.isAnswered(entry.answers[index], in: chapter) && (!isLastStep || entry.isSubmittable)
    }

    private func toggleTakeaway(_ tag: String) {
        if let index = entry.takeaways.firstIndex(of: tag) {
            entry.takeaways.remove(at: index)
        } else if entry.takeaways.count < 2 {
            entry.takeaways.append(tag)
        } else {
            entry.takeaways = [entry.takeaways[1], tag]
        }
    }

    // MARK: Quoting

    private func insertQuote(_ verse: BibleVerse) {
        insert("\u{201C}\(verse.text)\u{201D} (v. \(verse.number))")
    }

    private func insert(_ text: String) {
        let index = max(step - 1, 0)
        guard entry.answers.indices.contains(index) else { return }
        if step == 0 { withAnimation(.snappy) { step = 1 } }
        // The text box places it on its own line at the cursor (see `AnswerEditor`).
        pendingInsert = PendingInsert(index: index, text: text)
    }

    // MARK: Submit

    private func advance() {
        isEditing = false
        guard isLastStep else {
            withAnimation(.snappy) { step += 1 }
            return
        }
        isSubmitting = true
        errorText = nil
        Task {
            defer { isSubmitting = false }
            if mode == .edit {
                await model.updateReflection(entry)
                dismiss()
                return
            }
            do {
                let completed = try await model.submitReflection(entry)
                withAnimation(.spring(duration: 0.5)) { result = completed }
                if completed == nil { dismiss() }
            } catch let error as CompletionError {
                errorText = switch error {
                case .versesNotFinished: "Finish every verse card first, then come back to reflect."
                case .reflectionIncomplete: "Answer at least one question to complete today."
                case .alreadyCompletedToday: "You've already completed today's chapter."
                }
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}

/// The whole chapter in compact form, for refreshing your memory mid-reflection.
private struct RereadSheet: View {
    let chapter: BibleChapter
    let highlights: [Int]
    let palette: Palette
    let onQuote: (BibleVerse) -> Void

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List(chapter.verses) { verse in
                    let isMarked = highlights.contains(verse.number)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(verse.number)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 22, alignment: .trailing)
                        Text(verse.text)
                            .font(.system(.body, design: .serif))
                        if isMarked {
                            Spacer(minLength: 0)
                            Image(systemName: "bookmark.fill").foregroundStyle(.orange)
                        }
                    }
                    .listRowBackground(isMarked ? palette.accent.opacity(0.14) : nil)
                    .swipeActions(edge: .trailing) {
                        Button("Quote") { onQuote(verse) }.tint(palette.accent)
                    }
                    .id(verse.number)
                }
                .listStyle(.plain)
                .safeAreaInset(edge: .top, spacing: 0) {
                    Text("Swipe left on a verse to quote it")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(.bar)
                }
                .onAppear {
                    if let first = highlights.first { proxy.scrollTo(first, anchor: .top) }
                }
            }
            .navigationTitle(chapter.reference)
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}

/// A quote or note on its way into the answer at `index`.
private struct PendingInsert: Equatable {
    let id = UUID()
    let index: Int
    let text: String
}

/// The answer's text box. Quotes and notes tapped above it go on their own line where the
/// cursor is (iOS 18 and later report it); on older systems they go at the end.
private struct AnswerEditor: View {
    @Binding var text: String
    let index: Int
    @Binding var pending: PendingInsert?
    var focus: FocusState<Bool>.Binding

    var body: some View {
        if #available(iOS 18, *) {
            CursorAwareEditor(text: $text, index: index, pending: $pending, focus: focus)
        } else {
            TextEditor(text: $text)
                .focused(focus)
                .onChange(of: pending, initial: true) { _, request in
                    guard let request, request.index == index else { return }
                    text = AnswerInsertion.insert(request.text, into: text, at: nil).text
                    pending = nil
                }
        }
    }
}

@available(iOS 18, *)
private struct CursorAwareEditor: View {
    @Binding var text: String
    let index: Int
    @Binding var pending: PendingInsert?
    var focus: FocusState<Bool>.Binding
    @State private var selection: TextSelection?

    var body: some View {
        TextEditor(text: $text, selection: $selection)
            .focused(focus)
            .onChange(of: pending, initial: true) { _, request in
                guard let request, request.index == index else { return }
                place(request.text)
                pending = nil
            }
    }

    private func place(_ snippet: String) {
        var offset: Int?
        if let selection, case .selection(let range) = selection.indices, range.upperBound <= text.endIndex {
            offset = text.distance(from: text.startIndex, to: range.upperBound)
        }
        let result = AnswerInsertion.insert(snippet, into: text, at: offset)
        text = result.text
        selection = TextSelection(insertionPoint: text.index(text.startIndex, offsetBy: result.cursor))
    }
}
