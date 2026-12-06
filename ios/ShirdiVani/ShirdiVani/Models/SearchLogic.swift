import Foundation

/// Search the book by its words (spec 3.1; #718), apart from SwiftUI so the tests run it. One way to search, over
/// the bundled text, without the internet. DataService builds it once, off the main thread.
///
/// The rules:
/// - **Words.** A word is a run of letters, digits and apostrophes. Anything else splits words, so "snake-bite" is
///   two words. Capitals don't matter. The book's typographic apostrophes (’ and ‘) count as plain ones.
///   Apostrophes at a word's edges are quotation marks and go ('Existence' is "existence"). A possessive "'s" goes
///   too, so "baba" finds "Baba's". An apostrophe inside a word keeps it whole: "don't" is one word, and "don"
///   doesn't find it.
/// - **All the words, in one unit, in any order.** "Shama snake" finds a unit holding both words. Whole words only,
///   no prefixes: "sai" finds "Sai" and "Sai's", not "said".
/// - **A plural counts both ways** (`forms`): "snake" finds "snakes" and "snakes" finds "snake".
/// - **What's searched.** Every unit except the title unit, which is only the chapter line ("Chapter XXIII"), and each
///   chapter's title as the chapter list shows it (data/text/titles.json). Matching chapters come first, as chapter
///   rows. Then the units, in book order (the chapter list's order, then the chapter's own), at most `maxUnits`.
nonisolated struct SearchLogic: Sendable {
    /// The most units a search lists. Chapter rows aren't counted: there are 48 at most.
    static let maxUnits = 200

    /// A unit found, with its chapter.
    struct UnitHit: Hashable, Sendable {
        let chapter: String
        let chapterLine: String
        let unit: TextUnit
    }

    struct Results: Equatable, Sendable {
        /// The chapters whose titles hold every typed word, in book order.
        var chapters: [ChapterSummary] = []
        /// The units that hold every typed word, in book order, at most `maxUnits`.
        var units: [UnitHit] = []

        var isEmpty: Bool { chapters.isEmpty && units.isEmpty }
    }

    private let titles: [(summary: ChapterSummary, words: Set<String>)]
    private let units: [(hit: UnitHit, words: Set<String>)]

    /// `index` gives the book order. `chapters` are the decoded chapters, in any order; one that's missing is still
    /// found by its title.
    init(index: ChapterIndex, chapters: [Chapter]) {
        let byKey = Dictionary(chapters.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        titles = index.chapters.map { ($0, Set(Self.words($0.title))) }
        var units: [(hit: UnitHit, words: Set<String>)] = []
        for summary in index.chapters {
            guard let chapter = byKey[summary.key] else { continue }
            for unit in chapter.units where unit.kind != .title {
                let hit = UnitHit(chapter: chapter.key, chapterLine: chapter.chapterLine, unit: unit)
                units.append((hit, Set(Self.words(unit.text))))
            }
        }
        self.units = units
    }

    /// The chapters and units holding every word typed. Nothing for a query with no words (empty, spaces, only
    /// punctuation).
    func search(_ query: String) -> Results {
        let wanted = Self.words(query).map(Self.forms)
        guard !wanted.isEmpty else { return Results() }
        func holdsAll(_ words: Set<String>) -> Bool { wanted.allSatisfy { !$0.isDisjoint(with: words) } }
        var results = Results()
        results.chapters = titles.filter { holdsAll($0.words) }.map(\.summary)
        for entry in units where holdsAll(entry.words) {
            results.units.append(entry.hit)
            if results.units.count == Self.maxUnits { break }
        }
        return results
    }

    /// A text's words, lowercased, as the rules above split them.
    static func words(_ text: String) -> [String] {
        text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .split { !($0.isLetter || $0.isNumber || $0 == "'") }
            .compactMap { piece in
                var word = piece.trimmingCharacters(in: CharacterSet(charactersIn: "'"))
                if word.hasSuffix("'s") { word.removeLast(2) }
                return word.isEmpty ? nil : word
            }
    }

    /// The words a typed word finds: itself, and itself with "s" or "es" added or taken off, so a plural counts both
    /// ways ("snake" and "snakes", "box" and "boxes", "mango" and "mangoes"). Three limits keep short words apart:
    ///
    /// 1. The shorter of the two words has at least 3 letters, so "is" doesn't find "i", nor "was" "wa", "his" "hi",
    ///    "yes" "ye", "its" "it" or "uses" "us".
    /// 2. A word ending in "s" takes no second "s": "his" doesn't find "hiss".
    /// 3. "es" goes only after s, x, z, ch, sh or o, as in English plurals ("buses", "boxes", "wishes", "mangoes"),
    ///    so "notes" doesn't find "not" and "planes" doesn't find "plan".
    ///
    /// The rule goes both ways: a typed word finds a word exactly when that word, typed, finds it. It still lets a few
    /// pairs through that aren't plurals, such as "new" and "news", or "her" and "hers".
    static func forms(_ word: String) -> Set<String> {
        var forms: Set<String> = [word]
        if word.count >= 3 {
            if !word.hasSuffix("s") { forms.insert(word + "s") }
            if takesES(word) { forms.insert(word + "es") }
        }
        if word.hasSuffix("s") {
            let base = String(word.dropLast())
            if base.count >= 3, !base.hasSuffix("s") { forms.insert(base) }
        }
        if word.hasSuffix("es") {
            let base = String(word.dropLast(2))
            if base.count >= 3, takesES(base) { forms.insert(base) }
        }
        return forms
    }

    /// Whether a word's plural adds "es" rather than "s".
    private static func takesES(_ word: String) -> Bool {
        ["s", "x", "z", "ch", "sh", "o"].contains { word.hasSuffix($0) }
    }

    /// A unit's words in a result row: a summary's or closing line's parts on their own lines, as the reader shows
    /// them; other units as they read.
    static func rowWords(_ unit: TextUnit) -> String {
        unit.kind == .summary ? unit.parts.joined(separator: "\n") : FavoritesLogic.cardWords(unit)
    }
}
