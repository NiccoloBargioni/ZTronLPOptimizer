// Clique cuts (specification v0.2 §6.11, group CUT-23): the literals in the order the
// separator takes them, the greedy clique, the cut of a clique, the separator and its place
// in the cut loop. What the cuts stand on is proved in `verification/lean/CliqueCuts.lean`
// (K1 to K5) and `verification/lean/CliqueTable.lean`. The expected numbers are worked in
// the comment of each test, but for those of `aSearchWithoutCliqueCutsIsWhatItWas`, which
// were read from the package as it was before the group.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct CliqueCutTests {
    // MARK: Helpers

    /// The literal of column `j`.
    static func plain(_ j: Int) -> Literal { Literal(column: Int32(j), complemented: false) }
    /// The complemented literal of column `j`.
    static func complement(_ j: Int) -> Literal { Literal(column: Int32(j), complemented: true) }

    /// K5 as ten rows `x_i + x_j ≤ 1` over five binaries, maximizing their sum (row CUT-23.4).
    /// `integer`, `lower4` and `upper4` change what column 4 is, for the tests of the columns
    /// a clique may be read on.
    static func k5(integer: [Int] = [0, 1, 2, 3, 4], lower4: Double = 0, upper4: Double = 1) -> CompiledLP {
        var rows: [[Double]] = []
        for i in 0..<5 {
            for j in (i + 1)..<5 {
                var row = [Double](repeating: 0, count: 5)
                row[i] = 1
                row[j] = 1
                rows.append(row)
            }
        }
        return denseMIP(
            c: [1, 1, 1, 1, 1], rows: rows, rl: [Double](repeating: -.infinity, count: 10),
            ru: [Double](repeating: 1, count: 10), xl: [0, 0, 0, 0, lower4], xu: [1, 1, 1, 1, upper4], integer: integer,
            sense: .maximize)
    }

    /// A set-packing model: `m` rows `Σ x ≤ 1` over two or three of `n` binaries each, costs
    /// 1 to 9, maximized. The stream of the seed alone decides it.
    static func packing(seed: UInt64, columns n: Int = 12, rows m: Int = 18) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        var rows: [[Double]] = []
        for _ in 0..<m {
            var row = [Double](repeating: 0, count: n)
            let size = rng.integer(in: 2...3)
            var placed = 0
            while placed < size {
                let j = rng.integer(in: 0...(n - 1))
                if row[j] == 0 {
                    row[j] = 1
                    placed += 1
                }
            }
            rows.append(row)
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: 1...9)) }
        return denseMIP(
            c: c, rows: rows, rl: [Double](repeating: -.infinity, count: m), ru: [Double](repeating: 1, count: m),
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n), integer: Array(0..<n),
            sense: .maximize)
    }

    /// The models of `aSearchWithoutCliqueCutsIsWhatItWas`.
    static func models() -> [(name: String, lp: CompiledLP)] {
        [
            ("k5", k5()), ("packing1", packing(seed: 1, columns: 20, rows: 36)),
            ("knapsack3", InstanceGenerator.randomMILP(rows: 5, columns: 12, seed: 3)),
            ("mixed7", InstanceGenerator.randomMILP(rows: 4, columns: 10, seed: 7, integerFraction: 0.6, upper: 3)),
        ]
    }

    /// The settings of `aSearchWithoutCliqueCutsIsWhatItWas`: the other families off and on.
    static func settings() -> [(name: String, cuts: Cuts, presolve: MILPPresolve)] {
        [
            ("none", .none, .boundsOnly), ("default", .default, .boundsOnly),
            ("all3", Cuts(gomory: true, knapsackCover: true, mir: true), .boundsOnly),
            ("mir", Cuts(gomory: false, knapsackCover: false, mir: true), .boundsOnly),
            ("default-reduce", .default, .reduce),
        ]
    }

    /// What a search answered, as one line: the status, the nodes, the LP iterations, a hash
    /// of the bits of the point, and the cut summary without its seconds (the counts of the
    /// three families there were before the group, the two bounds as bits).
    static func fingerprint<A>(_ a: BranchAndBoundAnalysis<A>) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for v in a.primal ?? [] { hash = (hash ^ v.bitPattern) &* 0x100_0000_01b3 }
        let c = a.cuts
        let families: [CutFamily] = [.gomory, .knapsackCover, .mir]
        let bounds = [c.rootBoundBefore, c.rootBoundAfter].map { $0.map { String($0.bitPattern, radix: 16) } ?? "-" }
        return "\(a.status) n\(a.nodesProcessed) i\(a.lpIterations) x\(String(hash, radix: 16)) r\(c.rounds) "
            + "s\(families.map { c.separated[$0, default: 0] }) a\(families.map { c.applied[$0, default: 0] }) "
            + "k\(c.kept) b\(bounds) ci\(c.lpIterations) g\(c.gomoryRowsRefused.values.reduce(0, +))"
    }

    /// The fingerprints of the searches of `models()` under `settings()` on the package as
    /// it was before step CUT-23.1 (2026-12-22; a probe with these helpers, run twice).
    /// Read by key only. Thirteen of the twenty were read again in step SPX-04.9 (2026-12-22,
    /// two separate runs with the same bits; node engine `.afterRefactoring`): every search
    /// with cut rounds but `knapsack3|mir`. In each only the root bound after the rounds
    /// moved, by 1 to 5 units in its last place; the status, the nodes, the iterations, the
    /// point and the counts are those of before. The old value stands above each. The five of
    /// `packing1` were read again in step SPX-01.1 (2026-12-22, the same bits with the tests
    /// alone and in the whole target): the dual ratio test now takes breakpoints of equal
    /// ratio by column where it took them as the pivot row listed them, and on this model the
    /// pivots move; the status and the point are those of before, the old value stands above.
    static let before: [String: String] = [
        "k5|none": #"optimal n2 i51 x2ec4fd9252be94f r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "3ff000000101b2b9" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        "k5|default": #"optimal n1 i5 x2ec4fd9252be94f r4 s[32, 0, 0] a[4, 0, 0] k1 b["4004000000000000", "3ff000000101b2ba"] ci9 g2"#,
        // Read again in step SPX-04.9: the bound after the rounds was "3ff000000101b2b9" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        "k5|all3": #"optimal n1 i5 x2ec4fd9252be94f r4 s[32, 0, 0] a[4, 0, 0] k1 b["4004000000000000", "3ff000000101b2ba"] ci9 g2"#,
        "k5|mir": #"optimal n2 i51 x2ec4fd9252be94f r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "3ff000000101b2b9" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        "k5|default-reduce": #"optimal n1 i5 x2ec4fd9252be94f r4 s[32, 0, 0] a[4, 0, 0] k1 b["4004000000000000", "3ff000000101b2ba"] ci9 g2"#,
        // Read again in step SPX-01.1 (2026-12-22, the ratio test's order of equal ratios made explicit: by column):
        // it was "optimal n3 i111 x85a5fafd354b0935 r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"; one node and
        // 20 iterations more, the status and the point are those of before.
        "packing1|none": #"optimal n4 i131 x85a5fafd354b0935 r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "40410000001db500" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        // Read again in step SPX-01.1 (2026-12-22, the ratio test's order of equal ratios made explicit: by column):
        // it was "optimal n1 i23 x85a5fafd354b0935 r3 s[64, 0, 0] a[6, 0, 0] k3 b["4042000000000000", "40410000001db503"] ci10 g0";
        // one iteration less and the bound after the rounds 2 units up in its last place, the rest as before.
        "packing1|default": #"optimal n1 i22 x85a5fafd354b0935 r3 s[64, 0, 0] a[6, 0, 0] k3 b["4042000000000000", "40410000001db505"] ci10 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "40410000001db500" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        // Read again in step SPX-01.1 (2026-12-22, the ratio test's order of equal ratios made explicit: by column):
        // it was "optimal n1 i23 x85a5fafd354b0935 r3 s[64, 0, 0] a[6, 0, 0] k3 b["4042000000000000", "40410000001db503"] ci10 g0";
        // one iteration less and the bound after the rounds 2 units up in its last place, the rest as before.
        "packing1|all3": #"optimal n1 i22 x85a5fafd354b0935 r3 s[64, 0, 0] a[6, 0, 0] k3 b["4042000000000000", "40410000001db505"] ci10 g0"#,
        // Read again in step SPX-01.1 (2026-12-22, the ratio test's order of equal ratios made explicit: by column):
        // it was "optimal n3 i111 x85a5fafd354b0935 r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"; one node and
        // 20 iterations more, the status and the point are those of before.
        "packing1|mir": #"optimal n4 i131 x85a5fafd354b0935 r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "40410000001db500" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        // Read again in step SPX-01.1 (2026-12-22, the ratio test's order of equal ratios made explicit: by column):
        // it was "optimal n1 i23 x85a5fafd354b0935 r3 s[64, 0, 0] a[6, 0, 0] k3 b["4042000000000000", "40410000001db503"] ci10 g0";
        // one iteration less and the bound after the rounds 2 units up in its last place, the rest as before.
        "packing1|default-reduce": #"optimal n1 i22 x85a5fafd354b0935 r3 s[64, 0, 0] a[6, 0, 0] k3 b["4042000000000000", "40410000001db505"] ci10 g0"#,
        "knapsack3|none": #"optimal n83 i293 x51c7b0da1d106495 r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "4054c001aa2dcbb0" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        "knapsack3|default": #"optimal n1 i7 x51c7b0da1d106495 r5 s[52, 17, 0] a[14, 15, 0] k10 b["405a5bceca28b6be", "4054c001aa2dcbb4"] ci39 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "4054c000b37c4ad6" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        "knapsack3|all3": #"optimal n1 i7 x51c7b0da1d106495 r5 s[52, 17, 13] a[12, 15, 2] k9 b["405a5bceca28b6be", "4054c000b37c4ada"] ci44 g0"#,
        "knapsack3|mir": #"optimal n2 i44 x51c7b0da1d106495 r5 s[0, 0, 12] a[0, 0, 11] k9 b["405a5bceca28b6be", "4055a00000967544"] ci13 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "4054c001aa2dcbb0" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        "knapsack3|default-reduce": #"optimal n1 i7 x51c7b0da1d106495 r5 s[52, 17, 0] a[14, 15, 0] k10 b["405a5bceca28b6be", "4054c001aa2dcbb4"] ci39 g0"#,
        "mixed7|none": #"optimal n7 i38 x8d8155ba552cf259 r0 s[0, 0, 0] a[0, 0, 0] k0 b["-", "-"] ci0 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "4075674261cf638b" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        "mixed7|default": #"optimal n6 i85 x36e287ba241cffab r10 s[35, 0, 0] a[12, 0, 0] k4 b["4075c84444444445", "4075674261cf638c"] ci18 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "4075311fb4a76c84" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        "mixed7|all3": #"optimal n4 i85 xcad0765a2b1d2d23 r10 s[30, 0, 13] a[12, 0, 8] k6 b["4075c84444444445", "4075311fb4a76c89"] ci31 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "407548f263394bd1" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        "mixed7|mir": #"optimal n4 i42 x9fdaa2971d3db7f2 r4 s[0, 0, 7] a[0, 0, 7] k6 b["4075c84444444445", "407548f263394bd0"] ci10 g0"#,
        // Read again in step SPX-04.9: the bound after the rounds was "4075674261cf638b" while the re-solve of the
        // cut loop concluded after refactoring; it concludes on kept factors whatever the node engine names.
        "mixed7|default-reduce": #"optimal n6 i85 x36e287ba241cffab r10 s[35, 0, 0] a[12, 0, 0] k4 b["4075c84444444445", "4075674261cf638c"] ci18 g0"#,
    ]

    // MARK: - CUT-23.1: the family, the option and the order of the literals

    /// Row CUT-23.1. One clique over four columns at the values 0.5, 0.9, 0.04, 0.9: the two
    /// literals of value 0.9 come first, the lower column before the higher, then the one of
    /// value 0.5; 0.04 does not exceed 0.05 and is left out. `Cuts.default.clique` is false.
    @Test func literalsAreOrderedByValue() {
        var table = CliqueTable()
        table.add([0, 1, 2, 3].map(Self.plain), origin: .row)
        let ordered = CliqueCuts.orderedLiterals(table: table, x: [0.5, 0.9, 0.04, 0.9])
        #expect(ordered == [Self.plain(1), Self.plain(3), Self.plain(0)])
        #expect(!Cuts.default.clique)
    }

    /// A complemented literal has the value 1 − x_j; a literal that several cliques hold is
    /// listed once; equal values are taken by column, the plain literal of a column before
    /// its complement; a value of exactly 0.05 does not exceed 0.05.
    @Test func complementedLiteralsAreValuedAtOneLessTheColumn() {
        // x̄0 = 0.75, x1 = 0.625, x0 = 0.25, x̄1 = 0.375, x2 = 0.875.
        var table = CliqueTable()
        table.add([Self.complement(0), Self.plain(1)], origin: .row)
        table.add([Self.plain(0), Self.complement(1), Self.plain(2)], origin: .probing)
        table.add([Self.plain(1), Self.plain(2)], origin: .row)
        #expect(
            CliqueCuts.orderedLiterals(table: table, x: [0.25, 0.625, 0.875])
                == [Self.plain(2), Self.complement(0), Self.plain(1), Self.complement(1), Self.plain(0)])
        // Four literals of value 0.5.
        var ties = CliqueTable()
        ties.add([Self.complement(1), Self.complement(0)], origin: .row)
        ties.add([Self.plain(1), Self.plain(0)], origin: .row)
        #expect(
            CliqueCuts.orderedLiterals(table: ties, x: [0.5, 0.5])
                == [Self.plain(0), Self.complement(0), Self.plain(1), Self.complement(1)])
        // x0 = 0.05 is left out, x̄1 = 0.25 is not; x̄0 = 0.95 and x1 = 0.75 are in the table too.
        #expect(
            CliqueCuts.orderedLiterals(table: ties, x: [0.05, 0.75])
                == [Self.complement(0), Self.plain(1), Self.complement(1)])
        #expect(CliqueCuts.orderedLiterals(table: CliqueTable(), x: [0.5, 0.5]).isEmpty)
    }

    /// A literal of a column the point does not have is left out, and so is one whose value
    /// is not a number: neither is a literal to cut with, and nothing traps.
    @Test func aLiteralWithoutAValueIsLeftOut() {
        var table = CliqueTable()
        table.add([Self.plain(0), Self.plain(1), Self.complement(7)], origin: .row)
        #expect(CliqueCuts.orderedLiterals(table: table, x: [0.5, 0.75]) == [Self.plain(1), Self.plain(0)])
        #expect(CliqueCuts.orderedLiterals(table: table, x: [.nan, 0.75]) == [Self.plain(1)])
        #expect(CliqueCuts.orderedLiterals(table: table, x: []).isEmpty)
    }

    /// `.clique` is a family of its own, the last in the order of the families, switched by
    /// `Cuts.clique`, which is off by default (G11 decides) and off in `.none`. A clique cut
    /// has coefficients ±1 and a whole right-hand side, exact in doubles: `clean` does not
    /// relax it, as it does not relax a cover.
    @Test func cliqueIsAFamilyThatIsOffByDefault() {
        #expect(CutFamily.allCases == [.gomory, .knapsackCover, .mir, .clique])
        #expect(!Cuts.default.clique && !Cuts.default.isOn(.clique) && !Cuts().clique)
        #expect(!Cuts.none.clique && !Cuts.none.isOn(.clique) && !Cuts.none.anyFamilyOn)
        #expect(Cuts(clique: true).clique && Cuts(clique: true).isOn(.clique) && Cuts(clique: true) != .default)
        let alone = Cuts(gomory: false, knapsackCover: false, mir: false, clique: true)
        #expect(alone.anyFamilyOn && alone.normalized.clique && alone.normalized.isOn(.clique))
        #expect(!alone.isOn(.gomory) && !alone.isOn(.knapsackCover) && !alone.isOn(.mir))
        var options = Cuts.none
        options.clique = true
        #expect(options == alone && options != .none)
        // In the order of selection a clique cut comes after a MIR cut of the same efficacy.
        func cut(_ family: CutFamily) -> Cut { Cut(columns: [0, 1], coefficients: [1, 1], atMost: 1, family: family) }
        #expect(CutPool.precedes(cut(.mir), cut(.clique)) && !CutPool.precedes(cut(.clique), cut(.mir)))
        // x0 + x1 ≤ 1 at (1, 1): violated by 1, efficacy 1/√2, and the right-hand side stays −1.
        let lp = denseMIP(c: [0, 0], rows: [[1, 1]], rl: [-.infinity], ru: [2], xl: [0, 0], xu: [1, 1], integer: [0, 1])
        let cleaned = cut(.clique).clean(against: lp, minEfficacy: 1e-5, at: [1, 1])
        #expect(cleaned?.lower == -1 && cleaned?.family == .clique && cleaned?.columns == [0, 1])
        #expect(abs((cleaned?.efficacy ?? .nan) - 1 / 2.0.squareRoot()) <= 1e-15)
    }

    /// `Cuts.default.clique` is false, and a search without clique cuts is what it was
    /// before the group, to the bit: on K5, a set-packing model, a knapsack model and a
    /// mixed model, with the other families off and on and under both presolves, a
    /// deterministic search gives the point, the nodes, the LP iterations and the cut
    /// summary it gave before step CUT-23.1, and its summary counts no clique cut. (The
    /// node engine concludes after a factorization built afresh, `.afterRefactoring`, as it
    /// did when the searches were recorded: with a conclusion on kept factors, the default,
    /// the last bits of a cut round's bound and of the point differ. The re-solves of the cut
    /// loop conclude on kept factors all the same, since `CutLoop.resolve` builds its own
    /// engine (`CutLoopConclusionFindingTests`): the bound after the rounds is therefore not
    /// what it was before steps SPX-04.7 and SPX-04.8, and the records with cut rounds are
    /// those read again in step SPX-04.9, see `before`.)
    @Test func aSearchWithoutCliqueCutsIsWhatItWas() async throws {
        #expect(Self.before.count == Self.models().count * Self.settings().count)
        for model in Self.models() {
            for setting in Self.settings() {
                let key = "\(model.name)|\(setting.name)"
                #expect(!setting.cuts.clique && !setting.cuts.isOn(.clique), "\(key)")
                let search = BranchAndBound(
                    engine: Simplex(.dual, conclusion: .afterRefactoring), cuts: setting.cuts, presolve: setting.presolve,
                    deterministic: true)
                let answer = try await search.solve(model.lp)
                #expect(Self.fingerprint(answer) == Self.before[key], "\(key): \(Self.fingerprint(answer))")
                #expect(answer.cuts.separated[.clique] == nil && answer.cuts.applied[.clique] == nil, "\(key)")
            }
        }
    }
}

