import ScriptoriKit
import SwiftUI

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
