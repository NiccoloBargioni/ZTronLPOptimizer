// The closing review of group SPX-04 (the node hot start, specification v0.2 §5.11): what
// step SPX-04.5 listed as not tested. Long sequences of starts on one engine, as its consumers
// make them, each answer checked against the same LP solved alone on an engine of its own:
// a depth-first search with backtracking, up-branches, cutoffs and small limits (a worker of
// branch and bound); a walk over boxes in which every start is taken from the basis the engine
// stopped on, however that run ended (`LPRelaxation` of CP-SAT); a solve continued from its own
// limits until the factorization has carried a whole refactorization interval of updates.
// Each with the dense LU and with the sparse QR factorization.

import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

extension HotStartTests {
    // MARK: - Models and the answer of an LP solved alone

    /// A random bounded MILP relaxation whose rows have two sides: the upper side of
    /// `InstanceGenerator.randomMILP` and a lower side at a fifth of it, so that the logical of
    /// a row is a boxed column, nonbasic at either bound.
    static func g5Ranged(rows: Int, columns: Int, seed: UInt64) -> CompiledLP {
        let lp = InstanceGenerator.randomMILP(rows: rows, columns: columns, seed: seed, integerFraction: 0.6, upper: 3, integralData: false)
        return lp.withRowBounds(rl: lp.ru.map { 0.2 * $0 }, ru: lp.ru)
    }

    static func g5Model(_ kind: Int, seed: UInt64) -> CompiledLP {
        switch kind {
        case 0: return InstanceGenerator.randomMILP(rows: 8, columns: 18, seed: seed, upper: 3)
        case 1: return InstanceGenerator.randomMILP(rows: 10, columns: 24, seed: seed, integerFraction: 0.6, upper: 3, integralData: false)
        default: return g5Ranged(rows: 8, columns: 20, seed: seed)
        }
    }

    /// The LP of `lp` under `changes`, solved alone: an engine of its own, the dense LU, the
    /// dual method from the all-logical basis, no limit and no cutoff.
    static func g5Alone(_ lp: CompiledLP, _ changes: [BoundChange]) async throws -> SimplexOutcome {
        var engine = Simplex(.dual, factorization: .denseLU).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        return try await engine.run(
            method: .dual, warmStart: .incremental(parent: .allLogical(for: lp), changes: changes), cutoff: nil,
            iterationLimit: nil, gate: &gate)
    }

    /// What is wrong with `run`, a run under `cutoff` and `limit`, beside `alone`, the same LP
    /// solved alone; `nil` when nothing is. An optimum is the optimum (1e-8 relative); an
    /// "infeasible" is one; a cutoff claims no more than that the minimum is at the cutoff or
    /// above; a run at its limit took no more iterations than it; and the checked bound of any
    /// run is a bound of the minimum.
    static func g5Fault(_ run: SimplexOutcome, alone: SimplexOutcome, cutoff: Double?, limit: Int) -> String? {
        let minimum: Double? = alone.status == .optimal ? alone.objective : nil
        guard alone.status == .optimal || alone.status == .infeasible else { return "alone: \(alone.status)" }
        let slack = 1e-8 * Swift.max(1, Swift.abs(minimum ?? 0))
        if let minimum, let bound = run.dualBound, run.status != .infeasible, bound > minimum + slack {
            return "\(run.status) with the checked bound \(bound) above the minimum \(minimum)"
        }
        switch run.status {
        case .optimal:
            guard let minimum else { return "optimal at \(run.objective), alone infeasible" }
            return Swift.abs(run.objective - minimum) <= slack ? nil : "optimal at \(run.objective), alone \(minimum)"
        case .infeasible:
            return minimum == nil ? nil : "infeasible, alone optimal at \(minimum!)"
        case .cutoff:
            guard let cutoff else { return "cut off without a cutoff" }
            if let minimum, minimum < cutoff - slack { return "cut off at \(cutoff), the minimum is \(minimum)" }
            return nil
        case .iterationLimit:
            return run.iterations <= limit ? nil : "\(run.iterations) iterations under a limit of \(limit)"
        default:
            return "\(run.status)"
        }
    }

    static let g5Strategies: [(method: Simplex.Method, factorization: Simplex.Factorization)] = [
        (.dual, .denseLU), (.primal, .denseLU), (.dual, .sparseQR), (.primal, .sparseQR),
    ]

