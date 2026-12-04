import Foundation

/// The bundled, public-domain English Bibles the reader can choose between. The text of each
/// is taken word for word from the PDFs in `bible_versions/public_domain` (see
/// `scripts/build_bible_from_pdf.py`) and lives in `Resources/Bible/<code>`.
public enum BibleTranslation: String, Codable, CaseIterable, Identifiable, Sendable {
    case kjv = "KJV"
    case asv = "ASV"
    case web = "WEB"
    case ylt = "YLT"

    public var id: String { rawValue }

    /// Short label shown on the Today header, e.g. "KJV".
    public var code: String { rawValue }

    /// Folder under `Resources/Bible` that holds the text.
    public var directory: String { rawValue }

    public static let `default`: BibleTranslation = .kjv

    public var name: String {
        switch self {
        case .kjv: "King James Version"
        case .asv: "American Standard Version"
        case .web: "World English Bible"
        case .ylt: "Young's Literal Translation"
        }
    }

    /// One line to help a reader choose.
    public var blurb: String {
        switch self {
        case .kjv: "The classic 1769 text, with “thee” and “thou”."
        case .asv: "A careful 1901 revision of the KJV, using “Jehovah”."
        case .web: "Modern, easy-to-read English."
        case .ylt: "Strictly word for word from the Hebrew and Greek."
        }
    }

    /// A reader's saved choice that this version of the app no longer offers falls back to the default.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = BibleTranslation(rawValue: raw) ?? .default
    }
}
