import ScriptoriKit
import SwiftUI

/// Full-screen vertical "bloomscroll" feed for today's chapter:
/// intro card → themes card → main ideas card → verse cards (1–3 verses each, with checkpoints in long
/// chapters) → reflection card.
struct ScriptoriFeedView: View {
    @Environment(AppModel.self) private var model
    @State private var sharePage: VersePage?
    @State private var reflectionStart: CheckInStart?
    /// The check-in sheet was reopened after a quit, so it opens on the question the reader reached.
    @State private var resumingCheckIn = false
    @State private var editingEntry: ReflectionEntry?
    @State private var showBookPicker = false
    /// Height of the note and its buttons under the verses, so cards keep their verses above it.
    @State private var dockHeight: CGFloat = 60

    var body: some View {
        if let today = model.today, let profile = model.profile {
            feed(today: today, profile: profile)
        } else if let reason = model.bookChoice {
            BookChoiceView(reason: reason)
        } else {
            LaunchView()
        }
    }

    private func feed(today: TodayContext, profile: UserProfile) -> some View {
        let session = today.session
        let palette = model.theme.palette
        let prefs = profile.preferences

        return ZStack {
            PaletteBackground(palette: palette)

            CardPager(
                items: session.items,
                focusedID: session.focusedItemID,
                onFocus: { session.focus(on: $0) }
            ) { item in
                card(for: item, today: today, palette: palette, prefs: prefs)
            }
            .ignoresSafeArea(edges: .top)
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: session.focusedItemID)

            VStack(spacing: 0) {
                FeedHeader(
                    reference: today.chapter.reference,
                    progressLabel: today.assignment.progressLabel,
                    progress: session.readFraction,
                    streak: model.displayedStreak,
                    streakStatus: model.streakStatus,
                    foreground: palette.foreground,
                    translation: model.translation,
                    onSelectTranslation: { choice in model.updatePreferences { $0.translation = choice } },
                    onChangeBook: { showBookPicker = true }
                )
                if let banner = model.banner {
                    EncouragementBanner(banner: banner, palette: palette) {
                        withAnimation(.spring(duration: 0.4)) { model.banner = nil }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }
            .animation(.spring(duration: 0.4), value: model.banner)

            // Fixed under the verses: only the verses move when swiping.
            if let page = session.focusedPage {
                dock(for: page, today: today, palette: palette)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(.opacity)
            }
        }
        // Cards are sized to the screen; the checkpoint note keyboard must not resize them.
        .ignoresSafeArea(.keyboard)
        .onChange(of: session.focusedItemID) {
            let page = session.focusedPage
            model.audio.cardChanged(to: page?.verses, reference: page.map { today.chapter.reference(for: $0.verses) })
            if page != nil { model.audio.beginReading() }
        }
        // Reopening the app restores the reader onto the card they left; no focus change fires
        // for that, so the saved soundscape would stay silent until they swiped.
        .onAppear {
            if session.focusedPage != nil { model.audio.beginReading() }
        }
        .onDisappear { model.audio.stopListening() }
        // The app was quit with the check-in sheet open: land back on the reflection and reopen it.
        .task {
            guard reflectionStart == nil, let draft = model.checkInToResume() else { return }
            session.focus(on: FeedItem.reflection.id)
            resumingCheckIn = true
            reflectionStart = draft.feelingLabel.map(CheckInStart.init)
        }
        .sheet(item: $sharePage) { page in
            ShareCardSheet(chapter: today.chapter, verses: page.verses, typeface: prefs.typeface, palette: palette)
        }
        .sheet(item: $reflectionStart) { start in
            ReflectionView(chapter: today.chapter, session: session, draft: model.reflectionDraft, initialFeeling: start.feeling, palette: palette, resuming: resumingCheckIn)
        }
        .sheet(item: $editingEntry) { entry in
            ReflectionView(editing: entry, chapter: today.chapter, palette: palette)
        }
        .sheet(isPresented: $showBookPicker) {
            NavigationStack { ChangeBookScreen() }
        }
    }

    @ViewBuilder
    private func card(for item: FeedItem, today: TodayContext, palette: Palette, prefs: ReadingPreferences) -> some View {
        switch item {
        case .intro:
            ChapterIntroCard(chapter: today.chapter, book: model.book(id: today.chapter.bookID), palette: palette)
        case .themes:
            ChapterThemesCard(chapter: today.chapter, palette: palette)
        case .mainIdeas:
            ChapterMainIdeasCard(chapter: today.chapter, palette: palette)
        case .checkpoint(let checkpoint):
            CheckpointCard(
                chapter: today.chapter,
                checkpoint: checkpoint,
                markedVerses: today.session.markedVerses.filter { checkpoint.range.contains($0.number) },
                palette: palette,
                note: today.session.note(for: checkpoint),
                onNoteChange: { today.session.setNote($0, for: checkpoint) }
            )
        case .verses(let page):
            VerseCardView(
                chapter: today.chapter,
                verses: page.verses,
                typeface: prefs.typeface,
                palette: palette,
                isMarked: today.session.isMarked(page),
                onToggleMark: { today.session.toggleMark(page) },
                options: options(for: page, today: today, prefs: prefs),
                bottomInset: dockHeight + 36
            )
        case .reflection:
            ReflectionPromptCard(
                chapter: today.chapter,
                isCompleted: today.assignment.isCompletedToday,
                streak: model.displayedStreak,
                palette: palette,
                todaysEntry: model.todaysReflection,
                draft: model.reflectionDraft,
                upNext: upNextLabel(today.assignment),
                isBookFinished: today.assignment.isBookFinished,
                onFeelingSelected: {
                    resumingCheckIn = false
                    reflectionStart = CheckInStart(feeling: $0)
                },
                onEdit: { editingEntry = $0 },
                onContinue: { Task { await model.continueToNextChapter() } }
            )
        }
    }

    /// The "⋯" on a verse card: Listen and its voice, ambient sound, share, font and verses per card.
    private func options(for page: VersePage, today: TodayContext, prefs: ReadingPreferences) -> CardOptions {
        let reference = today.chapter.reference(for: page.verses)
        return CardOptions(
            typeface: prefs.typeface,
            // Listen stays on from card to card, so it shows Stop until it's tapped.
            isSpeaking: model.audio.isListening,
            ambientSound: prefs.ambientSound,
            narration: prefs.narration,
            versesPerCard: today.session.versesPerCard,
            onListen: { next in
                guard let next else { return model.audio.stopListening() }
                // Switching voice while listening reads the card again in the new one.
                model.updatePreferences { $0.narration = next }
                model.audio.listen(page.verses, reference: reference)
            },
            onSelectAmbient: { sound in model.updatePreferences { $0.ambientSound = sound } },
            onShare: { sharePage = page },
            onToggleTypeface: { model.updatePreferences { $0.typeface = $0.typeface == .serif ? .sans : .serif } },
            onCycleVersesPerCard: {
                let range = ReadingPreferences.versesPerCardRange
                model.updatePreferences { $0.versesPerCard = $0.versesPerCard >= range.upperBound ? range.lowerBound : $0.versesPerCard + 1 }
            }
        )
    }

    private func dock(for page: VersePage, today: TodayContext, palette: Palette) -> some View {
        let session = today.session
        return VerseDock(
            pageID: page.id,
            verse: page.firstVerse,
            palette: palette,
            isMarked: session.isMarked(page),
            // This time through and every earlier one: what was written on these verses.
            thread: model.verseNotes.thread(in: today.chapter.id, verses: page.firstVerse...page.lastVerse),
            authorName: model.noteAuthorName,
            onPost: { verse, text in Task { await model.postNote(text, verse: verse, in: today.chapter.id) } },
            onEdit: { note, text in Task { await model.editNote(note, text: text) } },
            onDelete: { note in Task { await model.deleteNote(note) } },
            onToggleMark: { session.toggleMark(page) },
            onRestingHeight: { dockHeight = $0 }
        )
    }

    private func upNextLabel(_ assignment: DailyAssignment) -> String? {
        guard let next = assignment.nextChapterID.flatMap(ChapterID.parse),
              let book = model.book(id: next.bookID) else { return nil }
        return "\(book.name) \(next.number)"
    }
}

/// The feeling picked on the last card, which opens the check-in sheet.
private struct CheckInStart: Identifiable {
    let feeling: String
    var id: String { feeling }
}

private struct FeedHeader: View {
    let reference: String
    let progressLabel: String
    let progress: Double
    let streak: Int
    let streakStatus: StreakStatus
    let foreground: Color
    let translation: BibleTranslation
    let onSelectTranslation: (BibleTranslation) -> Void
    let onChangeBook: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: onChangeBook) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(reference)
                                .font(.headline)
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.bold))
                                .opacity(0.7)
                        }
                        Text(progressLabel)
                            .font(.caption)
                            .opacity(0.7)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Change book")
                Spacer()
                if case .repairable(let deadline) = streakStatus {
                    Label {
                        Text(deadline, style: .relative)
                    } icon: {
                        Image(systemName: "bandage.fill")
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.orange.opacity(0.85), in: .capsule)
                    .accessibilityLabel("Streak repair available")
                }
                TranslationMenu(selection: translation, foreground: foreground, onSelect: onSelectTranslation)
                StreakBadge(count: streak, isAtRisk: streakStatus.isAtRisk)
            }
            ProgressRail(progress: progress, foreground: foreground)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }
}