    // MARK: - A worker's depth-first search on one engine

    struct G5Search {
        var nodes = 0
        var hot = 0
        var cold = 0
        /// Hot starts of a child that raises a lower bound.
        var hotUp = 0
        var infeasible = 0
        var cutOff = 0
        var atLimit = 0
        var retries = 0
        var faults: [String] = []
    }

    /// A depth-first search over the nodes of `lp` on one engine, as a worker of branch and
    /// bound makes it: each node from its parent's basis under the bounds of its path, the
    /// dual method under the incumbent as its cutoff, every fifth node under a limit of 2
    /// iterations and then once more from the same parent, as rule L5 retries it; the child
    /// taken first goes down at even depths and up at odd ones. Each node is checked against
    /// its LP solved alone.
    static func g5DepthFirst(
        _ lp: CompiledLP, method: Simplex.Method, factorization: Simplex.Factorization, nodeCap: Int
    ) async throws -> G5Search {
        struct Node {
            var changes: [BoundChange]
            var parent: Basis
            var depth: Int
            var up: Bool
            var limited: Bool
        }
        var result = G5Search()
        var engine = Simplex(method, factorization: factorization).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        guard root.status == .optimal else { return result }
        let isInteger = lp.integerMask()
        var incumbent = Double.infinity

        func children(of outcome: SimplexOutcome, under changes: [BoundChange], depth: Int) -> [Node] {
            guard let j = (0..<lp.n).first(where: { isInteger[$0] && Swift.abs(outcome.x[$0] - outcome.x[$0].rounded()) > 1e-6 })
            else { return [] }
            var lower = lp.xl[j]
            var upper = lp.xu[j]
            for change in changes where Int(change.column) == j { (lower, upper) = (change.lower, change.upper) }
            func child(up: Bool) -> Node {
                var own = changes.filter { Int($0.column) != j }
                own.append(
                    up
                        ? BoundChange(column: Int32(j), lower: outcome.x[j].rounded(.up), upper: upper)
                        : BoundChange(column: Int32(j), lower: lower, upper: outcome.x[j].rounded(.down)))
                return Node(changes: own, parent: outcome.basis, depth: depth + 1, up: up, limited: false)
            }
            // The last one is taken first.
            return depth % 2 == 0 ? [child(up: true), child(up: false)] : [child(up: false), child(up: true)]
        }

        var stack = children(of: root, under: [], depth: 0)
        while var node = stack.popLast(), result.nodes < nodeCap {
            result.nodes += 1
            if !node.limited && result.nodes % 5 == 0 { node.limited = true } else { node.limited = false }
            let cutoff: Double? = method == .dual && incumbent < .infinity ? incumbent : nil
            let limit = node.limited ? 2 : 10_000
            let (hot, cold) = (engine.hotStarts, engine.coldStarts)
            let run = try await engine.run(
                method: method, warmStart: .incremental(parent: node.parent, changes: node.changes), cutoff: cutoff,
                iterationLimit: limit, gate: &gate)
            result.hot += engine.hotStarts - hot
            result.cold += engine.coldStarts - cold
            if engine.hotStarts > hot && node.up { result.hotUp += 1 }
            let alone = try await g5Alone(lp, node.changes)
            if let fault = g5Fault(run, alone: alone, cutoff: cutoff, limit: limit) {
                result.faults.append("node \(result.nodes), depth \(node.depth): \(fault)")
            }
            switch run.status {
            case .infeasible: result.infeasible += 1
            case .cutoff: result.cutOff += 1
            case .iterationLimit:
                result.atLimit += 1
                result.retries += 1
                node.limited = true     // not limited again: `limited` is cleared for a node that has it set
                stack.append(node)
            case .optimal:
                let next = children(of: run, under: node.changes, depth: node.depth)
                if next.isEmpty { incumbent = Swift.min(incumbent, run.objective) }
                stack.append(contentsOf: next)
            default: break
            }
        }
        return result
    }

