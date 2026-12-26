// Review of step MPR-04.4, side of the solves. Reviewer: claude-opus-5-6. See ReviewMPR04Step4Tests.swift.

import Testing
@testable import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

enum ReviewMPR04Step4Support {
    typealias Rules = Presolve.Options.Rules
    static let withTheRule: Rules = Rules.all.union(.doubletonEquations)

    struct Answer {
        var status: String
        var optimal = false
        var refused = false
        var objective = 0.0
        var x: [Double] = []
        var y: [Double] = []
        var basis = Basis(status: [], basic: [])
        var iterations = 0
        var steps: [(removed: Int, kept: Int, record: Presolve.DoubletonRecord)] = []
    }

    /// The whole of `Simplex.solve` on the reduced problem (its second runs included), and the
    /// postsolve of `Simplex.postsolved`: point, duals, basis.
    static func solve(_ given: CompiledLP, _ method: Simplex.Method, rules: Rules) async throws -> Answer {
        let lp = given.relaxed()
        let tolerances = Simplex(method).tolerances
        var steps: [(removed: Int, kept: Int, record: Presolve.DoubletonRecord)] = []
        func passes(_ impliedFree: Bool) -> PresolveWorkspace? {
            var ws = PresolveWorkspace(lp, tolerances: tolerances, mode: .full, options: .init(rules: rules))
            ws.takesImpliedFree = impliedFree
            return ws.runPasses(stop: { false }) == nil ? ws : nil
        }
        guard var ws = passes(true) else { return Answer(status: "presolve: infeasible") }
        if !ws.impliedFreePromisesHold() {
            guard let again = passes(false) else { return Answer(status: "presolve: infeasible") }
            ws = again
        }
        for case .doubleton(_, let removed, let kept, let record) in ws.steps { steps.append((removed, kept, record)) }
        let pre = ws.assemble()
        if pre.unboundedColumn != nil, !Simplex.presolveRayHolds(pre, on: lp, tolerance: tolerances.dualFeasibility) {
            return Answer(status: "record refused", refused: true, steps: steps)
        }
        if pre.unboundedColumn != nil { return Answer(status: "record holds", steps: steps) }
        var answer = Answer(status: "optimal", steps: steps)
        if pre.outcome == .solved {
            answer.x = pre.expandPrimal([]); answer.y = pre.expandDual([])
            answer.basis = pre.expandBasis(Basis(status: [], basic: []), duals: [], primal: [])
        } else {
            let analysis = try await Simplex(method, presolve: false).solve(pre.reduced)
            answer.status = "\(analysis.status)"
            answer.iterations = analysis.iterations
            guard analysis.status == .optimal, let x = analysis.primal, let y = analysis.dual else { return answer }
            let flip: Double = lp.sense == .maximize ? -1 : 1
            let dual = y.map { flip * $0 }
            answer.x = pre.expandPrimal(x); answer.y = pre.expandDual(dual)
            answer.basis = pre.expandBasis(analysis.basis, duals: dual, primal: x)
        }
        answer.optimal = true
        answer.objective = lp.objective(at: answer.x)
        return answer
    }

    /// One planted optimum with three equations `t + q·x_k = b`.
    static func ratioModel(_ seed: UInt64, q size: Double, shift: Double, wide: Bool) -> (lp: CompiledLP, x: [Double], y: [Double]) {
        var rng = SeededGenerator(seed: seed &* 104_729 &+ 11)
        let base = InstanceGenerator.constructedOptimum(rows: 8 + Int(seed % 5), columns: 20, seed: 9_000 + seed)
        let b = base.lp
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<b.n { for p in b.a.range(ofColumn: j) { entries.append((Int(b.a.rowIndex[p]), j, b.a.values[p])) } }
        var x = base.primal, y = base.dual, c = b.c, xl = b.xl, xu = b.xu, rl = b.rl, ru = b.ru
        var partners: [Int] = []
        while partners.count < 3 { let k = rng.integer(in: 0...(b.n - 1)); if !partners.contains(k), xl[k] < xu[k] { partners.append(k) } }
        for (p, k) in partners.enumerated() {
            let q = (rng.chance(0.5) ? 1 : -1) * size * rng.uniform(in: 1...3)
            let e = rng.uniform(in: 0.5...2), r = rng.integer(in: 0...(b.m - 1))
            let rhs = (shift + rng.uniform(in: -3...3)) + q * x[k]
            let t = rhs.addingProduct(-q, x[k])
            let width = wide ? Swift.max(1, size) : 1.0
            let dual = rng.uniform(in: -2...2)
            var d = 0.0, lo = t - 0.4 * width, hi = t + 0.6 * width
            switch rng.integer(in: 0...3) {
            case 0: lo = t; hi = t + width; d = 1
            case 1: hi = t; lo = t - width; d = -1
            default: break
            }
            entries.append((b.m + p, b.n + p, 1)); entries.append((b.m + p, k, q)); entries.append((r, b.n + p, e))
            c.append(dual + e * y[r] + d); c[k] += q * dual
            xl.append(lo); xu.append(hi); rl[r] += e * t; ru[r] += e * t
            x.append(t); y.append(dual); rl.append(rhs); ru.append(rhs)
        }
        let a = SparseCSC.fromTriplets(rows: b.m + 3, cols: b.n + 3, entries)
        return (CompiledLP(a: a, c: c, xl: xl, xu: xu, rl: rl, ru: ru), x, y)
    }

