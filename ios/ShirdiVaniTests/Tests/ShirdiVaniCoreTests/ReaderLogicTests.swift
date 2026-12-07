import XCTest
@testable import ShirdiVaniCore

/// Step 3: the reader's logic (spec 3.2, 3.4, 7). The blocks the page is drawn in, where a unit sits in its
/// block, the Continue place found from the blocks' frames, opening at a place, and a sentence's tap ID.
final class ReaderLogicTests: XCTestCase {

    private func unit(_ id: String, _ kind: TextUnit.Kind, _ paragraph: Int, _ text: String) -> TextUnit {
        TextUnit(id: id, kind: kind, paragraph: paragraph, text: text)
    }

    /// A small chapter: a title, a summary, a heading, a paragraph of three sentences, a one-sentence
    /// paragraph and the closing line.
    private var chapter: Chapter {
        Chapter(key: "11", order: 11, title: "Sai, as Sagun Brahman", chapterLine: "Chapter XI", units: [
            unit("11.1", .title, 1, "Chapter XI"),
            unit("11.2", .summary, 2, "Sai, as Sagun Brahman -- Dr. Pandit's Worship"),
            unit("11.3", .heading, 3, "Sai as Sagun Brahman"),
            unit("11.4", .sentence, 4, "There are two aspects."),          // 22 characters, 0 to 22
            unit("11.5", .sentence, 4, "The Nirgun is formless."),         // 23, from 23 to 46
            unit("11.6", .sentence, 4, "So let us start."),                // 16, from 47 to 63
            unit("11.7", .sentence, 5, "Amen!"),
            unit("11.8", .closing, 6, "Bow to Shri Sai -- Peace be to all"),
        ])
    }

    // MARK: Blocks

    func testSentencesOfOneParagraphShareABlock() {
        let blocks = ReaderLogic.blocks(chapter)
        XCTAssertEqual(blocks.map(\.kind), [.title, .summary, .heading, .sentence, .sentence, .closing])
        XCTAssertEqual(blocks.map(\.index), Array(0..<6))
        XCTAssertEqual(blocks[3].units.map(\.id), ["11.4", "11.5", "11.6"])
        XCTAssertEqual(blocks.flatMap(\.units).map(\.id), chapter.units.map(\.id), "every unit once, in order")
        XCTAssertTrue(blocks[3].flows)
        XCTAssertFalse(blocks[2].flows)
        XCTAssertEqual(ReaderLogic.block(of: "11.5", in: blocks)?.index, 3)
        XCTAssertNil(ReaderLogic.block(of: "12.1", in: blocks))
    }

    func testRangesAndLengthMatchTheJoinedText() {
        let block = ReaderLogic.blocks(chapter)[3]
        let joined = block.units.map(\.text).joined(separator: " ")
        XCTAssertEqual(block.length, joined.count)
        for r in block.ranges {
            let s = joined.index(joined.startIndex, offsetBy: r.start)
            let e = joined.index(joined.startIndex, offsetBy: r.end)
            XCTAssertEqual(String(joined[s..<e]), block.units.first { $0.id == r.id }?.text)
        }
    }

    func testPositionIsTheUnitsShareOfItsBlock() {
        let block = ReaderLogic.blocks(chapter)[3]       // 63 characters
        XCTAssertEqual(ReaderLogic.position(of: "11.4", in: block, at: .start), 0, accuracy: 1e-9)
        XCTAssertEqual(ReaderLogic.position(of: "11.5", in: block, at: .start), 23.0 / 63, accuracy: 1e-9)
        XCTAssertEqual(ReaderLogic.position(of: "11.6", in: block), (47.0 + 63) / 2 / 63, accuracy: 1e-9)
        XCTAssertEqual(ReaderLogic.position(of: "nope", in: block), 0)
        let single = ReaderLogic.blocks(chapter)[4]
        XCTAssertEqual(ReaderLogic.position(of: "11.7", in: single), 0.5, accuracy: 1e-9)
    }