// MARK: - CUT-23.2: the greedy clique

extension CliqueCutTests {
    /// The table of a graph on plain literals: one clique of two, of origin `.probing`, an edge.
    static func graph(_ edges: [(Int, Int)]) -> CliqueTable {
        var table = CliqueTable()
        for (a, b) in edges { table.add([plain(a), plain(b)], origin: .probing) }
        return table
    }

    /// Row CUT-23.2. On K4 less the edge {2, 3}, seeded at a vertex of degree 3, the clique
    /// has 3 members: from 0 over the order 0, 1, 2, 3 it takes 1 and 2, and 3 is not
    /// adjacent to 2; from 1 over 3, 2, 1, 0 it takes 3 and 0, and 2 is not adjacent to 3.
    /// On 100 random tables (cliques of two to four literals over eight columns, some with a
    /// literal and its complement; the order a shuffle of all sixteen literals with three
    /// repeated) the result starts with the seed, every pair of it is adjacent, no two
    /// members are on one column, every member but the seed is of the order, and no literal
    /// of the order on another column is adjacent to every member: the clique is maximal
    /// among what it was offered.
    @Test func theGreedyCliqueIsAClique() {
        let k4 = Self.graph([(0, 1), (0, 2), (0, 3), (1, 2), (1, 3)])
        #expect(
            CliqueCuts.growClique(from: Self.plain(0), among: [0, 1, 2, 3].map(Self.plain), table: k4)
                == [0, 1, 2].map(Self.plain))
        #expect(
            CliqueCuts.growClique(from: Self.plain(1), among: [3, 2, 1, 0].map(Self.plain), table: k4)
                == [1, 3, 0].map(Self.plain))

        var grown = 0
        var largest = 0
        for seed in 0..<100 {
            var rng = SeededGenerator(seed: UInt64(seed))
            func literal() -> Literal { Literal(column: Int32(rng.integer(in: 0...7)), complemented: rng.chance(0.5)) }
            var table = CliqueTable()
            for _ in 0..<rng.integer(in: 6...14) {
                table.add((0..<rng.integer(in: 2...4)).map { _ in literal() }, origin: rng.chance(0.5) ? .row : .probing)
            }
            var ordered = (0..<8).flatMap { [Self.plain($0), Self.complement($0)] }
            ordered += [ordered[rng.integer(in: 0...15)], ordered[rng.integer(in: 0...15)], ordered[rng.integer(in: 0...15)]]
            ordered.shuffle(using: &rng)
            let start = table.cliques.isEmpty ? literal() : table.cliques[rng.integer(in: 0...(table.cliques.count - 1))][0]
            let clique = CliqueCuts.growClique(from: start, among: ordered, table: table)
            #expect(clique.first == start, "table \(seed)")
            for (p, a) in clique.enumerated() {
                for b in clique[(p + 1)...] {
                    #expect(table.adjacent(a, b) && a.column != b.column, "table \(seed): \(a), \(b)")
                }
            }
            #expect(clique.dropFirst().allSatisfy(ordered.contains), "table \(seed)")
            for candidate in ordered where !clique.contains(where: { $0.column == candidate.column }) {
                #expect(!clique.allSatisfy { table.adjacent(candidate, $0) }, "table \(seed): \(candidate) left out")
            }
            if clique.count >= 2 { grown += 1 }
            largest = max(largest, clique.count)
        }
        print("theGreedyCliqueIsAClique: \(grown) of 100 cliques grew, the largest has \(largest) members")
        #expect(grown >= 50 && largest >= 3, "\(grown), \(largest)")
    }

    /// The members come in the order they were offered, after the seed. A literal of a
    /// column the clique holds is passed over: the seed where the order repeats it, and the
    /// complement of a member, which the table calls adjacent to it (`cut_with_both` of
    /// `CliqueCuts.lean`: a clique with both is a fixing of the others, not a sum cut). A
    /// seed that nothing offered is adjacent to stays alone.
    @Test func theCliqueKeepsTheOrderOfferedAndHoldsAColumnOnce() {
        var triangle = CliqueTable()
        triangle.add([0, 1, 2].map(Self.plain), origin: .row)
        let (x0, x1, x2) = (Self.plain(0), Self.plain(1), Self.plain(2))
        #expect(CliqueCuts.growClique(from: x1, among: [x2, x1, x0], table: triangle) == [x1, x2, x0])
        #expect(CliqueCuts.growClique(from: x0, among: [x0, x0, x1, x1], table: triangle) == [x0, x1])
        #expect(
            CliqueCuts.growClique(from: x0, among: [Self.complement(0), x1, Self.complement(1), x2], table: triangle)
                == [x0, x1, x2])
        #expect(CliqueCuts.growClique(from: x0, among: [], table: triangle) == [x0])
        #expect(CliqueCuts.growClique(from: Self.plain(5), among: [x0, Self.complement(5), x1], table: triangle) == [Self.plain(5)])
        // A table clique that holds x0 and x̄0 with x1: grown from x1, the clique takes the
        // first of the two that is offered and passes the other over.
        var both = CliqueTable()
        both.add([x0, Self.complement(0), x1], origin: .probing)
        #expect(CliqueCuts.growClique(from: x1, among: [Self.complement(0), x0], table: both) == [x1, Self.complement(0)])
        #expect(CliqueCuts.growClique(from: x1, among: [x0, Self.complement(0)], table: both) == [x1, x0])
    }
}