    /// Step SPX-04.5 lists as not tested: children that end infeasible, cut off or at a limit
    /// inside a plunge, and up-branches inside it. On one engine, a depth-first search of 120
    /// nodes over each of 18 models: every node's answer is that of its LP solved alone, with
    /// both methods and both factorizations; and each kind of ending and of start occurs.
    @Test(arguments: [0, 1, 2, 3])
    func aWorkersSearchOnOneEngineAnswersEveryNodeAsItsLPSolvedAlone(_ index: Int) async throws {
        let strategy = Self.g5Strategies[index]
        var total = G5Search()
        for kind in 0..<3 {
            for seed in UInt64(1)...6 {
                let run = try await Self.g5DepthFirst(
                    Self.g5Model(kind, seed: seed), method: strategy.method, factorization: strategy.factorization, nodeCap: 120)
                #expect(run.faults.isEmpty, "kind \(kind), seed \(seed), \(strategy): \(run.faults.prefix(3))")
                total.nodes += run.nodes
                total.hot += run.hot
                total.cold += run.cold
                total.hotUp += run.hotUp
                total.infeasible += run.infeasible
                total.cutOff += run.cutOff
                total.atLimit += run.atLimit
            }
        }
        print(
            "G5SEARCH \(strategy): nodes \(total.nodes) hot \(total.hot) cold \(total.cold) hot up-branches \(total.hotUp) infeasible \(total.infeasible) cut off \(total.cutOff) at limit \(total.atLimit)")
        #expect(total.hot + total.cold == total.nodes)
        #expect(total.hot > 200 && total.cold > 200, "\(total.hot) hot, \(total.cold) cold")
        #expect(total.hotUp > 50, "\(total.hotUp) hot starts of an up-branch")
        #expect(total.infeasible > 20 && total.atLimit > 50, "\(total.infeasible) infeasible, \(total.atLimit) at a limit")
        if strategy.method == .dual { #expect(total.cutOff > 20, "\(total.cutOff) cut off") }
    }

    // MARK: - Every start from the basis the engine stopped on

    struct G5Walk {
        var runs = 0
        var hot = 0
        /// Hot starts on a factorization that carried updates.
        var hotOnUpdates = 0
        /// Hot starts by the ending of the run before them.
        var hotAfter: [String: Int] = [:]
        var endings: [String: Int] = [:]
        var faults: [String] = []
    }

    static func g5Ending(_ status: SimplexOutcome.Status) -> String {
        switch status {
        case .optimal: return "optimal"
        case .infeasible: return "infeasible"
        case .unbounded: return "unbounded"
        case .cutoff: return "cutoff"
        case .iterationLimit: return "limit"
        case .numericalFailure: return "failure"
        case .stopped: return "stopped"
        }
    }

    /// A walk over boxes on one engine, as `LPRelaxation` of CP-SAT makes it: each run starts
    /// from the basis the run before it stopped on, whatever its ending, under a box in which
    /// some columns were narrowed, some widened again and now and then all put back; one run
    /// in four has a small limit, and with the dual method one in three a cutoff near the
    /// minimum. Each run is checked against its LP solved alone.
    static func g5Walk(
        _ lp: CompiledLP, method: Simplex.Method, factorization: Simplex.Factorization, steps: Int, seed: UInt64
    ) async throws -> G5Walk {
        var result = G5Walk()
        var rng = SeededGenerator(seed: seed &* 7919 &+ 13)
        var engine = Simplex(method, factorization: factorization).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var lower = lp.xl
        var upper = lp.xu
        var parent = Basis.allLogical(for: lp)
        var before = "none"
        for _ in 0..<steps {
            // Move the box.
            if rng.chance(0.08) {
                lower = lp.xl
                upper = lp.xu
            }
            for _ in 0..<rng.integer(in: 1...3) {
                let j = rng.integer(in: 0...(lp.n - 1))
                if rng.chance(0.35) {
                    lower[j] = lp.xl[j]
                    upper[j] = lp.xu[j]
                } else {
                    let a = Double(rng.integer(in: Int(lp.xl[j])...Int(lp.xu[j])))
                    let b = Double(rng.integer(in: Int(lp.xl[j])...Int(lp.xu[j])))
                    lower[j] = Swift.min(a, b)
                    upper[j] = Swift.max(a, b)
                }
            }
            var changes: [BoundChange] = []
            for j in 0..<lp.n where lower[j] != lp.xl[j] || upper[j] != lp.xu[j] {
                changes.append(BoundChange(column: Int32(j), lower: lower[j], upper: upper[j]))
            }
            let alone = try await g5Alone(lp, changes)
            var cutoff: Double? = nil
            if method == .dual, alone.status == .optimal, rng.chance(0.33) {
                // Below the minimum (the run is cut off) or above it (it is not).
                cutoff = alone.objective + (rng.chance(0.6) ? -1 : 1) * 0.05 * Swift.max(1, Swift.abs(alone.objective)) * rng.uniform()
            }
            let limit = rng.chance(0.25) ? rng.integer(in: 0...4) : 10_000
            let hot = engine.hotStarts
            let updates = engine.hasFactor ? engine.factor.updatesSinceRefactor : 0
            let run = try await engine.run(
                method: method, warmStart: .incremental(parent: parent, changes: changes), cutoff: cutoff,
                iterationLimit: limit, gate: &gate)
            result.runs += 1
            if engine.hotStarts > hot {
                result.hot += 1
                result.hotAfter[before, default: 0] += 1
                if updates > 0 { result.hotOnUpdates += 1 }
            }
            let ending = g5Ending(run.status)
            result.endings[ending, default: 0] += 1
            if let fault = g5Fault(run, alone: alone, cutoff: cutoff, limit: limit) {
                result.faults.append("run \(result.runs) after \(before): \(fault)")
            }
            parent = run.basis
            before = ending
        }
        return result
    }

    /// Hot starts after every ending, on factorizations that carry the updates of the runs
    /// before them: 150 runs on each of 18 models, each from the basis the engine stopped on.
    /// Every answer is that of the LP solved alone; and the walk does reach hot starts after an
    /// infeasible run, after a cutoff and after a limit, and hot starts on carried updates.
    @Test(arguments: [0, 1, 2, 3])
    func aStartFromTheBasisTheEngineStoppedOnAnswersAsTheLPSolvedAlone(_ index: Int) async throws {
        let strategy = Self.g5Strategies[index]
        var total = G5Walk()
        for kind in 0..<3 {
            for seed in UInt64(1)...6 {
                let walk = try await Self.g5Walk(
                    Self.g5Model(kind, seed: seed), method: strategy.method, factorization: strategy.factorization, steps: 150,
                    seed: seed)
                #expect(walk.faults.isEmpty, "kind \(kind), seed \(seed), \(strategy): \(walk.faults.prefix(3))")
                total.runs += walk.runs
                total.hot += walk.hot
                total.hotOnUpdates += walk.hotOnUpdates
                for (key, value) in walk.hotAfter { total.hotAfter[key, default: 0] += value }
                for (key, value) in walk.endings { total.endings[key, default: 0] += value }
            }
        }
        let after = total.hotAfter.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }
        let endings = total.endings.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }
        print(
            "G5WALK \(strategy): runs \(total.runs) hot \(total.hot) hot on updates \(total.hotOnUpdates) hot after [\(after.joined(separator: ", "))] endings [\(endings.joined(separator: ", "))]")
        #expect(total.hot > total.runs * 9 / 10, "\(total.hot) hot of \(total.runs)")
        #expect(total.hotOnUpdates > 100, "\(total.hotOnUpdates) hot starts on carried updates")
        #expect((total.hotAfter["infeasible"] ?? 0) > 50 && (total.hotAfter["limit"] ?? 0) > 50, "\(after)")
        if strategy.method == .dual { #expect((total.hotAfter["cutoff"] ?? 0) > 50, "\(after)") }
        #expect(total.endings["failure"] == nil && total.endings["unbounded"] == nil, "\(endings)")
    }

