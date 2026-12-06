import ScriptoriKit
import SwiftUI

/// A chapter's text, to read or reread. Just the verses: no reflection, check-in or streak.
/// The reader picks 1, 2 or 3 verses per card, swiped like the Today feed, or the whole
/// chapter on one scrolling page, and can change the font and the Bible version.
struct ChapterReaderView: View {
    @Environment(AppModel.self) private var model

    let chapterID: String

    @State private var chapter: BibleChapter?
    @State private var didFail = false
    /// 0 shows every verse at once; 1–3 is verses per card.
    @AppStorage("scriptori.rereadVersesPerCard") private var versesPerCard = 0
    @State private var focusedID: String?

    private var typeface: Typeface { model.profile?.preferences.typeface ?? .serif }
    /// Verses of this chapter saved with the bookmark, marked the same way as on the Today cards.
    private var savedVerses: Set<Int> { model.bookmarks.verses(in: chapterID) }

    var body: some View {
        let palette = model.theme.palette
        ZStack {
            PaletteBackground(palette: palette)
            Group {
                if let chapter {
                    if versesPerCard == 0 {
                        allVerses(chapter, palette: palette)
                    } else {
                        cards(chapter, palette: palette)
                    }
                } else if didFail {
                    ContentUnavailableView("Couldn't open this chapter", systemImage: "book.closed")
                } else {
                    ProgressView().tint(palette.foreground)
                }
            }
            .foregroundStyle(palette.foreground)
        }
        .navigationTitle(chapter?.reference ?? "")
        .navigationBarTitleDisplayMode(.inline)
        // An adaptive palette already follows light/dark mode, so the bar does too.
        .toolbarColorScheme(palette.isAdaptive ? nil : (palette.isLight ? .light : .dark), for: .navigationBar)
        .toolbar {
            if chapter != nil {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    typefaceButton(palette: palette)
                    groupingButton(palette: palette)
                    TranslationMenu(selection: model.translation, foreground: palette.foreground) { choice in
                        model.updatePreferences { $0.translation = choice }
                    }
                }
            }
        }
        .task(id: "\(chapterID)|\(model.translation.code)") {
            // Switching version keeps the reader on the same card.
            let anchor = chapter.flatMap { currentPage(in: $0)?.firstVerse }
            chapter = await model.chapter(id: chapterID)
            didFail = chapter == nil
            if let chapter, let anchor, versesPerCard > 0 {
                let pages = pages(for: chapter, size: versesPerCard)
                let index = VersePaginator.pageIndex(containing: anchor, in: pages)
                focusedID = pages.indices.contains(index) ? FeedItem.verses(pages[index]).id : nil
            }
        }
    }

    // MARK: Controls (the same ones Today has)

    private func typefaceButton(palette: Palette) -> some View {
        Button {
            model.updatePreferences { $0.typeface = $0.typeface == .serif ? .sans : .serif }
        } label: {
            Text("Aa").font(.system(size: 17, weight: .semibold, design: typeface == .serif ? .default : .serif))
        }
        .foregroundStyle(palette.foreground)
        .accessibilityLabel("Switch to \(typeface == .serif ? "sans-serif" : "serif") font")
    }

    /// Steps through 1, 2 and 3 verses a card, then the whole chapter on one page.
    private func groupingButton(palette: Palette) -> some View {
        Button {
            let range = ReadingPreferences.versesPerCardRange
            groupingBinding.wrappedValue = versesPerCard == 0 ? range.lowerBound : versesPerCard >= range.upperBound ? 0 : versesPerCard + 1
        } label: {
            Text(versesPerCard == 0 ? "All" : "\(versesPerCard)")
                .font(.system(size: 18, weight: .semibold).monospacedDigit())
                .contentTransition(.numericText())
                .frame(minWidth: 24)
        }
        .foregroundStyle(palette.foreground)
        .sensoryFeedback(.selection, trigger: versesPerCard)
        .accessibilityLabel(versesPerCard == 0 ? "All verses on one page" : "\(versesPerCard) verse\(versesPerCard == 1 ? "" : "s") per card")
        .accessibilityHint("Changes how many verses each card shows")
    }

    /// Switching keeps the reader on the verse they were looking at when cards are involved.
    private var groupingBinding: Binding<Int> {
        Binding(
            get: { versesPerCard },
            set: { newValue in
                guard newValue != versesPerCard, let chapter else { return }
                let anchor = currentPage(in: chapter)?.firstVerse ?? 1
                withAnimation(.spring(duration: 0.35)) {
                    versesPerCard = newValue
                    if newValue > 0 {
                        let pages = pages(for: chapter, size: newValue)
                        let index = VersePaginator.pageIndex(containing: anchor, in: pages)
                        focusedID = pages.indices.contains(index) ? FeedItem.verses(pages[index]).id : nil
                    }
                }
            }
        )
    }

    private func pages(for chapter: BibleChapter, size: Int) -> [VersePage] {
        VersePaginator.pages(for: chapter.verses, versesPerCard: size)
    }

    private func currentPage(in chapter: BibleChapter) -> VersePage? {
        guard versesPerCard > 0 else { return nil }
        return pages(for: chapter, size: versesPerCard).first { FeedItem.verses($0).id == focusedID }
    }

    // MARK: Layouts

    private func cards(_ chapter: BibleChapter, palette: Palette) -> some View {
        let items = pages(for: chapter, size: versesPerCard).map(FeedItem.verses)
        return CardPager(
            items: items,
            focusedID: focusedID ?? items.first?.id,
            onFocus: { focusedID = $0 }
        ) { item in
            if case .verses(let page) = item {
                RereadCard(chapter: chapter, page: page, typeface: typeface, palette: palette, isSaved: page.verses.contains { savedVerses.contains($0.number) })
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: focusedID)
    }

    private func allVerses(_ chapter: BibleChapter, palette: Palette) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(chapter.reference)
                        .font(Typography.display(34))
                    if let title = chapter.title {
                        Text(title)
                            .font(.subheadline)
                            .foregroundStyle(palette.secondaryForeground)
                    }
                }
                .padding(.bottom, 8)

                let saved = savedVerses
                ForEach(chapter.verses) { verse in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(verse.number)")
                            .font(.system(size: 12, weight: .semibold, design: typeface.design).monospacedDigit())
                            .foregroundStyle(palette.accent)
                            .frame(width: 24, alignment: .trailing)
                        Text(verse.text)
                            .font(Typography.verse(20, typeface))
                            .lineSpacing(6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if saved.contains(verse.number) {
                            Image(systemName: "bookmark.fill")
                                .font(.footnote)
                                .foregroundStyle(palette.accent)
                                .accessibilityLabel("Saved")
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
    }
}

/// One card of verses for rereading: the Today card's text, without its mark/share/listen rail.
private struct RereadCard: View {
    let chapter: BibleChapter
    let page: VersePage
    let typeface: Typeface
    let palette: Palette
    var isSaved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VerseText(
                verses: page.verses,
                typeface: typeface,
                size: Typography.verseSize(forCharacterCount: page.verses.reduce(0) { $0 + $1.text.count }),
                palette: palette
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Text(chapter.reference(for: page.verses))
                if isSaved {
                    Image(systemName: "bookmark.fill")
                        .foregroundStyle(palette.accent)
                        .accessibilityLabel("Saved")
                }
            }
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .tracking(1.5)
            .foregroundStyle(palette.secondaryForeground)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.vertical, 40)
    }
}
