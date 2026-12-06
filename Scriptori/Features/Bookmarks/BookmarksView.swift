import ScriptoriKit
import SwiftUI

/// The saved verses of one chapter, in reading order: the Bookmarks part of a chapter in My Journey.
struct BookmarkedChapterSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let chapterID: String
    @State private var chapter: BibleChapter?

    var body: some View {
        // Read live, so a verse unmarked on Today disappears here too.
        let numbers = model.bookmarks.verses(in: chapterID)
        List {
            if let chapter {
                ForEach(chapter.verses.filter { numbers.contains($0.number) }) { verse in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(verse.number)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                            .monospacedDigit()
                        Text(verse.text).font(.system(.body, design: .serif))
                    }
                    .padding(.vertical, 4)
                }
            } else if !numbers.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .themedBackground(theme)
        .overlay { if numbers.isEmpty { StudyEmptyState(section: .bookmarks) } }
        .task(id: chapterID) { chapter = await model.chapter(id: chapterID) }
    }
}
