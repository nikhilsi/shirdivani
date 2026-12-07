import Foundation

/// The prose reader's logic, kept apart from the views so the test package compiles it too (spec 3.2, 3.4, 7).
///
/// A chapter is drawn as blocks: the title, the summary, each story heading, each paragraph of sentences,
/// each note and the closing line. The sentences of one paragraph flow together in one block. A block's
/// text is its units joined by a space, and positions inside a block are measured in characters of that text.

/// One block of the reader.
nonisolated struct ReaderBlock: Identifiable, Hashable {
    /// The block's place in the chapter, from 0. It is the block's scroll ID.
    let index: Int
    let kind: TextUnit.Kind
    let units: [TextUnit]

    var id: Int { index }

    /// Where each unit starts and ends in the block's text.
    var ranges: [UnitRange] {
        var out: [UnitRange] = []
        var at = 0
        for unit in units {
            out.append(UnitRange(id: unit.id, start: at, end: at + unit.text.count))
            at += unit.text.count + 1      // the space between units
        }
        return out
    }

    /// The length of the block's text.
    var length: Int { max(1, units.map(\.text.count).reduce(0, +) + max(0, units.count - 1)) }

    /// Sentences and notes flow as one paragraph with a highlight on the sentence being read. The other
    /// kinds light up as a whole.
    var flows: Bool { kind == .sentence || kind == .note }

    func contains(_ unit: String) -> Bool { units.contains { $0.id == unit } }
}

nonisolated struct UnitRange: Hashable {
    let id: String
    let start: Int
    let end: Int
}

/// Where a block was on screen, in the reading area's coordinates: 0 is the top of the reading area.
nonisolated struct BlockFrame: Hashable {
    let top: Double
    let bottom: Double
}

/// A place in the book: the chapter, the unit to pick up at and, when the player saved it, the seconds into
/// the recording and the voice those seconds belong to (spec 3.4). The seconds and the voice are optional so
/// places saved before they existed still decode. Seconds only mean something in their own voice's recording:
/// in another voice the place picks up at its unit (player review finding 4).
nonisolated struct ContinuePlace: Codable, Hashable {
    let chapter: String
    let unit: String
    var seconds: Double? = nil
    var voice: String? = nil
}

