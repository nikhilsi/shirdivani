import XCTest
@testable import ShirdiVaniCore

/// Spec 3.1, #718: search's rules (whole words in any order within one unit, capitals and punctuation, apostrophes,
/// the plural fold), its order (chapter titles first, then units in book order) and its cap of 200 units. The last
/// tests read the bundled book in data/app and skip when it isn't built.
final class SearchLogicTests: XCTestCase {

    // MARK: A small book

    /// Three readings whose book order isn't their keys' order: 2, then 10, then the Epilogue.
    private let index = ChapterIndex(chapters: [
        ChapterSummary(key: "2", order: 1, title: "Object of Writing the Work", chapterLine: "Chapter II", units: 4, words: 0),
        ChapterSummary(key: "10", order: 2, title: "Shama and the Snakes", chapterLine: "Chapter X", units: 4, words: 0),
        ChapterSummary(key: "E", order: 3, title: "Fala Shruti", chapterLine: "Epilogue", units: 2, words: 0),
    ])

    private let chapters = [
        Chapter(key: "E", order: 3, title: "Fala Shruti", chapterLine: "Epilogue", units: [
            TextUnit(id: "E.1", kind: .title, paragraph: 1, text: "Epilogue"),
            TextUnit(id: "E.2", kind: .sentence, paragraph: 2, text: "Shama saw a snake."),
        ]),
        Chapter(key: "2", order: 1, title: "Object of Writing the Work", chapterLine: "Chapter II", units: [
            TextUnit(id: "2.1", kind: .title, paragraph: 1, text: "Chapter II"),
            TextUnit(id: "2.2", kind: .sentence, paragraph: 2, text: "The snake-bite was cured; Shama said so."),
            TextUnit(id: "2.3", kind: .sentence, paragraph: 2, text: "Sai Baba's words don't change."),
            TextUnit(id: "2.4", kind: .sentence, paragraph: 3, text: "He said nothing more."),
        ]),
        Chapter(key: "10", order: 2, title: "Shama and the Snakes", chapterLine: "Chapter X", units: [
            TextUnit(id: "10.1", kind: .title, paragraph: 1, text: "Chapter X"),
            TextUnit(id: "10.2", kind: .summary, paragraph: 2, text: "Snakes - Mangoes - Boxes of Udi.",
                     displayParts: ["Snakes", "Mangoes", "Boxes of Udi."]),
            TextUnit(id: "10.3", kind: .sentence, paragraph: 3, text: "SHAMA, seeing the ‘Snake’, called out: 'Is it here?'"),
            TextUnit(id: "10.4", kind: .closing, paragraph: 4, text: "Bow to Shri Sai - Peace be to all",
                     displayParts: ["Bow to Shri Sai", "Peace be to all"]),
        ]),
    ]

    private lazy var logic = SearchLogic(index: index, chapters: chapters)

    private func unitIDs(_ query: String) -> [String] { logic.search(query).units.map(\.unit.id) }
    private func chapterKeys(_ query: String) -> [String] { logic.search(query).chapters.map(\.key) }

    /// Whether a typed word finds a word in the text.
    private func finds(_ typed: String, _ word: String) -> Bool { SearchLogic.forms(typed).contains(word) }

    // MARK: Words

    func testCapitalsAndPunctuationDontMatterAndAHyphenSplitsWords() {
        XCTAssertEqual(SearchLogic.words("The snake-bite was cured; SHAMA said so."),
                       ["the", "snake", "bite", "was", "cured", "shama", "said", "so"])
        XCTAssertEqual(SearchLogic.words("(Existence, Knowledge!) 1915?"), ["existence", "knowledge", "1915"])
        XCTAssertEqual(unitIDs("snake bite"), ["2.2"])
        XCTAssertEqual(unitIDs("SNAKE-BITE"), ["2.2"])
        XCTAssertEqual(unitIDs("  snake,,, bite!  "), ["2.2"])
    }

    func testApostrophes() {
        // Inside a word it keeps the word whole; "don" isn't a word of "don't".
        XCTAssertEqual(SearchLogic.words("don't"), ["don't"])
        XCTAssertEqual(unitIDs("don't"), ["2.3"])
        XCTAssertEqual(unitIDs("don"), [])
        // At the edges it's a quotation mark, straight or curly.
        XCTAssertEqual(SearchLogic.words("'Existence-knowledge-bliss', ‘Snake’ `Pulava'"),
                       ["existence", "knowledge", "bliss", "snake", "pulava"])
        // A possessive "'s", with either apostrophe, finds the word and the word finds it.
        XCTAssertEqual(SearchLogic.words("Baba's Baba’s devotees'"), ["baba", "baba", "devotees"])
        XCTAssertEqual(unitIDs("baba"), ["2.3"])
        XCTAssertEqual(unitIDs("Baba's"), ["2.3"])
        XCTAssertEqual(unitIDs("Baba’s words"), ["2.3"])
    }

