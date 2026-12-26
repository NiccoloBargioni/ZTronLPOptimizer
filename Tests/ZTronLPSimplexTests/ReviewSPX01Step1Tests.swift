import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// The linear programs of the review of step SPX-01.1: 420 seeded ones, five families of which
/// are full of equal ratios (costs and entries from two or three values), large enough
/// (24 to 40 rows) that some pivot rows are computed row-wise, where columns arrive unordered.
enum ReviewSPX01Step1Family {
    static let names = ["packing", "cover", "transport", "unitBoxes", "constructed", "continuous", "maybeInfeasible"]
    static let seeds = 60

    static func lp(_ name: String, _ seed: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(seed) &* 1_000_003 &+ name.utf8.reduce(UInt64(0)) { ($0 &* 31 &+ UInt64($1)) % 1_000_000 })
        let inf = Double.infinity
        var entries: [(row: Int, col: Int, value: Double)] = []
        switch name {
        case "packing", "cover", "maybeInfeasible":
            // Rows of two to four ones over boxes [0, 1]; costs 1, 2 or 3; "at most 1" or "at
            // least 1"; the last family has both kinds and equalities, and is often infeasible.
            let m = 24 + rng.integer(in: 0...16)
            let n = 16 + rng.integer(in: 0...20)
            var rl = [Double](repeating: -inf, count: m), ru = [Double](repeating: inf, count: m)
            for i in 0..<m {
                var used: Set<Int> = []
                let size = rng.integer(in: 2...4)
                while used.count < size { used.insert(rng.integer(in: 0...(n - 1))) }
                for j in used.sorted() { entries.append((i, j, 1)) }
                switch name {
                case "packing": ru[i] = 1
                case "cover": rl[i] = 1
                default:
                    let kind = rng.integer(in: 0...5)
                    if kind == 0 { rl[i] = 1; ru[i] = 1 } else if kind < 3 { rl[i] = 1 } else { ru[i] = kind == 3 ? 1 : 2 }
                }
            }
            let sign: Double = name == "packing" ? -1 : 1
            let c = (0..<n).map { _ in sign * Double(rng.integer(in: 1...3)) }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n),
                xu: [Double](repeating: 1, count: n), rl: rl, ru: ru)
        case "transport":
            // Supplies and demands that balance: a degenerate polytope, costs 1 to 4.
            let s = 10 + rng.integer(in: 0...4), t = 14 + rng.integer(in: 0...4)
            var supply = [Double](repeating: 0, count: s), demand = [Double](repeating: 0, count: t)
            for _ in 0..<(3 * t) {
                supply[rng.integer(in: 0...(s - 1))] += 1
                demand[rng.integer(in: 0...(t - 1))] += 1
            }
            var c: [Double] = []
            for i in 0..<s { for j in 0..<t {
                entries.append((i, c.count, 1))
                entries.append((s + j, c.count, 1))
                c.append(Double(rng.integer(in: 1...4)))
            } }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: s + t, cols: s * t, entries), c: c, xl: [Double](repeating: 0, count: s * t),
                xu: [Double](repeating: inf, count: s * t), rl: supply.map { _ in -inf } + demand, ru: supply + demand.map { _ in inf })
        case "unitBoxes":
            // Entries ±1, boxes [0, 1] or [0, 2], costs −1, 0 or 1: long steps with ties.
            let m = 24 + rng.integer(in: 0...12), n = 40 + rng.integer(in: 0...20)
            for j in 0..<n { for i in 0..<m where rng.chance(0.08) { entries.append((i, j, rng.chance(0.7) ? 1 : -1)) } }
            let c = (0..<n).map { _ in Double(rng.integer(in: -1...1)) }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n),
                xu: (0..<n).map { _ in Double(rng.integer(in: 1...2)) }, rl: (0..<m).map { _ in rng.chance(0.5) ? 1 : -inf },
                ru: [Double](repeating: 2, count: m))
        default:
            var options = ConstructedOptions()
            options.density = 0.1
            options.degenerate = name == "constructed"
            options.freeColumns = seed % 2 == 0
            options.rangeRows = true
            return InstanceGenerator.constructedOptimum(
                rows: 24 + seed % 16, columns: 40 + seed % 25, seed: UInt64(seed), options: options).lp
        }
    }
}