    /// `x_t − ratio·x_{t+1} = shift`, x in [0, 100], beside `x_L + 2z ≤ 106.5`, z in [0, 200]: min cost·x_0 − z.
    static func chain(ratio: Double, shift: Double, length: Int, cost: Double) -> CompiledLP {
        let n = length + 2
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
        for t in 0..<length { var r = [Double](repeating: 0, count: n); r[t] = 1; r[t + 1] = -ratio; rows.append(r); rl.append(shift); ru.append(shift) }
        var last = [Double](repeating: 0, count: n); last[length] = 1; last[length + 1] = 2
        rows.append(last); rl.append(-.infinity); ru.append(106.5)
        var c = [Double](repeating: 0, count: n); c[0] = cost; c[n - 1] = -1
        return denseLP(c: c, rows: rows, rl: rl, ru: ru, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 100, count: n - 1) + [200])
    }

    /// `x0 + q·x1 = q`, x0 in [0, 1], x1 in [1 + gap, 2] and rows that keep both columns: the point (0, 1, …) misses x1's bound by `gap`.
    static func crossing(_ q: Double, gap: Double) -> CompiledLP {
        denseLP(
            c: [1, 1, 1], rows: [[1, q, 0], [1, 0, 1], [0, 1, 1], [0, 1, -1]], rl: [q, 0.3, 1.2, -5], ru: [q, 5, 5, 5],
            xl: [0, 1 + gap, 0], xu: [1, 2, 4])
    }

    static func restart(_ lp: CompiledLP, _ method: Simplex.Method, _ basis: Basis) async throws -> SimplexAnalysis {
        var context = SolveContext()
        context.warmStart = .basis(basis)
        return try await Simplex(method, presolve: false).solve(lp, context: context)
    }
}

@Suite struct ReviewMPR04Step4FindingSolveTests {
    typealias S = ReviewMPR04Step4Support

