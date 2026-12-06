import XCTest
@testable import ShirdiVaniCore

/// Spec 3.1, #718: search's rules (whole words in any order within one unit, capitals, accents and punctuation,
/// apostrophes, hyphens, the plural fold, chapter numbers), what's searched and its order (chapter rows first, then
/// every unit found, in book order). The last tests read the bundled book in data/app and skip when it isn't built.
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

    func testCapitalsAndPunctuationDontMatter() {
        XCTAssertEqual(SearchLogic.words("(Existence, Knowledge!) 1915?"), ["existence", "knowledge", "1915"])
        XCTAssertEqual(unitIDs("snake bite"), ["2.2"])
        XCTAssertEqual(unitIDs("  snake,,, bite!  "), ["2.2"])
    }

    func testAHyphenatedWordIsItsPartsAndTheJoinedWord() {
        XCTAssertEqual(SearchLogic.words("The snake-bite was cured; SHAMA said so."),
                       ["the", "snake", "bite", "snakebite", "was", "cured", "shama", "said", "so"])
        XCTAssertEqual(unitIDs("snakebite"), ["2.2"])
        XCTAssertEqual(unitIDs("snake"), ["2.2", "10.2", "10.3", "E.2"])
        XCTAssertEqual(unitIDs("bite"), ["2.2"])
        XCTAssertEqual(unitIDs("SNAKE-BITE"), ["2.2"])
        // Typed with a hyphen, the parts still find what they found apart: 10.3 has "SHAMA" and "Snake" apart.
        XCTAssertEqual(unitIDs("shama-snake"), unitIDs("shama snake"))
        // A double hyphen is a dash between two words.
        XCTAssertEqual(SearchLogic.words("anybody--whether Sai-- --Control"), ["anybody", "whether", "sai", "control"])
    }

    func testAccentsAndCommasBetweenDigitsDontMatter() {
        XCTAssertEqual(SearchLogic.words("Sāī Bābā’s Ṛṣi"), ["sai", "baba", "rsi"])
        XCTAssertEqual(unitIDs("Sāī"), unitIDs("sai"))
        XCTAssertEqual(unitIDs("Bābā"), ["2.3"])
        XCTAssertEqual(SearchLogic.words("Rs. 1,000 and 30,000, then 11,193."), ["rs", "1000", "and", "30000", "then", "11193"])
        XCTAssertEqual(SearchLogic.words("1, 2"), ["1", "2"])
    }

    func testApostrophes() {
        // Inside a word it goes and the word stays whole: "dont" finds "don't", and "don" isn't a word of it.
        XCTAssertEqual(SearchLogic.words("don't won’t o'clock"), ["dont", "wont", "oclock"])
        XCTAssertEqual(unitIDs("don't"), ["2.3"])
        XCTAssertEqual(unitIDs("don’t"), ["2.3"])
        XCTAssertEqual(unitIDs("dont"), ["2.3"])
        XCTAssertEqual(unitIDs("don"), [])
        // At the edges it's a quotation mark, straight or curly.
        XCTAssertEqual(SearchLogic.words("'Existence-knowledge-bliss', ‘Snake’ `Pulava'"),
                       ["existence", "knowledge", "bliss", "existenceknowledgebliss", "snake", "pulava"])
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
        XCTAssertEqual(unitIDs("sai"), ["2.3"])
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
        // "y" after a consonant and "ies", both ways; after a vowel the plain "s".
        XCTAssertTrue(finds("story", "stories"))
        XCTAssertTrue(finds("stories", "story"))
        XCTAssertTrue(finds("duty", "duties"))
        XCTAssertTrue(finds("duties", "duty"))
        XCTAssertTrue(finds("fly", "flies"))
        XCTAssertTrue(finds("day", "days"))
        XCTAssertTrue(finds("days", "day"))
        XCTAssertFalse(finds("day", "daies"))
        XCTAssertFalse(finds("days", "dais"))
        // In the book: the summary says "Snakes", "Mangoes" and "Boxes".
        XCTAssertEqual(unitIDs("snakes"), ["2.2", "10.2", "10.3", "E.2"])
        XCTAssertEqual(unitIDs("mango"), ["10.2"])
        XCTAssertEqual(unitIDs("box"), ["10.2"])
    }

    func testThePluralFoldKeepsShortWordsApart() {
        for (a, b) in [("is", "i"), ("was", "wa"), ("his", "hi"), ("yes", "ye"), ("its", "it"), ("uses", "us"),
                       ("as", "a"), ("has", "ha"), ("does", "do"), ("goes", "go"),
                       ("his", "hiss"), ("pass", "pas"), ("notes", "not"), ("planes", "plan"), ("bases", "bass"),
                       ("dies", "dy"), ("lies", "ly"), ("ties", "ty"), ("by", "bies"), ("my", "mies")] {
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
                     "not", "house", "houses", "kiss", "kisses", "bus", "buses", "use", "uses", "us", "news", "new",
                     "story", "stories", "storys", "duty", "duties", "day", "days", "daies", "fly", "flies", "dies", "dy",
                     "series", "sery", "key", "keys", "keies"]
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

    func testTheClosingLineIsntSearched() {
        // 10.4 is "Bow to Shri Sai - Peace be to all", which ends every reading.
        XCTAssertEqual(unitIDs("peace"), [])
        XCTAssertEqual(unitIDs("bow"), [])
        XCTAssertTrue(logic.search("peace").isEmpty)
    }

    // MARK: Chapter numbers

    func testAChapterNumberPutsItsChapterFirst() {
        for query in ["10", "x", "X", "chapter 10", "Chapter X", "chapter x.", "  10  "] {
            XCTAssertEqual(chapterKeys(query).first, "10", query)
        }
        XCTAssertEqual(chapterKeys("2"), ["2"])
        XCTAssertEqual(chapterKeys("ii"), ["2"])
        XCTAssertEqual(chapterKeys("epilogue"), ["E"])
        // Before the chapters whose titles match, and only once.
        XCTAssertEqual(logic.search("chapter x").chapters.map(\.key), ["10"])
        XCTAssertEqual(logic.namedChapter("snakes"), nil)
    }

    func testANumberThatIsntAChapterIsSearchedAsAWord() {
        XCTAssertNil(logic.namedChapter("1000"))
        XCTAssertNil(logic.namedChapter("3"), "this small book has no chapter 3")
        XCTAssertNil(logic.namedChapter("chapter"))
        XCTAssertNil(logic.namedChapter("ii x"), "two readings")
        XCTAssertEqual(chapterKeys("1000"), [])
        XCTAssertEqual(chapterKeys("e"), [], "the Epilogue's key isn't a name")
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

    // MARK: No cap

    func testEveryUnitFoundIsListedInBookOrder() {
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
        XCTAssertEqual(results.units.count, 300)
        XCTAssertEqual(results.units.first?.unit.id, "1.2")
        XCTAssertEqual(results.units.last?.unit.id, "3.101")
    }

    // MARK: The bundled book

    private func bundledChapters() throws -> (ChapterIndex, [Chapter]) {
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
        return (index, chapters)
    }

    private func bundledBook() throws -> SearchLogic {
        let (index, chapters) = try bundledChapters()
        return SearchLogic(index: index, chapters: chapters)
    }

    func testShamaSnakeFindsItsFourUnitsInTheBook() throws {
        let book = try bundledBook()
        let results = book.search("Shama snake")
        XCTAssertEqual(results.units.map(\.unit.id), ["23.2", "23.26", "23.32", "23.47"])
        XCTAssertEqual(results.chapters, [])
        XCTAssertEqual(book.search("snakes SHAMA").units.map(\.unit.id), ["23.2", "23.26", "23.32", "23.47"])
    }

    func testSaiInTheBookFindsSaiNeverSaidAndEveryOne() throws {
        let book = try bundledBook()
        let units = book.search("sai").units
        XCTAssertGreaterThan(units.count, 400, "every unit with Sai, with no cap")
        XCTAssertEqual(units.last?.chapter, "E", "the list runs to the Epilogue")
        for hit in units {
            XCTAssertFalse(Set(SearchLogic.words(hit.unit.text)).isDisjoint(with: ["sai", "sais"]), "\(hit.unit.id) has no Sai")
        }
        XCTAssertTrue(book.search("said").units.contains { $0.unit.id == "1.48" })
        XCTAssertFalse(units.contains { $0.unit.id == "1.48" }, "1.48 has \"said\" and no \"Sai\"")
        // "baba" stopped at 6.76 under the old cap of 200.
        XCTAssertEqual(book.search("baba").units.last?.chapter, "E")
    }

    func testStoryFindsTheStoriesChapters() throws {
        let book = try bundledBook()
        let keys = book.search("story").chapters.map(\.key)
        for key in ["21", "26", "29", "36", "40", "49", "50"] {
            XCTAssertTrue(keys.contains(key), "\"story\" misses chapter \(key), \"Stories of...\"")
        }
        XCTAssertTrue(keys.contains("1"), "The Story of Grinding Wheat")
        XCTAssertFalse(book.search("duty").units.filter { $0.unit.text.lowercased().contains("duties") }.isEmpty)
    }

    func testTheClosingLinesDontCrowdTheResults() throws {
        let book = try bundledBook()
        let peace = book.search("peace").units
        XCTAssertFalse(peace.isEmpty)
        XCTAssertFalse(peace.contains { $0.unit.kind == .closing })
        XCTAssertFalse(book.search("bow shri sai").units.contains { $0.unit.kind == .closing })
    }

    func testChapterNumbersInTheBook() throws {
        let book = try bundledBook()
        for query in ["23", "xxiii", "XXIII", "chapter 23", "chapter xxiii", "Chapter XXIII"] {
            XCTAssertEqual(book.search(query).chapters.first?.key, "23", query)
        }
        for query in ["16", "17", "xvi", "XVII", "16-17", "chapter 16", "Chapters XVI & XVII"] {
            XCTAssertEqual(book.search(query).chapters.first?.key, "16-17", query)
        }
        XCTAssertEqual(book.search("43").chapters.first?.key, "43-44")
        // Chapter 39's line is "Chapter XXXIX & L" (the original's 50 is folded in), but "L" is this book's 50.
        XCTAssertEqual(book.search("l").chapters.first?.key, "50")
        XCTAssertEqual(book.search("50").chapters.first?.key, "50")
        XCTAssertEqual(book.search("xxxix").chapters.first?.key, "39")
        // Every reading's number and numeral in the book, as its chapter line prints it.
        let index = try bundledChapters().0
        for summary in index.chapters where summary.key != "E" {
            let numerals = SearchLogic.words(summary.chapterLine).filter { $0 != "chapter" && $0 != "chapters" }
            XCTAssertEqual(book.search(numerals[0]).chapters.first?.key, summary.key, summary.chapterLine)
            for number in summary.key.split(separator: "-") {
                XCTAssertEqual(book.search(String(number)).chapters.first?.key, summary.key, String(number))
            }
        }
        XCTAssertEqual(book.search("epilogue").chapters.first?.key, "E")
        // Not a chapter: searched as a word, which finds "1,000" in 47.65.
        XCTAssertNil(book.namedChapter("1000"))
        XCTAssertNil(book.namedChapter("51"))
        XCTAssertEqual(book.search("1000").chapters, [])
        XCTAssertTrue(book.search("1000").units.contains { $0.unit.id == "47.65" })
    }

    func testTheCheapFoldsInTheBook() throws {
        let book = try bundledBook()
        XCTAssertTrue(book.search("snakebite").units.contains { $0.unit.id == "23.26" }, "Shama Cured of Snake-Bite")
        let jnana = book.search("brahmajnana")
        XCTAssertEqual(jnana.chapters.map(\.key), ["16-17"], "Qualifications for Brahma-Jnana")
        XCTAssertTrue(jnana.units.contains { $0.unit.id == "16-17.20" })
        XCTAssertEqual(book.search("brahma jnana").units.map(\.unit.id).filter { jnana.units.map(\.unit.id).contains($0) },
                       jnana.units.map(\.unit.id), "the parts still find every unit the joined word finds")
        XCTAssertEqual(book.search("dont").units, book.search("don't").units)
        XCTAssertFalse(book.search("dont").units.isEmpty)
        XCTAssertEqual(book.search("Sāī Bābā").units, book.search("sai baba").units)
    }

    /// A typed word finds a word exactly when that word, typed, finds it, for every word in the book.
    func testTheFoldGoesBothWaysAcrossTheBook() throws {
        let (_, chapters) = try bundledChapters()
        let vocabulary = Set(chapters.flatMap(\.units).flatMap { SearchLogic.words($0.text) })
        XCTAssertGreaterThan(vocabulary.count, 7000)
        var pairs = 0
        for a in vocabulary {
            for b in SearchLogic.forms(a) where b != a && vocabulary.contains(b) {
                pairs += 1
                XCTAssertTrue(SearchLogic.forms(b).contains(a), "\(a) finds \(b), not the reverse")
            }
        }
        XCTAssertGreaterThan(pairs, 0)
    }
}
