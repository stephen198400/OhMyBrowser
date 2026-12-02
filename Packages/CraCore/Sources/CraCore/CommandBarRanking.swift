import Foundation

/// The command bar's ranking pieces that need no store (SuggestionEngine, GitHub #617): how much a
/// recent visit lifts a row, which switches count, the empty bar's most recent tabs, and the space the
/// typed text names. At 5,000 tabs a keystroke built a Date() twice per matching tab and the empty bar
/// sorted every tab to take seven.
/// It also ranks every match (up to 5,000 history entries with a letter or two typed) but lists
/// five rows: `top` and `first` pick the rows a stable sort by score would put first without
/// sorting the rest, so a keystroke builds rows only for what can show.
public enum CommandBarRanking {
    /// Switches to a tab this recent count towards its rank.
    public static let switchWindow: TimeInterval = 7 * 86400

    /// What a visit `age` seconds ago adds to a row's score (nil: never visited).
    public static func recencyBoost(age: TimeInterval?) -> Double {
        guard let age else { return 0 }
        if age < 600 { return 30 }
        if age < 3600 { return 22 }
        if age < 86400 { return 14 }
        if age < switchWindow { return 7 }
        return 0
    }

    /// How many of `switches` fall in the last week before `now`, at most 10.
    public static func recentSwitches(_ switches: [Date]?, now: Date) -> Int {
        guard let switches else { return 0 }
        let since = now.addingTimeInterval(-switchWindow)
        return min(switches.lazy.filter { $0 > since }.count, 10)
    }

    /// The `count` items with the latest `date`, latest first, ties in their given order: what sorting all
    /// of them and taking the first `count` gave, in one pass with no full sort.
    public static func mostRecent<T>(_ items: some Sequence<T>, count: Int, date: (T) -> Date) -> [T] {
        guard count > 0 else { return [] }
        var top: [(item: T, date: Date)] = []
        top.reserveCapacity(count + 1)
        for item in items {
            let d = date(item)
            if top.count == count, let last = top.last, d.isAtOrBefore(last.date) { continue }
            // After the last one with a date at least as late: ties keep their order.
            let at = top.firstIndex { $0.date < d } ?? top.count
            top.insert((item, d), at: at)
            if top.count > count { top.removeLast() }
        }
        return top.map(\.item)
    }

    /// Which of the ranked `rows` goes above the typed search: the first whose space's name (`spaceTitle`, nil for a row
    /// that switches to no space) starts with the lowercased text `q`. Arc lists "Focus on FINANCE" first for "finan" and
    /// selects it, so Return goes to the space. The start of the whole name only: a word inside it would take Return
    /// from a search that shares a word with the space. Nil for a single letter or an address ("localhost").
    public static func leadingSpace<T>(_ q: String, in rows: some Sequence<T>, spaceTitle: (T) -> String?) -> Int? {
        guard q.count >= 2, !TypedURL.looksLikeURL(q) else { return nil }
        for (i, row) in rows.enumerated() where spaceTitle(row)?.lowercased().hasPrefix(q) == true { return i }
        return nil
    }

    /// Positions of the `k` best scores, best first, equal scores in the order given: the same as
    /// a stable sort by descending score cut to `k`.
    public static func top(_ k: Int, of scores: [Double]) -> [Int] {
        guard k > 0 else { return [] }
        var best: [Int] = []
        best.reserveCapacity(min(k, scores.count) + 1)
        for (i, s) in scores.enumerated() {
            // Later positions lose ties, so a score enters only above the worst one held.
            if best.count == k, s <= scores[best[best.count - 1]] { continue }
            var lo = 0, hi = best.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if scores[best[mid]] >= s { lo = mid + 1 } else { hi = mid }
            }
            best.insert(i, at: lo)
            if best.count > k { best.removeLast() }
        }
        return best
    }

    /// The first position in that order that `accept` takes: its best score, the earliest among
    /// equals. The same as the stable sort's `first(where:)`.
    public static func first(of scores: [Double], where accept: (Int) -> Bool) -> Int? {
        var found: Int?
        for (i, s) in scores.enumerated() where found.map({ s > scores[$0] }) ?? true {
            if accept(i) { found = i }
        }
        return found
    }

    /// The last ranking, kept while its inputs stay the same: the search engine's answer lists
    /// again with the local rows already ranked for that text.
    public struct Memo<Key: Equatable, Value> {
        private var last: (key: Key, value: Value)?
        /// How many times `value(for:make:)` ranked anew.
        public private(set) var made = 0

        public init() {}

        public mutating func value(for key: Key, make: () -> Value) -> Value {
            if let last, last.key == key { return last.value }
            let value = make()
            made += 1
            last = (key, value)
            return value
        }

        /// Changes the value held for `key`, if that is the one held (a lazily worked-out part).
        public mutating func update(for key: Key, _ change: (inout Value) -> Void) {
            guard var held = last, held.key == key else { return }
            last = nil
            change(&held.value)
            last = held
        }

        public mutating func reset() { last = nil }
    }
}
