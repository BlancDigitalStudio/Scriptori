import ScriptoriKit
import SwiftUI

/// A book on Chapters: one solid square with the book's name and what's in it.
struct BookBox: View {
    let name: String
    /// What it holds, one per line ("2 entries", "2 chapters").
    let lines: [String]
    /// Keeps each book's colour its own.
    let seed: String

    @Environment(\.appTheme) private var theme

    var body: some View {
        let colors = theme.coverColors(seed: seed)
        VStack(alignment: .leading, spacing: 3) {
            Text(name)
                .font(.system(size: 17, weight: .semibold, design: .serif))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .opacity(0.85)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .aspectRatio(1, contentMode: .fit)
        .foregroundStyle(colors.foreground)
        .background(colors.colors[1], in: .rect(cornerRadius: 16, style: .continuous))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A book ID made `Identifiable` for the board grid.
struct BookBoardID: Identifiable, Hashable {
    let id: String
}

/// A grid of boxes: three across for books, four for chapters.
struct BoardGrid<Item: Identifiable, Card: View>: View {
    let items: [Item]
    var columns = 3
    @ViewBuilder let card: (Item) -> Card

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), alignment: .leading, spacing: 10) {
            ForEach(items) { card($0) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

/// "2 entries", "1 chapter".
func countLabel(_ count: Int, _ singular: String, _ plural: String? = nil) -> String {
    "\(count) \(count == 1 ? singular : plural ?? singular + "s")"
}

/// What a chapter's Journal, Notes or Bookmarks shows when it has none.
struct StudyEmptyState: View {
    let section: AppModel.StudySection

    var body: some View {
        switch section {
        case .bookmarks:
            ContentUnavailableView("No saved verses", systemImage: "bookmark",
                                   description: Text("Tap the bookmark beside the note on a verse card, and the verse is pinned here."))
        case .journal:
            ContentUnavailableView("No reflection yet", systemImage: "book.closed",
                                   description: Text("Finish this chapter on Today and reflect to add an entry."))
        case .notes:
            ContentUnavailableView("No notes", systemImage: "note.text",
                                   description: Text("Write a note under any verse card in this chapter and it's collected here."))
        }
    }
}