nonisolated enum ReaderLogic {

    /// The chapter's blocks, in order. Every unit is in exactly one block.
    static func blocks(_ chapter: Chapter) -> [ReaderBlock] {
        chapter.paragraphs.enumerated().map { i, units in
            ReaderBlock(index: i, kind: units.first?.kind ?? .sentence, units: units)
        }
    }

    static func block(of unit: String, in blocks: [ReaderBlock]) -> ReaderBlock? {
        blocks.first { $0.contains(unit) }
    }

    enum Point { case start, middle }

    /// Where a unit sits in its block, from 0 (the block's top) to 1 (its bottom), by characters: its start, or
    /// its middle. The reader uses the start both for Follow and for opening at a place, so the sentence's
    /// first words are what lands where the scroll aims.
    static func position(of unit: String, in block: ReaderBlock, at point: Point = .middle) -> Double {
        guard let r = block.ranges.first(where: { $0.id == unit }) else { return 0 }
        let at = point == .start ? Double(r.start) : Double(r.start + r.end) / 2
        return min(1, max(0, at / Double(block.length)))
    }

    /// The scroll anchor that puts a point of a block (its share `start` of the block's height) at `target` of
    /// the screen's height. Scrolling to a block with anchor a lines up the block's point a with the screen's
    /// point a, so the block's top lands at a*(screen - block) and the point at that plus start*block. Solved
    /// for a and kept between 0 and 1. Without the heights it falls back to `start`, which keeps the point on
    /// screen. Follow puts the sentence being read a third of the way down; opening at a place puts it near
    /// the top. A sentence taller than the screen at the largest text sizes still starts in view.
    ///
    /// `inRange: false` lets a go outside 0 to 1. A unit opened marked uses it, with its start measured from the text's
    /// own layout once that's drawn (ChapterView.landMarked; the estimate by characters before). Near the top of a
    /// paragraph taller than the screen, a unit needs a below 0 to sit at the target. Kept at 0, the paragraph's top
    /// went to the screen's top. So 23.32, five lines into its paragraph, landed 117 points under the top bar. A third
    /// of the way down that page is 203 points. With a below 0 it landed at 175, the character estimate putting it a line
    /// high. With its start measured (Dec 6) it lands at 197, a third of the scroll view's own height. The scroll puts the
    /// block's top at target*screen - start*block. The scroll view stops it at the chapter's
    /// ends. Where the block is about as tall as the screen, a gets large, and an error in either height would be
    /// multiplied by it (marked sentence review, nit 1). The heights are SwiftUI's own layout sizes, though. On the iPad
    /// Simulator (Dec 6) 23.32's paragraph is 965 points tall in a 960-point page, so a is about -46. It landed 30% of
    /// the way down by the estimate, and 32% measured, against a target of 33%. Kept in range there, it landed at 7%.
    /// Follow keeps the range, as before.
    static func anchor(start: Double, blockHeight: Double?, screenHeight: Double?, target: Double, inRange: Bool = true) -> Double {
        guard let h = blockHeight, let v = screenHeight, h > 0, v > 0, abs(v - h) > 1 else { return min(1, max(0, start)) }
        let a = (target * v - start * h) / (v - h)
        return inRange ? min(1, max(0, a)) : a
    }

    // MARK: A unit opened marked (phone test T20; the first device run, Dec 6)

    /// Where a unit starts in a piece of a paragraph (ChapterView's FlowingPiece: its units joined by a space), in
    /// UTF-16 code units, as the text's own layout (SwiftUI's Text.Layout) counts its characters. Nil when the piece
    /// doesn't hold it.
    static func utf16Start(of unit: String, in units: [TextUnit]) -> Int? {
        var at = 0
        for u in units {
            if u.id == unit { return at }
            at += u.text.utf16.count + 1
        }
        return nil
    }

    /// Whether a landing missed: once the page has settled, the unit's first line is more than a line from its target.
    /// The reader then lands it again, once.
    static func missed(y: Double, screenHeight: Double, target: Double, line: Double) -> Bool {
        abs(y - target * screenHeight) > line
    }

    /// Whether the reader has scrolled since the marked unit landed: the page's content moved more than 8 points while
    /// it kept its size. The text flowing again (the device turned, the iPad's window changed size, the text size
    /// changed) changes the content's size, and can move it too, but that isn't the reader's doing.
    static func scrolledSinceLanding(landedY: Double, landedWidth: Double, landedHeight: Double,
                                     y: Double, width: Double, height: Double) -> Bool {
        abs(width - landedWidth) < 1 && abs(height - landedHeight) < 1 && abs(y - landedY) > 8
    }

    /// The Continue place when reading without audio (spec 3.4): the first unit whose top edge is at or below
    /// the top of the reading area. Blocks wholly above it are passed over. In a block cut by the top edge,
    /// the line is placed by its share of the block's height, and the first unit starting at or after that
    /// point is the answer; if none does, the next block's first unit is. Blocks without a frame (not laid out)
    /// are skipped.
    ///
    /// With `bottom`, the bottom of the reading area: when that next unit starts below the screen, the unit cut
    /// by the top edge is kept instead. At the largest text sizes a sentence can be taller than the screen, and
    /// the next one can start screens further on (reader review finding 4). Nil when no block qualifies.
    static func firstUnit(atOrBelow top: Double, bottom: Double? = nil, blocks: [ReaderBlock],
                          frames: [Int: BlockFrame]) -> String? {
        var cutUnit: String?        // the unit the top edge cuts, when the block ends inside it
        for block in blocks {
            guard let f = frames[block.index] else { continue }
            if f.bottom <= top { continue }
            if f.top >= top {
                if let bottom, let cutUnit, f.top > bottom { return cutUnit }
                return block.units.first?.id
            }
            let height = f.bottom - f.top
            guard height > 0 else { continue }
            let cut = (top - f.top) / height * Double(block.length)
            let ranges = block.ranges
            if let r = ranges.first(where: { Double($0.start) >= cut }) {
                let y = f.top + Double(r.start) / Double(block.length) * height
                if let bottom, y > bottom { return ranges.last(where: { Double($0.start) < cut })?.id ?? r.id }
                return r.id
            }
            cutUnit = ranges.last?.id
        }
        return cutUnit
    }

    // MARK: Text size

    /// The largest text the reader draws, in points (reader review finding 1). At the system's largest
    /// accessibility size with the app's largest font, the text reached about 106 pt: whole paragraphs drew
    /// blank and words broke in the middle. At 48 pt every word in chapters 6 and 26 fits a 375 pt wide
    /// phone; across the book 19 pieces don't fit a 393 pt wide one (long Sanskrit compounds such as
    /// "Kalpavrikshadhikam"), against 226 at 60 pt (measured Dec 1 with New York, the reader's serif).
    static let maxFontSize = 48.0

    static func readerFontSize(_ scaled: Double) -> Double { min(scaled, maxFontSize) }

    /// How many characters of a paragraph go in one text view (reader review finding 1). In the reviewer's runs a
    /// single text view of chapter 26's or 6's longest paragraph drew nothing at about 100 to 106 pt and drew at
    /// about 94 pt; by the estimate below that is a view roughly 85,000 to 110,000 points tall. The budget keeps
    /// each piece under about 4,000 points, estimating 0.5 em per character and 1.4 em per line. With the text
    /// 361 points wide (a 393-point phone) that is 5,157 characters at the default 20 pt, so only the longest
    /// paragraph in the book (5,144 characters) comes near it, and 895 at 48 pt.
    static func chunkBudget(fontSize: Double, width: Double) -> Int {
        let size = max(8, fontSize)
        let lines = 4_000 / (size * 1.4)
        let perLine = max(1, width) / (size * 0.5)
        return max(300, Int(lines * perLine))
    }

    /// A flowing block's units cut into pieces of whole sentences, each within `budget` characters. A sentence
    /// longer than the budget is a piece on its own. The pieces stack with no gap, so the paragraph reads on.
    static func chunks(_ units: [TextUnit], budget: Int) -> [[TextUnit]] {
        var out: [[TextUnit]] = []
        var current: [TextUnit] = []
        var length = 0
        for unit in units {
            let add = unit.text.count + (current.isEmpty ? 0 : 1)
            if !current.isEmpty, length + add > budget {
                out.append(current)
                current = []
                length = 0
            }
            current.append(unit)
            length += unit.text.count + (current.count > 1 ? 1 : 0)
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    /// Where a chapter opened at a place puts the sentence's start, as a share of the screen's height: about two
    /// lines below the top (reader review finding 5). Positions inside a paragraph are estimated by characters
    /// and can be a line or two off, so landing right at the top could hide the sentence's first words.
    static func openTarget(fontSize: Double, screenHeight: Double?) -> Double {
        guard let v = screenHeight, v > 0 else { return 0.1 }
        return min(0.4, 2 * fontSize * 1.4 / v)
    }

    /// The unit a chapter opens at: the Continue place when it is in this chapter and the unit still exists.
    /// Otherwise nil, and the chapter opens at its top.
    static func startUnit(for place: ContinuePlace?, in chapter: Chapter) -> String? {
        guard let place, place.chapter == chapter.key, chapter.units.contains(where: { $0.id == place.unit }) else { return nil }
        return place.unit
    }

    /// The chapter a unit ID belongs to: "11.42" is in 11, "16-17.3" in 16-17, "E.5" in E.
    static func chapterKey(ofUnit id: String) -> String? {
        guard let dot = id.lastIndex(of: ".") else { return nil }
        let key = String(id[..<dot])
        return key.isEmpty ? nil : key
    }

    // A sentence is a link to itself, so a tap knows which sentence it was. The scheme never leaves the app.

    static let unitScheme = "shirdivani-unit"

    static func unitURL(_ id: String) -> URL {
        var c = URLComponents()
        c.scheme = unitScheme
        c.host = "unit"
        c.queryItems = [URLQueryItem(name: "id", value: id)]
        return c.url!
    }

    static func unitID(from url: URL) -> String? {
        guard url.scheme == unitScheme,
              let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value,
              !id.isEmpty
        else { return nil }
        return id
    }

    /// The words the Continue banner shows under the chapter line: the unit's first words, or nil for a title
    /// or summary, so the banner shows the chapter's title instead of repeating its line (reader review finding 8).
    static func continueWords(_ unit: TextUnit) -> String? {
        unit.kind == .title || unit.kind == .summary ? nil : firstWords(unit.text)
    }

    // MARK: Words (#716)

    /// A unit's words, where they sit in its text: the whitespace-separated pieces with a letter or a digit in
    /// them. A piece with neither ("-", "--", "&") isn't a word and never lights on its own. The word timings
    /// count words the same way (scripts/word_timings.py, display_words).
    static func wordRanges(in text: String) -> [Range<String.Index>] {
        var out: [Range<String.Index>] = []
        var i = text.startIndex
        while i < text.endIndex {
            while i < text.endIndex, text[i].isWhitespace { i = text.index(after: i) }
            guard i < text.endIndex else { break }
            var j = i
            while j < text.endIndex, !text[j].isWhitespace { j = text.index(after: j) }
            if text[i..<j].contains(where: { $0.isLetter || $0.isNumber }) { out.append(i..<j) }
            i = j
        }
        return out
    }

    /// The first words of a unit, for the Continue banner (spec 3.1).
    static func firstWords(_ text: String, count: Int = 8) -> String {
        let words = text.split(separator: " ")
        return words.count <= count ? text : words.prefix(count).joined(separator: " ") + "\u{2026}"
    }
}
