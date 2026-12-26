// Review of group PRE-23 (rule M3 of specification v0.2 §7.3, integer rows), 2026-12-22:
// what the search answers with the rule among its root presolve's rules and without it.
// Findings fail on purpose (`ReviewPRE23SearchFindingTests`); confirmations pass
// (`ReviewPRE23SearchConfirmationTests`). Nothing here is repaired.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

enum ReviewPRE23Search {
    typealias Rules = Presolve.Options.Rules
    typealias Run = BranchAndBoundAnalysis<SimplexAnalysis>

    static func solve(_ lp: CompiledLP, rules: Rules = .all) async throws -> Run {
        var context = SolveContext()
        context.threads = 1
        return try await BranchAndBound(deterministic: true, presolveRules: rules).solve(lp, context: context)
    }

    /// The exact optimum (of the stored, minimizing objective) over the integer points of a
    /// small pure-integer box, rows compared with no tolerance; `nil` for none.
    static func exactOptimum(_ lp: CompiledLP) -> Double? {
        var point = lp.xl.map { $0.rounded(.up) }
        var best: Double?
        while true {
            let activity = lp.a.multiply(point)
            if (0..<lp.m).allSatisfy({ activity[$0] >= lp.rl[$0] && activity[$0] <= lp.ru[$0] }) {
                let value = zip(lp.c, point).reduce(0) { $0 + $1.0 * $1.1 }
                if best == nil || value < best! { best = value }
            }
            var j = 0
            while j < lp.n {
                point[j] += 1
                if point[j] <= lp.xu[j] { break }
                point[j] = lp.xl[j].rounded(.up)
                j += 1
            }
            if j == lp.n { break }
        }
        return best
    }

    static let steps: [Double] = [1, 2, 3, 6, 0.5, 0.25, 1.5, 0.015625, 100, 1e6]
    static let offsets: [Double] = [0, 1e-9, -1e-9, 5e-8, -5e-8, 1e-6, -1e-6, 1e-4, -1e-4]

    /// A small pure-integer model: 2 or 3 columns with boxes of up to four values, 1 or 2
    /// rows with coefficients g times whole numbers in [−3, 3], sides at a multiple of g
    /// moved by an offset or a fraction of g, upper, lower, range or equation.
    static func model(_ seed: UInt64) -> (lp: CompiledLP, label: String) {
        var rng = SeededGenerator(seed: seed &+ 0x5EA2_0023)
        let g = steps[rng.integer(in: 0...(steps.count - 1))]
        let n = rng.integer(in: 2...3)
        let xl = (0..<n).map { _ in Double(rng.integer(in: -2...1)) }
        let xu = xl.map { $0 + Double(rng.integer(in: 1...3)) }
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for _ in 0..<rng.integer(in: 1...2) {
            var row = (0..<n).map { _ in rng.chance(0.75) ? g * Double(rng.integer(in: -3...3)) : 0 }
            if row.allSatisfy({ $0 == 0 }) { row[0] = g }
            var least = 0.0
            var most = 0.0
            for j in 0..<n {
                least += Swift.min(row[j] * xl[j], row[j] * xu[j])
                most += Swift.max(row[j] * xl[j], row[j] * xu[j])
            }
            func side() -> Double {
                let k = ((least + (most - least) * rng.uniform()) / g).rounded()
                return rng.chance(0.5)
                    ? k * g + offsets[rng.integer(in: 0...(offsets.count - 1))]
                    : k * g + g * [0.3, -0.3, 0.5][rng.integer(in: 0...2)]
            }
            switch rng.integer(in: 0...3) {
            case 0: rl.append(-inf); ru.append(side())
            case 1: rl.append(side()); ru.append(inf)
            case 2:
                let a = side()
                let b = side()
                rl.append(Swift.min(a, b))
                ru.append(Swift.max(a, b))
            default:
                let a = side()
                rl.append(a)
                ru.append(a)
            }
            rows.append(row)
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -3...3)) }
        let lp = denseMIP(c: c, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: Array(0..<n))
        return (lp, "g \(g) rows \(rows) rl \(rl) ru \(ru) xl \(xl) xu \(xu) c \(c)")
    }
}

