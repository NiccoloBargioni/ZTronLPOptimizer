import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// Review of step SPX-01.5: one failing test for each finding. The review found no defect in
/// the step, so there is none: the suite stands empty on purpose.
@Suite struct ReviewSPX01Step5FindingTests {}

/// Review of step SPX-01.5 (the long step pops from the heap, the Harris pass scans the rest
/// unordered): what was checked and found right. The reference is the routine of the step
/// before, transcribed from `runDual` as SPX-01.4 left it.
@Suite struct ReviewSPX01Step5ConfirmationTests {
    /// What the ratio test decides, and what the reference saw on the way.
    struct Choice {
        var entering: Int
        var flips: [Int32]
        var gap: Double
        var exactBudget = false
        var harrisTies = 0
        var onHarrisBound = false
    }

    /// The ratio test of SPX-01.4: sort, walk, the Harris two-pass over the rest in order.
    static func sorted(
        _ items: [DualCandidate], gap start: Double, status: [BasisStatus], lower: [Double], upper: [Double],
        tol: Tolerances, bland: Bool
    ) -> Choice {
        let candidates = items.sorted { SimplexEngine.breakpointPrecedes($0.ratio, $0.column, $1.ratio, $1.column) }
        var gap = start
        var firstRemaining = 0
        var flips: [Int32] = []
        var exact = false
        while firstRemaining < candidates.count - 1 {
            let candidate = candidates[firstRemaining]
            let j = Int(candidate.column)
            let range = upper[j] - lower[j]
            guard status[j] != .free, range < .infinity else { break }
            let reduction = abs(candidate.entry) * range
            if gap - reduction == tol.primalFeasibility { exact = true }
            if gap - reduction <= tol.primalFeasibility { break }
            gap -= reduction
            flips.append(candidate.column)
            firstRemaining += 1
        }
        var ratioMax = Double.infinity
        for k in firstRemaining..<candidates.count {
            let limit = candidates[k].ratio + tol.dualFeasibility / abs(candidates[k].entry)
            if limit < ratioMax { ratioMax = limit }
        }
        var chosen = -1
        var bestMagnitude = 0.0
        var ties = 0
        for k in firstRemaining..<candidates.count where candidates[k].ratio <= ratioMax {
            let magnitude = abs(candidates[k].entry)
            if bland {
                if chosen < 0 || candidates[k].column < candidates[chosen].column { chosen = k }
            } else if magnitude > bestMagnitude {
                bestMagnitude = magnitude
                chosen = k
                ties = 0
            } else if magnitude == bestMagnitude {
                ties += 1
            }
        }
        if chosen < 0 { chosen = firstRemaining }
        return Choice(
            entering: Int(candidates[chosen].column), flips: flips, gap: gap, exactBudget: exact, harrisTies: ties,
            onHarrisBound: candidates[chosen].ratio == ratioMax)
    }

    static let width: [Double] = [1, 2, 0.25, 0, .infinity, .infinity]

