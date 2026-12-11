import CraCore
import Testing

/// The command bar ranks only the rows it can list, and the same as sorting them all.
struct CommandBarRankingTests {
    /// 5,000 history-like rows with a letter typed: scores on a coarse grid (many ties), a page in
    /// three seen twice (address variants), some open tabs.
    private static func rows(seed: UInt64) -> [CommandBarDedupe.Row] {
        var state = seed
        func next(_ n: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(n))
        }
        return (0..<5000).map { i in
            let page = i % 3 == 0 ? next(1500) : 2000 + i
            var keys = ["https://site\(page).com/a"]
            if next(10) == 0 { keys.append("github.com|title\(next(200))") }
            let score = 30 + Double(next(40)) * 2.5 + (next(4) == 0 ? 0.5 : 0)
            return CommandBarDedupe.Row(keys: keys, score: score, isOpenTab: next(50) == 0)
        }
    }

    @Test func topIsTheFullSortCut() {
        for seed: UInt64 in [1, 2, 3, 42] {
            let rows = Self.rows(seed: seed)
            let sorted = CommandBarDedupe.kept(rows)
            let pages = CommandBarDedupe.pages(rows)
            let scores = pages.map(\.score)
            for k in [0, 1, 5, 6, 10, sorted.count, sorted.count + 3] {
                let top = CommandBarRanking.top(k, of: scores).map { pages[$0] }
                #expect(top.map(\.index) == sorted.prefix(k).map(\.index))
                #expect(top.map(\.score) == sorted.prefix(k).map(\.score))
            }
        }
    }

    /// The inline completion takes the first page in ranked order that completes the text.
    @Test func firstIsTheFullSortFirstWhere() {
        let rows = Self.rows(seed: 7)
        let sorted = CommandBarDedupe.kept(rows)
        let pages = CommandBarDedupe.pages(rows)
        let scores = pages.map(\.score)
        for m in [1, 7, 97, 4999, 100_000] {
            let accept = { (row: Int) in row % m == 3 }
            let first = CommandBarRanking.first(of: scores, where: { accept(pages[$0].index) }).map { pages[$0].index }
            #expect(first == sorted.first(where: { accept($0.index) })?.index)
        }
    }

    @Test func tiesKeepTheirOrder() {
        #expect(CommandBarRanking.top(3, of: [5, 7, 7, 5, 7]) == [1, 2, 4])
        #expect(CommandBarRanking.top(9, of: [5, 7, 7, 5, 7]) == [1, 2, 4, 0, 3])
        #expect(CommandBarRanking.first(of: [5, 7, 7, 5], where: { $0 != 1 }) == 2)
        #expect(CommandBarRanking.first(of: [5, 7], where: { _ in false }) == nil)
    }

    /// The search engine's answer lists the same text again: the local rows aren't ranked anew.
    @Test func sameTextRanksOnce() {
        var memo = CommandBarRanking.Memo<String, [Int]>()
        var ranked = 0
        func rank(_ q: String) -> [Int] {
            memo.value(for: q) { ranked += 1; return [q.count] }
        }
        #expect(rank("gi") == [2])
        #expect(rank("gi") == [2])
        memo.update(for: "gi") { $0.append(9) }
        #expect(rank("gi") == [2, 9])
        #expect(ranked == 1 && memo.made == 1)
        #expect(rank("git") == [3])
        #expect(ranked == 2)
        memo.reset()
        #expect(rank("git") == [3])
        #expect(ranked == 3)
    }

    /// Arc lists the space whose name starts with the typed text first and selects it: "finan" with a space called
    /// FINANCE. Cra's rows are ranked first, and an archived "… Financial …" page outscored "Switch to FINANCE", so
    /// the space never led. Rows are given in rank order, nil for a row that switches to no space.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/911"))
    func aSpaceTheTextStartsLeads() {
        let rows: [String?] = [nil, nil, "FINANCE", nil]
        #expect(CommandBarRanking.leadingSpace("finan", in: rows, spaceTitle: { $0 }) == 2)
        #expect(CommandBarRanking.leadingSpace("finance", in: rows, spaceTitle: { $0 }) == 2)
    }

    /// With spaces RNDM and RNDM EU and a tab on rndm-ad…, "rndm" listed the tab first, completed the text to its
    /// address, and showed no "Focus on" row: the completing row took the first place before the space was tried, and
    /// the space's row ranked below the five shown. The space goes first and is selected, the tab one row down. One
    /// typed letter names no space, so a completion from one letter (#1244 asks for it, as in Arc) still leads.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/911"))
    func aSpaceTheTextNamesGoesBeforeATabWhoseAddressItCompletes() {
        #expect(CommandBarRanking.firstRow("rndm", space: (4, "RNDM"), completion: 0, command: false) == .space(4))
        // A command the text names doesn't take it back while an address completes the text.
        #expect(CommandBarRanking.firstRow("rndm", space: (4, "RNDM"), completion: 0, command: true) == .space(4))
        let rows: [String?] = [nil, nil, nil, "RNDM EU", "RNDM"]
        #expect(CommandBarRanking.leadingSpace("r", in: rows, spaceTitle: { $0 }) == nil)
        #expect(CommandBarRanking.firstRow("r", space: nil, completion: 0, command: false) == .completion(0))
        // The rest of the order stays: the completion, then a command the text names, then the typed row.
        #expect(CommandBarRanking.firstRow("sett", space: nil, completion: 2, command: true) == .completion(2))
        #expect(CommandBarRanking.firstRow("sett", space: nil, completion: nil, command: true) == .command)
        #expect(CommandBarRanking.firstRow("library", space: (1, "Library"), completion: nil, command: true) == .command)
        #expect(CommandBarRanking.firstRow("finan", space: (1, "FINANCE"), completion: nil, command: false) == .space(1))
        #expect(CommandBarRanking.firstRow("weather", space: nil, completion: nil, command: false) == .typed)
    }

    /// A space typed after the name, as in Arc ("rt " lists Focus on RT first): the space goes first over a command the
    /// text names too ("library " with a space called Library and Open Library…). The bar trims the text, so "rndm "
    /// found what "rndm" found, the tab first.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/911"))
    func aSpaceTypedAfterTheNamePutsTheSpaceFirst() {
        #expect(CommandBarRanking.firstRow("library ", space: (2, "Library"), completion: nil, command: true) == .space(2))
        #expect(CommandBarRanking.firstRow("rndm ", space: (4, "RNDM"), completion: 0, command: false) == .space(4))
        #expect(CommandBarRanking.firstRow("sett ", space: nil, completion: nil, command: true) == .command)
    }

    /// The space after the name goes before a command only when each typed word is a whole word of the name, in any
    /// case: "rndm " for RNDM, "rndm eu " for RNDM EU. After only the start of a name ("new ", a space called News) the
    /// command the text names keeps the first row (New Tab…) while nothing completes, as with no space after the text.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/911"))
    func aSpaceAfterOnlyTheStartOfANameKeepsTheCommandFirst() {
        #expect(CommandBarRanking.firstRow("new ", space: (2, "News"), completion: nil, command: true) == .command)
        #expect(CommandBarRanking.firstRow("rndm ", space: (2, "RNDM"), completion: nil, command: true) == .space(2))
        #expect(CommandBarRanking.firstRow("rndm eu ", space: (2, "RNDM EU"), completion: nil, command: true) == .space(2))
        #expect(CommandBarRanking.firstRow("rndm e ", space: (2, "RNDM EU"), completion: nil, command: true) == .command)
    }

    /// A text that ends in a space picks its space among the names that hold each typed word whole: "new " with News and
    /// New York gives New York, though News is shorter. With News alone the command keeps the first row, and without the
    /// space News is still the shortest match.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/911"))
    func aSpaceAfterTheTextPicksTheSpaceThatHoldsTheWordWhole() {
        let both: [String?] = [nil, "News", "New York"]
        #expect(CommandBarRanking.leadingSpace("new", endsInSpace: true, in: both, spaceTitle: { $0 }) == 2)
        #expect(CommandBarRanking.leadingSpace("new", endsInSpace: true, in: [nil, "News"], spaceTitle: { $0 }) == nil)
        #expect(CommandBarRanking.leadingSpace("new", in: both, spaceTitle: { $0 }) == 1)
    }

    /// Cra goes past Arc, which matches the start of the whole name only: each typed word starts a word of the name, in
    /// order, from its first word. "lo s" and "lo spac ne" find LONG SPACE NEME, in any case. A word from inside the name
    /// ("space") still finds nothing, so a search that shares a word with a space keeps Return; nor does one letter.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/911"))
    func typedWordsThatStartTheWordsOfTheNameFindTheSpace() {
        let rows: [String?] = [nil, "Finance", "LONG SPACE NEME", nil]
        #expect(CommandBarRanking.leadingSpace("lo s", in: rows, spaceTitle: { $0 }) == 2)
        #expect(CommandBarRanking.leadingSpace("lo spac ne", in: rows, spaceTitle: { $0 }) == 2)
        #expect(CommandBarRanking.leadingSpace("LO SPAC NE", in: rows, spaceTitle: { $0 }) == 2)
        #expect(CommandBarRanking.leadingSpace("long space neme", in: rows, spaceTitle: { $0 }) == 2)
        #expect(CommandBarRanking.namesSpace("lo s", name: "LONG SPACE NEME"))
        #expect(CommandBarRanking.namesSpace("work st", name: "Work-Stuff"))
        #expect(!CommandBarRanking.namesSpace("space", name: "LONG SPACE NEME"))
        #expect(!CommandBarRanking.namesSpace("spac ne", name: "LONG SPACE NEME"))
        #expect(!CommandBarRanking.namesSpace("lo ne", name: "LONG SPACE NEME"))
        #expect(!CommandBarRanking.namesSpace("lo s n x", name: "LONG SPACE NEME"))
        #expect(CommandBarRanking.leadingSpace("space", in: rows, spaceTitle: { $0 }) == nil)
        #expect(CommandBarRanking.leadingSpace("l", in: rows, spaceTitle: { $0 }) == nil)
    }

    /// Several spaces match: the exact name wins ("rndm", RNDM before RNDM EU), then the shortest name ("fin", Finance
    /// before Fine Art), then the rank order.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/911"))
    func theExactNameThenTheShortestLeads() {
        #expect(CommandBarRanking.leadingSpace("rndm", in: [nil, "RNDM EU", "RNDM"], spaceTitle: { $0 }) == 2)
        #expect(CommandBarRanking.leadingSpace("fin", in: [nil, "Fine Art", "Finance"], spaceTitle: { $0 }) == 2)
        #expect(CommandBarRanking.leadingSpace("ab", in: [nil, "Abd", "Abc"], spaceTitle: { $0 }) == 1)
    }

    /// The whole name only: a word inside it would take Return from a search that shares the word. Nor an address,
    /// a single letter, or text longer than the name.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/911"))
    func otherwiseNoSpaceLeads() {
        #expect(CommandBarRanking.leadingSpace("proj", in: ["Side Projects"], spaceTitle: { $0 }) == nil)
        #expect(CommandBarRanking.leadingSpace("localhost", in: ["Localhost"], spaceTitle: { $0 }) == nil)
        #expect(CommandBarRanking.leadingSpace("cra.app", in: ["cra.app notes"], spaceTitle: { $0 }) == nil)
        #expect(CommandBarRanking.leadingSpace("f", in: ["Finance"], spaceTitle: { $0 }) == nil)
        #expect(CommandBarRanking.leadingSpace("finances", in: ["Finance"], spaceTitle: { $0 }) == nil)
        #expect(CommandBarRanking.leadingSpace("weather", in: [nil, "Finance"], spaceTitle: { $0 }) == nil)
        #expect(CommandBarRanking.leadingSpace("finan", in: [String?](), spaceTitle: { $0 }) == nil)
    }
}