@Suite("PRE-23 review: the search, confirmations")
struct ReviewPRE23SearchConfirmationTests {
    typealias S = ReviewPRE23Search

    /// Point 1 through `BranchAndBound()`: on 300 small models (steps 1 to 10⁶, sides at,
    /// near and off multiples) the default search answers what it answers without M3
    /// wherever the run without M3 gives the exact answer (status, and the optimum to 1e-6).
    /// Counted: the models on which the two runs differ at all.
    @Test func theSearchAnswersAsWithoutTheRule() async throws {
        var wrong: [String] = []
        var differ = 0
        var infeasibleWith = 0
        for seed in 0..<UInt64(300) {
            let (lp, label) = S.model(seed)
            let truth = S.exactOptimum(lp)
            let with = try await S.solve(lp)
            let without = try await S.solve(lp, rules: Presolve.Options.Rules.all.subtracting(.integerRows))
            if with.status == .infeasible { infeasibleWith += 1 }
            func right(_ run: S.Run) -> Bool {
                guard let truth else { return run.status == .infeasible }
                guard run.status == .optimal, let value = run.objectiveValue else { return false }
                return Swift.abs(value - (lp.sense == .maximize ? -truth : truth)) <= 1e-6
            }
            let same = with.status == without.status && with.objectiveValue == without.objectiveValue
            if !same { differ += 1 }
            if right(without) && !right(with) {
                wrong.append("seed \(seed): with M3 \(with.status) \(String(describing: with.objectiveValue)), without \(without.status) \(String(describing: without.objectiveValue)), exact \(String(describing: truth)); \(label)")
            }
        }
        print("REVIEW-PRE23 search: 300 models, the two runs differ on \(differ), infeasible with M3 \(infeasibleWith), wrong with M3 only \(wrong.count)")
        for line in wrong.prefix(5) { print("REVIEW-PRE23 search wrong: \(line)") }
        #expect(wrong.isEmpty)
    }

    /// Point 2 through the search, the models run on HiGHS 1.16.1 (`review/highs`): what
    /// the default search answers with M3 and without, printed for the report; pinned: on
    /// none of them does M3 turn an optimum into `.infeasible`, except the large one of
    /// finding A (`ReviewPRE23SearchFindingTests`).
    @Test func theHiGHSModelsThroughTheSearch() async throws {
        let models: [(String, CompiledLP)] = [
            ("d1 g=1/64 x/64 <= 3/64 - 5e-8, x in [3,10]",
             denseMIP(c: [1], rows: [[0.015625]], rl: [-inf], ru: [0.046875 - 5e-8], xl: [3], xu: [10], integer: [0], sense: .maximize)),
            ("d2 g=1/64 x/64 + y/64 <= 5/64 - 5e-8",
             denseMIP(c: [1, 1], rows: [[0.015625, 0.015625]], rl: [-inf], ru: [0.078125 - 5e-8], xl: [0, 0], xu: [10, 10], integer: [0, 1], sense: .maximize)),
            ("b1 g=100 100x + 200y <= 300 - 5e-6",
             denseMIP(c: [1, 1], rows: [[100, 200]], rl: [-inf], ru: [300 - 5e-6], xl: [0, 0], xu: [10, 10], integer: [0, 1], sense: .maximize)),
            ("b2 g=100 100x + 200y = 300 + 5e-6",
             denseMIP(c: [1, 1], rows: [[100, 200]], rl: [300 + 5e-6], ru: [300 + 5e-6], xl: [0, 0], xu: [10, 10], integer: [0, 1], sense: .maximize)),
            ("b3 g=100 100x + 200y = 300 + 5e-8",
             denseMIP(c: [1, 1], rows: [[100, 200]], rl: [300 + 5e-8], ru: [300 + 5e-8], xl: [0, 0], xu: [10, 10], integer: [0, 1], sense: .maximize)),
            ("c2 g=1 x + y = 3 + 5e-7",
             denseMIP(c: [1, 0], rows: [[1, 1]], rl: [3 + 5e-7], ru: [3 + 5e-7], xl: [0, 0], xu: [10, 10], integer: [0, 1], sense: .maximize)),
            ("c3 g=1 x + y = 3 + 5e-8",
             denseMIP(c: [1, 0], rows: [[1, 1]], rl: [3 + 5e-8], ru: [3 + 5e-8], xl: [0, 0], xu: [10, 10], integer: [0, 1], sense: .maximize)),
        ]
        var turned: [String] = []
        for (name, lp) in models {
            let with = try await S.solve(lp)
            let without = try await S.solve(lp, rules: Presolve.Options.Rules.all.subtracting(.integerRows))
            print("REVIEW-PRE23 highs-model \(name): with M3 \(with.status) \(String(describing: with.objectiveValue)); without \(without.status) \(String(describing: without.objectiveValue))")
            if with.status == .infeasible && without.status == .optimal { turned.append(name) }
        }
        #expect(turned.isEmpty, "\(turned)")
    }
}

