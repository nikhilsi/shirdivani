import Foundation

/// Favorites and the share card's words (spec 3.7; step 9, #685), apart from SwiftUI so the tests run them.
///
/// A favorite is a sentence (or a note, or the closing line) kept by its unit ID, such as "11.42", the newest first,
/// as AmritBani keeps lines. IDs are fixed (spec 2), so favorites survive app updates. If a later text change drops
/// an ID, the favorite stays in the list, marked as gone, until it's removed.
nonisolated enum FavoritesLogic {
    /// Where the phone keeps them (UserDefaults).
    static let defaultsKey = "favoriteUnits"

    /// The kinds a reader can keep or share: what's read as prose, not titles, summaries or headings.
    static func canKeep(_ kind: TextUnit.Kind) -> Bool {
        kind == .sentence || kind == .note || kind == .closing
    }

    /// Add a favorite at the top, or take it out if it's there.
    static func toggled(_ ids: [String], _ id: String) -> [String] {
        ids.contains(id) ? ids.filter { $0 != id } : [id] + ids
    }

    /// The favorites saved on the phone; none when nothing is saved or what's there can't be read.
    static func load(from defaults: UserDefaults) -> [String] {
        (defaults.array(forKey: defaultsKey) as? [String]) ?? []
    }

    static func save(_ ids: [String], to defaults: UserDefaults) {
        defaults.set(ids, forKey: defaultsKey)
    }

    /// A favorite as the list shows it.
    enum Entry: Equatable {
        /// The unit is in the book: its chapter and the unit.
        case found(chapter: String, chapterLine: String, unit: TextUnit)
        /// The ID isn't in this version of the text. The chapter's line when the chapter itself is still there.
        case missing(id: String, chapterLine: String?)
    }

    /// Look up a favorite in the book. `chapter` returns a chapter by key, or nil.
    static func entry(_ id: String, chapter: (String) -> Chapter?) -> Entry {
        guard let key = ReaderLogic.chapterKey(ofUnit: id), let c = chapter(key) else {
            return .missing(id: id, chapterLine: nil)
        }
        guard let unit = c.units.first(where: { $0.id == id }) else {
            return .missing(id: id, chapterLine: c.chapterLine)
        }
        return .found(chapter: key, chapterLine: c.chapterLine, unit: unit)
    }

    /// A unit's words on the card and in the shared text: a closing line's parts on their own lines, as the reader
    /// shows them; other units as they read.
    static func cardWords(_ unit: TextUnit) -> String {
        unit.kind == .closing ? unit.parts.joined(separator: "\n") : unit.text
    }

    /// The words sent with the card, for apps that take text: the sentence, where it is in the book, and the app.
    static func shareText(_ unit: TextUnit, chapterLine: String, bookName: String, sharedFrom: String) -> String {
        "\(cardWords(unit))\n\(bookName), \(chapterLine)\n\n\(sharedFrom)"
    }

    /// The label for a sentence in the reader's menu: its first words.
    static func menuLabel(_ unit: TextUnit, words: Int = 9) -> String {
        ReaderLogic.firstWords(cardWords(unit).replacingOccurrences(of: "\n", with: " "), count: words)
    }

    /// The labels for a paragraph's sentences in the menu: nine words each, and more for sentences whose labels would
    /// otherwise read the same, until they differ or are whole (5.33 and 5.34 begin with the same ten words; step 9
    /// review finding 7).
    static func menuLabels(_ units: [TextUnit]) -> [String] {
        var counts = Array(repeating: 9, count: units.count)
        var labels = units.indices.map { menuLabel(units[$0], words: counts[$0]) }
        for _ in 0..<200 {
            let groups = Dictionary(grouping: units.indices, by: { labels[$0] }).values.filter { $0.count > 1 }
            // Sentences that are whole and still read the same can't be told apart by more words.
            let growing = groups.flatMap { $0 }.filter { labels[$0].hasSuffix("\u{2026}") }
            if growing.isEmpty { break }
            for i in growing {
                counts[i] += 3
                labels[i] = menuLabel(units[i], words: counts[i])
            }
        }
        return labels
    }
}
