import Foundation

public struct BibleVerse: Codable, Hashable, Identifiable, Sendable {
    public let chapterID: String
    public let number: Int
    public let text: String

    public var id: String { "\(chapterID).\(number)" }

    public init(chapterID: String, number: Int, text: String) {
        self.chapterID = chapterID
        self.number = number
        self.text = text
    }
}

public struct BibleChapter: Codable, Hashable, Identifiable, Sendable {
    /// OSIS-style identifier, e.g. `PSA.23`.
    public let id: String
    public let book: String
    public let number: Int
    public let translation: String
    public let title: String?
    /// Name of the gradient palette the UI should use for this chapter.
    public let palette: String
    public let verses: [BibleVerse]
    public let reflection: ReflectionGuide
    /// One sentence on what the chapter is about, shown on its intro card.
    public let intro: String?
    /// The chapter's main ideas, in order, shown on their own card after the themes.
    public let mainIdeas: [String]

    public var reference: String { "\(book) \(number)" }
    public var bookID: String { ChapterID.parse(id)?.bookID ?? id }

    public init(
        id: String,
        book: String,
        number: Int,
        translation: String,
        title: String?,
        palette: String,
        verses: [BibleVerse],
        reflection: ReflectionGuide,
        intro: String? = nil,
        mainIdeas: [String] = []
    ) {
        self.id = id
        self.book = book
        self.number = number
        self.translation = translation
        self.title = title
        self.palette = palette
        self.verses = verses
        self.reflection = reflection
        self.intro = intro
        self.mainIdeas = mainIdeas
    }

    public func reference(for verses: [BibleVerse]) -> String {
        guard let first = verses.first?.number, let last = verses.last?.number else { return reference }
        return first == last ? "\(reference):\(first)" : "\(reference):\(first)–\(last)"
    }

    public func verses(in range: ClosedRange<Int>) -> [BibleVerse] {
        verses.filter { range.contains($0.number) }
    }

    /// Verses a prompt points at, e.g. "Verse 8 lists…" or "verses 6–7".
    public func citedVerses(in prompt: String) -> [BibleVerse] {
        guard let match = prompt.firstMatch(of: /[Vv]erses? (\d+)(?:\s*[–-]\s*(\d+))?/),
              let first = Int(match.1) else { return [] }
        let last = match.2.flatMap { Int($0) } ?? first
        return verses(in: first...max(first, last))
    }
}

public enum ChapterID {
    public static func make(bookID: String, number: Int) -> String { "\(bookID).\(number)" }

    public static func parse(_ id: String) -> (bookID: String, number: Int)? {
        let parts = id.split(separator: ".")
        guard parts.count == 2, let number = Int(parts[1]) else { return nil }
        return (String(parts[0]), number)
    }
}

public enum Testament: String, Codable, CaseIterable, Sendable {
    case old, new

    public var label: String {
        switch self {
        case .old: "Old Testament"
        case .new: "New Testament"
        }
    }
}

/// Catalog entry for one book, used by onboarding and the library.
public struct BibleBook: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let testament: Testament
    public let category: String
    public let palette: String
    /// 1 = a good first book, 3 = best read with some background.
    public let level: Int
    public let chapterCount: Int
    public let minutesPerDay: Int
    public let blurb: String
    public let themes: [String]
    public let intents: [ReadingIntent]

    public init(
        id: String,
        name: String,
        testament: Testament,
        category: String,
        palette: String = "dawn",
        level: Int = 1,
        chapterCount: Int,
        minutesPerDay: Int = 3,
        blurb: String = "",
        themes: [String] = [],
        intents: [ReadingIntent] = []
    ) {
        self.id = id
        self.name = name
        self.testament = testament
        self.category = category
        self.palette = palette
        self.level = level
        self.chapterCount = chapterCount
        self.minutesPerDay = minutesPerDay
        self.blurb = blurb
        self.themes = themes
        self.intents = intents
    }
}