@Suite("PRE-23 review: the search, findings")
struct ReviewPRE23SearchFindingTests {
    typealias S = ReviewPRE23Search

    /// Finding A through the search (medium): max x subject to `x + y = 10⁸ − 5e-7`, x
    /// and y integer in [0, 2·10⁸]. Without M3 the default search answers optimal with
    /// x = 10⁸ (the incumbent rule admits it: 5e-7 is below its allowance at that
    /// magnitude, 1e-7 + 2.2e-12·10⁸; rule 6 and M1 read the bound as 10⁸ too); with M3
    /// the root presolve calls the model infeasible (its snap on the quotient is 1e-7, with
    /// no term for the magnitude). HiGHS 1.16.1 answers optimal 10⁸ at its default
    /// tolerance (1e-6 on the quotient) and infeasible at 1e-7. Expected: the default
    /// search answers what it answers without M3.
    @Test func aBoundOffAMultipleByLessThanTheSearchAdmitsIsNotInfeasible() async throws {
        let lp = denseMIP(
            c: [1, 0], rows: [[1, 1]], rl: [100_000_000 - 5e-7], ru: [100_000_000 - 5e-7], xl: [0, 0],
            xu: [2e8, 2e8], integer: [0, 1], sense: .maximize)
        let with = try await S.solve(lp)
        let without = try await S.solve(lp, rules: Presolve.Options.Rules.all.subtracting(.integerRows))
        print("REVIEW-PRE23 F-A search: with M3 \(with.status) \(String(describing: with.objectiveValue)); without \(without.status) \(String(describing: without.objectiveValue))")
        #expect(with.status == without.status, "with M3 \(with.status), without \(without.status)")
    }
}

// MARK: - Family A of the UNB-01 review, copied (the file's helpers are private), for point 4.

private struct Pre23SplitMix {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// Uniform in lo...hi.
    mutating func int(_ lo: Int, _ hi: Int) -> Int { lo + Int(next() % UInt64(hi - lo + 1)) }
    mutating func chance(_ p: Double) -> Bool { Double(next() >> 11) / Double(1 << 53) < p }
}

private func pre23Dense(
    c: [Double], c0: Double = 0, rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double],
    integer: [Int], sense: ObjectiveSense = .minimize
) -> CompiledLP {
    let n = c.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
    }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: [Double](repeating: 0, count: n), sense: sense,
        xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integer.map { Int32($0) })
    return lp.withObjective(c, constant: c0)
}