// MARK: - CUT-23.3: the cut of a clique

extension CliqueCutTests {
    /// Row CUT-23.3. A cut is stored as `Σ a_j·x_j ≥ lower`, the negation of the `≤` form:
    /// {x, ȳ} is `x − y ≤ 0`, stored `−x + y ≥ 0`; {x, y, z} is `x + y + z ≤ 1`, stored
    /// `−x − y − z ≥ −1`; {x̄, ȳ} is `−x − y ≤ −1`, stored `x + y ≥ 1`
    /// (`ex_cut_x_ybar`, `ex_cut_xyz`, `ex_cut_xbar_ybar` of `CliqueCuts.lean`).
    @Test func complementedLiteralsMoveToTheRightHandSide() {
        let (x, y, z) = (0, 1, 2)
        let first = CliqueCuts.cliqueCut([Self.plain(x), Self.complement(y)])
        #expect(first.columns == [0, 1] && first.coefficients == [-1, 1] && first.lower == 0)
        let second = CliqueCuts.cliqueCut([Self.plain(x), Self.plain(y), Self.plain(z)])
        #expect(second.columns == [0, 1, 2] && second.coefficients == [-1, -1, -1] && second.lower == -1)
        let third = CliqueCuts.cliqueCut([Self.complement(x), Self.complement(y)])
        #expect(third.columns == [0, 1] && third.coefficients == [1, 1] && third.lower == 1)
        for cut in [first, second, third] {
            #expect(cut.family == .clique && cut.efficacy == 0 && cut.isWellFormed)
        }
        // The order of the literals is not the cut's: its columns ascend.
        let swapped = CliqueCuts.cliqueCut([Self.complement(z), Self.plain(x)])
        #expect(swapped.columns == [0, 2] && swapped.coefficients == [-1, 1] && swapped.lower == 0)
    }