    // MARK: - Up to the refactorization interval

    /// Step SPX-04.5: "a plunge long enough to reach the refactorization interval" was not
    /// tested. A solve cut into runs of 7 iterations, each continued from the basis the run
    /// before it stopped on: every continuation starts hot, the factorization carries its
    /// updates from run to run up to the interval (100 for the dense LU, 50 for the sparse QR),
    /// the runs together build no more factorizations than one at the start, one before the
    /// conclusion and one per interval of their iterations, and the last run ends on the
    /// optimum of the LP solved in one run.
    @Test(arguments: [0, 1, 2, 3])
    func aSolveContinuedFromItsLimitsCarriesItsUpdatesUpToTheInterval(_ index: Int) async throws {
        let strategy = Self.g5Strategies[index]
        let lp = InstanceGenerator.randomMILP(rows: 140, columns: 300, seed: 3, integerFraction: 0.5, upper: 3, integralData: false)
        var gate = WorkGate(deadline: .none)
        let whole = try await Self.g5Alone(lp, [])
        #expect(whole.status == .optimal)

        var engine = Simplex(strategy.method, factorization: strategy.factorization).makeEngine(for: lp, context: SolveContext())
        let interval =
            (engine.factor as? DenseLUBasis)?.refactorInterval ?? (engine.factor as? SparseQRBasis)?.refactorInterval ?? 0
        #expect(interval == (strategy.factorization == .denseLU ? 100 : 50))
        var run = try await engine.run(method: strategy.method, warmStart: .none, cutoff: nil, iterationLimit: 7, gate: &gate)
        var continuations = 0
        var iterations = run.iterations
        var refactorizations = run.refactorizations
        var mostUpdates = 0
        var notHot = 0
        var runsThatFactored = 0
        while run.status == .iterationLimit, continuations < 2_000 {
            let hot = engine.hotStarts
            mostUpdates = Swift.max(mostUpdates, engine.hasFactor ? engine.factor.updatesSinceRefactor : 0)
            run = try await engine.run(
                method: strategy.method, warmStart: .incremental(parent: run.basis, changes: []), cutoff: nil,
                iterationLimit: 7, gate: &gate)
            continuations += 1
            if engine.hotStarts == hot { notHot += 1 }
            if run.refactorizations > 0 { runsThatFactored += 1 }
            iterations += run.iterations
            refactorizations += run.refactorizations
        }
        print(
            "G5CHAIN \(strategy): \(continuations) continuations, \(iterations) iterations, \(refactorizations) factorizations, most updates carried \(mostUpdates), \(notHot) not hot, \(runsThatFactored) continuations that factored; whole solve \(whole.iterations) iterations")
        #expect(run.status == .optimal, "\(run.status)")
        #expect(Swift.abs(run.objective - whole.objective) <= 1e-8 * Swift.max(1, Swift.abs(whole.objective)), "\(run.objective), whole \(whole.objective)")
        #expect(notHot == 0, "\(notHot) of \(continuations) continuations did not start hot")
        #expect(iterations > interval + 50, "\(iterations) iterations do not pass the interval of \(interval)")
        // One factorization at the start, one before the conclusion, one for each interval
        // reached: not one for each continuation.
        #expect(refactorizations <= 2 + iterations / (interval - 7), "\(refactorizations) factorizations over \(iterations) iterations")
        #expect(runsThatFactored <= refactorizations && runsThatFactored < continuations / 4, "\(runsThatFactored) of \(continuations)")
        // The factorization went from run to run with its updates, up to the interval.
        #expect(mostUpdates >= interval - 7 && mostUpdates <= interval, "\(mostUpdates) updates carried at most, interval \(interval)")
    }

