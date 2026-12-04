import Foundation

public protocol BibleContentProviding: Sendable {
    var books: [BibleBook] { get }
    func chapter(bookID: String, number: Int, translation: BibleTranslation) async throws -> BibleChapter
}

public extension BibleContentProviding {
    func book(id: String) -> BibleBook? {
        books.first { $0.id == id }
    }

    func chapter(bookID: String, number: Int) async throws -> BibleChapter {
        try await chapter(bookID: bookID, number: number, translation: .default)
    }

    func chapter(id: String, translation: BibleTranslation = .default) async throws -> BibleChapter {
        guard let parsed = ChapterID.parse(id) else { throw ContentError.chapterNotFound(id) }
        return try await chapter(bookID: parsed.bookID, number: parsed.number, translation: translation)
    }
}

public enum ContentError: Error, Sendable {
    case missingResource
    case chapterNotFound(String)
}

/// Offline content bundled with the app: the full text of every `BibleTranslation`, one file
/// per book, plus the study guide (intro, themes, main ideas and reflection options) of each
/// chapter that has one. Swap in a remote provider (e.g. API.Bible + a CMS for guides) behind
/// the same protocol.
public struct BundledContentLibrary: BibleContentProviding {
    public let books: [BibleBook]
    private let bibleDirectory: URL
    private let guideDirectory: URL

    public init(bundle: Bundle? = nil) throws {
        let bundle = bundle ?? .module
        guard let catalog = bundle.url(forResource: "Books", withExtension: "json"),
              let root = bundle.resourceURL else {
            throw ContentError.missingResource
        }
        let file = try JSONDecoder().decode(CatalogFile.self, from: Data(contentsOf: catalog))
        self.books = file.books
        self.bibleDirectory = root.appending(path: "Bible", directoryHint: .isDirectory)
        self.guideDirectory = root.appending(path: "Guides", directoryHint: .isDirectory)
    }

    public func chapter(bookID: String, number: Int, translation: BibleTranslation) async throws -> BibleChapter {
        let id = ChapterID.make(bookID: bookID, number: number)
        guard let book = book(id: bookID) else { throw ContentError.chapterNotFound(id) }
        let url = bibleDirectory
            .appending(path: translation.directory, directoryHint: .isDirectory)
            .appending(path: "\(bookID).json")
        guard let data = try? Data(contentsOf: url) else { throw ContentError.missingResource }
        let text = try JSONDecoder().decode(BookText.self, from: data)
        guard text.chapters.indices.contains(number - 1) else { throw ContentError.chapterNotFound(id) }

        // A verse a translation leaves out of its main text (the ASV omits a few that the
        // oldest manuscripts lack) is empty: skipped, so the numbering of the rest holds.
        let verses = text.chapters[number - 1].enumerated().compactMap { index, verse in
            verse.isEmpty ? nil : BibleVerse(chapterID: id, number: index + 1, text: verse)
        }

        guard let guide = guides(for: bookID)[id] else {
            return BibleChapter(
                id: id,
                book: book.name,
                number: number,
                translation: translation.code,
                title: nil,
                palette: book.palette,
                verses: verses,
                reflection: .fallback(for: book, chapter: number)
            )
        }
        return BibleChapter(
            id: id,
            book: book.name,
            number: number,
            translation: translation.code,
            title: nil,
            palette: book.palette,
            verses: verses,
            reflection: guide.reflection(chapterID: id),
            intro: guide.intro,
            mainIdeas: guide.mainIdeas
        )
    }

    private func guides(for bookID: String) -> [String: ChapterGuide] {
        let url = guideDirectory.appending(path: "\(bookID).json")
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: ChapterGuide].self, from: data)) ?? [:]
    }
}

private struct CatalogFile: Decodable {
    let books: [BibleBook]
}

private struct BookText: Decodable {
    let chapters: [[String]]
}

/// One chapter of the study guide as bundled (see `scripts/build_guides.py`).
private struct ChapterGuide: Decodable {
    struct Theme: Decodable {
        let title: String
        let summary: String?
        let keyVerse: Int?
    }

    let intro: String
    let themes: [Theme]
    let mainIdeas: [String]
    let feelingOptions: [String]
    let keyTakeaways: [String]
    let reflectionQuestion: String

    func reflection(chapterID: String) -> ReflectionGuide {
        ReflectionGuide(
            questions: [ReflectionQuestion(id: "\(chapterID.lowercased())-q", prompt: reflectionQuestion)],
            takeaways: keyTakeaways,
            themes: themes.map { ChapterTheme(title: $0.title, summary: $0.summary, keyVerse: $0.keyVerse) },
            feelings: feelingOptions
        )
    }
}