    /// `lsum_eq_cut`: at any point the cut is missed by the sum of its literals less 1. On
    /// 200 random lists of one to five literals on different columns and every 0/1 point of
    /// six columns, `violation(at:)` is exactly the number of literals that are 1, less 1: so
    /// the cut holds exactly where at most one literal is 1 (`clique_iff_cut`).
    @Test func theCutIsTheSumOfTheLiteralsLessOne() {
        var rng = SeededGenerator(seed: 23)
        for list in 0..<200 {
            var columns = Array(0..<6)
            columns.shuffle(using: &rng)
            let clique = columns.prefix(rng.integer(in: 1...5)).map {
                Literal(column: Int32($0), complemented: rng.chance(0.5))
            }
            let cut = CliqueCuts.cliqueCut(clique)
            for mask in 0..<64 {
                let point = (0..<6).map { Double((mask >> $0) & 1) }
                let ones = clique.filter { (point[Int($0.column)] == 1) != $0.complemented }.count
                #expect(cut.violation(at: point) == Double(ones - 1), "list \(list), point \(mask)")
            }
        }
    }

    /// A list that holds a literal and its complement (`growClique` makes none; a table can
    /// hold one): the two terms cancel and the cut says that the others are 0, here
    /// `z ≤ 0`, which is what such a clique says (`cut_with_both`).
    @Test func aLiteralAndItsComplementLeaveAFixingOfTheOthers() {
        let cut = CliqueCuts.cliqueCut([Self.plain(0), Self.complement(0), Self.plain(2)])
        #expect(cut.columns == [2] && cut.coefficients == [-1] && cut.lower == 0 && cut.family == .clique)
    }
}

// MARK: - CUT-23.4: the separator

extension CliqueCutTests {
    /// The LP solver of the tests that need the relaxation's optimum.
    static let simplex = Simplex(.dual, presolve: false)

    /// The table of the rows of `lp`.
    static func rowTable(of lp: CompiledLP) -> CliqueTable {
        var table = CliqueTable()
        table.addRows(of: lp)
        return table
    }