    /// 48 columns, six kinds: boxed by 1, 2 and 1/4, a box of width 0, one-sided, free.
    static func engine(columns: Int = 48) -> SimplexEngine {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: columns, (0..<columns).map { (row: 0, col: $0, value: 1) }),
            c: [Double](repeating: 1, count: columns),
            xl: (0..<columns).map { $0 % 6 == 5 ? -Double.infinity : 0 },
            xu: (0..<columns).map { width[$0 % 6] }, rl: [1], ru: [Double.infinity])
        return DualLoopTests.strategy(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
    }

    static func isHeap(_ items: [DualCandidate]) -> Bool {
        (1..<max(1, items.count)).allSatisfy { k in
            let parent = items[(k - 1) / 2]
            return !SimplexEngine.breakpointPrecedes(items[k].ratio, items[k].column, parent.ratio, parent.column)
        }
    }

    /// 24,000 sets with heavy exact ties: the entering column, the flipped columns in their
    /// order, the gap bit for bit, and what is left in the buffer: exactly the breakpoints
    /// that were not flipped, the one that failed the flip condition among them. Columns at
    /// either bound, so entries of either sign; ratios 0, −0, equal, one ulp apart, and on the
    /// Harris bound to the last bit; budgets that end exactly on a breakpoint, and one ulp
    /// beyond. Half of the sets on tolerances of 2⁻²³, where those equalities are exact, half
    /// on the engine's own with entries and ratios that are not dyadic. Closes two mutants that
    /// `DualLoopTests` lets through: `<` for `<=` in the flip condition, and in the bound of
    /// the second Harris pass.
    @Test func theChoiceIsTheSortedRoutinesOn24000SetsWithExactTies() {
        let columns = 48
        var engine = Self.engine(columns: columns)
        var dyadic = engine.tol
        dyadic.primalFeasibility = 0x1p-23
        dyadic.dualFeasibility = 0x1p-23
        let standard = engine.tol
        let lower = engine.lower, upper = engine.upper
        var generator = SeededGenerator(seed: 0x51)
        var differing: [String] = []
        var flipped = 0, exactBudgets = 0, tied = 0, onBound = 0, negative = 0, allButOne = 0, longest = 0
        for trial in 0..<24_000 {
            let exact = trial % 2 == 0
            let tol = exact ? dyadic : standard
            let bland = trial % 8 >= 6
            engine.tol = tol
            engine.blandRemaining = bland ? 3 : 0
            for j in 0..<columns {
                engine.status[j] = j % 6 == 5 ? .free : (j % 6 != 4 && generator.chance(0.5) ? .atUpper : .atLower)
            }
            let status = engine.status
            // Sets of boxed columns alone let the long step run far; the others end it early.
            let boxedOnly = generator.chance(0.6)
            var pool = (0..<columns).filter { !boxedOnly || $0 % 6 < 4 }
            pool.shuffle(using: &generator)
            let count = generator.chance(0.2) ? generator.integer(in: 1...3) : generator.integer(in: 1...pool.count)
            let base = exact ? 1.0 : 0.1 + 0.2
            let items = pool.prefix(count).map { j -> DualCandidate in
                let magnitudes: [Double] = exact ? [0.5, 1, 1, 1, 2] : [0.1, 0.3, 0.3, 0.7, 1.1]
                var entry = magnitudes[generator.integer(in: 0...4)]
                if status[j] == .atUpper || (status[j] == .free && generator.chance(0.5)) { entry = -entry }
                let step = tol.dualFeasibility / abs(entry)
                let ratios: [Double] = [
                    0, -0.0, base, base, base, base.nextUp, base.nextDown, base + step, (base + step).nextUp,
                    base + tol.dualFeasibility, base + 2 * tol.dualFeasibility, tol.dualFeasibility, 2 * base,
                ]
                let ratio = status[j] == .free ? 0 : ratios[generator.integer(in: 0...12)]
                return DualCandidate(column: Int32(j), entry: entry, ratio: ratio)
            }
            // A budget that ends exactly on a breakpoint of the sorted order, or an ulp beyond.
            let inOrder = items.sorted { SimplexEngine.breakpointPrecedes($0.ratio, $0.column, $1.ratio, $1.column) }
            let last = generator.integer(in: 0...(count - 1))
            var start = tol.primalFeasibility
            for k in stride(from: last, through: 0, by: -1) where inOrder[k].column % 6 < 4 {
                start += abs(inOrder[k].entry) * (upper[Int(inOrder[k].column)] - lower[Int(inOrder[k].column)])
            }
            switch generator.integer(in: 0...5) {
            case 0: start = start.nextUp
            case 1: start += 0.375
            case 2: start = max(start * generator.uniform(), 2 * tol.primalFeasibility)
            default: break
            }
            let expected = Self.sorted(
                items, gap: start, status: status, lower: lower, upper: upper, tol: tol, bland: bland)
            engine.candidateBuffer = items
            engine.flipBuffer = [7, 7, 7]
            var gap = start
            let entering = engine.chooseDualEntering(gap: &gap)
            let flips = engine.flipBuffer
            let rest = engine.candidateBuffer
            let restIsRight =
                Set(rest.map(\.column)) == Set(items.map(\.column)).subtracting(expected.flips)
                && rest.count == items.count - expected.flips.count && Self.isHeap(rest)
            if entering != expected.entering || flips != expected.flips
                || gap.bitPattern != expected.gap.bitPattern || !restIsRight {
                differing.append("trial \(trial): \(entering), \(flips), \(gap), \(rest.count) left; sorted \(expected)")
            }
            if !expected.flips.isEmpty { flipped += 1 }
            if expected.exactBudget { exactBudgets += 1 }
            if expected.harrisTies > 0 { tied += 1 }
            if expected.onHarrisBound && !bland { onBound += 1 }
            if items[0].entry < 0 { negative += 1 }
            if count > 1 && expected.flips.count == count - 1 { allButOne += 1 }
            longest = max(longest, expected.flips.count)
        }
        print(
            "REVIEW SPX-01.5 sets: \(differing.count) differ; \(flipped) with flips (longest \(longest)), \(exactBudgets) budgets end exactly, \(tied) with Harris ties, \(onBound) chosen on the Harris bound, \(negative) with a negative first entry, \(allButOne) flip all but one")
        #expect(differing.isEmpty, "\(differing.count) of 24,000 differ; the first: \(differing.prefix(2))")
        #expect(flipped > 5_000 && exactBudgets > 2_000 && tied > 5_000 && onBound > 200 && negative > 5_000 && allButOne > 500)
    }

    /// Ratios that are infinite or not a number, among finite ones and alone: with none inside
    /// the Harris bound the first breakpoint in the order enters, as from the sorted array.
    /// Closes the mutant that takes the buffer's last entry there, which `DualLoopTests` lets
    /// through.
    @Test func ratiosThatAreNotNumbersGiveTheSortedChoice() {
        let columns = 48
        var engine = Self.engine(columns: columns)
        let lower = engine.lower, upper = engine.upper, status = engine.status, tol = engine.tol
        var generator = SeededGenerator(seed: 0x52)
        var differing: [String] = []
        var fallbacks = 0
        for trial in 0..<2_000 {
            var pool = Array(0..<columns)
            pool.shuffle(using: &generator)
            let values: [Double] = trial % 2 == 0 ? [.nan] : [.nan, .infinity, 1, 1e308]
            let items = pool.prefix(generator.integer(in: 1...20)).map { j in
                DualCandidate(
                    column: Int32(j), entry: [0.5, 1, 1, .infinity][generator.integer(in: 0...3)],
                    ratio: values[generator.integer(in: 0...(values.count - 1))])
            }
            let start = generator.uniform(in: 0.1...8)
            let expected = Self.sorted(
                items, gap: start, status: status, lower: lower, upper: upper, tol: tol, bland: trial % 8 >= 6)
            engine.blandRemaining = trial % 8 >= 6 ? 1 : 0
            engine.candidateBuffer = items
            var gap = start
            let entering = engine.chooseDualEntering(gap: &gap)
            let flips = engine.flipBuffer
            if entering != expected.entering || flips != expected.flips || gap.bitPattern != expected.gap.bitPattern {
                differing.append("trial \(trial): \(entering) after \(flips), sorted \(expected)")
            }
            if trial % 2 == 0 { fallbacks += 1 }
        }
        #expect(differing.isEmpty && fallbacks == 1_000, "\(differing.count) differ; the first: \(differing.prefix(2))")
    }

    /// The smallest cases by hand. Two boxed columns of width 1, entries 1, ratios 1 and 2, a
    /// feasibility tolerance of 2⁻²³. A gap of exactly 1 + 2⁻²³ does not pass column 0: it
    /// enters. One ulp more passes it, and column 1, the only one left, enters whatever the gap.
    @Test func aBudgetThatEndsOnABreakpointDoesNotPassIt() {
        var engine = Self.engine()
        engine.tol.primalFeasibility = 0x1p-23
        func choose(_ engine: inout SimplexEngine, _ start: Double) -> (Int, [Int32], Double) {
            engine.candidateBuffer = [DualCandidate(column: 6, entry: 1, ratio: 2), DualCandidate(column: 0, entry: 1, ratio: 1)]
            var gap = start
            let q = engine.chooseDualEntering(gap: &gap)
            return (q, engine.flipBuffer, gap)
        }
        let on = choose(&engine, 1 + 0x1p-23)
        #expect(on == (0, [], 1 + 0x1p-23), "\(on)")
        let beyond = choose(&engine, (1 + 0x1p-23).nextUp)
        #expect(beyond.0 == 6 && beyond.1 == [0], "\(beyond)")
        let far = choose(&engine, 100)
        #expect(far == (6, [0], 99), "\(far)")
    }

    // MARK: - Whole runs

    /// A degenerate LP with small integer data, so that ratios and entries tie exactly: costs
    /// in −2…2 and often 0, boxes of width 1 and 2, some one-sided and a few free columns, rows
    /// of all kinds that are mostly tight at one integer point, which keeps it feasible.
    static func degenerate(seed: Int) -> CompiledLP {
        var g = SeededGenerator(seed: UInt64(1_000 + seed))
        let m = g.integer(in: 8...36), n = g.integer(in: 16...70)
        var xl = [Double](repeating: 0, count: n), xu = xl, c = xl, point = xl
        for j in 0..<n {
            let kind = g.integer(in: 0...19)
            xu[j] = kind < 9 ? 1 : (kind < 15 ? 2 : .infinity)
            if kind == 19 { xl[j] = -.infinity }
            point[j] = Double(g.integer(in: 0...(xu[j] == 1 ? 1 : 2)))
            let costs: [Double] = [0, 0, 1, 1, 1, 2, -1, -2]
            c[j] = kind == 19 ? 0 : costs[g.integer(in: 0...(xu[j] == .infinity ? 5 : 7))]
        }
        var entries: [(row: Int, col: Int, value: Double)] = []
        var activity = [Double](repeating: 0, count: m)
        let density = g.chance(0.5) ? 0.12 : 0.35
        for i in 0..<m {
            for j in 0..<n where g.chance(density) {
                let value = [1.0, 1, 1, -1, 2][g.integer(in: 0...4)]
                entries.append((i, j, value))
                activity[i] += value * point[j]
            }
        }
        var rl = activity, ru = activity
        for i in 0..<m {
            let slack = g.chance(0.8) ? 0.0 : 1.0
            switch g.integer(in: 0...4) {
            case 0: break
            case 1, 2, 3: (rl[i], ru[i]) = (activity[i] - slack, .infinity)
            default: (rl[i], ru[i]) = (-.infinity, activity[i] + slack)
            }
        }
        return CompiledLP(a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }

    /// 300 seeded degenerate LPs, a third of them scaled: the fold of their trace hashes is the
    /// one read with the sorted routine of SPX-01.4 in the loop. The line of each run goes to
    /// the log (hash, iterations, status, the objective's bits).
    @Test func threeHundredDegenerateRunsMakeThePivotsOfTheSortedLoop() async throws {
        var fold: UInt64 = 0
        var pivots = 0, notOptimal: [String] = []
        for seed in 0..<300 {
            let lp = Self.degenerate(seed: seed)
            let run = try await DualLoopTests.traced(lp, .dual, scaling: seed % 3 == 2 ? .geometricEquilibration : .none)
            fold = SimplexEngine.mix(fold ^ run.hash)
            pivots += run.outcome.iterations
            let status = "\(run.outcome.status)"
            if run.outcome.status != .optimal && run.outcome.status != .unbounded { notOptimal.append("\(seed): \(status)") }
            print(
                "REVIEW-LP \(seed) \(String(run.hash, radix: 16)) \(run.outcome.iterations) \(status.prefix(12)) \(String(run.outcome.objective.bitPattern, radix: 16))")
        }
        print("REVIEW-LP fold 0x\(String(fold, radix: 16)), \(pivots) pivots")
        #expect(notOptimal.isEmpty, "\(notOptimal)")
        #expect(pivots > 3_000, "\(pivots)")
        #expect(fold == 0x9ddb_ca9b_b0d1_a265, "0x\(String(fold, radix: 16)) after \(pivots) pivots")
    }

    /// The 300 runs are worth comparing: stopped after each of the first pivots, many of the
    /// ratio tests have flipped columns, and some more than one.
    @Test func theDegenerateRunsTakeLongSteps() async throws {
        var tests = 0, withFlips = 0, withSeveral = 0
        for seed in stride(from: 0, to: 300, by: 10) {
            let lp = Self.degenerate(seed: seed)
            for limit in 1...12 {
                var engine = DualLoopTests.strategy(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                _ = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: limit, gate: &gate)
                guard engine.iterations == limit else { break }
                tests += 1
                if !engine.flipBuffer.isEmpty { withFlips += 1 }
                if engine.flipBuffer.count > 1 { withSeveral += 1 }
            }
        }
        print("REVIEW-LP long steps: \(withFlips) of \(tests) ratio tests flip, \(withSeveral) flip several")
        #expect(withFlips > 40 && withSeveral > 10, "\(withFlips) and \(withSeveral) of \(tests)")
    }
}