    /// The anchor puts the unit's start where it's asked for: block top = a*(V - H), start = top + s*H.
    func testAnchorPutsTheStartAtTheTarget() {
        func landing(_ a: Double, s: Double, h: Double, v: Double) -> Double { a * (v - h) + s * h }
        for (s, h, v) in [(0.3, 4000.0, 1500.0), (0.5, 600.0, 1500.0), (0.5, 2500.0, 1600.0)] {
            let a = ReaderLogic.anchor(start: s, blockHeight: h, screenHeight: v, target: 1.0 / 3)
            XCTAssertEqual(landing(a, s: s, h: h, v: v), v / 3, accuracy: 0.5, "s \(s) h \(h) v \(v)")
        }
        // A target it can't reach is kept in range, and the start stays on screen.
        let early = ReaderLogic.anchor(start: 0.05, blockHeight: 4000, screenHeight: 1500, target: 1.0 / 3)
        XCTAssertEqual(early, 0)
        XCTAssertLessThan(landing(early, s: 0.05, h: 4000, v: 1500), 1500)
        let late = ReaderLogic.anchor(start: 0.8, blockHeight: 2500, screenHeight: 1600, target: 1.0 / 3)
        XCTAssertEqual(late, 1)
        XCTAssertLessThan(landing(late, s: 0.8, h: 2500, v: 1600), 1600)
        // Without heights it falls back to the start's share.
        XCTAssertEqual(ReaderLogic.anchor(start: 0.4, blockHeight: nil, screenHeight: 900, target: 0.3), 0.4)
        XCTAssertEqual(ReaderLogic.anchor(start: 0.4, blockHeight: 900, screenHeight: 900, target: 0.3), 0.4)
    }

    /// A unit opened marked leaves the anchor out of range (phone test T20). The start then reaches the target near
    /// the top of a tall paragraph and near its end too. Kept in range, the same cases miss it.
    func testAnchorOutOfRangeReachesTheTarget() {
        func landing(_ a: Double, s: Double, h: Double, v: Double) -> Double { a * (v - h) + s * h }
        // 23.32 at the default size: 9.3% into a paragraph of about 1,460 points, on a page about 610 points tall.
        for (s, h, v) in [(0.093, 1460.0, 610.0), (0.05, 4000, 1500), (0.8, 2500, 1600), (0.9, 300, 610)] {
            let a = ReaderLogic.anchor(start: s, blockHeight: h, screenHeight: v, target: 1.0 / 3, inRange: false)
            XCTAssertEqual(landing(a, s: s, h: h, v: v), v / 3, accuracy: 0.5, "s \(s) h \(h) v \(v)")
            let kept = ReaderLogic.anchor(start: s, blockHeight: h, screenHeight: v, target: 1.0 / 3)
            XCTAssertGreaterThan(abs(landing(kept, s: s, h: h, v: v) - v / 3), 50, "kept in range, s \(s) misses")
        }
        // The fallbacks are the same either way.
        XCTAssertEqual(ReaderLogic.anchor(start: 0.4, blockHeight: nil, screenHeight: 900, target: 0.3, inRange: false), 0.4)
        XCTAssertEqual(ReaderLogic.anchor(start: 0.4, blockHeight: 900, screenHeight: 900, target: 0.3, inRange: false), 0.4)
        // 23.32 on the iPad: its paragraph about as tall as the page gives a far out of range, about -46. On the
        // Simulator it landed where the algebra says (marked sentence review, nit 1).
        let ipad = ReaderLogic.anchor(start: 189.0 / 2022, blockHeight: 965, screenHeight: 960, target: 1.0 / 3, inRange: false)
        XCTAssertEqual(ipad, -46, accuracy: 1)
        XCTAssertEqual(landing(ipad, s: 189.0 / 2022, h: 965, v: 960), 320, accuracy: 0.5)
    }

