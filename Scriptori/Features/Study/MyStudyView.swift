import ScriptoriKit
import SwiftUI

/// Where a My Study board leads.
enum StudyRoute: Hashable {
    /// A book's chapter boards in one collection.
    case book(AppModel.StudySection, String)
    /// One chapter's saved verses or notes.
    case chapter(AppModel.StudySection, String)
    case entry(UUID)
    /// The whole chapter, to reread.
    case read(String)
}

/// Bookmarks, Journal and Notes under one tab. Which one shows is picked from the stack that
/// opens over the tab, or from the switcher at the top.
struct MyStudyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    @State private var path = NavigationPath()

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $path) {
            ScrollView {
                Picker("Collection", selection: $model.studySection) {
                    ForEach(AppModel.StudySection.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 4)

                switch model.studySection {
                case .bookmarks: BookmarkBoards()
                case .journal: JournalBoards()
                case .notes: NoteBoards()
                }
            }
            .themedBackground(theme)
            .navigationTitle(model.studySection.title)
            .navigationDestination(for: StudyRoute.self) { destination($0) }
        }
        // Picking another collection from the stack starts it from its boards.
        .onChange(of: model.studySection) { path = NavigationPath() }
    }

    private func latestEntry(in chapterID: String) -> UUID {
        model.reflections.filter { $0.chapterID == chapterID }.max { $0.createdAt < $1.createdAt }?.id ?? UUID()
    }

    @ViewBuilder
    private func destination(_ route: StudyRoute) -> some View {
        switch route {
        case .book(.bookmarks, let bookID): BookmarkChapterBoards(bookID: bookID)
        case .book(.journal, let bookID): JournalChapterBoards(bookID: bookID)
        case .book(.notes, let bookID): NoteChapterBoards(bookID: bookID)
        case .chapter(.bookmarks, let chapterID): BookmarkedChapterView(chapterID: chapterID)
        // Journal chapter boxes open their entry directly; this covers a route to the chapter itself.
        case .chapter(.journal, let chapterID): JournalDetailView(entryID: latestEntry(in: chapterID))
        case .chapter(.notes, let chapterID): NotesChapterView(chapterID: chapterID)
        case .entry(let id): JournalDetailView(entryID: id)
        case .read(let chapterID): ChapterReaderView(chapterID: chapterID)
        }
    }
}
