import Foundation

/// Python's difflib.SequenceMatcher with no junk function (CPython 3.12, Lib/difflib.py), ported for family voices'
/// timing (#694, FamilyTiming.swift). scripts/time_readings.py anchors its alignment on get_matching_blocks and
/// measures word likeness with ratio, so the phone has to find the very same blocks as the Mac, or a family voice's
/// timings would differ from the pipeline's.
///
/// What is ported, line for line: find_longest_match (the longest block, the earliest in a, then the earliest in b,
/// grown over elements it skipped), get_matching_blocks (the queue, the sort, adjacent blocks joined, the closing
/// (len(a), len(b), 0)) and ratio (2 * matches / total). With autojunk, an element of b that is "popular" (b has 200
/// or more elements and it appears more than len(b) / 100 + 1 times) is left out of the search, as in __chain_b, but
/// can still grow a block. There is no junk function: the pipeline passes None.
///
/// Elements are small non-negative integers: a byte for letters, an interned id for words. The test package
/// compiles this same file.
nonisolated enum Difflib {

    /// One matching block: a[a ..< a + size] == b[b ..< b + size].
    struct Block: Equatable, Sendable {
        let a: Int
        let b: Int
        let size: Int
    }

    /// get_matching_blocks for two sequences of ids. The last block is always (a.count, b.count, 0).
    static func matchingBlocks(_ a: [Int], _ b: [Int], autojunk: Bool) -> [Block] {
        var matcher = IndexedMatcher(a: a, b: b, autojunk: autojunk)
        return matchingBlocks(la: a.count, lb: b.count) { matcher.findLongestMatch($0, $1, $2, $3) }
    }

    /// ratio for two sequences of ids: 2 * matches / (a.count + b.count), 1 when both are empty.
    static func ratio(_ a: [Int], _ b: [Int], autojunk: Bool) -> Double {
        calculateRatio(matchingBlocks(a, b, autojunk: autojunk), a.count + b.count)
    }

    /// get_matching_blocks for two byte strings (the pipeline's words are ASCII). Python's default autojunk is on.
    static func matchingBlocks(_ a: [UInt8], _ b: [UInt8], autojunk: Bool = true) -> [Block] {
        var matcher = ByteMatcher(a: a, b: b, autojunk: autojunk)
        return matchingBlocks(la: a.count, lb: b.count) { matcher.findLongestMatch($0, $1, $2, $3) }
    }

    /// difflib.SequenceMatcher(None, a, b).ratio() for two byte strings, autojunk on as Python's default.
    static func ratio(_ a: [UInt8], _ b: [UInt8], autojunk: Bool = true) -> Double {
        calculateRatio(matchingBlocks(a, b, autojunk: autojunk), a.count + b.count)
    }

    /// _calculate_ratio: 2.0 * matches / length, or 1.0 for two empty sequences.
    private static func calculateRatio(_ blocks: [Block], _ length: Int) -> Double {
        let matches = blocks.reduce(0) { $0 + $1.size }
        return length > 0 ? 2.0 * Double(matches) / Double(length) : 1.0
    }

    /// get_matching_blocks, given find_longest_match over (alo, ahi, blo, bhi).
    private static func matchingBlocks(la: Int, lb: Int, find: (Int, Int, Int, Int) -> Block) -> [Block] {
        var queue = [(0, la, 0, lb)]
        var found: [Block] = []
        while let range = queue.popLast() {
            let (alo, ahi, blo, bhi) = range
            let x = find(alo, ahi, blo, bhi)
            let (i, j, k) = (x.a, x.b, x.size)
            if k > 0 {
                found.append(x)
                if alo < i && blo < j { queue.append((alo, i, blo, j)) }
                if i + k < ahi && j + k < bhi { queue.append((i + k, ahi, j + k, bhi)) }
            }
        }
        // Python sorts the (i, j, k) triples.
        found.sort { ($0.a, $0.b, $0.size) < ($1.a, $1.b, $1.size) }
        // Adjacent blocks are joined into one.
        var i1 = 0, j1 = 0, k1 = 0
        var out: [Block] = []
        for x in found {
            if i1 + k1 == x.a && j1 + k1 == x.b {
                k1 += x.size
            } else {
                if k1 > 0 { out.append(Block(a: i1, b: j1, size: k1)) }
                (i1, j1, k1) = (x.a, x.b, x.size)
            }
        }
        if k1 > 0 { out.append(Block(a: i1, b: j1, size: k1)) }
        out.append(Block(a: la, b: lb, size: 0))
        return out
    }

    /// The popular elements of b (__chain_b with autojunk): b has 200 or more elements and the element appears more
    /// than len(b) // 100 + 1 times.
    private static func popular<S: Sequence>(_ b: S, count n: Int, autojunk: Bool) -> Set<Int> where S.Element == Int {
        guard autojunk && n >= 200 else { return [] }
        let ntest = n / 100 + 1
        var counts: [Int: Int] = [:]
        for x in b { counts[x, default: 0] += 1 }
        return Set(counts.filter { $0.value > ntest }.keys)
    }

    /// find_longest_match over b2j, for sequences of word ids (long chapters: the search visits only where a[i]
    /// occurs in b). j2len and newj2len are arrays cleared after use instead of fresh dictionaries.
    private struct IndexedMatcher {
        let a: [Int]
        let b: [Int]
        var b2j: [Int: [Int]] = [:]
        var j2len: [Int]
        var newj2len: [Int]
        var touched: [Int] = []
        var newTouched: [Int] = []

        init(a: [Int], b: [Int], autojunk: Bool) {
            self.a = a
            self.b = b
            for (j, x) in b.enumerated() { b2j[x, default: []].append(j) }
            for x in Difflib.popular(b, count: b.count, autojunk: autojunk) { b2j[x] = nil }
            j2len = Array(repeating: 0, count: b.count)
            newj2len = Array(repeating: 0, count: b.count)
        }

        mutating func findLongestMatch(_ alo: Int, _ ahi: Int, _ blo: Int, _ bhi: Int) -> Block {
            var besti = alo, bestj = blo, bestsize = 0
            for i in alo..<ahi {
                newTouched.removeAll(keepingCapacity: true)
                if let js = b2j[a[i]] {
                    // Python skips the indexes below blo one by one; a binary search lands on the same first one.
                    var lo = 0, hi = js.count
                    while lo < hi {
                        let mid = (lo + hi) / 2
                        if js[mid] < blo { lo = mid + 1 } else { hi = mid }
                    }
                    var p = lo
                    while p < js.count {
                        let j = js[p]
                        if j >= bhi { break }
                        let k = (j > 0 ? j2len[j - 1] : 0) + 1
                        newj2len[j] = k
                        newTouched.append(j)
                        if k > bestsize { (besti, bestj, bestsize) = (i - k + 1, j - k + 1, k) }
                        p += 1
                    }
                }
                for j in touched { j2len[j] = 0 }
                swap(&j2len, &newj2len)
                swap(&touched, &newTouched)
            }
            for j in touched { j2len[j] = 0 }
            touched.removeAll(keepingCapacity: true)
            return Difflib.extend(a, b, alo, ahi, blo, bhi, besti, bestj, bestsize)
        }
    }

    /// find_longest_match for short byte strings: the same j2len recurrence filled densely, row by row (i rising,
    /// j rising within a row, as Python visits b2j's indexes), so the first longest block found is Python's.
    private struct ByteMatcher {
        let a: [UInt8]
        let b: [UInt8]
        var popular = [Bool](repeating: false, count: 256)
        var row: [Int]
        var next: [Int]

        init(a: [UInt8], b: [UInt8], autojunk: Bool) {
            self.a = a
            self.b = b
            for x in Difflib.popular(b.lazy.map { Int($0) }, count: b.count, autojunk: autojunk) { popular[x] = true }
            // row[j + 1] holds j2len[j]; row[blo] stands for j2len[blo - 1], which is never set.
            row = Array(repeating: 0, count: b.count + 1)
            next = Array(repeating: 0, count: b.count + 1)
        }

        mutating func findLongestMatch(_ alo: Int, _ ahi: Int, _ blo: Int, _ bhi: Int) -> Block {
            var besti = alo, bestj = blo, bestsize = 0
            for j in blo...bhi { row[j] = 0; next[j] = 0 }
            for i in alo..<ahi {
                let x = a[i]
                for j in blo..<bhi {
                    if b[j] == x && !popular[Int(x)] {
                        let k = row[j] + 1
                        next[j + 1] = k
                        if k > bestsize { (besti, bestj, bestsize) = (i - k + 1, j - k + 1, k) }
                    } else {
                        next[j + 1] = 0
                    }
                }
                swap(&row, &next)
            }
            return Difflib.extend(a, b, alo, ahi, blo, bhi, besti, bestj, bestsize)
        }
    }

    /// The end of find_longest_match: the best block grown over equal elements on each side (popular ones included;
    /// with no junk function nothing is junk, so the junk loops after it never run).
    private static func extend<T: Equatable>(_ a: [T], _ b: [T], _ alo: Int, _ ahi: Int, _ blo: Int, _ bhi: Int,
                                             _ i: Int, _ j: Int, _ k: Int) -> Block {
        var (besti, bestj, bestsize) = (i, j, k)
        while besti > alo && bestj > blo && a[besti - 1] == b[bestj - 1] {
            (besti, bestj, bestsize) = (besti - 1, bestj - 1, bestsize + 1)
        }
        while besti + bestsize < ahi && bestj + bestsize < bhi && a[besti + bestsize] == b[bestj + bestsize] {
            bestsize += 1
        }
        return Block(a: besti, b: bestj, size: bestsize)
    }
}