    /// Row CUT-23.4. K5 as ten rows `x_i + x_j ≤ 1`, maximizing Σx. The relaxation has the
    /// optimum 2.5 at the half point, and only there: a column above ½ keeps the other four
    /// below 1 − it, and the sum below 4 − 3·½. The package's simplex computes it. Every
    /// pair is adjacent, so each of the five seeds grows the same clique, which is cut once:
    /// `Σx ≤ 1`, missed by 1.5 at the half point. No row holds more than two of its
    /// literals, so it is not skipped. The LP with the cut has the optimum 1
    /// (`k5_half_cut_off`, `k5_max_is_one` of `CliqueCuts.lean`).
    @Test func theOddCycleWithChordsIsCutOff() async throws {
        let lp = Self.k5()
        let relaxation = try await Self.simplex.solve(lp)
        let x = try #require(relaxation.primal)
        #expect(relaxation.status == .optimal && abs((relaxation.objectiveValue ?? .nan) - 2.5) <= 1e-9)
        #expect(x.count == 5 && x.allSatisfy { abs($0 - 0.5) <= 1e-9 })
        let table = Self.rowTable(of: lp)
        #expect(table.cliques.count == 10 && table.origins.allSatisfy { $0 == .row })
        let cuts = CliqueCuts.cliqueCuts(lp: lp, x: x, table: table, limit: 100)
        #expect(cuts.count == 1)
        #expect(cuts.first?.columns == [0, 1, 2, 3, 4] && cuts.first?.coefficients == [-1, -1, -1, -1, -1])
        #expect(cuts.first?.lower == -1 && cuts.first?.family == .clique)
        #expect(abs((cuts.first?.violation(at: x) ?? .nan) - 1.5) <= 1e-9)
        let withCut = CutLoop.augmented(lp, with: cuts, firstName: 1)
        let again = try await Self.simplex.solve(withCut)
        #expect(withCut.m == 11 && again.status == .optimal && abs((again.objectiveValue ?? .nan) - 1) <= 1e-9)
    }

    /// A clique that a clique of origin `.row` contains is skipped: its cut is implied by
    /// the row (`contained_adds_nothing`). With the one row `x0 + x1 + x2 ≤ 1` the table has
    /// that clique, and neither it nor the pair {x0, x1} inside it is cut, at points that
    /// miss the row (the separator does not ask where a point comes from). The same clique
    /// held with the origin `.probing` or `.merged` is cut: the whole of it at the half
    /// point, the pair where the third literal is 0.
    @Test func aCliqueInsideARowCliqueIsSkipped() {
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, 1, 1]], rl: [-.infinity], ru: [1], xl: [0, 0, 0], xu: [1, 1, 1], integer: [0, 1, 2],
            sense: .maximize)
        let rows = Self.rowTable(of: lp)
        #expect(rows.cliques == [[0, 1, 2].map(Self.plain)] && rows.origins == [.row])
        #expect(CliqueCuts.cliqueCuts(lp: lp, x: [0.5, 0.5, 0.5], table: rows, limit: 100).isEmpty)
        #expect(CliqueCuts.cliqueCuts(lp: lp, x: [0.75, 0.75, 0], table: rows, limit: 100).isEmpty)
        for origin in [CliqueTable.Origin.probing, .merged] {
            var table = CliqueTable()
            table.add([0, 1, 2].map(Self.plain), origin: origin)
            let whole = CliqueCuts.cliqueCuts(lp: lp, x: [0.5, 0.5, 0.5], table: table, limit: 100)
            #expect(whole.map(\.columns) == [[0, 1, 2]] && whole.first?.lower == -1, "\(origin)")
            let pair = CliqueCuts.cliqueCuts(lp: lp, x: [0.75, 0.75, 0], table: table, limit: 100)
            #expect(pair.map(\.columns) == [[0, 1]] && pair.first?.coefficients == [-1, -1] && pair.first?.lower == -1, "\(origin)")
        }
    }

    /// Two triangles given as six rows of two. Each clique is cut once, whichever of its
    /// three literals is the seed, in the order of the seeds: by value, the higher first,
    /// and by column among equal values. At most `limit` cuts come back; a limit of 0 or
    /// less gives none. Two calls give the same cuts.
    @Test func eachCliqueIsCutOnceAndTheLimitHolds() {
        var rows: [[Double]] = []
        for (a, b) in [(0, 1), (0, 2), (1, 2), (3, 4), (3, 5), (4, 5)] {
            var row = [Double](repeating: 0, count: 6)
            (row[a], row[b]) = (1, 1)
            rows.append(row)
        }
        let lp = denseMIP(
            c: [1, 1, 1, 1, 1, 1], rows: rows, rl: [Double](repeating: -.infinity, count: 6),
            ru: [Double](repeating: 1, count: 6), xl: [0, 0, 0, 0, 0, 0], xu: [1, 1, 1, 1, 1, 1], integer: Array(0..<6),
            sense: .maximize)
        let table = Self.rowTable(of: lp)
        let half = [Double](repeating: 0.5, count: 6)
        let all = CliqueCuts.cliqueCuts(lp: lp, x: half, table: table, limit: 100)
        #expect(all.map(\.columns) == [[0, 1, 2], [3, 4, 5]] && all.allSatisfy { $0.lower == -1 && $0.family == .clique })
        #expect(CliqueCuts.cliqueCuts(lp: lp, x: half, table: table, limit: 2).map(\.columns) == [[0, 1, 2], [3, 4, 5]])
        #expect(CliqueCuts.cliqueCuts(lp: lp, x: half, table: table, limit: 1).map(\.columns) == [[0, 1, 2]])
        #expect(CliqueCuts.cliqueCuts(lp: lp, x: half, table: table, limit: 0).isEmpty)
        #expect(CliqueCuts.cliqueCuts(lp: lp, x: half, table: table, limit: -3).isEmpty)
        let later = [0.5, 0.5, 0.5, 0.75, 0.75, 0.75]
        #expect(CliqueCuts.cliqueCuts(lp: lp, x: later, table: table, limit: 100).map(\.columns) == [[3, 4, 5], [0, 1, 2]])
        #expect(CliqueCuts.cliqueCuts(lp: lp, x: later, table: table, limit: 1).map(\.columns) == [[3, 4, 5]])
        let again = CliqueCuts.cliqueCuts(lp: lp, x: half, table: table, limit: 100)
        #expect(again.map(\.columns) == all.map(\.columns) && again.map(\.coefficients) == all.map(\.coefficients))
    }

    /// The cut is kept when the point misses it by more than 1e-6. On K5: at 0.25 a column
    /// the sum is 1.25 and the cut is kept; at 0.2 the sum is 1 and it is not; with one
    /// column 5e-7 above 0.2 it is missed by 5e-7 and not kept, with 2e-6 it is kept.
    @Test func aCutThePointDoesNotMissIsNotKept() {
        let lp = Self.k5()
        let table = Self.rowTable(of: lp)
        func cuts(_ x: [Double]) -> [Cut] { CliqueCuts.cliqueCuts(lp: lp, x: x, table: table, limit: 100) }
        #expect(cuts([0.25, 0.25, 0.25, 0.25, 0.25]).map(\.columns) == [[0, 1, 2, 3, 4]])
        #expect(cuts([0.2, 0.2, 0.2, 0.2, 0.2]).isEmpty)
        #expect(cuts([0.2, 0.2, 0.2, 0.2, 0.2 + 5e-7]).isEmpty)
        #expect(cuts([0.2, 0.2, 0.2, 0.2, 0.2 + 2e-6]).count == 1)
    }

    /// A clique with complemented literals: the rows `x0 − x1 ≤ 0`, `x0 + x2 ≤ 1` and
    /// `−x1 + x2 ≤ 0` are the cliques {x0, x̄1}, {x0, x2} and {x̄1, x2}, and at the half point
    /// the clique {x0, x̄1, x2} is cut: `x0 − x1 + x2 ≤ 0`, missed by ½. The cut holds at each
    /// of the four 0/1 points of the rows, (0,0,0), (0,1,0), (1,1,0) and (0,1,1), with
    /// equality at all but the second.
    @Test func aCliqueWithComplementedLiteralsIsCutAndHoldsByEnumeration() throws {
        let lp = denseMIP(
            c: [1, 1, 1], rows: [[1, -1, 0], [1, 0, 1], [0, -1, 1]], rl: [-.infinity, -.infinity, -.infinity],
            ru: [0, 1, 0], xl: [0, 0, 0], xu: [1, 1, 1], integer: [0, 1, 2], sense: .maximize)
        let table = Self.rowTable(of: lp)
        #expect(table.cliques.count == 3)
        let cuts = CliqueCuts.cliqueCuts(lp: lp, x: [0.5, 0.5, 0.5], table: table, limit: 100)
        #expect(cuts.count == 1 && cuts.first?.columns == [0, 1, 2] && cuts.first?.coefficients == [-1, 1, -1])
        #expect(cuts.first?.lower == 0 && cuts.first?.violation(at: [0.5, 0.5, 0.5]) == 0.5)
        let points = try #require(IntegerEnumeration.feasiblePoints(of: lp))
        #expect(points.count == 4)
        for cut in cuts {
            #expect(points.allSatisfy { cut.violation(at: $0) <= 0 })
            #expect(points.filter { cut.violation(at: $0) == 0 }.count == 3)
        }
    }

    /// A literal is read only on a column that is binary in the problem handed in, or fixed
    /// inside 0 to 1 there. With the table of K5 and a problem in which column 4 is
    /// continuous, or an integer up to 2, the clique is grown without it: `x0 + … + x3 ≤ 1`.
    /// With column 4 fixed at 1 the literal stays, and the cut is that of the five.
    @Test func aColumnThatIsNotBinaryInTheProblemGivesNoLiteral() {
        let table = Self.rowTable(of: Self.k5())
        let half = [Double](repeating: 0.5, count: 5)
        let continuous = Self.k5(integer: [0, 1, 2, 3])
        #expect(CliqueCuts.cliqueCuts(lp: continuous, x: half, table: table, limit: 100).map(\.columns) == [[0, 1, 2, 3]])
        let wide = Self.k5(upper4: 2)
        #expect(CliqueCuts.cliqueCuts(lp: wide, x: half, table: table, limit: 100).map(\.columns) == [[0, 1, 2, 3]])
        let fixed = Self.k5(lower4: 1)
        #expect(
            CliqueCuts.cliqueCuts(lp: fixed, x: [0.5, 0.5, 0.5, 0.5, 1], table: table, limit: 100).map(\.columns)
                == [[0, 1, 2, 3, 4]])
    }
}