    func testEmptyWhitespaceAndPunctuationOnlyQueriesFindNothing() {
        for query in ["", " ", "   \t\n ", "-", "' ' ...", "‘’"] {
            XCTAssertTrue(logic.search(query).isEmpty, "\(query.debugDescription) found something")
        }
    }

    // MARK: Matching

    func testWholeWordsOnlySoSaiDoesntFindSaid() {
        XCTAssertEqual(unitIDs("sai"), ["2.3", "10.4"])
        XCTAssertFalse(unitIDs("sai").contains("2.2"), "\"said\" isn't \"sai\"")
        XCTAssertEqual(unitIDs("said"), ["2.2", "2.4"])
        XCTAssertFalse(finds("sai", "said"))
        XCTAssertFalse(finds("said", "sai"))
        XCTAssertEqual(unitIDs("sha"), [], "no prefixes")
    }

    func testAllTypedWordsInOneUnitInAnyOrder() {
        XCTAssertEqual(unitIDs("Shama snake"), ["2.2", "10.3", "E.2"])
        XCTAssertEqual(unitIDs("snake Shama"), unitIDs("Shama snake"))
        // "cured" is in 2.2 and "snakes" in 10.2: words in two units don't make a match.
        XCTAssertEqual(unitIDs("cured mangoes"), [])
        XCTAssertEqual(unitIDs("shama shama snake"), unitIDs("Shama snake"))
    }

    func testAPluralCountsBothWays() {
        XCTAssertTrue(finds("snake", "snakes"))
        XCTAssertTrue(finds("snakes", "snake"))
        XCTAssertTrue(finds("box", "boxes"))
        XCTAssertTrue(finds("boxes", "box"))
        XCTAssertTrue(finds("mango", "mangoes"))
        XCTAssertTrue(finds("mangoes", "mango"))
        XCTAssertTrue(finds("house", "houses"))
        XCTAssertTrue(finds("houses", "house"))
        XCTAssertTrue(finds("kiss", "kisses"))
        XCTAssertTrue(finds("wish", "wishes"))
        XCTAssertTrue(finds("church", "churches"))
        XCTAssertTrue(finds("bhakta", "bhaktas"))
        // In the book: the summary says "Snakes", "Mangoes" and "Boxes".
        XCTAssertEqual(unitIDs("snakes"), ["2.2", "10.2", "10.3", "E.2"])
        XCTAssertEqual(unitIDs("mango"), ["10.2"])
        XCTAssertEqual(unitIDs("box"), ["10.2"])
    }

    func testThePluralFoldKeepsShortWordsApart() {
        for (a, b) in [("is", "i"), ("was", "wa"), ("his", "hi"), ("yes", "ye"), ("its", "it"), ("uses", "us"),
                       ("as", "a"), ("has", "ha"), ("does", "do"), ("goes", "go"),
                       ("his", "hiss"), ("pass", "pas"), ("notes", "not"), ("planes", "plan"), ("bases", "bass")] {
            XCTAssertFalse(finds(a, b), "\(a) finds \(b)")
            XCTAssertFalse(finds(b, a), "\(b) finds \(a)")
        }
        XCTAssertEqual(SearchLogic.forms("is"), ["is"])
        XCTAssertEqual(SearchLogic.forms("i"), ["i"])
        // "Is" in 10.3 is found by "is", and "is" finds nothing else here.
        XCTAssertEqual(unitIDs("is"), ["10.3"])
    }

    func testTheFoldGoesBothWays() {
        let words = ["snake", "snakes", "box", "boxes", "mango", "mangoes", "is", "his", "hiss", "was", "yes", "notes",
                     "not", "house", "houses", "kiss", "kisses", "bus", "buses", "use", "uses", "us", "news", "new"]
        for a in words {
            for b in words {
                XCTAssertEqual(finds(a, b), finds(b, a), "\(a) and \(b)")
            }
        }
    }

    // MARK: What's searched and the order

