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

/// A place in the book: the chapter and the unit to pick up at (spec 3.4).
nonisolated struct ContinuePlace: Codable, Hashable {
    let chapter: String
    let unit: String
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

    /// Where a unit sits in its block, from 0 (the block's top) to 1 (its bottom), by characters. Following the
    /// voice scrolls to the middle of the sentence being read; opening at a place scrolls to its start.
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
    static func anchor(start: Double, blockHeight: Double?, screenHeight: Double?, target: Double) -> Double {
        guard let h = blockHeight, let v = screenHeight, h > 0, v > 0, abs(v - h) > 1 else { return min(1, max(0, start)) }
        let a = (target * v - start * h) / (v - h)
        return min(1, max(0, a))
    }

    /// The Continue place when reading without audio (spec 3.4): the first unit whose top edge is at or below
    /// the top of the reading area. Blocks wholly above it are passed over. In a block cut by the top edge,
    /// the line is placed by its share of the block's height, and the first unit starting at or after that
    /// point is the answer; if none does, the next block's first unit is. Blocks without a frame (not laid out)
    /// are skipped. Nil when no block qualifies.
    static func firstUnit(atOrBelow top: Double, blocks: [ReaderBlock], frames: [Int: BlockFrame]) -> String? {
        for block in blocks {
            guard let f = frames[block.index] else { continue }
            if f.bottom <= top { continue }
            if f.top >= top { return block.units.first?.id }
            let height = f.bottom - f.top
            guard height > 0 else { continue }
            let cut = (top - f.top) / height * Double(block.length)
            if let r = block.ranges.first(where: { Double($0.start) >= cut }) { return r.id }
        }
        return nil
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

    /// The first words of a unit, for the Continue banner (spec 3.1).
    static func firstWords(_ text: String, count: Int = 8) -> String {
        let words = text.split(separator: " ")
        return words.count <= count ? text : words.prefix(count).joined(separator: " ") + "\u{2026}"
    }
}
