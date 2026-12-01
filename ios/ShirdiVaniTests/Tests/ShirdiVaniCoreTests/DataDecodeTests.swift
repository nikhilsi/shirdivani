import XCTest
@testable import ShirdiVaniCore

/// Spec 6, steps 1 and 2: the index and every chapter file decode with the app's models, in book order.
/// Reads data/app, which scripts/build_app_data.py writes; skips when it isn't built.
final class DataDecodeTests: XCTestCase {

    private func dataDir() throws -> URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }      // .../Tests/ShirdiVaniCoreTests/file -> repo root
        let dir = url.appendingPathComponent("data/app")
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("index.json").path) else {
            throw XCTSkip("data/app isn't built. Run scripts/fetch_text.py and scripts/build_app_data.py first.")
        }
        return dir
    }

    private func index() throws -> ChapterIndex {
        try DataFile.decode(ChapterIndex.self, at: dataDir().appendingPathComponent("index.json"))
    }

    private func chapter(_ key: String) throws -> Chapter {
        try DataFile.decode(Chapter.self, at: dataDir().appendingPathComponent("chapters/\(key).json"))
    }

    /// The 48 readings: chapters 1 to 50 with three pairs joined, then the Epilogue (spec 2).
    func testIndexHasTheFortyEightReadingsInOrder() throws {
        let chapters = try index().chapters
        XCTAssertEqual(chapters.count, 48)
        XCTAssertEqual(chapters.map(\.order), Array(1...48))
        var expected = (1...50).map(String.init).filter { !["16", "17", "18", "19", "43", "44"].contains($0) }
        expected.insert("16-17", at: 15)
        expected.insert("18-19", at: 16)
        expected.insert("43-44", at: 40)
        expected.append("E")
        XCTAssertEqual(chapters.map(\.key), expected)
        XCTAssertEqual(Set(chapters.map(\.key)).count, 48)
        XCTAssertNil(chapters.last?.number, "the Epilogue has no number in lists")
        for c in chapters { XCTAssertFalse(c.title.isEmpty, "\(c.key) has no title") }
    }

    /// Every chapter file decodes, matches its index entry, opens with its title and ends with the closing
    /// line (a note may follow it, as in chapter 8), and every unit ID starts with the chapter's key.
    func testEveryChapterDecodes() throws {
        var units = 0
        for summary in try index().chapters {
            let c = try chapter(summary.key)
            XCTAssertEqual(c.key, summary.key)
            XCTAssertEqual(c.order, summary.order)
            XCTAssertEqual(c.title, summary.title)
            XCTAssertEqual(c.chapterLine, summary.chapterLine)
            XCTAssertEqual(c.units.count, summary.units, "\(c.key): unit count differs from the index")
            XCTAssertEqual(c.units.first?.kind, .title, "\(c.key) doesn't open with its title")
            XCTAssertTrue(c.units.contains { $0.kind == .closing }, "\(c.key) has no closing line")
            XCTAssertTrue(c.units.contains { $0.kind == .sentence }, "\(c.key) has no sentences")
            for u in c.units {
                XCTAssertTrue(u.id.hasPrefix("\(c.key)."), "\(u.id) isn't in chapter \(c.key)")
                XCTAssertFalse(u.text.trimmingCharacters(in: .whitespaces).isEmpty, "\(u.id) is empty")
            }
            XCTAssertEqual(Set(c.units.map(\.id)).count, c.units.count, "\(c.key) repeats an ID")
            units += c.units.count
        }
        XCTAssertGreaterThan(units, 5000)
    }

    /// The reader's grouping keeps every unit once, in order.
    func testParagraphsKeepEveryUnitInOrder() throws {
        for key in ["1", "11", "16-17", "E"] {
            let c = try chapter(key)
            XCTAssertEqual(c.paragraphs.flatMap { $0 }.map(\.id), c.units.map(\.id), "chapter \(key)")
        }
    }

    /// Summaries and closing lines split at the page's "--" into their parts.
    func testPartsSplitAtTheDoubleHyphen() {
        let unit = TextUnit(id: "11.102", kind: .closing, paragraph: 40, text: "Bow to Shri Sai -- Peace be to all")
        XCTAssertEqual(unit.parts, ["Bow to Shri Sai", "Peace be to all"])
        let plain = TextUnit(id: "11.3", kind: .sentence, paragraph: 3, text: "Let us now describe Sai.")
        XCTAssertEqual(plain.parts, ["Let us now describe Sai."])
    }

    /// The data build's split wins over the "--" split: it knows the page's " - " breaks and the compound
    /// words (reader review finding 7). Every summary and closing line in the data carries one.
    func testBuiltPartsSplitEverySummaryAndClosing() throws {
        let json = #"{"id": "3.2", "kind": "summary", "paragraph": 2, "text": "Beacon - Light - His Motherly Love", "parts": ["Beacon-Light", "His Motherly Love"]}"#
        let unit = try JSONDecoder().decode(TextUnit.self, from: Data(json.utf8))
        XCTAssertEqual(unit.parts, ["Beacon-Light", "His Motherly Love"])
        for key in ["2", "3", "8", "E"] {
            let c = try chapter(key)
            for u in c.units where u.kind == .summary || u.kind == .closing {
                XCTAssertNotNil(u.displayParts, "\(u.id) has no built parts")
            }
            let closing = try XCTUnwrap(c.units.first { $0.kind == .closing })
            XCTAssertEqual(closing.parts.count, 2, "\(key)'s closing line is two lines")
        }
    }
}