    func testChapterTitlesComeFirstThenUnitsInBookOrder() {
        let results = logic.search("shama snakes")
        XCTAssertEqual(results.chapters.map(\.key), ["10"])
        // Chapter 2, then 10, then the Epilogue: the index's order, not the keys' or the files'.
        XCTAssertEqual(results.units.map(\.unit.id), ["2.2", "10.3", "E.2"])
        XCTAssertEqual(results.units.map(\.chapterLine), ["Chapter II", "Chapter X", "Epilogue"])
        XCTAssertEqual(chapterKeys("writing work"), ["2"])
        XCTAssertEqual(chapterKeys("fala"), ["E"])
        XCTAssertEqual(unitIDs("fala"), [], "a title is a chapter row, not a unit")
    }

    func testTheTitleUnitIsntSearched() {
        XCTAssertEqual(unitIDs("chapter"), [])
        XCTAssertEqual(unitIDs("epilogue"), [])
    }

    func testAChapterThatDidntDecodeIsStillFoundByItsTitle() {
        let partial = SearchLogic(index: index, chapters: chapters.filter { $0.key != "10" })
        XCTAssertEqual(partial.search("snakes").chapters.map(\.key), ["10"])
        XCTAssertEqual(partial.search("snakes").units.map(\.unit.id), ["2.2", "E.2"])
    }

    func testRowWords() {
        let summary = chapters[2].units[1], closing = chapters[2].units[3], sentence = chapters[1].units[1]
        XCTAssertEqual(SearchLogic.rowWords(summary), "Snakes\nMangoes\nBoxes of Udi.")
        XCTAssertEqual(SearchLogic.rowWords(closing), "Bow to Shri Sai\nPeace be to all")
        XCTAssertEqual(SearchLogic.rowWords(sentence), sentence.text)
    }

    // MARK: The cap

    func testAtMost200UnitsTheFirstInBookOrderAndChapterRowsUncounted() {
        let summaries = (1...3).map {
            ChapterSummary(key: "\($0)", order: $0, title: "Udi \($0)", chapterLine: "Chapter \($0)", units: 101, words: 0)
        }
        let big = summaries.map { s in
            Chapter(key: s.key, order: s.order, title: s.title, chapterLine: s.chapterLine, units:
                [TextUnit(id: "\(s.key).1", kind: .title, paragraph: 1, text: s.chapterLine)]
                + (2...101).map { TextUnit(id: "\(s.key).\($0)", kind: .sentence, paragraph: $0, text: "Baba gave Udi.") })
        }
        let results = SearchLogic(index: ChapterIndex(chapters: summaries), chapters: big).search("udi")
        XCTAssertEqual(results.chapters.count, 3)
        XCTAssertEqual(results.units.count, SearchLogic.maxUnits)
        XCTAssertEqual(SearchLogic.maxUnits, 200)
        XCTAssertEqual(results.units.first?.unit.id, "1.2")
        XCTAssertEqual(results.units.last?.unit.id, "2.101")
    }

    // MARK: The bundled book

    private func bundledBook() throws -> SearchLogic {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }      // .../Tests/ShirdiVaniCoreTests/file -> repo root
        let dir = url.appendingPathComponent("data/app")
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("index.json").path) else {
            throw XCTSkip("data/app isn't built. Run scripts/fetch_text.py and scripts/build_app_data.py first.")
        }
        let index = try DataFile.decode(ChapterIndex.self, at: dir.appendingPathComponent("index.json"))
        let chapters = try index.chapters.map {
            try DataFile.decode(Chapter.self, at: dir.appendingPathComponent("chapters/\($0.key).json"))
        }
        return SearchLogic(index: index, chapters: chapters)
    }

    func testShamaSnakeFindsItsFourUnitsInTheBook() throws {
        let book = try bundledBook()
        let results = book.search("Shama snake")
        XCTAssertEqual(results.units.map(\.unit.id), ["23.2", "23.26", "23.32", "23.47"])
        XCTAssertEqual(results.chapters, [])
        XCTAssertEqual(book.search("snakes SHAMA").units.map(\.unit.id), ["23.2", "23.26", "23.32", "23.47"])
    }

    func testSaiInTheBookFindsSaiNeverSaidAndStopsAt200() throws {
        let book = try bundledBook()
        let units = book.search("sai").units
        XCTAssertEqual(units.count, 200, "the book has far more than 200 units with Sai")
        for hit in units {
            XCTAssertFalse(Set(SearchLogic.words(hit.unit.text)).isDisjoint(with: ["sai", "sais"]), "\(hit.unit.id) has no Sai")
        }
        // 1.48 has "said" and no "Sai", early enough in the book that the cap can't be what hides it.
        XCTAssertTrue(book.search("said").units.contains { $0.unit.id == "1.48" })
        XCTAssertFalse(units.contains { $0.unit.id == "1.48" })
    }
}