/// What the review found wrong: one failing test for each finding.
@Suite struct ReviewSPX01Step1FindingTests {
    static func text(_ relative: String) -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let raw = (try? String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)) ?? ""
        // Comments joined into running text, so that a line break inside a sentence does not matter.
        return raw.split(separator: "\n").map { line in
            let t = line.drop { $0 == " " }
            return t.hasPrefix("///") ? String(t.dropFirst(3).drop { $0 == " " }) : String(t)
        }.joined(separator: " ")
    }

    /// Finding 1. The doc of `breakpointPrecedes` says that the order of equal ratios before
    /// the step was one "which the standard library's sort keeps without promising to". The
    /// documentation of `sort(by:)` promises it ("guaranteed to be stable"). So the old order
    /// was a defined one, by ratio and then by arrival in the pivot row, and the step replaced
    /// it by another in the rows computed row-wise; it did not settle an undefined one.
    @Test func theDocOfTheTieOrderDoesNotDenyThatTheSortIsStable() {
        let source = Self.text("Sources/ZTronLPSimplex/SimplexEngine+Dual.swift")
        #expect(source.contains("static func breakpointPrecedes"), "the source was not read")
        #expect(!source.contains("keeps without promising to"))
    }

    /// Finding 2. The doc of `PhaseOneRunTests.theHookReplacesTheBudget` says what the run of
    /// that test does: 1,325 iterations in phase 1. Since the step it makes 1,238.
    @Test func theDocOfTheHookTestGivesTheCountOfTheRunItDescribes() async throws {
        let lp = try NetlibFixtures.load("israel")
        let run = try await DualPhaseOneTests.dualRun(
            lp, Simplex(.dual, perturbation: .onStall, presolve: false, scaling: .none), phaseOneIterationLimit: 10_000)
        let counted = run.analysis.phase1Iterations
        let grouped = counted < 1_000 ? "\(counted)" : "\(counted / 1_000)," + String(String(counted + 1_000).suffix(3))
        let source = Self.text("Tests/ZTronLPSimplexTests/PhaseOneRunTests.swift")
        #expect(source.contains("(\(grouped) iterations in phase 1, as before the budget)"), "the run makes \(grouped)")
    }
}

/// What the review checked and found right, and the tests that close what the group's tests let
/// through.
@Suite struct ReviewSPX01Step1ConfirmationTests {
    typealias Item = (column: Int32, entry: Double, ratio: Double)

    /// The Harris pass of the step, on `items` in the order given (the scan of `runDual`).
    static func pick(_ items: [Item], tolerance: Double = 1e-7) -> Int32? {
        var bound = Double.infinity
        for item in items { bound = Swift.min(bound, item.ratio + tolerance / abs(item.entry)) }
        var held: Item?
        for item in items where item.ratio <= bound {
            guard let now = held else { held = item; continue }
            if SimplexEngine.harrisPrefers(
                magnitude: abs(item.entry), ratio: item.ratio, column: item.column, toMagnitude: abs(now.entry),
                heldRatio: now.ratio, heldColumn: now.column) { held = item }
        }
        return held?.column
    }

    /// The routine before the step, transcribed: sorted by the ratio alone, then a strictly
    /// larger magnitude in that order.
    static func pickBefore(_ items: [Item], tolerance: Double = 1e-7) -> Int32? {
        let sorted = items.sorted { $0.ratio < $1.ratio }
        var bound = Double.infinity
        for item in sorted {
            let limit = item.ratio + tolerance / abs(item.entry)
            if limit < bound { bound = limit }
        }
        var best = 0.0
        var held: Int32?
        for item in sorted where item.ratio <= bound && abs(item.entry) > best {
            best = abs(item.entry)
            held = item.column
        }
        return held
    }

    static func tiedList(_ rng: inout SeededGenerator) -> [Item] {
        (0..<rng.integer(in: 2...30)).map { column in
            let entry = [0.5, 1, 2][rng.integer(in: 0...2)] * (rng.chance(0.5) ? 1 : -1)
            // Ratios that are equal, and ratios that differ by less than the Harris tolerance.
            return (Int32(column), entry, Double(rng.integer(in: 0...2)) * 1e-9 + Double(rng.integer(in: 0...1)))
        }
    }