/// Full-screen vertical pager. Each card's position is derived from the focused index and the
/// current height, never from a stored scroll offset, so it can't come to rest between cards
/// after tab switches, sheets, the keyboard or a tap mid-swipe (all of which a paging
/// `ScrollView` could do). Only the focused card and its neighbours are built.
struct CardPager<Card: View>: View {
    let items: [FeedItem]
    let focusedID: String?
    let onFocus: (String) -> Void
    @ViewBuilder let card: (FeedItem) -> Card

    @State private var isDragging = false

    private var currentIndex: Int {
        items.firstIndex { $0.id == focusedID } ?? 0
    }

    /// One card at a time. A swipe up or down swaps it for the next or previous one with a
    /// quick fade: the text stays put under the finger rather than sliding.
    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            let current = currentIndex
            ZStack(alignment: .top) {
                if items.indices.contains(current) {
                    card(items[current])
                        .frame(width: geometry.size.width, height: height)
                        .id(items[current].id)
                        .transition(.opacity)
                }
            }
            .frame(width: geometry.size.width, height: height, alignment: .top)
            .clipped()
            .contentShape(.rect)
            .gesture(drag(height: height, current: current))
            .accessibilityScrollAction { edge in
                switch edge {
                case .bottom: move(to: current + 1)
                case .top: move(to: current - 1)
                default: break
                }
            }
        }
    }

    private func drag(height: CGFloat, current: Int) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard !isDragging, abs(value.translation.height) > abs(value.translation.width) else { return }
                isDragging = true
            }
            .onEnded { value in
                guard isDragging else { return }
                isDragging = false
                let dy = value.translation.height
                let projected = value.predictedEndTranslation.height
                if dy < -height * 0.08 || projected < -height * 0.25 {
                    move(to: current + 1)
                } else if dy > height * 0.08 || projected > height * 0.25 {
                    move(to: current - 1)
                }
            }
    }

    private func move(to index: Int) {
        guard items.indices.contains(index), index != currentIndex else { return }
        withAnimation(.easeInOut(duration: 0.2)) { onFocus(items[index].id) }
    }
}

private struct EncouragementBanner: View {
    let banner: AppModel.Banner
    let palette: Palette
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RippleDrop(size: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(banner.title).font(.subheadline.weight(.bold))
                Text(banner.message)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.caption.weight(.bold))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .foregroundStyle(palette.foreground)
        .padding(14)
        .background(.ultraThinMaterial, in: .rect(cornerRadius: 20))
        .sensoryFeedback(.success, trigger: banner.id)
        .task(id: banner.id) {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { onDismiss() }
        }
    }
}

private struct ProgressRail: View {
    let progress: Double
    let foreground: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(foreground.opacity(0.2))
                Capsule()
                    .fill(foreground.opacity(0.9))
                    .frame(width: proxy.size.width * progress)
            }
        }
        .frame(height: 3)
        .animation(.spring(duration: 0.4), value: progress)
        .accessibilityLabel("Chapter progress")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }
}

extension StreakStatus {
    var isAtRisk: Bool {
        if case .repairable = self { return true }
        return false
    }
}