/// One of the (at most three) big ideas shown on the card after a chapter's intro.
public struct ChapterTheme: Codable, Hashable, Identifiable, Sendable {
    public let title: String
    /// What the chapter says under this theme; `nil` when the study guide has nothing for it.
    public let summary: String?
    /// SF Symbol name.
    public let symbol: String
    /// The verse the summary is about. Always `nil` without a summary.
    public let keyVerse: Int?

    public var id: String { title }

    public init(title: String, summary: String? = nil, symbol: String? = nil, keyVerse: Int? = nil) {
        self.title = title
        self.summary = summary
        self.symbol = symbol ?? ThemeSymbol.symbol(for: title)
        self.keyVerse = summary == nil ? nil : keyVerse
    }
}

/// A theme as the themes card lists it.
public struct ThemeRow: Hashable, Identifiable, Sendable {
    public let theme: ChapterTheme
    /// Whether the description is written under the title. It isn't when the theme has none, or
    /// when an earlier theme already covers the same verse: that one carries the text, this one
    /// just points at the verse.
    public let showsSummary: Bool

    public var id: String { theme.id }
    public var verse: Int? { theme.keyVerse }
}

/// Picks an SF Symbol for a theme from its title, since the study guide doesn't name one.
public enum ThemeSymbol {
    /// A title word matches a keyword when it is that word, or (for keywords of five letters or
    /// more) starts with it, so "Repentance" finds "repent" and "Sin" doesn't find "Singing".
    private static let keywords: [(words: [String], symbol: String)] = [
        (["love", "loving", "compassion", "mercy", "kindness", "grace", "forgiveness", "affection", "devotion", "tenderness"], "heart.fill"),
        (["prayer", "pray", "lament", "cry", "petition", "intercession", "plea", "supplication"], "hands.sparkles.fill"),
        (["worship", "praise", "thanks", "thanksgiving", "gratitude", "joy", "celebration", "song", "rejoicing"], "music.note"),
        (["king", "kingship", "kingdom", "rule", "reign", "authority", "sovereignty", "majesty", "throne", "leadership", "leader"], "crown.fill"),
        (["justice", "judgment", "judgement", "righteousness", "law", "covenant", "accountability", "consequences", "verdict", "vindication"], "scalemass.fill"),
        (["wisdom", "understanding", "teaching", "instruction", "knowledge", "insight", "discernment", "learning", "teachability"], "lightbulb.fill"),
        (["war", "battle", "enemy", "enemies", "conflict", "violence", "victory", "threat", "protection", "refuge", "security", "safety", "defense"], "shield.fill"),
        (["sin", "idolatry", "rebellion", "evil", "pride", "greed", "deceit", "deception", "corruption", "betrayal", "disobedience", "folly", "fear", "warning", "compromise"], "exclamationmark.triangle.fill"),
        (["repentance", "return", "restoration", "renewal", "redemption", "deliverance", "salvation", "rescue", "rebuilding", "revival", "reconciliation"], "arrow.uturn.backward.circle.fill"),
        (["creation", "nature", "rootedness", "growth", "fruit", "harvest", "life", "provision", "abundance", "rest", "blessing"], "leaf.fill"),
        (["unity", "community", "church", "fellowship", "family", "friendship", "together", "partnership", "marriage", "neighbor", "hospitality"], "person.2.fill"),
        (["suffering", "trial", "grief", "sorrow", "hardship", "pain", "loss", "mourning", "despair", "distress", "isolation", "doubt", "lament"], "cloud.rain.fill"),
        (["spirit", "presence", "holy", "holiness", "glory", "divine", "fire"], "flame.fill"),
        (["light", "truth", "revelation", "vision", "hope", "promise", "dawn"], "sun.max.fill"),
        (["death", "resurrection", "eternal", "eternity"], "sunrise.fill"),
        (["courage", "strength", "power", "perseverance", "steadfastness", "endurance", "faithfulness", "obedience", "commitment", "loyalty", "integrity", "trust", "faith", "confidence"], "mountain.2.fill"),
        (["temple", "sacrifice", "offering", "priest", "altar", "tabernacle", "ritual"], "building.columns.fill"),
        (["journey", "wilderness", "guidance", "path", "calling", "mission", "direction"], "signpost.right.fill"),
        (["speech", "words", "voice", "testimony", "witness", "message", "proclamation", "preaching", "gospel", "tongue"], "text.bubble.fill"),
        (["humility", "servant", "service", "generosity", "giving", "care", "help"], "hand.raised.fill"),
    ]

