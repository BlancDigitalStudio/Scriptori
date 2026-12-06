import ScriptoriKit
import SwiftUI

/// A book in a My Study collection: one solid square with the book's name and what's in it.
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

/// A chapter in a book: one solid square that just says its number, with a small caption when
/// it needs one (the date, for a chapter journaled more than once).
struct ChapterBox: View {
    let number: Int
    var caption: String?
    let seed: String
    /// Read out in place of the bare number.
    let accessibilityTitle: String

    @Environment(\.appTheme) private var theme

    var body: some View {
        let colors = theme.coverColors(seed: seed)
        VStack(spacing: 2) {
            Text("\(number)")
                .font(.system(size: 30, weight: .semibold, design: .serif))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            if let caption {
                Text(caption).font(.caption2.weight(.medium)).opacity(0.85).lineLimit(1)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .foregroundStyle(colors.foreground)
        .background(colors.colors[1], in: .rect(cornerRadius: 14, style: .continuous))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption.map { "\(accessibilityTitle), \($0)" } ?? accessibilityTitle)
    }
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

/// The empty state shared by the three collections.
struct StudyEmptyState: View {
    let section: AppModel.StudySection

    var body: some View {
        switch section {
        case .bookmarks:
            ContentUnavailableView("No saved verses yet", systemImage: "bookmark",
                                   description: Text("Tap the bookmark on a verse card while you read, and the verse is pinned here."))
        case .journal:
            ContentUnavailableView("Your journal is empty", systemImage: "book.closed",
                                   description: Text("Finish today's chapter and reflect to add your first entry."))
        case .notes:
            ContentUnavailableView("No notes yet", systemImage: "note.text",
                                   description: Text("Write a note under any verse card and it's collected here."))
        }
    }
}