// MARK: - CUT-23.5: clique cuts in the cut loop

extension CliqueCutTests {
    /// The clique cuts alone.
    static let onlyClique = Cuts(gomory: false, knapsackCover: false, mir: false, clique: true)

    /// Row CUT-23.5. On K5 with `clique` alone the loop finds `Σx ≤ 1` in its first round:
    /// the root bound goes from 2.5 to 1, one clique cut is applied and no cut of another
    /// family is counted. Under the default presolve the loop builds its table from the
    /// rows; under `.reduce` the search hands it the presolve's. With every family off the
    /// summary is the empty one, and with the default families it is what it was before the
    /// group (the fingerprint of `aSearchWithoutCliqueCutsIsWhatItWas`).
    @Test func cliqueCutsCloseTheGapOnK5() async throws {
        let lp = Self.k5()
        for engine in [Simplex(.primal), Simplex(.dual)] {
            for presolve in [MILPPresolve.boundsOnly, .reduce] {
                let label = "\(engine.method), \(presolve)"
                let on = try await BranchAndBound(engine: engine, cuts: Self.onlyClique, presolve: presolve, deterministic: true)
                    .solve(lp)
                #expect(on.status == .optimal && abs((on.objectiveValue ?? .nan) - 1) <= 1e-9, "\(label): \(on.status)")
                let (before, after) = (on.cuts.rootBoundBefore ?? .nan, on.cuts.rootBoundAfter ?? .nan)
                #expect(abs(before - 2.5) <= 1e-9 && abs(after - 1) <= 1e-9, "\(label): \(before), \(after)")
                #expect(on.cuts.applied == [.clique: 1], "\(label): \(on.cuts.applied)")
                #expect(on.cuts.separated.keys.allSatisfy { $0 == .clique } && on.cuts.gomoryRowsRefused.isEmpty, "\(label)")
                #expect(on.cuts.rounds == 1, "\(label): \(on.cuts.rounds)")
                let off = try await BranchAndBound(engine: engine, cuts: .none, presolve: presolve, deterministic: true).solve(lp)
                #expect(off.cuts == .empty && off.status == .optimal && abs((off.objectiveValue ?? .nan) - 1) <= 1e-9, "\(label)")
            }
        }
        // The search of the record: its node engine concludes after a factorization built afresh.
        // (The record of `k5|default` was read again in step SPX-04.9: see `before`.)
        let standard = try await BranchAndBound(
            engine: Simplex(.dual, conclusion: .afterRefactoring), cuts: .default, deterministic: true
        ).solve(lp)
        #expect(Self.fingerprint(standard) == Self.before["k5|default"], "\(Self.fingerprint(standard))")
    }

    /// The loop itself on K5, from the optimum of its relaxation, every cut kept. Without a
    /// table it builds one from the rows and finds `Σx ≤ 1`: one round, the bound at 1 (−1
    /// in the minimization form), the cut cleaned (its efficacy is 1.5/√5). A table handed
    /// in is the one read: with the empty table nothing is found; with the one clique
    /// {x0, x1, x2} of origin `.probing` the cut is `x0 + x1 + x2 ≤ 1`, and the bound is 2
    /// (the triangle and the row `x3 + x4 ≤ 1`). With `clique` off a table handed in is not
    /// read: the result is that of the loop without one.
    @Test func theLoopReadsTheTableItIsGivenOrBuildsOneFromTheRows() async throws {
        let lp = Self.k5()
        var context = SolveContext()
        context.threads = 1
        let relaxation = try await Self.simplex.solve(lp)
        let x = try #require(relaxation.primal)
        func loop(_ options: Cuts, cliques: CliqueTable?) async throws -> CutLoopResult {
            var gate = WorkGate(deadline: .none)
            return try await CutLoop.runCutLoop(
                lp: lp, x: x, basis: relaxation.basis, objective: -2.5, options: options, tolerances: Tolerances(),
                context: context, keepingSlackCuts: true, gate: &gate, cliques: cliques)
        }
        let built = try await loop(Self.onlyClique, cliques: nil)
        #expect(built.summary.rounds == 1 && built.cuts.map(\.columns) == [[0, 1, 2, 3, 4]] && !built.infeasible)
        #expect(built.cuts.allSatisfy { $0.family == .clique && $0.lower == -1 })
        #expect(built.summary.applied == [.clique: 1] && built.summary.kept == 1 && built.lp.m == 11)
        #expect(abs(built.bound + 1) <= 1e-9, "\(built.bound)")
        #expect(abs((built.cuts.first?.efficacy ?? .nan) - 1.5 / 5.0.squareRoot()) <= 1e-9)

        let empty = try await loop(Self.onlyClique, cliques: CliqueTable())
        #expect(empty.summary.rounds == 0 && empty.cuts.isEmpty && empty.summary.separated.isEmpty && empty.bound == -2.5)

        var triangle = CliqueTable()
        triangle.add([0, 1, 2].map(Self.plain), origin: .probing)
        let given = try await loop(Self.onlyClique, cliques: triangle)
        #expect(given.cuts.map(\.columns) == [[0, 1, 2]] && given.summary.applied == [.clique: 1])
        #expect(abs(given.bound + 2) <= 1e-9, "\(given.bound)")

        let off = try await loop(.default, cliques: triangle)
        let plainOff = try await loop(.default, cliques: nil)
        #expect(off.summary.withoutTime == plainOff.summary.withoutTime && off.summary.applied[.clique] == nil)
        #expect(off.cuts.allSatisfy { $0.family != .clique } && off.cuts.map(\.columns) == plainOff.cuts.map(\.columns))
        #expect(built.summary.withoutTime != plainOff.summary.withoutTime)
    }

