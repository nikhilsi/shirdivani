import Foundation

/// Search the book by its words (spec 3.1; #718), apart from SwiftUI so the tests run it. One way to search, over
/// the bundled text, without the internet. DataService builds it once, off the main thread.
///
/// The rules:
/// - **Words.** A word is a run of letters, digits and apostrophes. Anything else splits words. Capitals and accents
///   don't matter ("Sāī" is "sai"). The book's typographic apostrophes (’ and ‘) count as plain ones. Apostrophes at
///   a word's edges are quotation marks and go ('Existence' is "existence"). A possessive "'s" goes too, so "baba"
///   finds "Baba's". An apostrophe inside a word goes and leaves the word whole: "don't" is "dont", so "dont" finds
///   it and "don" doesn't. A comma between digits goes: "1,000" is "1000".
/// - **Hyphens.** A hyphenated word is its parts and also the parts joined: "Snake-Bite" is "snake", "bite" and
///   "snakebite", so each of those finds it. Typed with its hyphen, it finds a unit holding the joined word or every
///   part. A double hyphen is a dash between words, not a hyphen.
/// - **All the words, in one unit, in any order.** "Shama snake" finds a unit holding both words. Whole words only,
///   no prefixes: "sai" finds "Sai" and "Sai's", not "said".
/// - **A plural counts both ways** (`forms`): "snake" finds "snakes", "story" finds "stories", and back.
/// - **A chapter by its number** (`namedChapter`): "23", "xxiii" or "chapter 23" puts chapter XXIII's row first.
/// - **What's searched.** Every unit but two kinds, and each chapter's title as the chapter list shows it
///   (data/text/titles.json). The title unit is only the chapter line ("Chapter XXIII"), and the closing line ("Bow to
///   Shri Sai - Peace be to all") ends all 48 readings, so neither is searched. Matching chapters come first, as
///   chapter rows. Then every unit found, in book order (the chapter list's order, then the chapter's own).
nonisolated struct SearchLogic: Sendable {
    /// A unit found, with its chapter.
    struct UnitHit: Hashable, Sendable {
        let chapter: String
        let chapterLine: String
        let unit: TextUnit
    }

    struct Results: Equatable, Sendable {
        /// The chapter a number names, then the chapters whose titles hold every typed word, in book order.
        var chapters: [ChapterSummary] = []
        /// Every unit that holds every typed word, in book order.
        var units: [UnitHit] = []

        var isEmpty: Bool { chapters.isEmpty && units.isEmpty }
    }

    private let titles: [(summary: ChapterSummary, words: Set<String>)]
    private let units: [(hit: UnitHit, words: Set<String>)]
    /// Each reading's names for `namedChapter`.
    private let names: [(summary: ChapterSummary, names: Set<String>)]

    /// `index` gives the book order. `chapters` are the decoded chapters, in any order; one that's missing is still
    /// found by its title.
    init(index: ChapterIndex, chapters: [Chapter]) {
        let byKey = Dictionary(chapters.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        titles = index.chapters.map { ($0, Set(Self.words($0.title))) }
        names = index.chapters.map { ($0, Self.names($0)) }
        var units: [(hit: UnitHit, words: Set<String>)] = []
        for summary in index.chapters {
            guard let chapter = byKey[summary.key] else { continue }
            for unit in chapter.units where unit.kind != .title && unit.kind != .closing {
                let hit = UnitHit(chapter: chapter.key, chapterLine: chapter.chapterLine, unit: unit)
                units.append((hit, Set(Self.words(unit.text))))
            }
        }
        self.units = units
    }

    /// The chapters and units holding every word typed. Nothing for a query with no words (empty, spaces, only
    /// punctuation).
    func search(_ query: String) -> Results {
        let wanted = Self.pieces(query).map(Wanted.init)
        guard !wanted.isEmpty else { return Results() }
        func holdsAll(_ words: Set<String>) -> Bool { wanted.allSatisfy { $0.isFound(in: words) } }
        let named = namedChapter(query)
        var results = Results()
        results.chapters = (named.map { [$0] } ?? [])
            + titles.filter { $0.summary.key != named?.key && holdsAll($0.words) }.map(\.summary)
        results.units = units.filter { holdsAll($0.words) }.map(\.hit)
        return results
    }

    /// The reading a query names by its number, the way the chapter list and the reader show it: "23", "XXIII",
    /// "chapter 23" and "chapter xxiii" name chapter XXIII; "16", "17", "xvi" and "16-17" name the reading that joins
    /// XVI and XVII; "epilogue" names the Epilogue. Nil for anything else, such as "1000", which is searched as words.
    func namedChapter(_ query: String) -> ChapterSummary? {
        let typed = Set(query.lowercased().split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: .punctuationCharacters) })
            .subtracting(["chapter", "chapters", "and", ""])
        guard !typed.isEmpty else { return nil }
        return names.first { typed.isSubset(of: $0.names) }?.summary
    }

    /// A reading's names: its numbers in digits and in Roman numerals ("23" and "xxiii"; "16", "17", "xvi" and "xvii"
    /// for "16-17", and "16-17" itself), or, for the Epilogue, its chapter line ("epilogue"). Only the reading's own
    /// numbers: chapter 39's line, "Chapter XXXIX & L", also names the original's 50, but "L" is chapter 50 here.
    private static func names(_ summary: ChapterSummary) -> Set<String> {
        let numbers = summary.key.split(separator: "-").compactMap { Int($0) }
        guard !numbers.isEmpty else { return Set(words(summary.chapterLine)) }
        var names = Set(numbers.map(String.init) + numbers.map(roman))
        names.insert(summary.key)
        return names
    }

    /// A number from 1 to 50 in lowercase Roman numerals, as the chapter lines print them: 23 is "xxiii".
    private static func roman(_ number: Int) -> String {
        var n = number, numeral = ""
        for (value, letters) in [(50, "l"), (40, "xl"), (10, "x"), (9, "ix"), (5, "v"), (4, "iv"), (1, "i")] {
            while n >= value {
                numeral += letters
                n -= value
            }
        }
        return numeral
    }

    /// One typed word: found in a unit holding one of its forms, or, for a hyphenated word, a form of every part (so
    /// "snake-bite" still finds what "snake bite" finds).
    private struct Wanted {
        let forms: Set<String>
        let parts: [Set<String>]

        init(_ piece: [String]) {
            forms = SearchLogic.forms(piece.joined())
            parts = piece.count > 1 ? piece.map(SearchLogic.forms) : []
        }

        func isFound(in words: Set<String>) -> Bool {
            !forms.isDisjoint(with: words) || (!parts.isEmpty && parts.allSatisfy { !$0.isDisjoint(with: words) })
        }
    }

    /// A text's words, as the rules above make them: each word, and each hyphenated word's parts and the parts
    /// joined. A unit or a title is searched by these.
    static func words(_ text: String) -> [String] {
        var words: [String] = []
        for chunk in chunks(text) {
            if chunk.contains("-") {
                let parts = chunk.split(separator: "-").compactMap(cleaned)
                words += parts
                if parts.count > 1 { words.append(parts.joined()) }
            } else if let word = cleaned(chunk) {
                words.append(word)
            }
        }
        return words
    }

    /// A text's words, each as its parts: one for most words, more for a hyphenated one ("snake-bite" is ["snake",
    /// "bite"]).
    private static func pieces(_ text: String) -> [[String]] {
        chunks(text).compactMap { chunk in
            let parts = chunk.split(separator: "-").compactMap(cleaned)
            return parts.isEmpty ? nil : parts
        }
    }

    /// A text lowercased and cut into words, hyphens and apostrophes still in them. Most of the book is plain ASCII
    /// without digits or dashes, so only the units that need the other steps pay for them: the index is built when
    /// the bar is first tapped.
    private static func chunks(_ text: String) -> [Substring] {
        var text = text
        if !text.utf8.allSatisfy({ $0 < 0x80 }) {
            text = text.folding(options: .diacriticInsensitive, locale: nil)
                .replacingOccurrences(of: "\u{2019}", with: "'")
                .replacingOccurrences(of: "\u{2018}", with: "'")
        }
        if text.utf8.contains(where: { (0x30...0x39).contains($0) }) { text = withoutDigitCommas(text) }
        let chunks = text.lowercased().split { !($0.isLetter || $0.isNumber || $0 == "'" || $0 == "-") }
        guard text.contains("--") else { return chunks }
        return chunks.flatMap { $0.components(separatedBy: "--").map { Substring($0) } }
    }

    /// "1,000" is "1000": a comma between digits goes.
    private static func withoutDigitCommas(_ text: String) -> String {
        let chars = Array(text)
        var kept = ""
        for (i, c) in chars.enumerated()
        where !(c == "," && i > 0 && i + 1 < chars.count && chars[i - 1].isNumber && chars[i + 1].isNumber) {
            kept.append(c)
        }
        return kept
    }

    /// One word without its apostrophes: the quotation marks at its edges, a possessive "'s", then any inside it.
    private static func cleaned(_ part: Substring) -> String? {
        guard part.contains("'") else { return part.isEmpty ? nil : String(part) }
        var word = part.trimmingCharacters(in: CharacterSet(charactersIn: "'"))
        if word.hasSuffix("'s") { word.removeLast(2) }
        word.removeAll { $0 == "'" }
        return word.isEmpty ? nil : word
    }

    /// The words a typed word finds: itself, and itself with "s" or "es" added or taken off, or a "y" after a
    /// consonant turned to "ies" and back, so a plural counts both ways ("snake" and "snakes", "box" and "boxes",
    /// "mango" and "mangoes", "story" and "stories"). Four limits keep short words apart:
    ///
    /// 1. The shorter of the two words has at least 3 letters, so "is" doesn't find "i", nor "was" "wa", "his" "hi",
    ///    "yes" "ye", "its" "it" or "uses" "us".
    /// 2. A word ending in "s" takes no second "s": "his" doesn't find "hiss".
    /// 3. "es" goes only after s, x, z, ch, sh or o, as in English plurals ("buses", "boxes", "wishes", "mangoes"),
    ///    so "notes" doesn't find "not" and "planes" doesn't find "plan".
    /// 4. "ies" stands for "y" only after a consonant ("duty", "duties"). After a vowel the plain "s" does it ("day",
    ///    "days").
    ///
    /// The rule goes both ways: a typed word finds a word exactly when that word, typed, finds it. It still lets a few
    /// pairs through that aren't plurals, such as "new" and "news", or "her" and "hers".
    static func forms(_ word: String) -> Set<String> {
        var forms: Set<String> = [word]
        if word.count >= 3 {
            if !word.hasSuffix("s") { forms.insert(word + "s") }
            if takesES(word) { forms.insert(word + "es") }
            if takesIES(word) { forms.insert(String(word.dropLast()) + "ies") }
        }
        if word.hasSuffix("s") {
            let base = String(word.dropLast())
            if base.count >= 3, !base.hasSuffix("s") { forms.insert(base) }
        }
        if word.hasSuffix("es") {
            let base = String(word.dropLast(2))
            if base.count >= 3, takesES(base) { forms.insert(base) }
        }
        if word.hasSuffix("ies") {
            let base = String(word.dropLast(3)) + "y"
            if base.count >= 3, takesIES(base) { forms.insert(base) }
        }
        return forms
    }

    /// Whether a word's plural adds "es" rather than "s".
    private static func takesES(_ word: String) -> Bool {
        ["s", "x", "z", "ch", "sh", "o"].contains { word.hasSuffix($0) }
    }

    /// Whether a word's plural turns its last "y" into "ies": a consonant comes before the "y".
    private static func takesIES(_ word: String) -> Bool {
        guard word.hasSuffix("y"), let before = word.dropLast().last else { return false }
        return before.isLetter && !"aeiouy".contains(before)
    }

    /// A unit's words in a result row: a summary's or closing line's parts on their own lines, as the reader shows
    /// them; other units as they read.
    static func rowWords(_ unit: TextUnit) -> String {
        unit.kind == .summary ? unit.parts.joined(separator: "\n") : FavoritesLogic.cardWords(unit)
    }
}