    /// Critical (the primal side is the known finding of MPR-03's reviews; this is what it does to
    /// a linear program in mode `.full`): `x_t − r·x_{t+1} = −1`, all x in [0, 100],
    /// `x_L + 2z ≤ 106.5`, minimum of x_0 − z. The solve says `.optimal` and hands on an objective
    /// that is wrong by 1 to 386, on two of the five models with a point 8.7 and 285 outside its
    /// bounds. The default rules are right on such chains.
    @Test func aChainOfEquationsKeepsTheOptimumOfALinearProgram() async throws {
        for (ratio, shift, length, cost) in [(10.0, -1.0, 20, 1.0), (10, -1, 20, -1), (2, -1, 54, 1), (1000, -1, 7, -1), (10, -0.5, 25, 1)] {
            let lp = S.chain(ratio: ratio, shift: shift, length: length, cost: cost)
            for method in [Simplex.Method.dual, .primal] {
                let on = try await S.solve(lp, method, rules: S.withTheRule)
                let off = try await Simplex(method, presolve: false).solve(lp)
                let want = off.objectiveValue ?? .nan
                let outside = on.x.isEmpty ? .nan : lp.maxViolation(at: on.x).bounds
                #expect(
                    on.optimal && abs(on.objective - want) <= 1e-7 * abs(want) && outside <= 1e-7,
                    "ratio \(ratio), \(length) equations, \(method): \(on.status) \(on.objective), without the rule \(want); outside the bounds by \(outside)")
            }
        }
    }

    /// Critical, the same kind (known crossing of MPR-03, step 5): `x0 + q·x1 = q` with x0 in [0, 1]
    /// and x1 ≥ 1 + 9e-8. The midpoint of the crossing puts x0 at −q·4.5e-8, and the solve calls
    /// it optimal. Rule M1, which ends most such runs in mode `.reduceMILP`, does not run in `.full`.
    @Test func aCrossingWithinTheToleranceKeepsTheRemovedColumnInItsBox() async throws {
        let lp = S.crossing(1e6, gap: 9e-8)
        for method in [Simplex.Method.dual, .primal] {
            let on = try await S.solve(lp, method, rules: S.Rules.v01.union(.doubletonEquations))
            let outside = on.optimal ? lp.maxViolation(at: on.x).bounds : 0
            #expect(outside <= 1.1e-7, "\(method): \(on.status) \(on.x), outside the bounds by \(outside)")
        }
    }

    /// Low: with the right-hand side of the equation near 1e9 (one unit in the last place is
    /// 1.2e-7, above the feasibility tolerance) the primal restart takes 3 to 15 iterations on
    /// 4 of these seeds (9 of 200; the dual 5 of 200). The default rules: primal 0 of 200, dual 2.
    @Test func aLargeRightHandSideCostsNoIterationInTheRestart() async throws {
        for seed in [8, 31, 45, 74] as [UInt64] {
            let lp = S.ratioModel(seed, q: 1, shift: 1e9, wide: false).lp
            let on = try await S.solve(lp, .primal, rules: S.withTheRule)
            let again = try await S.restart(lp, .primal, on.basis)
            #expect(on.optimal && again.status == .optimal && again.iterations == 0, "seed \(seed): \(again.iterations) iterations")
        }
    }
}

@Suite struct ReviewMPR04Step4ConfirmationSolveTests {
    typealias S = ReviewMPR04Step4Support

    /// Duals, basis and point at large and small ratios: three equations `t + q·x_k = b` beside a
    /// planted optimum, 20 seeds, |q| up to 3e6 and down to 1e-6, both methods.
    @Test func aSingleLargeRatioKeepsPointDualsAndBasis() async throws {
        for size in [1e3, 1e4, 1e6, 1e-3, 1e-6] {
            for method in [Simplex.Method.dual, .primal] {
                var fired = 0, worst = 0.0
                for seed in 0..<20 as Range<UInt64> {
                    let (lp, x, _) = S.ratioModel(seed, q: size, shift: 0, wide: seed % 2 == 0)
                    let on = try await S.solve(lp, method, rules: S.withTheRule)
                    #expect(on.optimal, "\(size) seed \(seed): \(on.status)")
                    guard on.optimal else { continue }
                    fired += on.steps.count
                    let want = lp.objective(at: x)
                    #expect(abs(on.objective - want) <= 1e-9 * Swift.max(1, abs(want)), "\(size) seed \(seed)")
                    let miss = DoubletonRoundTripTests.pairViolation(lp, x: on.x, y: on.y, tolerance: 1e-9)
                    worst = Swift.max(worst, miss)
                    #expect(miss <= 1e-7, "\(size) seed \(seed): \(miss)")
                    #expect(on.basis.status.filter { $0 == .basic }.count == lp.m)
                    let again = try await S.restart(lp, method, on.basis)
                    #expect(again.status == .optimal && again.iterations == 0, "\(size) seed \(seed): \(again.status) \(again.iterations)")
                }
                print("MPR-04.4 review: |q| \(size) \(method): \(fired) steps, pair misses by \(worst)")
                #expect(fired >= 40, "\(size): \(fired)")
            }
        }
    }