    /// `breakpointPrecedes` is a strict total order on every triple of a set with both zeros,
    /// subnormals, infinities and numbers that are none (two signs, two payloads); so is
    /// `harrisPrefers` on finite magnitudes.
    @Test func bothOrdersAreStrictAndTotal() {
        let ratios: [Double] = [
            0, -0.0, .leastNonzeroMagnitude, 1, 1.0.nextUp, 1e300, .infinity, .nan, -Double.nan,
            Double(nan: 5, signaling: false),
        ]
        var points: [(Double, Int32)] = []
        for r in ratios { for column in [Int32(0), 1, 7] { points.append((r, column)) } }
        let key: ((Double, Int32), (Double, Int32)) -> Bool = { SimplexEngine.breakpointPrecedes($0.0, $0.1, $1.0, $1.1) }
        func same(_ a: (Double, Int32), _ b: (Double, Int32)) -> Bool { a.1 == b.1 && (a.0 == b.0 || (a.0.isNaN && b.0.isNaN)) }
        var failures = 0
        for a in points { for b in points {
            if (key(a, b) ? 1 : 0) + (key(b, a) ? 1 : 0) + (same(a, b) ? 1 : 0) != 1 { failures += 1 }
            for c in points where key(a, b) && key(b, c) && !key(a, c) { failures += 1 }
        } }
        #expect(failures == 0)
        var harris = 0
        var triples: [(Double, Double, Int32)] = []
        for m in [0.5, 1, 1.0.nextUp] { for p in points { triples.append((m, p.0, p.1)) } }
        func prefers(_ a: (Double, Double, Int32), _ b: (Double, Double, Int32)) -> Bool {
            SimplexEngine.harrisPrefers(magnitude: a.0, ratio: a.1, column: a.2, toMagnitude: b.0, heldRatio: b.1, heldColumn: b.2)
        }
        for a in triples { for b in triples {
            let equal = a.0 == b.0 && same((a.1, a.2), (b.1, b.2))
            if (prefers(a, b) ? 1 : 0) + (prefers(b, a) ? 1 : 0) + (equal ? 1 : 0) != 1 { harris += 1 }
            if prefers(a, b) { for c in triples where prefers(b, c) && !prefers(a, c) { harris += 1 } }
        } }
        #expect(harris == 0)
    }

    /// The pick does not depend on the order of the scan (step 5 scans a heap's array).
    @Test func theHarrisPickDoesNotDependOnTheScan() {
        var rng = SeededGenerator(seed: 11)
        var different = 0
        for _ in 0..<2_000 {
            let items = Self.tiedList(&rng)
            let expected = Self.pick(items)
            for _ in 0..<4 where Self.pick(items.shuffled(using: &rng)) != expected { different += 1 }
        }
        #expect(different == 0)
    }

    /// Which ties the step breaks differently, on the routine before it: with the columns
    /// arriving in ascending order, as from a row computed column-wise, none. Arriving in
    /// another order, as `rowTouched` may list them, only picks between equal ratio and
    /// magnitude move.
    @Test func theOrderIsTheOldOneWhereColumnsArriveAscending() {
        var rng = SeededGenerator(seed: 12)
        var ascending = 0, shuffled = 0, otherThanATie = 0
        for _ in 0..<2_000 {
            let items = Self.tiedList(&rng)
            if Self.pickBefore(items) != Self.pick(items) { ascending += 1 }
            let arrival = items.shuffled(using: &rng)
            guard let old = Self.pickBefore(arrival), let new = Self.pick(arrival), old != new else { continue }
            shuffled += 1
            let a = items[Int(old)], b = items[Int(new)]
            if a.ratio != b.ratio || abs(a.entry) != abs(b.entry) || new > old { otherThanATie += 1 }
        }
        #expect(ascending == 0 && otherThanATie == 0 && shuffled > 100, "\(ascending), \(otherThanATie), \(shuffled)")
    }