    /// A round separates the clique cuts last, after the Gomory cuts, the covers and the
    /// mixed-integer rounding cuts, and cleans them like every cut (§6.7): at the root of
    /// K5, the cuts of the three other families and then `Σx ≤ 1`; with `clique` alone that
    /// cut and no refusal; with `clique` off none of the family. The round's limit is the
    /// most clique cuts, and its efficacy the least: at 0.9, above 1.5/√5, the cut goes.
    @Test func theRoundSeparatesCliqueCutsAfterTheOthers() async throws {
        let lp = Self.k5()
        let relaxation = try await Self.simplex.solve(lp)
        let x = try #require(relaxation.primal)
        func separated(_ options: Cuts, cliques: CliqueTable? = nil) -> CutLoop.Separation {
            CutLoop.separate(
                lp: lp, x: x, basis: relaxation.basis, propagated: nil, options: options, tolerances: Tolerances(),
                cliques: cliques)
        }
        let others = separated(Cuts(gomory: true, knapsackCover: true, mir: true))
        #expect(!others.cuts.isEmpty && others.cuts.allSatisfy { $0.family != .clique })
        let all = separated(Cuts(gomory: true, knapsackCover: true, mir: true, clique: true))
        #expect(all.cuts.count == others.cuts.count + 1 && all.refused.count == others.refused.count)
        #expect(all.cuts.last?.family == .clique && all.cuts.last?.columns == [0, 1, 2, 3, 4] && all.cuts.last?.lower == -1)
        #expect(all.cuts.dropLast().map(\.columns) == others.cuts.map(\.columns))
        #expect(all.cuts.dropLast().map(\.coefficients) == others.cuts.map(\.coefficients))
        #expect(all.cuts.dropLast().map(\.family) == others.cuts.map(\.family))
        let alone = separated(Self.onlyClique)
        #expect(alone.cuts.count == 1 && alone.refused.isEmpty && alone.cuts.first?.family == .clique)
        #expect(alone.cuts.first?.coefficients == [-1, -1, -1, -1, -1] && alone.cuts.first?.lower == -1)
        #expect(abs((alone.cuts.first?.efficacy ?? .nan) - 1.5 / 5.0.squareRoot()) <= 1e-9)
        #expect(separated(.none).cuts.isEmpty && separated(.default).cuts.allSatisfy { $0.family != .clique })
        #expect(separated(Self.onlyClique, cliques: CliqueTable()).cuts.isEmpty)
        var strict = Self.onlyClique
        strict.minEfficacy = 0.9
        #expect(separated(strict).cuts.isEmpty)
        var loose = Self.onlyClique
        loose.minEfficacy = 0.6
        #expect(separated(loose).cuts.count == 1)
        var zero = Self.onlyClique
        zero.maxCutsPerRound = 0
        #expect(separated(zero).cuts.isEmpty)
    }

    /// A stop that the gate reports before the family's turn leaves it untried: with
    /// `clique` alone and a gate that has stopped, the round finds nothing, where a gate
    /// that runs finds the cut.
    @Test func aStoppedGateLeavesTheCliqueFamilyUntried() async throws {
        let lp = Self.k5()
        let relaxation = try await Self.simplex.solve(lp)
        let x = try #require(relaxation.primal)
        let flag = StopFlag()
        var stopped = WorkGate(deadline: .none)
        stopped.stopFlag = flag
        flag.set()
        let none = CutLoop.separate(
            lp: lp, x: x, basis: relaxation.basis, propagated: nil, options: Self.onlyClique, tolerances: Tolerances(),
            gate: &stopped)
        #expect(none.cuts.isEmpty)
        var running = WorkGate(deadline: .none)
        let some = CutLoop.separate(
            lp: lp, x: x, basis: relaxation.basis, propagated: nil, options: Self.onlyClique, tolerances: Tolerances(),
            gate: &running)
        #expect(some.cuts.count == 1 && some.cuts.allSatisfy { $0.family == .clique && $0.columns == [0, 1, 2, 3, 4] })
    }
}

// MARK: - CUT-23.6: clique cuts by enumeration

extension CliqueCutTests {
    /// One set-packing model of `cliqueEnumerationModel`, with the structure it was built on.
    struct EnumerationModel {
        var lp: CompiledLP
        var data: String
    }