    /// The zero-iteration question does not see a wrong answer: on the chain whose returned
    /// objective is 24.0 the postsolved basis is the right one, and the restart from it says
    /// `.optimal` after 0 iterations with the right objective, −53.194. A test of the rule has to
    /// compare the objective and the point too (`doubletonRoundTrips` does).
    @Test func theRestartIsRightAlsoWhereThePointHandedOnIsWrong() async throws {
        let lp = S.chain(ratio: 10, shift: -1, length: 20, cost: 1)
        for method in [Simplex.Method.dual, .primal] {
            let on = try await S.solve(lp, method, rules: S.withTheRule)
            let again = try await S.restart(lp, method, on.basis)
            #expect(again.status == .optimal && again.iterations == 0)
            #expect(abs((again.objectiveValue ?? .nan) + 53.194444444444) < 1e-9)
        }
    }

    /// Other models than the step's: planted instances with all kinds of planted columns beside
    /// the rows, and sparse whole-number equations with chains, fill and ties; the rule beside the
    /// default rules and beside `.v01`; both methods.
    @Test func otherModelsRoundTripWithoutAnIteration() async throws {
        for method in [Simplex.Method.dual, .primal] {
            for rules in [S.withTheRule, S.Rules.v01.union(.doubletonEquations)] {
                var fired = 0, optimal = 0, refused: [UInt64] = []
                for seed in 0..<UInt64(230) {
                    let lp = seed < 30
                        ? InstanceGenerator.planted(DoubletonRoundTripTests.base(seed), columns: 10, seed: seed, kinds: PlantedColumnKind.plantable).lp
                        : S.sparseEquations(seed)
                    let on = try await S.solve(lp, method, rules: rules)
                    fired += on.steps.count
                    if on.refused { refused.append(seed); continue }
                    let off = try await Simplex(method, presolve: false).solve(lp)
                    #expect(on.optimal == (off.status == .optimal), "seed \(seed): \(on.status), \(off.status)")
                    guard on.optimal, let want = off.objectiveValue else { continue }
                    optimal += 1
                    #expect(abs(on.objective - want) <= 1e-9 * Swift.max(1, abs(want)), "seed \(seed)")
                    #expect(DoubletonRoundTripTests.pairViolation(lp.relaxed(), x: on.x, y: on.y, tolerance: 1e-9) <= 1e-7, "seed \(seed)")
                    #expect(on.basis.status.count == lp.n + lp.m && on.basis.status.filter { $0 == .basic }.count == lp.m, "seed \(seed)")
                    let again = try await S.restart(lp, method, on.basis)
                    #expect(again.status == .optimal && again.iterations == 0, "seed \(seed): \(again.status) \(again.iterations)")
                }
                print("MPR-04.4 review: other models \(method): \(fired) steps, \(optimal) optimal, refused \(refused)")
                #expect(fired > 300 && optimal > 150 && refused.allSatisfy { $0 == 29 }, "\(fired) \(optimal) \(refused)")
            }
        }
    }
}

extension DoubletonRoundTripTests {
    static func base(_ seed: UInt64) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        return InstanceGenerator.planted(base, rows: 4, seed: seed)
    }
}

extension ReviewMPR04Step4Support {
    /// Sparse equations with small whole numbers: chains, fill, infinite bounds, ties.
    static func sparseEquations(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed &* 7919 &+ 3)
        let n = rng.integer(in: 5...12), m = rng.integer(in: 4...10)
        var rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
        let point = (0..<n).map { _ in Double(rng.integer(in: -3...3)) }
        for _ in 0..<m {
            var row = [Double](repeating: 0, count: n)
            let width = rng.chance(0.5) ? 2 : rng.integer(in: 2...4)
            for _ in 0..<width { row[rng.integer(in: 0...(n - 1))] = [-3, -2, -1, 1, 2, 3, 5][rng.integer(in: 0...6)] }
            let v = zip(row, point).reduce(0) { $0 + $1.0 * $1.1 }
            let kind = rng.integer(in: 0...3)
            rows.append(row)
            rl.append(kind == 2 ? -.infinity : v - (kind == 3 ? 1 : 0)); ru.append(kind == 3 ? .infinity : v + (kind == 2 ? 1 : 0))
        }
        var xl: [Double] = [], xu: [Double] = []
        for j in 0..<n {
            xl.append(rng.chance(0.15) ? -.infinity : point[j] - Double(rng.integer(in: 0...4)))
            xu.append(rng.chance(0.15) ? .infinity : point[j] + Double(rng.integer(in: 1...4)))
        }
        return denseLP(c: (0..<n).map { _ in Double(rng.integer(in: -4...4)) }, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu)
    }
}