    // MARK: Landing a unit opened marked (the first device run, Dec 6)

    /// A unit's start in a piece of a paragraph, in UTF-16 code units, as the text's own layout counts them: a letter
    /// outside the basic plane counts two, and the space between units one. (A probe of Text.Layout on macOS, Dec 6:
    /// in "A 🌼 é here." the flower takes indices 2 and 3, and the space after it is 4.) In the built book no unit has
    /// such a letter or a combining mark, so the two counts agree there.
    func testUTF16StartCountsAsTheLayoutDoes() {
        let units = [unit("1.1", .sentence, 1, "Om Sai."), unit("1.2", .sentence, 1, "A 🌼 here."), unit("1.3", .sentence, 1, "Then.")]
        XCTAssertEqual(ReaderLogic.utf16Start(of: "1.1", in: units), 0)
        XCTAssertEqual(ReaderLogic.utf16Start(of: "1.2", in: units), 8)             // "Om Sai." and a space
        XCTAssertEqual(ReaderLogic.utf16Start(of: "1.3", in: units), 8 + 10 + 1)    // "A 🌼 here." is 9 characters, 10 in UTF-16
        XCTAssertNil(ReaderLogic.utf16Start(of: "1.4", in: units))
    }

    /// A landing is checked once the page settles: a miss of more than a line is landed again. 26.60 at AX-XL on the
    /// 393-point Simulator (Dec 6): placed by the estimate, its first line was at 30 points, against a target of 185 in a
    /// 554-point page, with 66-point lines. Placed by its measured start, at 185.
    func testAMissOfMoreThanALineIsLandedAgain() {
        XCTAssertTrue(ReaderLogic.missed(y: 30, screenHeight: 554, target: 1.0 / 3, line: 66))
        XCTAssertFalse(ReaderLogic.missed(y: 185, screenHeight: 554, target: 1.0 / 3, line: 66))
        XCTAssertFalse(ReaderLogic.missed(y: 185 + 60, screenHeight: 554, target: 1.0 / 3, line: 66))
        XCTAssertTrue(ReaderLogic.missed(y: 185 + 70, screenHeight: 554, target: 1.0 / 3, line: 66))
        XCTAssertTrue(ReaderLogic.missed(y: 6507, screenHeight: 554, target: 1.0 / 3, line: 66))     // the device run's turn
    }

    /// The reader has scrolled since the landing when the page's content moved while it kept its size. The text flowing
    /// again changes the content's size and can move it too, and isn't the reader's doing: the marked unit lands again
    /// then (the device run review, finding 2).
    func testScrolledSinceLandingIsAMoveAtTheSameSize() {
        func scrolled(_ y: Double, _ width: Double = 381, _ height: Double = 80_000) -> Bool {
            ReaderLogic.scrolledSinceLanding(landedY: -12390, landedWidth: 381, landedHeight: 80_000, y: y, width: width, height: height)
        }
        XCTAssertFalse(scrolled(-12390))
        XCTAssertFalse(scrolled(-12385))                    // within 8 points
        XCTAssertTrue(scrolled(-13643))                     // two swipes up
        XCTAssertTrue(scrolled(-12350, 381.5, 80_000.5))    // under a point of size change is no change
        // Turned upright: the page kept its offset while the text flowed again from a wide column into a narrow one.
        XCTAssertFalse(scrolled(-12390, 700, 40_000))
        XCTAssertFalse(scrolled(-2000, 700, 40_000))
        // The text size changed at the same width: taller content, and the offset can move too.
        XCTAssertFalse(scrolled(-15000, 381, 120_000))
    }

    // MARK: The first visible unit (spec 3.4)