    /// A set-packing model for the enumeration test: 7 to 12 binaries, rows `Σ_{j∈S} x_j ≤ 1`
    /// over subsets of 2 to 4 columns, a positive cost maximized (chance 0.5) or its negative
    /// minimized. Three kinds, by the stream of `seed` alone: an odd cycle of 5 or 7 columns
    /// by pairwise rows, with each chord added with chance 0.25 (a chord makes triangles: a
    /// clique of three over rows of two); a K4 or K5 by pairwise rows; both. A few random
    /// rows of 2 to 4 columns on top. The columns of the structures cost 10 to 12, the others
    /// 1 to 9, so that the half point is the relaxation's optimum on most of them. 0 is
    /// always a point.
    static func enumerationModel(seed: UInt64) -> EnumerationModel {
        var rng = SeededGenerator(seed: seed)
        let n = rng.integer(in: 7...12)
        var order = Array(0..<n)
        for k in stride(from: n - 1, to: 0, by: -1) { order.swapAt(k, rng.integer(in: 0...k)) }
        var subsets: [[Int]] = []
        var structural = Set<Int>()
        func pair(_ a: Int, _ b: Int) {
            subsets.append([min(a, b), max(a, b)])
            structural.insert(a)
            structural.insert(b)
        }
        let kind = rng.integer(in: 0...2)
        var used = 0
        if kind != 1 {
            let length = rng.chance(0.5) ? 5 : 7
            let cycle = Array(order[0..<min(length, n)])
            let odd = cycle.count.isMultiple(of: 2) ? Array(cycle.dropLast()) : cycle
            for k in odd.indices {
                pair(odd[k], odd[(k + 1) % odd.count])
            }
            for a in odd.indices {
                for b in min(a + 2, odd.count)..<odd.count where !(a == 0 && b == odd.count - 1) && rng.chance(0.25) {
                    pair(odd[a], odd[b])
                }
            }
            used = odd.count
        }
        if kind != 0 {
            let size = rng.chance(0.5) ? 4 : 5
            let start = kind == 2 ? max(0, used - 2) : 0
            let members = Array(order[start..<min(n, start + size)])
            for a in members.indices {
                for b in (a + 1)..<members.count { pair(members[a], members[b]) }
            }
        }
        for _ in 0..<rng.integer(in: 1...4) {
            let size = rng.integer(in: 2...4)
            var members = Set<Int>()
            while members.count < size { members.insert(rng.integer(in: 0...(n - 1))) }
            subsets.append(members.sorted())
        }
        let rows = subsets.map { subset -> [Double] in
            var row = [Double](repeating: 0, count: n)
            for j in subset { row[j] = 1 }
            return row
        }
        let cost = (0..<n).map { j in Double(structural.contains(j) ? rng.integer(in: 10...12) : rng.integer(in: 1...9)) }
        let maximize = rng.chance(0.5)
        let lp = denseMIP(
            c: maximize ? cost : cost.map { -$0 }, rows: rows, rl: [Double](repeating: -.infinity, count: rows.count),
            ru: [Double](repeating: 1, count: rows.count), xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n), integer: Array(0..<n), sense: maximize ? .maximize : .minimize)
        return EnumerationModel(
            lp: lp, data: "seed \(seed): kind \(kind), n \(n), rows \(subsets), \(maximize ? "maximize" : "minimize") \(lp.sense == .maximize ? cost : cost.map { -$0 })")
    }

    /// What a search answered, to compare two runs bit for bit.
    struct Answer: Equatable {
        var status: String
        var objective: UInt64?
        var objectiveValue: Double
        var primal: [UInt64]?
        var nodes: Int
        var iterations: Int
        var summary: CutSummary
        init<A>(_ a: BranchAndBoundAnalysis<A>) {
            status = "\(a.status)"
            objective = a.objectiveValue?.bitPattern
            objectiveValue = a.objectiveValue ?? .nan
            primal = a.primal?.map(\.bitPattern)
            nodes = a.nodesProcessed
            iterations = a.lpIterations
            summary = a.cuts.withoutTime
        }
    }

    /// Row CUT-23.6. 200 set-packing models (debug 40) of at most 12 binaries, `Cuts` with
    /// only `clique` on, `cliqueEnumerationModel` above builds them. For each: (1) every cut
    /// the cut loop makes from the root's relaxation (`runCutLoop`, every cut kept, so the
    /// cuts of every round are read), and every cut `CliqueCuts.cliqueCuts` returns at that
    /// point, holds to 1e-7 at every point of `IntegerEnumeration.feasiblePoints`; (2) the
    /// search answers `.optimal` with the objective of `IntegerEnumeration.optimum` to 1e-7,
    /// with `clique` on and with every family off; (3) twenty deterministic runs of the
    /// search with `clique` on are identical in status, objective, point, nodes, LP
    /// iterations and cut summary (all models in release, the first 10 in debug: 20 runs of
    /// 200 models cost a minute and more). One summary line is printed so that a run that
    /// compares nothing is seen.
    @Test func cliqueCutsAreValidByEnumeration() async throws {
        #if DEBUG
            let (count, repeated) = (40, 10)
        #else
            let (count, repeated) = (200, 200)
        #endif
        var (fractional, withCut, cutsChecked, pointChecks, optima, searchCuts, rounds) = (0, 0, 0, 0, 0, 0, 0)
        var context = SolveContext()
        context.threads = 1
        for index in 0..<count {
            let model = Self.enumerationModel(seed: 0x0C17_2306 &+ UInt64(index))
            let (lp, data) = (model.lp, model.data)
            let points = try #require(IntegerEnumeration.feasiblePoints(of: lp), "no enumeration; \(data)")
            let best = try #require(IntegerEnumeration.optimum(of: lp), "no optimum; \(data)")

            // (1) the cuts of the loop and of the separator at the root's relaxation.
            let relaxation = try await Self.simplex.solve(lp)
            let x = try #require(relaxation.primal, "no relaxation; \(data)")
            #expect(relaxation.status == .optimal, "\(relaxation.status); \(data)")
            if x.contains(where: { abs($0 - $0.rounded()) > 1e-6 }) { fractional += 1 }
            var gate = WorkGate(deadline: .none)
            let flip: Double = lp.sense == .maximize ? -1 : 1
            let loop = try await CutLoop.runCutLoop(
                lp: lp, x: x, basis: relaxation.basis, objective: flip * (relaxation.objectiveValue ?? .nan),
                options: Self.onlyClique, tolerances: Tolerances(), context: context, keepingSlackCuts: true,
                gate: &gate, cliques: nil)
            #expect(!loop.infeasible, "the loop says infeasible; \(data)")
            #expect(loop.summary.applied.keys.allSatisfy { $0 == .clique }, "\(loop.summary.applied); \(data)")
            if (loop.summary.applied[.clique] ?? 0) > 0 { withCut += 1 }
            rounds += loop.summary.rounds
            let separated = CliqueCuts.cliqueCuts(
                lp: lp, x: x, table: Self.rowTable(of: lp), limit: Self.onlyClique.maxCutsPerRound)
            for cut in loop.cuts + separated {
                #expect(cut.family == .clique, "\(data)")
                cutsChecked += 1
                for point in points {
                    pointChecks += 1
                    #expect(
                        cut.violation(at: point) <= 1e-7,
                        """
                        \(data); LP optimum \(x); cut columns \(cut.columns), coefficients \(cut.coefficients), \
                        lower \(cut.lower); violated by \(cut.violation(at: point)) at the point \(point)
                        """)
                }
            }

            // (2) the answer of the search, with clique cuts and without any cut.
            func search(_ cuts: Cuts) async throws -> Answer {
                Answer(try await BranchAndBound(engine: Simplex(.dual), cuts: cuts, deterministic: true).solve(lp))
            }
            let on = try await search(Self.onlyClique)
            let off = try await search(.none)
            for (label, answer) in [("clique on", on), ("every family off", off)] {
                #expect(answer.status == "optimal", "\(label): \(answer.status); \(data)")
                let objective = answer.objectiveValue
                #expect(
                    abs(objective - best.objective) <= 1e-7,
                    "\(label): the search says \(objective), the enumeration \(best.objective); \(data)")
                optima += 1
            }
            #expect(off.summary.applied.isEmpty && on.summary.applied.keys.allSatisfy { $0 == .clique }, "\(data)")
            searchCuts += on.summary.applied[.clique] ?? 0

            // (3) twenty identical runs.
            if index < repeated {
                let first = on
                for run in 1..<20 {
                    let again = try await search(Self.onlyClique)
                    #expect(again == first, "run \(run) differs from run 0; \(data)")
                }
            }
        }
        print(
            "CUT-23.6 summary: models \(count), fractional root \(fractional), clique cut applied in the loop \(withCut) "
                + "(rounds \(rounds)), applied in the search \(searchCuts), cuts checked \(cutsChecked) against "
                + "\(pointChecks) point checks, optima compared \(optima), models run twenty times \(min(repeated, count))")
        #expect(withCut * 3 >= count, "clique cuts applied on \(withCut) of \(count) models")
        #expect(fractional * 2 >= count, "fractional roots on \(fractional) of \(count) models")
        #expect(cutsChecked > 0 && pointChecks > 0 && optima == 2 * count)
    }
}