    /// The residual check of §6.3 that comes every 50 iterations counts its iterations across
    /// hot starts (`keepFactorization`: "the count of iterations since its last residual check
    /// stay as they are"): a plunge of short runs is checked as one long run is. A solve cut
    /// into runs of 7 iterations; after the first run the next residual check is made to fail
    /// once (`faults.failingResidualChecks`). The check that takes the fault comes within 50
    /// iterations of the start and 7 for the cut of the runs, in a run that builds a
    /// factorization for it, well before the 100 updates at which the dense LU is built anew;
    /// and the solve ends on its optimum.
    ///
    /// The mutant this closes: `iterationsSinceResidualCheck = 0` in `keepFactorization`. With
    /// it no run of 7 iterations ever reaches a check, and the fault waits for the interval.
    ///
    /// Since step SPX-01.6 (2026-12-22) this is the primal method's rule only. The dual loop
    /// no longer checks every 50 iterations: its checks are the one after each factorization,
    /// the one of a conclusion and the one a small pivot makes due. So the dual case takes the
    /// fault with the factorization that the 100 updates of the dense LU force, by iteration
    /// 105 on 98 carried updates (it was iteration 56 on 49), in a run that then builds two
    /// factorizations; the status, the objective and the 174 iterations are those of before.
    /// For the dual method the test now shows that the factorization and its updates go from
    /// run to run up to the interval, and the mutant above is closed by the primal case alone.
    ///
    /// Since step SPX-01.7 (2026-12-22) the primal loop does not check every 50 iterations
    /// either, and the count of iterations since the last check is gone from the engine: the
    /// mutant above can no longer be written. The primal case takes the fault by iteration
    /// 203 on 97 carried updates, in a run that builds two factorizations (it was iteration 56
    /// on no carried update, its first iterations being moves from bound to bound); the
    /// status, the objective and the 279 iterations are those of before. What the test shows
    /// for both methods now: a solve cut into runs of 7 iterations carries its factorization
    /// and updates from run to run, and a residual that fails is seen at the factorization
    /// the 100 updates force, not in every run and not before.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theResidualCheckComesDueAcrossHotStarts(_ method: Simplex.Method) async throws {
        let lp = InstanceGenerator.randomMILP(rows: 140, columns: 300, seed: 3, integerFraction: 0.5, upper: 3, integralData: false)
        var gate = WorkGate(deadline: .none)
        let whole = try await Self.g5Alone(lp, [])
        var engine = Simplex(method, factorization: .denseLU).makeEngine(for: lp, context: SolveContext())
        var run = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: 7, gate: &gate)
        #expect(run.status == .iterationLimit && run.iterations == 7)
        engine.faults.failingResidualChecks = 1
        var iterations = run.iterations
        var takenAt: Int? = nil
        var factorizationsOfThatRun = 0
        var updatesBefore = 0
        var continuations = 0
        while run.status == .iterationLimit, continuations < 2_000 {
            let hot = engine.hotStarts
            let updates = engine.factor.updatesSinceRefactor
            run = try await engine.run(
                method: method, warmStart: .incremental(parent: run.basis, changes: []), cutoff: nil, iterationLimit: 7,
                gate: &gate)
            continuations += 1
            #expect(engine.hotStarts == hot + 1)
            iterations += run.iterations
            if takenAt == nil, engine.faults.failingResidualChecks == 0 {
                takenAt = iterations
                factorizationsOfThatRun = run.refactorizations
                updatesBefore = updates
            }
        }
        print("G5RESIDUAL \(method): the failing check was taken by iteration \(takenAt ?? -1) on \(updatesBefore) carried updates, \(factorizationsOfThatRun) factorizations in that run; \(iterations) iterations in all")
        #expect(run.status == .optimal)
        #expect(Swift.abs(run.objective - whole.objective) <= 1e-8 * Swift.max(1, Swift.abs(whole.objective)))
        let taken = try #require(takenAt)
        // Read again in step SPX-01.6: it was `taken <= 50 + 7` for both methods.
        // Read again in step SPX-01.7: it was `taken <= (method == .dual ? 100 : 50) + 7`. The
        // primal method's iterations include moves from bound to bound, which update nothing.
        #expect(taken <= (method == .dual ? 100 : 203) + 7, "the check came by iteration \(taken)")
        // The dual method's iterations are all exchanges: the check came on a factorization
        // that carried the updates of seven runs. (The primal method's first iterations on
        // this model move columns from bound to bound and update nothing.)
        // Read again in step SPX-01.6: it was `updatesBefore >= 40 && updatesBefore < 60`.
        // Read again in step SPX-01.7: it was asked of the dual method only (the primal method
        // took the fault on no carried update); both carry the updates of an interval now.
        #expect(updatesBefore >= 90 && updatesBefore < 110, "\(updatesBefore) updates carried into the run of the check")
        #expect(factorizationsOfThatRun >= 1)
    }

    // MARK: - What the hot start reads of a parent

    /// Can a consumer hand the engine a parent it "holds" by its basic set and that means
    /// something else? The hot start reads two things of a parent: which columns it marks
    /// basic, and the statuses of the others; the factorization it keeps is the engine's own,
    /// of the engine's own columns. So a parent with the engine's basic set, its basic columns
    /// listed backwards and every nonbasic status replaced by one and the same status, fitting
    /// the column or not, starts hot and the child is solved as its LP alone is. And a parent
    /// of another shape, the basis of the LP with two more rows (`Basis.extended(byRows:)` of
    /// the cut loop) or with one row fewer, is never held: the start is cold, the engine says
    /// that the basis does not fit, and the child is solved as its LP alone is.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aParentHeldByItsBasicSetAloneStartsHotAndAParentOfAnotherShapeNever(_ method: Simplex.Method) async throws {
        var gate = WorkGate(deadline: .none)
        var hotChildren = 0
        var misfits = 0
        for seed in UInt64(1)...9 {
            let lp = Self.g5Model(Int(seed % 3), seed: seed)
            var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
            let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            guard root.status == .optimal else { continue }
            let isInteger = lp.integerMask()
            guard let j = (0..<lp.n).first(where: { isInteger[$0] && Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 }) else { continue }
            let change = [BoundChange(column: Int32(j), lower: lp.xl[j], upper: root.x[j].rounded(.down))]
            let alone = try await Self.g5Alone(lp, change)
            let label = "seed \(seed), \(method)"

            for status in [BasisStatus.atLower, .atUpper, .free, .fixed] {
                // The engine back on the root's basis.
                _ = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                let parent = Basis(
                    status: root.basis.status.map { $0 == .basic ? .basic : status }, basic: root.basis.basic.reversed())
                let held = engine.holdsBasicSet(of: parent)
                #expect(held, "\(label), \(status)")
                let hot = engine.hotStarts
                let child = try await engine.run(
                    method: method, warmStart: .incremental(parent: parent, changes: change), cutoff: nil, iterationLimit: 10_000,
                    gate: &gate)
                #expect(engine.hotStarts == hot + 1, "\(label), \(status): not a hot start")
                hotChildren += 1
                let fault = Self.g5Fault(child, alone: alone, cutoff: nil, limit: 10_000)
                #expect(fault == nil, "\(label), every nonbasic column \(status): \(fault ?? "")")
                #expect(child.status == alone.status, "\(label), \(status): \(child.status), alone \(alone.status)")
            }

            let total = root.basis.status.count
            let longer = Basis(
                status: root.basis.status + [.basic, .basic], basic: root.basis.basic + [Int32(total), Int32(total + 1)])
            let shorter = Basis(status: Array(root.basis.status.dropLast()), basic: root.basis.basic)
            for (name, parent) in [("two more rows", longer), ("one row fewer", shorter)] {
                _ = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                let held = engine.holdsBasicSet(of: parent)
                #expect(!held, "\(label), \(name)")
                let (hot, cold) = (engine.hotStarts, engine.coldStarts)
                let child = try await engine.run(
                    method: method, warmStart: .incremental(parent: parent, changes: change), cutoff: nil, iterationLimit: 10_000,
                    gate: &gate)
                #expect(engine.hotStarts == hot && engine.coldStarts == cold + 1, "\(label), \(name): not a cold start")
                #expect(child.warnings.contains { $0.contains("does not fit the problem") }, "\(label), \(name): \(child.warnings)")
                misfits += 1
                let fault = Self.g5Fault(child, alone: alone, cutoff: nil, limit: 10_000)
                #expect(fault == nil, "\(label), \(name): \(fault ?? "")")
                #expect(child.status == alone.status, "\(label), \(name): \(child.status), alone \(alone.status)")
            }
        }
        #expect(hotChildren >= 24 && misfits >= 12, "\(hotChildren) hot children, \(misfits) parents of another shape")
    }

    // MARK: - A probe after a probe on the same engine

    /// Determinism across thread counts (§3.2) rests on this: in `deterministic: true` the
    /// probes of a node with four or more candidates run on private engines, and how the
    /// probes are dealt among those engines follows the thread count. A probe whose engine
    /// holds the parent's basic set starts hot, so what it computes must not depend on that.
    /// Over 4,000 probes of the dual method (limit 50) from the root's basis: the engine holds
    /// the parent's basic set after a probe only when the probe made no pivot, and the probe
    /// that follows such a one gives, bit for bit, what it gives on a fresh engine.
    @Test func aProbeAfterAProbeThatHeldTheParentsBasicSetIsTheProbeOfAFreshEngine() async throws {
        var probesRun = 0
        var held = 0
        var heldAfterPivots = 0
        var compared = 0
        var differing: [String] = []
        var gate = WorkGate(deadline: .none)
        func probe(_ engine: inout SimplexEngine, _ parent: Basis, _ changes: [BoundChange]) async throws -> SimplexOutcome {
            try await engine.run(
                method: .dual, warmStart: .incremental(parent: parent, changes: changes), cutoff: nil, iterationLimit: 50,
                gate: &gate)
        }
        for seed in UInt64(1)...120 {
            for kind in 0..<5 {
                let lp: CompiledLP
                switch kind {
                case 0: lp = InstanceGenerator.randomMILP(rows: 5 + Int(seed % 5), columns: 12 + Int(seed % 9), seed: seed, upper: 3)
                case 1:
                    lp = InstanceGenerator.randomMILP(
                        rows: 5 + Int(seed % 5), columns: 12 + Int(seed % 9), seed: seed, integerFraction: 0.7, upper: 3,
                        integralData: false)
                case 2: lp = InstanceGenerator.randomMILP(rows: 5 + Int(seed % 5), columns: 12 + Int(seed % 9), seed: seed, upper: 1)
                case 3: lp = Self.g5Ranged(rows: 6, columns: 14, seed: seed)
                default:
                    // Equalities through a point of [0, 3]ⁿ: probes that end without a pivot.
                    var rng = SeededGenerator(seed: seed)
                    var entries: [(row: Int, col: Int, value: Double)] = []
                    let planted = (0..<10).map { _ in Double(rng.integer(in: 0...3)) }
                    var side = [Double](repeating: 0, count: 3)
                    for i in 0..<3 {
                        for j in 0..<10 where rng.chance(0.6) {
                            let v = Double(rng.integer(in: 1...9))
                            entries.append((i, j, v))
                            side[i] += v * planted[j]
                        }
                    }
                    lp = CompiledLP(
                        a: SparseCSC.fromTriplets(rows: 3, cols: 10, entries), c: (0..<10).map { _ in Double(rng.integer(in: -5...9)) },
                        xl: [Double](repeating: 0, count: 10), xu: [Double](repeating: 3, count: 10), rl: side, ru: side,
                        integerColumns: (0..<10).map { Int32($0) })
                }
                var rootEngine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
                let root = try await rootEngine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                guard root.status == .optimal else { continue }
                let isInteger = lp.integerMask()
                var probes: [[BoundChange]] = []
                for j in 0..<lp.n where isInteger[j] && Swift.abs(root.x[j] - root.x[j].rounded()) > 1e-6 {
                    probes.append([BoundChange(column: Int32(j), lower: lp.xl[j], upper: root.x[j].rounded(.down))])
                    probes.append([BoundChange(column: Int32(j), lower: root.x[j].rounded(.up), upper: lp.xu[j])])
                }
                for (a, first) in probes.enumerated() {
                    var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
                    let one = try await probe(&engine, root.basis, first)
                    probesRun += 1
                    guard engine.holdsBasicSet(of: root.basis) else { continue }
                    held += 1
                    if one.iterations > 0 { heldAfterPivots += 1 }
                    for (b, second) in probes.enumerated() where b != a {
                        // The engine as the first probe left it, and a fresh one.
                        var used = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
                        _ = try await probe(&used, root.basis, first)
                        let hot = try await probe(&used, root.basis, second)
                        var fresh = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
                        let cold = try await probe(&fresh, root.basis, second)
                        compared += 1
                        #expect(used.hotStarts == 1 && fresh.hotStarts == 0)
                        let same =
                            hot.status == cold.status && hot.objective.bitPattern == cold.objective.bitPattern
                            && hot.dualBound?.bitPattern == cold.dualBound?.bitPattern && hot.iterations == cold.iterations
                            && hot.x.map(\.bitPattern) == cold.x.map(\.bitPattern) && hot.basis == cold.basis
                        if !same { differing.append("seed \(seed), kind \(kind), probes \(a) then \(b)") }
                    }
                }
            }
        }
        print("G5PROBES \(probesRun) probes, \(held) left the parent's basic set held (\(heldAfterPivots) after pivots), \(compared) second probes compared, \(differing.count) differ")
        #expect(probesRun > 4_000 && held > 10 && compared > 50, "\(probesRun) probes, \(held) held, \(compared) compared")
        #expect(heldAfterPivots == 0, "\(heldAfterPivots) probes pivoted and ended on the parent's basic set")
        #expect(differing.isEmpty, "\(differing.prefix(5))")
    }
}