    func testFirstUnitPassesBlocksWhollyAbove() {
        let blocks = ReaderLogic.blocks(chapter)
        let frames: [Int: BlockFrame] = [
            0: BlockFrame(top: -400, bottom: -300),
            1: BlockFrame(top: -280, bottom: -200),
            2: BlockFrame(top: 10, bottom: 40),
            3: BlockFrame(top: 60, bottom: 260),
        ]
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, blocks: blocks, frames: frames), "11.3")
    }

    func testABlockExactlyAtTheTopCounts() {
        let blocks = ReaderLogic.blocks(chapter)
        let frames: [Int: BlockFrame] = [2: BlockFrame(top: -40, bottom: 0), 3: BlockFrame(top: 0, bottom: 200)]
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, blocks: blocks, frames: frames), "11.4")
    }

    func testInACutBlockTheFirstSentenceStartingBelowTheEdgeWins() {
        let blocks = ReaderLogic.blocks(chapter)
        // The paragraph runs from -100 to 100, so the top edge cuts it halfway: character 31.5 of 63.
        // 11.5 starts at 23 (above the edge), 11.6 at 47 (below it).
        let frames: [Int: BlockFrame] = [3: BlockFrame(top: -100, bottom: 100), 4: BlockFrame(top: 110, bottom: 140)]
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, blocks: blocks, frames: frames), "11.6")
        // Cut near its bottom, past the last sentence's start: the next block's first unit.
        let late: [Int: BlockFrame] = [3: BlockFrame(top: -190, bottom: 10), 4: BlockFrame(top: 20, bottom: 50)]
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, blocks: blocks, frames: late), "11.7")
        // Cut just below its top: the second sentence.
        let early: [Int: BlockFrame] = [3: BlockFrame(top: -10, bottom: 190)]
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, blocks: blocks, frames: early), "11.5")
    }

    func testBlocksWithoutAFrameAreSkippedAndNothingVisibleIsNil() {
        let blocks = ReaderLogic.blocks(chapter)
        XCTAssertNil(ReaderLogic.firstUnit(atOrBelow: 0, blocks: blocks, frames: [:]))
        XCTAssertNil(ReaderLogic.firstUnit(atOrBelow: 0, blocks: blocks, frames: [5: BlockFrame(top: -50, bottom: -10)]))
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, blocks: blocks, frames: [5: BlockFrame(top: 300, bottom: 340)]), "11.8")
    }

    // MARK: The Continue place

    /// At the largest sizes a sentence can be taller than the screen. When the top edge cuts it and the next
    /// sentence starts below the screen, the cut sentence is the place, not the one screens further on
    /// (reader review finding 4).
    func testACutSentenceIsKeptWhenTheNextStartsBelowTheScreen() {
        let blocks = ReaderLogic.blocks(chapter)
        // The paragraph (63 characters) is 6,300 points tall: 100 points a character. The top edge is at 500
        // inside "There are two aspects." (0 to 22, so 0 to 2,200); the next sentence starts at 2,300.
        let frames: [Int: BlockFrame] = [3: BlockFrame(top: -500, bottom: 5_800), 4: BlockFrame(top: 5_820, bottom: 5_900)]
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, bottom: 800, blocks: blocks, frames: frames), "11.4")
        // Without the screen's bottom, the old rule: the next sentence to start.
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, blocks: blocks, frames: frames), "11.5")
        // With a screen tall enough to show that start, it is the place.
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, bottom: 3_000, blocks: blocks, frames: frames), "11.5")
        // The paragraph's last sentence cut, and the next block starting below the screen: keep the cut one.
        let tail: [Int: BlockFrame] = [3: BlockFrame(top: -5_000, bottom: 1_300), 4: BlockFrame(top: 1_320, bottom: 1_400)]
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, bottom: 800, blocks: blocks, frames: tail), "11.6")
        XCTAssertEqual(ReaderLogic.firstUnit(atOrBelow: 0, bottom: 2_000, blocks: blocks, frames: tail), "11.7")
    }

    /// The text size cap and the pieces a long paragraph is cut into (reader review finding 1).
    func testTheFontCapAndTheParagraphPieces() {
        XCTAssertEqual(ReaderLogic.readerFontSize(20), 20)
        XCTAssertEqual(ReaderLogic.readerFontSize(106), ReaderLogic.maxFontSize)
        // At the default size on a phone the budget is more than the longest paragraph (5,144 characters).
        XCTAssertGreaterThan(ReaderLogic.chunkBudget(fontSize: 20, width: 361), 5_144)
        XCTAssertLessThan(ReaderLogic.chunkBudget(fontSize: 48, width: 361), 1_000)
        XCTAssertLessThan(ReaderLogic.chunkBudget(fontSize: 48, width: 361), ReaderLogic.chunkBudget(fontSize: 30, width: 361))
        let units = chapter.units.filter { $0.paragraph == 4 }      // 22, 23 and 16 characters
        XCTAssertEqual(ReaderLogic.chunks(units, budget: 1_000).map { $0.map(\.id) }, [["11.4", "11.5", "11.6"]])
        XCTAssertEqual(ReaderLogic.chunks(units, budget: 46).map { $0.map(\.id) }, [["11.4", "11.5"], ["11.6"]])
        XCTAssertEqual(ReaderLogic.chunks(units, budget: 10).map { $0.map(\.id) }, [["11.4"], ["11.5"], ["11.6"]],
                       "a sentence over the budget is a piece of its own")
        XCTAssertEqual(ReaderLogic.chunks(units, budget: 46).flatMap { $0 }.map(\.id), units.map(\.id), "nothing lost")
    }

    /// Opening at a place lands the sentence's start about two lines below the top (reader review finding 5).
    func testOpeningLandsTwoLinesDown() {
        XCTAssertEqual(ReaderLogic.openTarget(fontSize: 20, screenHeight: 700), 2 * 20 * 1.4 / 700, accuracy: 1e-9)
        XCTAssertEqual(ReaderLogic.openTarget(fontSize: 48, screenHeight: 600), 2 * 48 * 1.4 / 600, accuracy: 1e-9)
        XCTAssertEqual(ReaderLogic.openTarget(fontSize: 48, screenHeight: 200), 0.4, "never past 40% of the screen")
        XCTAssertEqual(ReaderLogic.openTarget(fontSize: 20, screenHeight: nil), 0.1)
    }

    /// The Continue banner shows the chapter's title for a title or summary, not its line again (finding 8).
    func testTheBannersWords() {
        XCTAssertNil(ReaderLogic.continueWords(chapter.units[0]))
        XCTAssertNil(ReaderLogic.continueWords(chapter.units[1]))
        XCTAssertEqual(ReaderLogic.continueWords(chapter.units[3]), "There are two aspects.")
    }

    /// A place saved before the seconds existed still decodes, and one with seconds keeps them (finding 6).
    func testOldPlacesStillDecode() throws {
        let old = try JSONDecoder().decode(ContinuePlace.self, from: Data(#"{"chapter":"6","unit":"6.105"}"#.utf8))
        XCTAssertEqual(old, ContinuePlace(chapter: "6", unit: "6.105"))
        XCTAssertNil(old.seconds)
        let timed = ContinuePlace(chapter: "11", unit: "11.12", seconds: 92.5)
        XCTAssertEqual(try JSONDecoder().decode(ContinuePlace.self, from: JSONEncoder().encode(timed)), timed)
    }

    func testOpeningAtTheContinuePlace() {
        XCTAssertEqual(ReaderLogic.startUnit(for: ContinuePlace(chapter: "11", unit: "11.5"), in: chapter), "11.5")
        XCTAssertNil(ReaderLogic.startUnit(for: ContinuePlace(chapter: "12", unit: "12.5"), in: chapter), "another chapter opens at the top")
        XCTAssertNil(ReaderLogic.startUnit(for: ContinuePlace(chapter: "11", unit: "11.99"), in: chapter), "a unit that no longer exists opens at the top")
        XCTAssertNil(ReaderLogic.startUnit(for: nil, in: chapter))
    }

    func testThePlaceSavesAndRestores() throws {
        let place = ContinuePlace(chapter: "16-17", unit: "16-17.40")
        let data = try JSONEncoder().encode(place)
        XCTAssertEqual(try JSONDecoder().decode(ContinuePlace.self, from: data), place)
    }

    func testChapterKeyOfAUnit() {
        XCTAssertEqual(ReaderLogic.chapterKey(ofUnit: "11.42"), "11")
        XCTAssertEqual(ReaderLogic.chapterKey(ofUnit: "16-17.3"), "16-17")
        XCTAssertEqual(ReaderLogic.chapterKey(ofUnit: "E.5"), "E")
        XCTAssertNil(ReaderLogic.chapterKey(ofUnit: "11"))
        XCTAssertNil(ReaderLogic.chapterKey(ofUnit: ".5"))
    }

    // MARK: A tap on a sentence

    func testUnitLinksRoundTrip() {
        for id in ["11.42", "16-17.3", "43-44.120", "E.5"] {
            XCTAssertEqual(ReaderLogic.unitID(from: ReaderLogic.unitURL(id)), id)
        }
        XCTAssertNil(ReaderLogic.unitID(from: URL(string: "https://saibaba.org")!))
        XCTAssertNil(ReaderLogic.unitID(from: URL(string: "shirdivani-unit://unit")!))
    }

    func testFirstWordsForTheBanner() {
        XCTAssertEqual(ReaderLogic.firstWords("Amen!"), "Amen!")
        XCTAssertEqual(ReaderLogic.firstWords("one two three four five six seven eight nine ten"),
                       "one two three four five six seven eight\u{2026}")
    }

    // MARK: The real book

    /// Every chapter's blocks hold every unit once, in order, and no block mixes kinds.
    func testEveryChaptersBlocksKeepEveryUnit() throws {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let dir = url.appendingPathComponent("data/app")
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("index.json").path) else {
            throw XCTSkip("data/app isn't built")
        }
        let index = try DataFile.decode(ChapterIndex.self, at: dir.appendingPathComponent("index.json"))
        for summary in index.chapters {
            let c = try DataFile.decode(Chapter.self, at: dir.appendingPathComponent("chapters/\(summary.key).json"))
            let blocks = ReaderLogic.blocks(c)
            XCTAssertEqual(blocks.flatMap(\.units).map(\.id), c.units.map(\.id), summary.key)
            for b in blocks { XCTAssertEqual(Set(b.units.map(\.kind)).count, 1, "\(summary.key) block \(b.index) mixes kinds") }
            XCTAssertEqual(blocks.first?.kind, .title, summary.key)
        }
    }

    // MARK: Words (#716)

    private func words(_ text: String) -> [String] { ReaderLogic.wordRanges(in: text).map { String(text[$0]) } }

    /// The app's split matches word_timings.py's display_words (scripts/tests/test_word_timings.py has the same
    /// cases): whitespace-separated pieces with a letter or a digit.
    func testWordsArePiecesWithALetterOrADigit() {
        XCTAssertEqual(words("Baba - the Fakir -- came: :- & went."), ["Baba", "the", "Fakir", "came:", "went."])
        XCTAssertEqual(words("In 1916 (or so) the court-yard of Baba's 'Masjid' saw (1) Mhalsapati and (2) \"Shama\"."),
                       ["In", "1916", "(or", "so)", "the", "court-yard", "of", "Baba's", "'Masjid'", "saw", "(1)",
                        "Mhalsapati", "and", "(2)", "\"Shama\"."])
        XCTAssertEqual(words("( \" , ; ! . ? -"), [])
        XCTAssertEqual(words(""), [])
        XCTAssertEqual(words("  Sai  "), ["Sai"])
    }
}
