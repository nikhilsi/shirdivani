import Foundation

/// Family voices (#694, docs/family-voice-spec.md, decision F1): the phone times a family member's recording of a
/// chapter with the pipeline's own rules, so a family voice lights the same sentences and words the Mac pipeline
/// would light for that transcript. The test package compiles this same file.
///
/// Input: the chapter's units, as the app decodes them, and what the recognizer heard (SpeechTranscriber's runs, or
/// a transcript in transcribe.swift's text format, the Mac's data/raw/transcripts-copies). Output: one TimingEntry
/// per unit, as the app decodes data/timings/<voice>/<key>.json: start, end, passed, and words on lit sentences and
/// notes.
///
/// A port of scripts/time_readings.py (time_units: the units' start, end and check) and scripts/word_timings.py
/// (time_chapter's word step), rule for rule; Difflib.swift ports the difflib parts they use. Their docstrings
/// explain the rules; the comments here name the Python each part follows. Numbers are rounded as Python's
/// round(x, 2) rounds them. FamilyTimingTests checks the port against all 288 committed timing files.
nonisolated enum FamilyTiming {

    // MARK: The pipeline's numbers

    // time_readings.py
    static let goodCost = 0.45      // GOOD: a matched word counts as good at this cost or lower
    static let minMatched = 0.4     // MIN_MATCHED: share of a unit's words that must be good
    static let minClosing = 0.3     // MIN_CLOSING: the closing line, often heard garbled
    static let follow = 3.0         // FOLLOW: a lit unit runs to the next lit start within this many seconds
    static let tail = 0.3           // TAIL: otherwise it ends this long after its last good word
    static let split = 8.0          // SPLIT: good words further apart than this are separate clusters
    static let skipText = 0.9       // SKIP_TEXT: cost of a text word nobody was heard saying
    static let skipHeard = 0.7      // SKIP_HEARD: cost of a heard word that is in no unit
    static let bookName: [Word] = ["shri", "sri", "shree", "sree", "sai", "satcharitra", "sacharitra", "satcharita",
                                   "charitra"].map { Array($0.utf8) }
    // word_timings.py
    static let pad = 0.25           // PAD: seconds either side of an entry whose heard words are aligned to it
    static let minShare = 0.5       // MIN_SHARE: share of words 2 to n that must be placed from hearing
    static let minGap = 0.05        // MIN_GAP: a heard start counts only this long after the word before it
    static let minWord = 0.15       // MIN_WORD: each word stays lit at least this long

    /// A normalized word. The pipeline's words are ASCII (letters, digits and an apostrophe), so a byte is a letter.
    typealias Word = [UInt8]

    /// One heard word after normalizing, as read_heard returns it: (word, start, end), in time order.
    struct HeardWord: Equatable, Sendable {
        let word: String
        let start: Double
        let end: Double
    }

    /// One run of a SpeechTranscriber result with an audio time range: its text and its start and end in seconds.
    struct Run: Equatable, Sendable {
        let text: String
        let start: Double
        let end: Double
    }

    /// Where time_readings.py would stop with an error, the port throws instead, so the phone never makes up a timing
    /// the pipeline wouldn't make, and never crashes. No input reaches it today.
    enum TimingError: Error, Equatable {
        /// No pause to start the unit at. Unreachable since both the pipeline and the port start a unit at its first
        /// good word when every pause before it is negative (heard words overlapping, as when one recognized "25,000"
        /// becomes three words at the same time); before that fix the Python's min() raised ValueError there.
        /// The unit's id.
        case noPauseToStartAt(String)
    }

    // MARK: Timing a chapter

    /// The chapter's timing entries from the recognizer's runs, in the chapter's order. Throws CancellationError when
    /// its task is cancelled (checked as the gaps fill), and TimingError where the Python would raise (no input does).
    static func time(units: [TextUnit], runs: [Run]) throws -> [TimingEntry] {
        try time(units: units, heard: heard(runs: runs))
    }

    /// The chapter's timing entries from its heard words: time_readings.time_units, then word_timings.time_chapter's
    /// word times on lit sentences and notes. The heard words are sorted by start first, as read_heard sorts them, so
    /// words given out of time order get the Python's answer too. The sort is stable: words that start together (one
    /// heard "25" is "twenty five") stay in the order given.
    static func time(units: [TextUnit], heard: [HeardWord]) throws -> [TimingEntry] {
        let lex = Lexicon()
        let got = Heard(sortedByStart(heard), lex)
        let entries = try timeUnits(units, got, lex)
        return try wordTimes(entries, units, got, lex)
    }

    // MARK: Heard words

    /// transcribe.swift's timings line for one result: each run's text trimmed of spaces and tabs, empty ones left
    /// out, written "word@start-end" with the times to two decimals, joined by spaces.
    static func timingsLine(_ runs: [Run]) -> String {
        runs.compactMap { run -> String? in
            let w = run.text.trimmingCharacters(in: .whitespaces)
            return w.isEmpty ? nil : String(format: "%@@%.2f-%.2f", w, run.start, run.end)
        }.joined(separator: " ")
    }

    /// The heard words from the recognizer's runs, exactly as the Mac gets them: written as transcribe.swift writes
    /// them (the times to two decimals), then read as read_heard reads them.
    static func heard(runs: [Run]) -> [HeardWord] {
        readHeard(timingsLine(runs))
    }

    /// read_heard: every "word@start-end" in a transcript (the regex (\S+)@(\d+(?:\.\d+)?)-(\d+(?:\.\d+)?), \s and
    /// \d as Python reads them), each word normalized into its words with the same times, sorted by start (stable).
    /// The times the recognizer's runs give are ASCII ("%.2f"), so the Unicode digits below matter only for a word.
    static func readHeard(_ transcript: String) -> [HeardWord] {
        let s = Array(transcript.unicodeScalars)
        var got: [HeardWord] = []
        var p = 0
        while p < s.count {
            if isPythonSpace(s[p]) { p += 1; continue }
            var q = p
            while q < s.count && !isPythonSpace(s[q]) { q += 1 }
            // Matches inside s[p..<q]. At a start, \S+ takes the whole piece and gives back from the end until an
            // "@" with the two times after it. If no "@" works from a start, none works from a later one.
            var start = p
            while start < q {
                var matched = false
                var at = q - 1
                while at > start {
                    if s[at] == "@", let t = times(s, at + 1) {
                        let w = String(String.UnicodeScalarView(s[start..<at]))
                        for k in normalized(w, romans: false) {
                            got.append(HeardWord(word: String(decoding: k, as: UTF8.self), start: t.start, end: t.end))
                        }
                        start = t.next
                        matched = true
                        break
                    }
                    at -= 1
                }
                if !matched { break }
            }
            p = q
        }
        return sortedByStart(got)
    }

    /// got.sort(key=lambda g: g[1]): by start, stable.
    private static func sortedByStart(_ heard: [HeardWord]) -> [HeardWord] {
        heard.enumerated().sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }.map(\.element)
    }

    /// "start-end" at s[i...]: two numbers (\d+(?:\.\d+)?) joined by "-", and where the match ends.
    private static func times(_ s: [Unicode.Scalar], _ i: Int) -> (start: Double, end: Double, next: Int)? {
        guard let a = number(s, i), a.next < s.count, s[a.next] == "-", let b = number(s, a.next + 1) else {
            return nil
        }
        return (a.value, b.value, b.next)
    }

    /// \d+(?:\.\d+)? at s[i...], as Python's float() reads it (any decimal digit), and where it ends.
    private static func number(_ s: [Unicode.Scalar], _ i: Int) -> (value: Double, next: Int)? {
        var text = ""
        var j = i
        while j < s.count, let d = decimalDigit(s[j]) { text.append(d); j += 1 }
        guard j > i else { return nil }
        if j + 1 < s.count && s[j] == "." && decimalDigit(s[j + 1]) != nil {
            text.append(".")
            j += 1
            while j < s.count, let d = decimalDigit(s[j]) { text.append(d); j += 1 }
        }
        guard let value = Double(text) else { return nil }
        return (value, j)
    }

    /// Python's \d: a Unicode decimal digit (category Nd), as its ASCII digit. From the system's Unicode tables, which
    /// can be newer than Python 3.12's (Unicode 15.0): a digit added since is a digit here only.
    private static func decimalDigit(_ c: Unicode.Scalar) -> Character? {
        guard c.properties.numericType == .decimal, let v = c.properties.numericValue else { return nil }
        return Character(String(Int(v)))
    }

    /// Python's \s and str.isspace: the Unicode whitespace characters.
    private static func isPythonSpace(_ c: Unicode.Scalar) -> Bool {
        switch c.value {
        case 0x09...0x0D, 0x1C...0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000:
            return true
        default:
            return false
        }
    }

    // MARK: Words

    private static let ones = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                               "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen",
                               "eighteen", "nineteen"]
    private static let tens = ["_", "_", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
    private static let ordinals: [Word: Int] = Dictionary(uniqueKeysWithValues: [
        ("first", 1), ("second", 2), ("third", 3), ("fourth", 4), ("fifth", 5), ("sixth", 6), ("seventh", 7),
        ("eighth", 8), ("ninth", 9), ("tenth", 10), ("eleventh", 11), ("twelfth", 12), ("thirteenth", 13),
        ("fourteenth", 14), ("fifteenth", 15), ("sixteenth", 16), ("seventeenth", 17), ("eighteenth", 18),
        ("nineteenth", 19), ("twentieth", 20), ("thirtieth", 30), ("fortieth", 40), ("fiftieth", 50),
    ].map { (Array($0.0.utf8), $0.1) })

    /// words: the normalized words of a text, as Strings (for tests and checks).
    static func words(_ text: String, romans: Bool = false) -> [String] {
        normalized(text, romans: romans).map { String(decoding: $0, as: UTF8.self) }
    }

    /// words: the pieces [A-Za-z0-9]+(?:'[A-Za-z]+)? of the text (curly apostrophes made straight), lowercased, with
    /// numbers under 100 and ordinals spelled out as numbers, and (romans, the chapter line) Roman numerals as numbers.
    static func normalized(_ text: String, romans: Bool) -> [Word] {
        let s: [UInt32] = text.unicodeScalars.map { $0 == "\u{2019}" || $0 == "\u{2018}" ? 0x27 : $0.value }
        var out: [Word] = []
        var i = 0
        while i < s.count {
            guard isAlnum(s[i]) else { i += 1; continue }
            var j = i
            while j < s.count && isAlnum(s[j]) { j += 1 }
            var end = j
            if j < s.count && s[j] == 0x27 {
                var k = j + 1
                while k < s.count && isLetter(s[k]) { k += 1 }
                if k > j + 1 { end = k }
            }
            normalize(s[i..<end].map { UInt8($0) }, romans: romans, into: &out)
            i = end
        }
        return out
    }

    private static func normalize(_ w: Word, romans: Bool, into out: inout [Word]) {
        // A Roman numeral is all capitals, so the Python's w.isupper() holds whenever roman(w) has a value.
        if romans, let r = roman(w) {
            out += numberWords(r)
            return
        }
        var v = w.map { $0 >= 0x41 && $0 <= 0x5A ? $0 + 0x20 : $0 }
        // (\d{1,2})(st|nd|rd|th): "25th" is 25.
        let d = v.count - 2
        if d == 1 || d == 2, v[0..<d].allSatisfy(isDigit) {
            let suffix = String(decoding: v[d...], as: UTF8.self)
            if ["st", "nd", "rd", "th"].contains(suffix) { v = Array(v[0..<d]) }
        }
        if let n = ordinals[v] {
            out += numberWords(n)
            return
        }
        if v.allSatisfy(isDigit) {
            let digits = v.drop { $0 == 0x30 }       // int(w): leading zeros don't count
            if digits.count <= 2 {
                out += numberWords(digits.reduce(0) { $0 * 10 + Int($1 - 0x30) })
                return
            }
        }
        out.append(v)
    }

    /// number_words: under 20 one word, under 100 the tens and the ones, else the digits.
    private static func numberWords(_ n: Int) -> [Word] {
        let w: [String]
        if n < 20 {
            w = [ones[n]]
        } else if n < 100 {
            w = [tens[n / 10]] + (n % 10 != 0 ? [ones[n % 10]] : [])
        } else {
            w = [String(n)]
        }
        return w.map { Array($0.utf8) }
    }

    /// roman: the value of a Roman numeral of I, V, X, L and C, or nil.
    private static func roman(_ w: Word) -> Int? {
        let values: [UInt8: Int] = [0x49: 1, 0x56: 5, 0x58: 10, 0x4C: 50, 0x43: 100]
        guard !w.isEmpty, w.allSatisfy({ values[$0] != nil }) else { return nil }
        var total = 0
        for (k, c) in w.enumerated() {
            let v = values[c]!
            total += k + 1 < w.count && values[w[k + 1]]! > v ? -v : v
        }
        return total
    }

    private static func isAlnum(_ c: UInt32) -> Bool { (0x30...0x39).contains(c) || isLetter(c) }
    private static func isLetter(_ c: UInt32) -> Bool { (0x41...0x5A).contains(c) || (0x61...0x7A).contains(c) }
    private static func isDigit(_ c: UInt8) -> Bool { c >= 0x30 && c <= 0x39 }

    // MARK: Cost

    private static let foldPairs: [(Word, Word)] = [("sh", "s"), ("ph", "f"), ("ck", "k"), ("c", "k"), ("q", "k"),
                                                     ("z", "s"), ("w", "u"), ("y", "i"), ("ee", "i"), ("oo", "u"),
                                                     ("'", "")].map { (Array($0.0.utf8), Array($0.1.utf8)) }

    /// fold: spelling folded toward sound, for tests and checks.
    static func fold(_ word: Word) -> Word {
        var w = word
        fold(&w)
        return w
    }

    /// fold, in place: the replacements in order, then "h" after a letter that isn't a vowel (the lookbehind sees
    /// the letter before as it was, before any "h" went), then each run of one letter as one. Every step keeps or
    /// shortens the word, so each is done in place, left to right.
    static func fold(_ w: inout Word) {
        for (a, b) in foldPairs { replace(&w, a, b) }
        var o = 0
        var before: UInt8 = 0
        for i in 0..<w.count {
            let c = w[i]
            let dropped = c == 0x68 && i > 0 && !isVowel(before)
            before = c
            if !dropped {
                w[o] = c
                o += 1
            }
        }
        w.removeLast(w.count - o)
        o = 0
        for i in 0..<w.count where o == 0 || w[o - 1] != w[i] {
            w[o] = w[i]
            o += 1
        }
        w.removeLast(w.count - o)
    }

    private static func isVowel(_ c: UInt8) -> Bool {
        c == 0x61 || c == 0x65 || c == 0x69 || c == 0x6F || c == 0x75
    }

    /// str.replace, in place: left to right, without overlaps. a has one or two letters and b none or one, so the
    /// word never grows and every letter is read before it's written over.
    private static func replace(_ w: inout Word, _ a: Word, _ b: Word) {
        let n = w.count
        var i = 0, o = 0
        while i < n {
            if w[i] == a[0] && (a.count == 1 || (i + 1 < n && w[i + 1] == a[1])) {
                for c in b {
                    w[o] = c
                    o += 1
                }
                i += a.count
            } else {
                w[o] = w[i]
                o += 1
                i += 1
            }
        }
        w.removeLast(n - o)
    }

    /// cost: 0 for the same word, 0.05 for the same folded spelling, else 1 less difflib's ratio of the folded words
    /// (autojunk on, Python's default).
    static func cost(_ a: Word, _ b: Word) -> Double {
        let memory = CostMemory()
        memory.a = a
        memory.b = b
        return memory.cost()
    }

    /// cost's working memory, kept from call to call: filling a gap asks for a cost at nearly every cell, so a warm
    /// cost allocates nothing. Python keeps every cost it worked out (lru_cache); the port keeps none, so its memory
    /// doesn't grow with a long unmatched stretch, and gives the same costs.
    final class CostMemory {
        var a = Word()
        var b = Word()
        private let match = Difflib.ByteMemory()

        /// The cost of a against b. Folds both in place.
        func cost() -> Double {
            if a == b { return 0.0 }
            FamilyTiming.fold(&a)
            FamilyTiming.fold(&b)
            if a == b { return 0.05 }
            return 1.0 - Difflib.ratio(a, b, memory: match)
        }
    }

    /// The words of one timing run as ids, and the working memory for their costs.
    final class Lexicon {
        private(set) var words: [Word] = []
        private var ids: [Word: Int] = [:]
        private let memory = CostMemory()

        func id(_ w: Word) -> Int {
            if let i = ids[w] { return i }
            ids[w] = words.count
            words.append(w)
            return words.count - 1
        }

        func joined(_ group: [Int]) -> Word { group.reduce(into: Word()) { $0 += words[$1] } }

        /// cost of the words a0 a1 a2 run together against b0 b1 b2 run together; -1 for none.
        func cost(_ a0: Int, _ a1: Int, _ a2: Int, _ b0: Int, _ b1: Int, _ b2: Int) -> Double {
            if a0 == b0 && a1 < 0 && b1 < 0 { return 0.0 }
            memory.a.removeAll(keepingCapacity: true)
            memory.b.removeAll(keepingCapacity: true)
            memory.a += words[a0]
            if a1 >= 0 { memory.a += words[a1] }
            if a2 >= 0 { memory.a += words[a2] }
            memory.b += words[b0]
            if b1 >= 0 { memory.b += words[b1] }
            if b2 >= 0 { memory.b += words[b2] }
            return memory.cost()
        }

        /// cost of two words.
        func cost(_ a: Word, _ b: Word) -> Double {
            memory.a.removeAll(keepingCapacity: true)
            memory.b.removeAll(keepingCapacity: true)
            memory.a += a
            memory.b += b
            return memory.cost()
        }
    }

    // MARK: Alignment

    /// One text word's match: its first and last heard word (indexes into the heard words aligned) and the cost.
    struct Match: Equatable, Sendable {
        let first: Int
        let last: Int
        let cost: Double
    }

    /// align: exact matches as anchors (difflib's matching blocks of two or more words, or one word of four letters
    /// or more), the gaps between them filled by the small dynamic program. One match or nil per text word.
    static func align(_ exp: [Int], _ got: [Int], _ lex: Lexicon) throws -> [Match?] {
        var match = [Match?](repeating: nil, count: exp.count)
        let blocks = Difflib.matchingBlocks(exp, got, autojunk: false)
        let anchors = blocks.filter { $0.size >= 2 || ($0.size == 1 && lex.words[exp[$0.a]].count >= 4) }
        var ia = 0, ja = 0
        for b in anchors {
            if b.size == 0 { continue }
            if b.a < ia || b.b < ja { continue }
            try gap(exp, got, ia, b.a, ja, b.b, &match, lex)
            for k in 0..<b.size { match[b.a + k] = Match(first: b.b + k, last: b.b + k, cost: 0.0) }
            (ia, ja) = (b.a + b.size, b.b + b.size)
        }
        try gap(exp, got, ia, exp.count, ja, min(got.count, ja + 3 * (exp.count - ia) + 10), &match, lex)
        return match
    }

    /// _gap: exp[i0..<i1] against got[j0..<j1], one to one, one to two or three, two or three to one, or skipped.
    /// The steps are tried in the Python's order, and a step wins only when strictly cheaper, so ties go the same way.
    /// A big gap takes seconds on a bad recording, so each row checks whether the timing was cancelled.
    private static func gap(_ exp: [Int], _ got: [Int], _ i0: Int, _ i1: Int, _ j0: Int, _ j1: Int,
                            _ match: inout [Match?], _ lex: Lexicon) throws {
        let n = i1 - i0, m = j1 - j0
        if n == 0 || m == 0 { return }
        if n * m > 400_000 { return }          // too big to fill: left unmatched, as in the Python
        let w = m + 1
        var dist = [Double](repeating: .infinity, count: (n + 1) * w)
        var how = [UInt8](repeating: 0, count: (n + 1) * w)     // the step into the cell, as (di, dj) below
        let steps: [(Int, Int)] = [(0, 0), (1, 1), (1, 2), (2, 1), (1, 3), (3, 1), (1, 0), (0, 1)]
        dist[0] = 0.0
        func e(_ i: Int) -> Int { exp[i0 + i] }
        func g(_ j: Int) -> Int { got[j0 + j] }
        func relax(_ i: Int, _ j: Int, _ c: Double, _ step: UInt8) {
            if c < dist[i * w + j] {
                dist[i * w + j] = c
                how[i * w + j] = step
            }
        }
        for i in 0...n {
            try Task.checkCancellation()
            for j in 0...m {
                let d = dist[i * w + j]
                if d == .infinity { continue }
                if i < n && j < m {
                    relax(i + 1, j + 1, d + lex.cost(e(i), -1, -1, g(j), -1, -1), 1)
                }
                if i < n && j + 1 < m {
                    relax(i + 1, j + 2, d + lex.cost(e(i), -1, -1, g(j), g(j + 1), -1) + 0.1, 2)
                }
                if i + 1 < n && j < m {
                    relax(i + 2, j + 1, d + lex.cost(e(i), e(i + 1), -1, g(j), -1, -1) + 0.1, 3)
                }
                if i < n && j + 2 < m {
                    relax(i + 1, j + 3, d + lex.cost(e(i), -1, -1, g(j), g(j + 1), g(j + 2)) + 0.2, 4)
                }
                if i + 2 < n && j < m {
                    relax(i + 3, j + 1, d + lex.cost(e(i), e(i + 1), e(i + 2), g(j), -1, -1) + 0.2, 5)
                }
                if i < n { relax(i + 1, j, d + skipText, 6) }
                if j < m { relax(i, j + 1, d + skipHeard, 7) }
            }
        }
        var i = n, j = m
        while i > 0 || j > 0 {
            let (di, dj) = steps[Int(how[i * w + j])]
            if di > 0 && dj > 0 {
                let a = (i - di..<i).map { e($0) }, b = (j - dj..<j).map { g($0) }
                let c = lex.cost(a[0], a.count > 1 ? a[1] : -1, a.count > 2 ? a[2] : -1,
                                 b[0], b.count > 1 ? b[1] : -1, b.count > 2 ? b[2] : -1)
                for k in (i - di)..<i { match[i0 + k] = Match(first: j0 + j - dj, last: j0 + j - 1, cost: c) }
            }
            (i, j) = (i - di, j - dj)
        }
    }

    /// _similar: difflib's ratio of two word lists (autojunk off), 0 when either is empty.
    private static func similar(_ a: [Int], _ b: [Int]) -> Double {
        if a.isEmpty || b.isEmpty { return 0.0 }
        return Difflib.ratio(a, b, autojunk: false)
    }

    /// longest_rising: the first items (unit indexes) of the longest strictly rising run of values.
    static func longestRising(_ values: [(Int, Double)]) -> Set<Int> {
        var tails: [Double] = [], idx: [Int] = [], prev: [Int?] = []
        for (k, (_, v)) in values.enumerated() {
            let pos = bisectLeft(tails, v)
            if pos == tails.count {
                tails.append(v)
                idx.append(k)
            } else {
                tails[pos] = v
                idx[pos] = k
            }
            prev.append(pos > 0 ? idx[pos - 1] : nil)
        }
        var out = Set<Int>()
        var k = idx.last
        while let kk = k {
            out.insert(values[kk].0)
            k = prev[kk]
        }
        return out
    }

    private static func bisectLeft(_ a: [Double], _ x: Double) -> Int {
        var lo = 0, hi = a.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if a[mid] < x { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    private static func bisectRight(_ a: [Double], _ x: Double) -> Int {
        var lo = 0, hi = a.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if x < a[mid] { hi = mid } else { lo = mid + 1 }
        }
        return lo
    }

    /// round(x, 2): printf's "%.2f" rounds the exact binary value half to even, as Python's round does.
    static func round2(_ x: Double) -> Double {
        Double(String(format: "%.2f", x))!
    }

    // MARK: time_readings.time_units

    /// The heard words as ids and times.
    private struct Heard {
        let words: [Int]
        let starts: [Double]
        let ends: [Double]
        var count: Int { words.count }

        init(_ heard: [HeardWord], _ lex: Lexicon) {
            words = heard.map { lex.id(Array($0.word.utf8)) }
            starts = heard.map(\.start)
            ends = heard.map(\.end)
        }
    }

    private struct Pair: Hashable {
        let first: Int
        let last: Int
    }

    private static func timeUnits(_ units: [TextUnit], _ got: Heard, _ lex: Lexicon) throws -> [TimingEntry] {
        let n = units.count
        let toks: [[Int]] = units.map { u in normalized(u.text, romans: u.kind == .title).map { lex.id($0) } }
        let exp = toks.flatMap { $0 }
        let heard = got.words
        let match = !exp.isEmpty && !heard.isEmpty ? try align(exp, heard, lex)
            : [Match?](repeating: nil, count: exp.count)

        var good = [[Match]](repeating: [], count: n)      // per unit: its good words' matches, in text order
        var firstK = [Int?](repeating: nil, count: n)      // where in the unit its first good word is
        var pos = 0
        for ui in 0..<n {
            for k in 0..<toks[ui].count {
                if let m = match[pos + k], m.cost <= goodCost {
                    if firstK[ui] == nil { firstK[ui] = k }
                    good[ui].append(m)
                }
            }
            pos += toks[ui].count
        }

        // Good words must sit together: drop clusters cut off from the unit's main one (the first of the largest).
        for ui in 0..<n where good[ui].count >= 2 {
            let g = good[ui]
            var clusters: [[Match]] = []
            var cur = [g[0]]
            for m in g.dropFirst() {
                if got.starts[m.first] - got.ends[cur[cur.count - 1].last] > split {
                    clusters.append(cur)
                    cur = [m]
                } else {
                    cur.append(m)
                }
            }
            clusters.append(cur)
            if clusters.count > 1 {
                var best = 0
                for c in 1..<clusters.count where clusters[c].count > clusters[best].count { best = c }
                good[ui] = clusters[best]
                if best != 0 { firstK[ui] = nil }
            }
        }

        // Starts.
        var starts = [Double?](repeating: nil, count: n)
        var ends = [Double?](repeating: nil, count: n)
        let lastGoodEnd: [Int?] = good.map { $0.map(\.last).max() }
        var prevLast = -1
        for ui in 0..<n {
            guard let firstGood = good[ui].first else { continue }
            var j = firstGood.first
            if firstK[ui] != 0 && j > prevLast + 1 {
                // The pause nearest where the unit's unmatched head should begin, of those at least 40% of the
                // longest; on a tie, the later one.
                let lo = prevLast >= 0 ? prevLast + 1 : max(0, j - 4)
                let pauses = (lo...j).map { k in (k, got.starts[k] - (k > 0 ? got.ends[k - 1] : 0.0)) }
                let longest = pauses.map(\.1).max()!
                let target = j - (firstK[ui] ?? 0)
                var cands = pauses.filter { $0.1 >= 0.4 * longest }.map(\.0)
                // When every pause there is negative (heard words overlapping, as when one heard "25,000" is three
                // words at one time), none reaches 40% of the longest: start at the first good word.
                if cands.isEmpty { cands = [j] }
                // A heard word that sounds more like the dark unit just before than like this unit's head is that
                // unit's.
                if ui > 0 && good[ui - 1].isEmpty && !toks[ui - 1].isEmpty {
                    let head = Array(toks[ui].prefix(2))
                    let theirs = toks[ui - 1].map { lex.words[$0] } + [lex.joined(toks[ui - 1])]
                    let mine = head.map { lex.words[$0] } + [lex.joined(head)]
                    func isTheirs(_ k: Int) -> Bool {
                        let w = lex.words[heard[k]]
                        return theirs.map { lex.cost(w, $0) }.min()! < mine.map { lex.cost(w, $0) }.min()!
                    }
                    cands = cands.filter { $0 == j || !isTheirs($0) }
                    if cands.isEmpty { cands = [j] }
                }
                // Never empty: each filter above falls back to [j]. The throw is unreachable; it stays so a change
                // that could empty it throws instead of crashing.
                guard let best = cands.min(by: { (abs($0 - target), -$0) < (abs($1 - target), -$1) }) else {
                    throw TimingError.noPauseToStartAt(units[ui].id)
                }
                j = best
            }
            if units[ui].kind == .title {     // the spoken book name before "Chapter"
                var k = j - 1
                while k >= 0 && k > prevLast && j - k <= 5
                        && bookName.map({ lex.cost(lex.words[heard[k]], $0) }).min()! <= 0.4
                        && got.starts[j] - got.starts[k] < 4.0 {
                    k -= 1
                }
                j = k + 1
            }
            starts[ui] = got.starts[j]
            prevLast = lastGoodEnd[ui]!
        }

        // The check.
        var passed = [Bool](repeating: false, count: n)
        for ui in 0..<n {
            guard starts[ui] != nil else { continue }
            // A heard word (or merged group) counts once, however many text words it matched.
            let credit = Set(good[ui].map { Pair(first: $0.first, last: $0.last) }).count
            let share = toks[ui].isEmpty ? 0.0 : Double(credit) / Double(toks[ui].count)
            if toks[ui].count <= 2 {
                passed[ui] = credit >= 1
                continue
            }
            if share < (units[ui].kind == .closing ? minClosing : minMatched) { continue }
            let lo = good[ui][0].first, hi = lastGoodEnd[ui]!
            let inside = lo <= hi ? Array(heard[lo...hi]) : []
            let own = similar(toks[ui], inside)
            let before = ui > 0 ? similar(toks[ui - 1], inside) : 0.0
            let after = ui + 1 < n ? similar(toks[ui + 1], inside) : 0.0
            passed[ui] = own >= before && own >= after
        }

        // Passed starts must rise.
        let keep = longestRising((0..<n).filter { passed[$0] }.map { ($0, starts[$0]!) })
        for ui in 0..<n { passed[ui] = passed[ui] && keep.contains(ui) }

        // Ends.
        func tailEnd(_ ui: Int) -> Double {
            if let last = lastGoodEnd[ui] { return got.ends[last] + tail }
            return starts[ui]! + 1.0
        }
        for ui in 0..<n where passed[ui] {
            let nxt = ui + 1
            if nxt < n && passed[nxt] && starts[nxt]! - got.ends[lastGoodEnd[ui]!] <= follow {
                ends[ui] = starts[nxt]
            } else if let nxtLit = ((ui + 1)..<n).first(where: { passed[$0] }) {
                ends[ui] = min(tailEnd(ui), starts[nxtLit]!)
            } else {
                ends[ui] = tailEnd(ui)
            }
        }

        // Dark units: a span of their own between their lit neighbors.
        let totalEnd = got.count > 0 ? got.ends[got.count - 1] : 0.0
        var ui = 0
        while ui < n {
            if passed[ui] {
                ui += 1
                continue
            }
            let a = ui
            while ui < n && !passed[ui] { ui += 1 }
            let lo = a > 0 && ends[a - 1] != nil ? ends[a - 1]! : 0.0
            var hi = ui < n ? starts[ui]! : (totalEnd > lo ? totalEnd : lo)
            if hi < lo { hi = lo }
            // Own first good words, where they fall inside the gap in order, mark where a dark unit starts.
            var points: [(Int, Double)] = [(a, lo)]
            var tPrev = lo
            for k in a..<ui {
                guard let first = good[k].first else { continue }
                let t = got.starts[first.first]
                if tPrev <= t && t < hi {
                    points.append((k, t))
                    tPrev = t
                }
            }
            points.append((ui, hi))
            // The rest by word count between the known points.
            for p in 0..<(points.count - 1) {
                let (k0, t0) = points[p], (k1, t1) = points[p + 1]
                guard k0 < k1 else { continue }
                let weights = (k0..<k1).map { max(1, toks[$0].count) }
                let total = Double(weights.reduce(0, +))
                let span = t1 - t0
                var t = t0
                for (k, w) in zip(k0..<k1, weights) {
                    let d = span * Double(w) / total
                    starts[k] = round2(t)
                    ends[k] = round2(t + d)
                    t += d
                }
            }
        }
        return units.indices.map { i in
            TimingEntry(id: units[i].id, start: round2(starts[i]!), end: round2(ends[i]!), passed: passed[i])
        }
    }

    // MARK: word_timings.time_chapter

    /// Word times on every lit sentence and note of two words or more, when enough of its words were heard.
    private static func wordTimes(_ entries: [TimingEntry], _ units: [TextUnit], _ got: Heard,
                                  _ lex: Lexicon) throws -> [TimingEntry] {
        var byId: [String: TextUnit] = [:]
        for u in units { byId[u.id] = u }
        return try entries.map { e in
            let plain = TimingEntry(id: e.id, start: e.start, end: e.end, passed: e.passed)
            guard e.passed, let unit = byId[e.id], unit.kind == .sentence || unit.kind == .note else { return plain }
            // display_words: the app's own split, which word_timings.py follows. They agree on the book's text
            // (ASCII and curly quotes; the pipeline's validator checks every unit), not on every Unicode text.
            let words = ReaderLogic.wordRanges(in: unit.text).map { String(unit.text[$0]) }
            guard words.count >= 2, let starts = try timeEntry(words, e.start, e.end, got, lex) else { return plain }
            return TimingEntry(id: e.id, start: e.start, end: e.end, passed: e.passed,
                               words: starts.dropFirst().map(round2))
        }
    }

    /// time_entry: every word's start (word 1 included), or nil when the unit lights whole.
    private static func timeEntry(_ words: [String], _ start: Double, _ end: Double, _ got: Heard,
                                  _ lex: Lexicon) throws -> [Double]? {
        let heardStarts = try matchWords(words, heardIn(got, start, end), got, lex)
        let (placed, heard) = placeWords(words, heardStarts, start, end)
        if Double(heard) < minShare * Double(words.count - 1) { return nil }
        return spread(placed, end)
    }

    /// heard_in: the heard words whose middle falls inside the entry, a pad either side, looked up from the heard
    /// starts (from 10 seconds before the entry).
    private static func heardIn(_ got: Heard, _ start: Double, _ end: Double) -> [Int] {
        let lo = bisectLeft(got.starts, start - pad - 10.0)
        let hi = bisectRight(got.starts, end + pad)
        guard lo < hi else { return [] }
        return (lo..<hi).filter { i in
            let mid = (got.starts[i] + got.ends[i]) / 2
            return start - pad <= mid && mid <= end + pad
        }
    }

    /// match_words: each display word's heard start, or nil. A display word starts where its first normalized word
    /// was heard, when that matched at goodCost or better on a heard word after every heard word an earlier word used.
    private static func matchWords(_ words: [String], _ heard: [Int], _ got: Heard, _ lex: Lexicon) throws -> [Double?] {
        var exp: [Int] = [], owner: [Int] = []
        for (k, w) in words.enumerated() {
            let ws = normalized(w, romans: false)
            exp += ws.map { lex.id($0) }
            owner += Array(repeating: k, count: ws.count)
        }
        var starts = [Double?](repeating: nil, count: words.count)
        if heard.isEmpty || exp.isEmpty { return starts }
        let match = try align(exp, heard.map { got.words[$0] }, lex)
        var used = -1
        var firstOf: [Int: Int] = [:]
        for (i, k) in owner.enumerated() where firstOf[k] == nil { firstOf[k] = i }
        for i in 0..<exp.count {
            guard let m = match[i] else { continue }
            let k = owner[i]
            if i == firstOf[k] && m.cost <= goodCost && m.first > used { starts[k] = got.starts[heard[m.first]] }
            if m.cost <= goodCost { used = max(used, m.last) }
        }
        return starts
    }

    /// place_words: word 1 at the unit's start, a heard word where it was heard when in order and inside the entry,
    /// the rest between their neighbors by length in letters. Also how many of words 2 to n were heard.
    private static func placeWords(_ words: [String], _ heardStarts: [Double?], _ start: Double,
                                   _ end: Double) -> ([Double], Int) {
        let n = words.count
        var known = [Double?](repeating: nil, count: n)
        known[0] = start
        var prev = start
        var heard = 0
        for k in 1..<n {
            if let s = heardStarts[k], prev + minGap <= s && s <= end - minGap {
                known[k] = s
                prev = s
                heard += 1
            }
        }
        let weight = words.map(letters)
        var out = known
        var k = 0
        while k < n {
            if out[k] != nil {
                k += 1
                continue
            }
            let a = k - 1
            var b = k
            while b < n && out[b] == nil { b += 1 }
            let lo = out[a]!
            let hi = b < n ? out[b]! : end
            let total = Double(weight[a..<b].reduce(0, +))
            for j in k..<b { out[j] = lo + (hi - lo) * Double(weight[a..<j].reduce(0, +)) / total }
            k = b
        }
        return (out.map { $0! }, heard)
    }

    /// letters: Python's isalpha over the word's code points (Unicode letters, from the system's tables), at least 1.
    private static func letters(_ w: String) -> Int {
        let count = w.unicodeScalars.filter { c in
            switch c.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: return true
            default: return false
            }
        }.count
        return max(1, count)
    }

    /// spread: every word lit at least minWord seconds, word 1 staying at the unit's start; nil when the unit is too
    /// short for that.
    private static func spread(_ starts: [Double], _ end: Double) -> [Double]? {
        let n = starts.count
        if end - starts[0] < Double(n) * minWord { return nil }
        var out = starts
        for k in 1..<n { out[k] = max(out[k], out[k - 1] + minWord) }
        var limit = end - minWord
        for k in stride(from: n - 1, to: 0, by: -1) {
            out[k] = min(out[k], limit)
            limit = out[k] - minWord
        }
        return out
    }
}