    private static let neutral = ["book.fill", "star.fill", "leaf.fill", "sun.max.fill", "drop.fill", "flame.fill"]

    public static func symbol(for title: String) -> String {
        let words = title.lowercased().split { !$0.isLetter }.map(String.init)
        for entry in keywords where words.contains(where: { word in
            entry.words.contains { word == $0 || ($0.count >= 5 && word.hasPrefix($0)) }
        }) {
            return entry.symbol
        }
        let seed = title.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 9973 }
        return neutral[seed % neutral.count]
    }
}

/// Chapter-specific guided reflection shown after the final verse card.
public struct ReflectionGuide: Codable, Hashable, Sendable {
    public static let maxThemes = 3

    /// How the reader can say they feel, when a chapter doesn't list its own.
    public static let defaultFeelings = Mood.allCases.map(\.label)

    public let questions: [ReflectionQuestion]
    /// The "Key Takeaway" options the reader picks from.
    public let takeaways: [String]
    public let themes: [ChapterTheme]
    /// The "How do you feel?" options.
    public let feelings: [String]

    public init(questions: [ReflectionQuestion], takeaways: [String], themes: [ChapterTheme] = [], feelings: [String] = []) {
        self.questions = questions
        self.takeaways = takeaways
        self.themes = Array(themes.prefix(Self.maxThemes))
        self.feelings = feelings.isEmpty ? Self.defaultFeelings : feelings
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            questions: try container.decode([ReflectionQuestion].self, forKey: .questions),
            takeaways: try container.decode([String].self, forKey: .takeaways),
            themes: try container.decodeIfPresent([ChapterTheme].self, forKey: .themes) ?? [],
            feelings: try container.decodeIfPresent([String].self, forKey: .feelings) ?? []
        )
    }

    /// The takeaway options, without repeats.
    public var takeawayOptions: [String] {
        var seen = Set<String>()
        return takeaways.filter { seen.insert($0).inserted }
    }

    /// The themes as the themes card lists them: a theme with no description shows no verse, and
    /// when several themes are about the same verse only the first one writes its description out.
    public var themeRows: [ThemeRow] {
        var coveredVerses = Set<Int>()
        return themes.map { theme in
            guard theme.summary != nil else { return ThemeRow(theme: theme, showsSummary: false) }
            guard let verse = theme.keyVerse else { return ThemeRow(theme: theme, showsSummary: true) }
            return ThemeRow(theme: theme, showsSummary: coveredVerses.insert(verse).inserted)
        }
    }

    /// General reflection for chapters that don't have a study guide yet.
    public static func fallback(for book: BibleBook, chapter: Int) -> ReflectionGuide {
        let prefix = "\(book.id.lowercased())\(chapter)-g"
        return ReflectionGuide(
            questions: [ReflectionQuestion(id: "\(prefix)1", prompt: "What stood out to you most in this chapter, and why?")],
            takeaways: book.themes + ["Something new", "A reminder"]
        )
    }
}

public struct ReflectionQuestion: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let prompt: String
    /// Optional quick-choice answers; an empty list means open text only.
    public let choices: [String]

    public init(id: String, prompt: String, choices: [String] = []) {
        self.id = id
        self.prompt = prompt
        self.choices = choices
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        prompt = try container.decode(String.self, forKey: .prompt)
        choices = try container.decodeIfPresent([String].self, forKey: .choices) ?? []
    }
}
