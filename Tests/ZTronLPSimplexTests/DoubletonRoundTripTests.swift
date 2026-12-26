// MPR-04.4: the doubleton rule seen from outside, through the simplex (specification v0.2
// §7.8, the zero-pivot oracle of §14.1). The answer with the rule in the presolve and the
// answer without presolve must agree, and the basis the postsolve hands back must start a
// solve without presolve that has nothing left to do.
//
// `Simplex` takes no presolve options, so the solve with the rule is put together here as
// `Simplex.solve` puts its own together (relaxed, presolved in mode `.full`, scaled, the
// engine on the reduced problem, `Simplex.postsolved`), with the rules of the row: `.all`
// plus `.doubletonEquations`. What it leaves out of `Simplex.solve`: the second solves
// (after an unscaled violation, a refused record, an unwritten point).

import Testing
@testable import ZTronLPCore          // `PresolveWorkspace` and the steps are internal
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct DoubletonRoundTripTests {
    typealias Rules = Presolve.Options.Rules

    /// The number of planted instances: 30 in a debug build, 100 in a release build.
    static let instanceCount: UInt64 = {
        #if DEBUG
        return 30
        #else
        return 100
        #endif
    }()

    /// The rules of row MPR-04.4.
    static let rules: Rules = Rules.all.union(.doubletonEquations)

    /// Instance `seed` of the family of MPR-03.7 (`PresolveMILPTests.plantedDoubletons` in
    /// the tests of the core): a base of 8 to 16 rows and 20 to 32 columns whose options
    /// follow `seed % 5`, and four planted doubleton equations. The two recipes must stay
    /// the same.
    static func plantedDoubletons(_ seed: UInt64) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        return InstanceGenerator.planted(base, columns: 4, seed: seed, kinds: [.doubleton])
    }

    /// What a solve with the presolve of `rules` gives back, and what the presolve did.
    struct Answer {
        var optimal = false
        var status = ""
        var objective: Double? = nil
        var basis = Basis(status: [], basic: [])
        var primal: [Double]? = nil
        /// The row duals in the minimization form.
        var dual: [Double]? = nil
        var iterations = 0
        var refactorizations = 0
        /// The doubleton steps: the equation, the two columns and the record of each.
        var doubletons: [(row: Int, removed: Int, kept: Int, record: Presolve.DoubletonRecord)] = []
        var reducedRows = 0
        var reducedColumns = 0
        var presolveSeconds = 0.0
        /// Where presolve recorded a column that improves forever and the record's ray does
        /// not pass the check on the problem as given (`Simplex.presolveRecordIsRefused`):
        /// what the record was. `Simplex.solve` solves again without presolve there.
        var refused: String? = nil
    }

    /// The presolve of mode `.full` under `rules`, as `Presolve.run` makes it, with its
    /// doubleton steps; `nil` where the passes call the problem infeasible.
    static func presolve(
        _ lp: CompiledLP, tolerances: Tolerances, rules: Rules
    ) -> (pre: Presolve, doubletons: [(row: Int, removed: Int, kept: Int, record: Presolve.DoubletonRecord)])? {
        var ws = PresolveWorkspace(lp, tolerances: tolerances, mode: .full, options: .init(rules: rules))
        guard ws.runPasses(stop: { false }) == nil else { return nil }
        if !ws.impliedFreePromisesHold() {
            ws = PresolveWorkspace(lp, tolerances: tolerances, mode: .full, options: .init(rules: rules))
            ws.takesImpliedFree = false
            guard ws.runPasses(stop: { false }) == nil else { return nil }
        }
        var found: [(row: Int, removed: Int, kept: Int, record: Presolve.DoubletonRecord)] = []
        for step in ws.steps {
            if case .doubleton(let row, let removed, let kept, let record) = step {
                found.append((row, removed, kept, record))
            }
        }
        return (ws.assemble(), found)
    }

    /// Solves `lp` as `Simplex(method).solve` does, with the presolve of mode `.full` under
    /// `rules`.
    static func solve(_ lp: CompiledLP, _ method: Simplex.Method, rules: Rules) async throws -> Answer {
        let strategy = Simplex(method)
        let original = lp.relaxed()
        var answer = Answer()
        var made: (pre: Presolve, doubletons: [(row: Int, removed: Int, kept: Int, record: Presolve.DoubletonRecord)])? = nil
        let spent = ContinuousClock().measure {
            made = presolve(original, tolerances: strategy.tolerances, rules: rules)
        }
        answer.presolveSeconds = Double(spent.components.seconds) + Double(spent.components.attoseconds) / 1e18
        guard let (pre, doubletons) = made else {
            answer.status = "presolve calls the problem infeasible"
            return answer
        }
        answer.doubletons = doubletons
        answer.reducedRows = pre.reduced.m
        answer.reducedColumns = pre.reduced.n
        let flip: Double = original.sense == .maximize ? -1 : 1
        switch pre.outcome {
        case .infeasible(let reason):
            answer.status = "presolve calls the problem infeasible: \(reason)"
        case .solved:
            let x = pre.expandPrimal([])
            answer.optimal = true
            answer.status = "optimal (presolve left nothing)"
            answer.objective = original.objective(at: x)
            answer.primal = x
            answer.dual = pre.expandDual([])
            answer.basis = pre.expandBasis(Basis(status: [], basic: []), duals: [], primal: [])
        case .reduced:
            let scaled = Scaler.scale(pre.reduced, mode: strategy.scaling)
            var engine = SimplexEngine(
                lp: scaled, strategy: strategy, factorization: strategy.makeFactorization(rows: scaled.m))
            engine.given = pre.reduced
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(
                method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            let rayTolerance = strategy.tolerances.dualFeasibility
            if Simplex.presolveRecordIsRefused(for: outcome, presolve: pre, original: original, tolerance: rayTolerance) {
                let column = pre.unboundedColumn ?? -1
                let kept = doubletons.contains { $0.kept == column }
                let removed = doubletons.contains { $0.removed == column }
                let check = pre.unboundedColumnRay().flatMap { original.rayCheck($0, tolerance: rayTolerance) }
                answer.status = "presolve's record of a column that improves forever is refused"
                answer.refused =
                    "column \(column) (\(kept ? "the kept column of a doubleton step" : removed ? "the removed column of a doubleton step" : "in no doubleton step")), "
                    + "direction \(pre.unboundedDirection), bounds [\(original.xl[column]), \(original.xu[column])], cost "
                    + "\(original.c[column]); the ray check misses by \(String(describing: check))"
                return answer
            }
            let analysis = Simplex.postsolved(outcome, presolve: pre, original: original, seconds: 0, warnings: [])
            answer.optimal = analysis.status == .optimal
            answer.status = "\(analysis.status)"
            answer.objective = analysis.objectiveValue
            answer.primal = analysis.primal
            answer.dual = analysis.dual.map { $0.map { flip * $0 } }
            answer.basis = analysis.basis
            answer.iterations = analysis.iterations
            answer.refactorizations = analysis.refactorizations
        }
        return answer
    }

    /// How far the pair (x, y) is from optimal for the minimization form of `lp`: the
    /// largest of the primal violations and of the complementary-slackness violations
    /// beyond `tolerance` (`optimalityViolation` of the core's tests).
    static func pairViolation(_ lp: CompiledLP, x: [Double], y: [Double], tolerance: Double = 1e-9) -> Double {
        guard x.count == lp.n, y.count == lp.m else { return .infinity }
        let d = lp.reducedCosts(forDuals: y)
        let activity = lp.rowActivity(x)
        var worst = 0.0
        for j in 0..<lp.n {
            worst = max(worst, lp.xl[j] - x[j], x[j] - lp.xu[j])
            if d[j] > tolerance { worst = max(worst, min(abs(x[j] - lp.xl[j]), abs(d[j]))) }
            if d[j] < -tolerance { worst = max(worst, min(abs(lp.xu[j] - x[j]), abs(d[j]))) }
        }
        for i in 0..<lp.m {
            worst = max(worst, lp.rl[i] - activity[i], activity[i] - lp.ru[i])
            if y[i] > tolerance { worst = max(worst, min(abs(activity[i] - lp.rl[i]), abs(y[i]))) }
            if y[i] < -tolerance { worst = max(worst, min(abs(lp.ru[i] - activity[i]), abs(y[i]))) }
        }
        return worst
    }

    /// What one instance adds to the counts of a test.
    struct Tally {
        var asked = 0
        var withTheRule = 0
        var steps = 0
        var largestDifference = 0.0
        var mostIterations = 0
        var worstPair = 0.0
        var branches: [String: Int] = [:]
        var oneValue = 0
        /// The instances whose presolve record was refused (`Answer.refused`).
        var refused: [String] = []
        /// Over the doubleton steps: the smallest and the largest |q|, the steps with
        /// |q| ≥ 1e4 or ≤ 1e-4, and for those and for all steps the worst excess of the
        /// expanded x_j over its bounds and the worst miss of the two reduced costs.
        var smallestRatio = Double.infinity
        var largestRatio = 0.0
        var extremeRatios = 0
        var worstExtremeBound = 0.0
        var worstExtremeDual = 0.0
        var worstRemovedBound = 0.0
    }

    /// The oracle of the row on one problem and one method: with the presolve of `rules`
    /// and without presolve the status is optimal and the objectives agree to `tolerance`,
    /// relative to max(1, |objective without presolve|) as in PRE-19; the postsolved pair
    /// is optimal to 1e-6 (the engine's own tolerances are 1e-7); and the postsolved basis
    /// starts `Simplex(method, presolve: false)` at an optimum, in 0 iterations.
    static func ask(
        _ lp: CompiledLP, _ method: Simplex.Method, rules: Rules, label: String, tolerance: Double = 1e-9,
        into tally: inout Tally
    ) async throws {
        let on = try await solve(lp, method, rules: rules)
        let off = try await Simplex(method, presolve: false).solve(lp)
        tally.asked += 1
        if !on.doubletons.isEmpty { tally.withTheRule += 1 }
        tally.steps += on.doubletons.count
        #expect(off.status == .optimal, "\(label): without presolve \(off.status)")
        if let refused = on.refused {
            // `Simplex.solve` solves again without presolve here: nothing of the presolve is
            // left to compare. Counted; the finding suite of the core holds the instance.
            tally.refused.append("\(label): \(refused)")
            return
        }
        #expect(on.optimal, "\(label): with the rule \(on.status)")
        guard on.optimal, let a = on.objective, let b = off.objectiveValue else { return }
        let difference = abs(a - b) / max(1, abs(b))
        #expect(abs(a - b) <= tolerance * max(1, abs(b)), "\(label): \(a) with the rule, \(b) without presolve, relative difference \(difference)")
        tally.largestDifference = max(tally.largestDifference, difference)
        if let x = on.primal, let y = on.dual {
            let violation = pairViolation(lp.relaxed(), x: x, y: y, tolerance: 1e-6)
            tally.worstPair = max(tally.worstPair, violation)
            #expect(violation <= 1e-6, "\(label): the postsolved pair misses optimality by \(violation)")
        } else {
            Issue.record("\(label): an optimal answer without its pair")
        }
        var context = SolveContext()
        context.warmStart = .basis(on.basis)
        let restart = try await Simplex(method, presolve: false).solve(lp, context: context)
        #expect(restart.status == .optimal, "\(label): started from the postsolved basis \(restart.status)")
        #expect(restart.iterations == 0, "\(label): started from the postsolved basis, \(restart.iterations) iterations")
        tally.mostIterations = max(tally.mostIterations, restart.iterations)
        guard on.basis.status.count == lp.n + lp.m else { return }
        let given = lp.relaxed()
        for step in on.doubletons {
            let q = abs(step.record.ratio)
            tally.smallestRatio = min(tally.smallestRatio, q)
            tally.largestRatio = max(tally.largestRatio, q)
            if let x = on.primal, let y = on.dual, x.count == given.n, y.count == given.m {
                let j = step.removed
                let excess = max(0, given.xl[j] - x[j], x[j] - given.xu[j])
                tally.worstRemovedBound = max(tally.worstRemovedBound, excess)
                if q >= 1e4 || q <= 1e-4 {
                    let d = given.reducedCosts(forDuals: y)
                    tally.extremeRatios += 1
                    tally.worstExtremeBound = max(tally.worstExtremeBound, excess)
                    for c in [j, step.kept] {
                        if d[c] > 0 { tally.worstExtremeDual = max(tally.worstExtremeDual, min(d[c], abs(x[c] - given.xl[c]))) }
                        if d[c] < 0 { tally.worstExtremeDual = max(tally.worstExtremeDual, min(-d[c], abs(given.xu[c] - x[c]))) }
                    }
                }
            }
            let ofRemoved = on.basis.status[step.removed]
            let ofKept = on.basis.status[step.kept]
            if step.record.keptLowerAfter == step.record.keptUpperAfter { tally.oneValue += 1 }
            if ofRemoved == .basic {
                tally.branches[ofKept == .basic ? "x_j basic, x_k basic" : "x_j basic, x_k \(ofKept)", default: 0] += 1
            } else {
                tally.branches["x_j \(ofRemoved), x_k \(ofKept)", default: 0] += 1
            }
        }
    }

    /// Row MPR-04.4: on the planted doubleton instances (100; 30 in a debug build), with
    /// `rules: .all` plus `.doubletonEquations` in mode `.full`, for both methods: the
    /// rule takes an equation on every instance, presolve on and off agree to 1e-9, and
    /// the postsolved basis warm-starts `Simplex(method, presolve: false)` to `.optimal`
    /// in 0 iterations. Printed: the doubleton steps by the two statuses they come back
    /// with, and how many have a kept column in a box of one value.
    ///
    /// Not asked of an instance whose presolve records a column that improves forever
    /// with a ray that does not pass the check (seed 29 of the first 30): `Simplex.solve`
    /// refuses that record and solves again without presolve, so no postsolve is left to
    /// ask. Those instances are counted and printed with the record; that a model with an
    /// optimum gets such a record at all is a finding, kept as a failing test in
    /// `DoubletonFindingTests` of the core's tests.
    @Test func doubletonRoundTrips() async throws {
        for method in [Simplex.Method.dual, .primal] {
            var tally = Tally()
            for seed in 0..<Self.instanceCount {
                let lp = Self.plantedDoubletons(seed).lp
                let before = tally.steps
                try await Self.ask(lp, method, rules: Self.rules, label: "seed \(seed) \(method)", into: &tally)
                #expect(tally.steps > before, "seed \(seed) \(method): the rule took no equation in mode .full")
            }
            #expect(tally.asked == Int(Self.instanceCount) && tally.withTheRule == Int(Self.instanceCount), "\(tally.asked) asked, the rule on \(tally.withTheRule)")
            #expect(tally.refused.count * 10 <= tally.asked, "\(tally.refused.count) of \(tally.asked) records refused")
            print(
                "MPR-04.4 doubletonRoundTrips \(method): presolve records refused: \(tally.refused.count) \(tally.refused); |q| "
                    + "from \(tally.smallestRatio) to \(tally.largestRatio); steps with |q| >= 1e4 or <= 1e-4: \(tally.extremeRatios), "
                    + "there the expanded x_j is outside its bounds by at most \(tally.worstExtremeBound) and the two reduced costs "
                    + "miss by at most \(tally.worstExtremeDual); over all steps x_j is outside its bounds by at most "
                    + "\(tally.worstRemovedBound)")
            print(
                "MPR-04.4 doubletonRoundTrips \(method): \(tally.asked) instances, the rule on \(tally.withTheRule), \(tally.steps) "
                    + "doubleton steps; largest relative difference of the objectives \(tally.largestDifference); the postsolved "
                    + "pair misses optimality by at most \(tally.worstPair); most iterations from the postsolved basis "
                    + "\(tally.mostIterations); the steps by their two statuses: \(tally.branches.sorted { $0.key < $1.key }); kept "
                    + "column in a box of one value: \(tally.oneValue)")
        }
    }

    /// `x0 + a·x1 = b` with the boxes and the costs given, and a second row `x1 + x2 ≤ 100`
    /// that makes x0 the column that leaves (x2 in [0, 10], cost 0).
    static func pair(
        _ a: Double, _ b: Double, box0: (Double, Double), box1: (Double, Double), c0: Double, c1: Double
    ) -> CompiledLP {
        denseLP(
            c: [c0, c1, 0], rows: [[1, a, 0], [0, 1, 1]], rl: [b, -inf], ru: [b, 100], xl: [box0.0, box1.0, 0],
            xu: [box0.1, box1.1, 10])
    }

    /// The branches the planted instances do not reach, by hand and through the same
    /// oracle, under the rules of v0.1 with the doubleton rule (under `.all` a forcing row
    /// takes these small models first): the fixed case with a cost that leans on the
    /// transferred end and one that leans on the own end (`exF 1`, `exF (−1)` in the Lean
    /// file), a transferred lower end and a transferred upper end (`exT`), the same with
    /// q < 0, and an own end. Each has one doubleton step, agrees with the solve without
    /// presolve and starts it in 0 iterations.
    @Test func thePointBoxAndTheTransferredEndsRoundTrip() async throws {
        let models: [(String, CompiledLP)] = [
            ("fixed, cost +x1", Self.pair(1, 4, box0: (0, 2), box1: (0, 2), c0: 0, c1: 1)),
            ("fixed, cost -x1", Self.pair(1, 4, box0: (0, 2), box1: (0, 2), c0: 0, c1: -1)),
            ("transferred lower end", Self.pair(1, 4, box0: (0, 2), box1: (0, 5), c0: 0, c1: 1)),
            ("transferred upper end", Self.pair(1, 4, box0: (0, 2), box1: (0, 5), c0: 0, c1: -1)),
            ("q < 0, transferred lower end", Self.pair(-2, -2, box0: (0, 2), box1: (0, 5), c0: 3, c1: 1)),
            ("q < 0, transferred upper end", Self.pair(-2, -2, box0: (0, 2), box1: (0, 5), c0: 3, c1: -10)),
            ("own lower end", Self.pair(1, 4, box0: (-20, 20), box1: (0, 5), c0: 0, c1: 1)),
            ("own upper end", Self.pair(1, 4, box0: (-20, 20), box1: (0, 5), c0: 0, c1: -1)),
        ]
        let rules = Rules.v01.union(.doubletonEquations)
        for method in [Simplex.Method.dual, .primal] {
            var tally = Tally()
            for (name, lp) in models {
                let before = tally.steps
                try await Self.ask(lp, method, rules: rules, label: "\(name) \(method)", into: &tally)
                #expect(tally.steps == before + 1, "\(name) \(method): \(tally.steps - before) doubleton steps")
            }
            print(
                "MPR-04.4 thePointBoxAndTheTransferredEndsRoundTrip \(method): \(tally.asked) models, \(tally.steps) doubleton "
                    + "steps; most iterations from the postsolved basis \(tally.mostIterations); the steps by their two "
                    + "statuses: \(tally.branches.sorted { $0.key < $1.key }); kept column in a box of one value: \(tally.oneValue)")
            #expect(tally.oneValue == 2, "\(tally.oneValue) models with a box of one value")
        }
    }
}