private func pre23FamilyA(seed: UInt64) -> CompiledLP {
    var g = Pre23SplitMix(seed &* 7919 &+ 13)
    let n = g.int(3, 8)
    let m = g.int(1, 5)
    let boxedOnly = g.chance(0.55)
    var xl = [Double](repeating: 0, count: n)
    var xu = [Double](repeating: 0, count: n)
    var integer: [Int] = []
    var plant = [Double](repeating: 0, count: n)
    for j in 0..<n {
        let isInteger = g.chance(0.7) || j == 0
        if isInteger { integer.append(j) }
        let kind = boxedOnly ? 0 : g.int(0, 3)
        switch kind {
        case 0:
            xl[j] = Double(g.int(-2, 1))
            xu[j] = xl[j] + Double(g.int(1, 7))
        case 1:
            xl[j] = 0
            xu[j] = inf
        case 2:
            xl[j] = -inf
            xu[j] = Double(g.int(0, 3))
        default:
            xl[j] = -inf
            xu[j] = inf
        }
        let lo = xl[j].isFinite ? xl[j] : (xu[j].isFinite ? xu[j] - 5 : -3)
        let hi = xu[j].isFinite ? xu[j] : lo + 5
        plant[j] = Double(g.int(Int(lo), Int(hi)))
        if !isInteger, g.chance(0.5) { plant[j] = Swift.min(hi, plant[j] + 0.5) }
    }
    let scales: [Double] = [1, 1, 1, 0.1, 1.0 / 3.0]
    var rows: [[Double]] = []
    var rl: [Double] = []
    var ru: [Double] = []
    for _ in 0..<m {
        let scale = scales[g.int(0, scales.count - 1)]
        var row = [Double](repeating: 0, count: n)
        var activity = 0.0
        for j in 0..<n where g.chance(0.6) {
            let v = Double(g.int(-5, 5))
            row[j] = v * scale
            activity += v * scale * plant[j]
        }
        rows.append(row)
        let feasible = g.chance(0.8)
        let shift = feasible ? 0.0 : Double(g.int(-3, 3)) * scale + 0.5 * scale
        switch g.int(0, 3) {
        case 0:
            rl.append(-inf)
            ru.append(activity + shift + Double(g.int(0, 3)) * scale)
        case 1:
            rl.append(activity + shift - Double(g.int(0, 3)) * scale)
            ru.append(inf)
        case 2:
            rl.append(activity + shift)
            ru.append(activity + shift)
        default:
            rl.append(activity + shift - Double(g.int(0, 2)) * scale)
            ru.append(activity + shift + Double(g.int(0, 2)) * scale)
        }
    }
    var c = [Double](repeating: 0, count: n)
    for j in 0..<n where g.chance(0.8) { c[j] = Double(g.int(-4, 4)) * (g.chance(0.2) ? 0.1 : 1) }
    let sense: ObjectiveSense = g.chance(0.3) ? .maximize : .minimize
    let c0 = g.chance(0.3) ? Double(g.int(-5, 5)) + 0.25 : 0
    return pre23Dense(c: c, c0: c0, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: integer, sense: sense)
}

@Suite("PRE-23 review: UNB-01's family A with and without M3")
struct ReviewPRE23SearchFamilyATests {
    /// Point 4: `answersBehindARootThatIsNotUnboundedAreThoseFromBeforeTheGroup` pins hashes
    /// of whole answers (nodes, events, iterations) of family A; M3 changes 16 of the 111.
    /// This test compares, on the same 40 models and the four configurations, only what an
    /// answer says (status, objective to 1e-9, and whether its point meets the model as
    /// given within 1e-9), with M3 and without it. Pinned: the only change of status is
    /// A32, from `.infeasibleOrUnbounded` to `.infeasible`, right in exact arithmetic; no
    /// optimum changes. Printed: the models on which only the work differs.
    @Test func familyAAnswersTheSameWithAndWithoutTheRule() async throws {
        var changed: [String] = []
        var other: [String] = []
        for seed in 0..<UInt64(40) {
            let lp = pre23FamilyA(seed: seed)
            for configuration in [0, 3, 4, 7] {
                func run(_ rules: Presolve.Options.Rules) async throws -> BranchAndBoundAnalysis<SimplexAnalysis> {
                    var context = SolveContext()
                    context.threads = configuration == 7 ? 4 : 1
                    return try await BranchAndBound(
                        engine: Simplex(configuration == 3 ? .dual : .primal), cuts: configuration == 4 ? .default : .none,
                        presolve: configuration == 3 ? .reduce : .boundsOnly, nodeLimit: 1500, deterministic: true,
                        presolveRules: rules
                    ).solve(lp, context: context)
                }
                let with = try await run(.all)
                let without = try await run(Presolve.Options.Rules.all.subtracting(.integerRows))
                let sameValue = with.objectiveValue == without.objectiveValue
                    || (with.objectiveValue.flatMap { a in without.objectiveValue.map { b in Swift.abs(a - b) <= 1e-9 } } ?? false)
                if with.status != without.status || !sameValue {
                    changed.append("A\(seed)/\(configuration): with \(with.status) \(String(describing: with.objectiveValue)), without \(without.status) \(String(describing: without.objectiveValue))")
                } else if with.nodesProcessed != without.nodesProcessed || with.lpIterations != without.lpIterations {
                    other.append("A\(seed)/\(configuration): nodes \(with.nodesProcessed) vs \(without.nodesProcessed), iterations \(with.lpIterations) vs \(without.lpIterations)")
                }
            }
        }
        // A32 (not among the 111 pinned: its root is unbounded): row 0 is
        // −x₀ + 4x₁ + 4x₂ = −8.5 over integer columns, which no integer point meets; M3
        // says `.infeasible` at the root, the search without it `.infeasibleOrUnbounded`.
        print("REVIEW-PRE23 family A: status or optimum changed \(changed.count): \(changed)")
        print("REVIEW-PRE23 family A: only the work changed \(other.count): \(other)")
        #expect(changed.allSatisfy { $0.hasPrefix("A32/") && $0.contains("with infeasible nil, without infeasibleOrUnbounded") } && changed.count == 4, "\(changed)")
    }
}