    /// The order of ties in the long step. `DualLoopTests` passes at step 1 with the breakpoints
    /// sorted by the ratio alone and only the Harris rule explicit; of the older tests run, the
    /// iteration count of `israel` in `PhaseOneRunTests` alone went red. 24 rows, so
    /// that a pivot row from two rows is computed row-wise. Columns v in [0, 1], x ≥ 0, u in
    /// [0, 1] (0, 1, 2), costs 1, 1, 0; row 0: x − u ≥ 4; row 1: (v + x)/2 ≥ 2.75; the other rows
    /// hold a column of their own. The first pivot brings x in for the logical of row 0. For
    /// row 1, short by 0.75, the candidates arrive as u, the logical of row 0, v, all with the
    /// entry 1/2 and the ratio 2, and one box passes (0.5). By column v flips and u enters; as
    /// they arrive u flips and v enters.
    @Test func tiedBoxedColumnsPassInColumnOrder() async throws {
        let m = 24
        let n = m + 1
        var entries: [(row: Int, col: Int, value: Double)] = [(0, 1, 1), (0, 2, -1), (1, 0, 0.5), (1, 1, 0.5)]
        for k in 2..<m { entries.append((k, k + 1, 1)) }
        var c = [Double](repeating: 1, count: n)
        c[2] = 0
        var xu = [Double](repeating: .infinity, count: n)
        xu[0] = 1
        xu[2] = 1
        var rl = [Double](repeating: 0, count: m)
        rl[0] = 4
        rl[1] = 2.75
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n), xu: xu,
            rl: rl, ru: [Double](repeating: .infinity, count: m))
        let run = try await DualLoopTests.traced(lp, .dual, scaling: .none, iterationLimit: 2)
        let first = SimplexEngine.foldPivot(0, entering: 1, leaving: n)
        let byColumn = SimplexEngine.foldPivot(first, entering: 2, leaving: n + 1)
        let byArrival = SimplexEngine.foldPivot(first, entering: 0, leaving: n + 1)
        #expect(run.outcome.iterations == 2 && byColumn != byArrival)
        #expect(run.hash == byColumn, "\(run.hash == byArrival ? "u flipped and v entered: the order of arrival" : "another sequence")")
    }

    /// The fold reads the column that left: one entering column, two leaving ones. (Every test
    /// of the step passes with a fold that ignores the leaving column.) And the fold is a fixed
    /// function: its value is a literal, so it is the same in another process.
    @Test func theFoldReadsTheLeavingColumnAndIsTheSameInEveryProcess() {
        #expect(SimplexEngine.foldPivot(0, entering: 3, leaving: 7) != SimplexEngine.foldPivot(0, entering: 3, leaving: 8))
        #expect(SimplexEngine.foldPivot(0, entering: 3, leaving: 7) == Self.reference(0, 3, 7))
        #expect(SimplexEngine.foldPivot(Self.reference(0, 3, 7), entering: 5, leaving: 9) == Self.reference(Self.reference(0, 3, 7), 5, 9))
        #expect(SimplexEngine.foldPivot(0, entering: 3, leaving: 7) == 0x7682DACCE083A22C)
    }

    /// The fold written out again from its description: SplitMix64's finalizer twice.
    static func reference(_ hash: UInt64, _ q: UInt64, _ p: UInt64) -> UInt64 {
        func finalize(_ v: UInt64) -> UInt64 {
            var z = v &+ 0x9E37_79B9_7F4A_7C15
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        return finalize(hash ^ finalize(q * 4_294_967_296 + p))
    }

    /// The row's own test (two LPs, two hashes) would pass with a hash that only counts pivots:
    /// its two LPs take different numbers of them. `theTraceHashFoldsEachExchangeInItsOrder` is
    /// what rules a count out.
    @Test func theRowsTwoLPsDifferInTheirCountAlready() async throws {
        let one = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 1, upper: 3)
        let other = InstanceGenerator.randomMILP(rows: 9, columns: 15, seed: 2, upper: 3)
        for method in [Simplex.Method.dual, .primal] {
            let a = try await DualLoopTests.traced(one, method), b = try await DualLoopTests.traced(other, method)
            #expect(a.outcome.iterations != b.outcome.iterations, "\(method): \(a.outcome.iterations), \(b.outcome.iterations)")
        }
    }

    /// A bound flip folds nothing: minimize −x with x in [0, 1] beside a slack row ends at x = 1
    /// without an exchange, with both methods; the primal method counts its flip as an iteration.
    @Test func aBoundFlipLeavesTheHash() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(0, 0, 1)]), c: [-1], xl: [0], xu: [1],
            rl: [-.infinity], ru: [5])
        for method in [Simplex.Method.dual, .primal] {
            let run = try await DualLoopTests.traced(lp, method, scaling: .none)
            #expect(run.outcome.status == .optimal && run.outcome.x == [1] && run.hash == 0, "\(method): \(run.hash)")
            #expect(run.outcome.iterations == (method == .primal ? 1 : 0), "\(method): \(run.outcome.iterations)")
        }
    }

    /// The dual method under the step's order against the primal method, which has no such ratio
    /// test: one status and one objective on the 420 LPs of the review. (Against the routine
    /// before the step, as a mutant of the source, the numbers are in the review's report.)
    @Test(arguments: ReviewSPX01Step1Family.names)
    func theDualMethodAgreesWithThePrimalOne(_ name: String) async throws {
        var optimal = 0, infeasible = 0
        for seed in 0..<ReviewSPX01Step1Family.seeds {
            let lp = ReviewSPX01Step1Family.lp(name, seed)
            let dual = try await DualLoopTests.traced(lp, .dual).outcome
            let primal = try await DualLoopTests.traced(lp, .primal).outcome
            #expect(dual.status == primal.status, "\(name) \(seed): \(dual.status), \(primal.status)")
            if case .infeasible = dual.status { infeasible += 1 }
            guard case .optimal = dual.status, case .optimal = primal.status else { continue }
            optimal += 1
            #expect(abs(dual.objective - primal.objective) <= 1e-7 * (1 + abs(primal.objective)), "\(name) \(seed)")
        }
        #expect(optimal + infeasible == ReviewSPX01Step1Family.seeds, "\(name): \(optimal) optimal, \(infeasible) infeasible")
    }
}