@Suite("PRE-23 review: twins of findings M3 turned green")
struct ReviewPRE23SearchTwinFindingTests {
    /// Point 4. `ReviewUNB01GroupFindingTests.aPointThatMissesARowOfWholeNumbersByOneDoesNotMakeAModelUnbounded`
    /// (high, UNB-01: the incumbent rule's allowance of 2.2e-12 times the row's terms admits a
    /// point that misses a row of whole numbers by 1 near 1e12) passes since PRE-23.5 because
    /// M3 decides its model, `2x − 2y = 1`, at the root; the defect is not repaired. The twin
    /// M3 does not decide: `2x − 2y + s = 1` with s continuous in [0, ½] (a row with a
    /// continuous column is not M3's), x, y ≥ 1e12 integer, min −x: 2(x − y) would have to
    /// lie in [½, 1], so there is no point. Red for the old reason while the search answers
    /// `.unbounded`.
    @Test func aPointThatMissesARowByOneBehindAContinuousColumnDoesNotMakeAModelUnbounded() async throws {
        var entries: [(row: Int, col: Int, value: Double)] = [(0, 0, 2), (0, 1, -2), (0, 2, 1)]
        entries.sort { $0.col < $1.col }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 3, entries), c: [-1, 0, 0], xl: [1e12, 1e12, 0], xu: [inf, inf, 0.5],
            rl: [1], ru: [1], integerColumns: [0, 1])
        var context = SolveContext()
        context.timeLimit = 5
        let answer = try await BranchAndBound(nodeLimit: 100).solve(lp, context: context)
        print("REVIEW-PRE23 twin: \(answer.status) point \(String(describing: answer.primal)) activity \(String(describing: answer.primal.map { lp.a.multiply($0) }))")
        #expect(answer.status != .unbounded, "answered \(answer.status) with the point \(String(describing: answer.primal))")
    }

    /// Point 4. `ReviewMPR02Step4FindingTests.theLastBoundEventIsNotAboveTheAnswersBound`
    /// (finding 4 of MPR-02, low) passes since PRE-23.5: on its model M3 rounds row 2 from
    /// `≤ 54` to `≤ 50` and the event of 4.4 is no longer sent. The twin: the same model and
    /// mode `.reduce`, the root presolve's rules without `.integerRows`. Red for the old
    /// reason while the last `.boundImproved` event lies above the answer's bound.
    @Test func theLastBoundEventIsNotAboveTheAnswersBoundWithoutIntegerRows() async throws {
        let tap = EventTap()
        var context = SolveContext()
        context.progress = tap.callback
        let a = try await BranchAndBound(
            presolve: .reduce, gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true,
            presolveRules: Presolve.Options.Rules.all.subtracting(.integerRows)
        ).solve(ReducedSearchModels.fixedColumnOfCostFive(), context: context)
        var bounds: [Double] = []
        for event in await tap.finish() {
            if case .boundImproved(let bound, _) = event { bounds.append(bound) }
        }
        guard let bound = a.bound, let objective = a.objectiveValue, let last = bounds.last else {
            Issue.record("no bound, objective or event: \(a.status)")
            return
        }
        #expect(last <= bound && last <= objective, "the last bound event is \(last); the answer's bound \(bound), objective \(objective)")
    }
}
