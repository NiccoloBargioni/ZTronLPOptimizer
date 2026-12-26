import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Group TRE-01 (specification v0.2 §8.8): propagation at the nodes of the search, behind
/// `SearchOptions.nodePropagation`, which is off by default. The proofs the steps stand on are
/// `verification/lean/NodePropagation.lean` (N1 to N8).
@Suite struct NodePropagationTests {
    static let inf = Double.infinity

    /// A problem in the minimization form from its rows, each entry (column, coefficient).
    static func problem(
        c: [Double], xl: [Double], xu: [Double], integers: [Int32],
        rows: [(entries: [(Int, Double)], lower: Double, upper: Double)]
    ) -> CompiledLP {
        let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, xl: xl, xu: xu,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integers)
    }

    // MARK: - TRE-01.1: the options of the search

    /// Row TRE-01.1. Every flag is off by default, in the type and in both initializers of the
    /// search; the parameter stands just before `gap:` and is stored as given.
    @Test func searchOptionsDefaultToOff() {
        #expect(BranchAndBound().search == .none)
        #expect(BranchAndBound(engine: Simplex(.dual)).search == .none)
        let none = SearchOptions.none
        #expect(!none.nodePropagation && !none.dualProofs && !none.restarts && !none.symmetry)
        #expect(SearchOptions() == .none)

        let on = SearchOptions(nodePropagation: true)
        #expect(on.nodePropagation && !on.dualProofs && !on.restarts && !on.symmetry)
        #expect(on != .none)
        #expect(BranchAndBound(presolve: .boundsOnly, search: on, gap: Gap()).search == on)
        #expect(BranchAndBound(engine: Simplex(.dual), presolve: .boundsOnly, search: on, gap: Gap()).search == on)
        // Four flags, each its own: `Hashable` tells them apart.
        let each: Set<SearchOptions> = [
            .none, on, SearchOptions(dualProofs: true), SearchOptions(restarts: true), SearchOptions(symmetry: true),
        ]
        #expect(each.count == 5)
    }

    /// `restarts` and `symmetry` have no code behind them (groups TRE-04, SYM): a search with
    /// one of them set is the search of `.none`, to the bit and to the event. `dualProofs` was
    /// the third such flag until group TRE-02 put code behind it (rows TRE-02.6 and TRE-02.7):
    /// what it does on this model is `DualProofTests.dualProofsOnTheModelOfTheFlagsTest`.
    @Test func theFlagsWithoutCodeBehindThemChangeNothing() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: 3, upper: 2)
        let base = try await DeterminismAcrossThreadsTests.fingerprint(
            BranchAndBound(deterministic: true), lp, threads: 1)
        #expect(base.first == "status optimal")
        for options in [SearchOptions(restarts: true), SearchOptions(symmetry: true)] {
            let other = try await DeterminismAcrossThreadsTests.fingerprint(
                BranchAndBound(search: options, deterministic: true), lp, threads: 1)
            #expect(other == base, "\(options)")
        }
    }

    // MARK: - TRE-01.2: the global bounds of the tree

    /// A tree of `lower.count` columns that starts from the given global bounds.
    static func tree(lower: [Double], upper: [Double], objectiveStep: Double = 0) -> SearchTree<Basis> {
        SearchTree<Basis>(
            columns: lower.count, selection: .bestBound, deterministic: true, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: objectiveStep, started: Deadline.now, lower: lower, upper: upper)
    }

    /// Row TRE-01.2. A looser bound changes nothing and keeps the version; a tighter one raises
    /// it by 1; a stale version gets the snapshot, the current one `nil`.
    @Test func globalBoundsOnlyTighten() async {
        let inf = Self.inf
        let tree = Self.tree(lower: [0, 0, -inf], upper: [10, 10, inf])
        #expect(await tree.globalLower == [0, 0, -inf])
        #expect(await tree.globalUpper == [10, 10, inf])
        #expect(await tree.globalVersion == 0)
        #expect(await tree.globalBounds(ifNewerThan: 0) == nil)
        #expect(
            await tree.globalBounds(ifNewerThan: -1)
                == GlobalBounds(lower: [0, 0, -inf], upper: [10, 10, inf], version: 0))

        // A looser bound, the bound in place, a NaN, no bound and no such column: nothing.
        #expect(await tree.tightenGlobal(column: 0, lower: -1, upper: 11) == false)
        #expect(await tree.tightenGlobal(column: 0, lower: 0, upper: 10) == false)
        #expect(await tree.tightenGlobal(column: 1, lower: .nan, upper: .nan) == false)
        #expect(await tree.tightenGlobal(column: 2, lower: -inf, upper: inf) == false)
        #expect(await tree.tightenGlobal(column: 3, lower: 1, upper: 1) == false)
        #expect(await tree.tightenGlobal(column: -1, lower: 1, upper: 1) == false)
        #expect(await tree.globalVersion == 0)
        #expect(await tree.globalBounds(ifNewerThan: 0) == nil)

        // A tighter one raises the version by 1: one call, whichever sides moved.
        #expect(await tree.tightenGlobal(column: 0, lower: -5, upper: 3))
        #expect(await tree.globalVersion == 1)
        #expect(await tree.tightenGlobal(column: 1, lower: 1, upper: 2))
        #expect(await tree.globalVersion == 2)
        // A NaN side is no bound; the other side counts.
        #expect(await tree.tightenGlobal(column: 2, lower: .nan, upper: 7))
        #expect(await tree.globalVersion == 3)
        #expect(await tree.globalLower == [0, 1, -inf])
        #expect(await tree.globalUpper == [3, 2, 7])
        // The same bounds again are not tighter.
        #expect(await tree.tightenGlobal(column: 1, lower: 1, upper: 2) == false)
        #expect(await tree.globalVersion == 3)

        // A stale version gets the snapshot, the current one `nil`.
        let stale = await tree.globalBounds(ifNewerThan: 1)
        #expect(stale == GlobalBounds(lower: [0, 1, -inf], upper: [3, 2, 7], version: 3))
        #expect(await tree.globalBounds(ifNewerThan: 3) == nil)

        // A snapshot is a value: what the tree tightens later is not in it.
        #expect(await tree.tightenGlobal(column: 0, lower: 2, upper: 3))
        #expect(stale?.lower == [0, 1, -inf])
        #expect(await tree.globalBounds(ifNewerThan: 3)?.lower == [2, 1, -inf])
        #expect(await tree.globalBounds(ifNewerThan: 3)?.version == 4)
    }

    /// Nothing is clamped and nothing is refused: bounds that pass each other are kept as they
    /// are, as the propagator keeps them, and the version rises. Who ends the search then is
    /// the propagation of the nodes (step 5).
    @Test func globalBoundsThatPassEachOtherAreKept() async {
        let tree = Self.tree(lower: [0], upper: [10])
        #expect(await tree.tightenGlobal(column: 0, lower: 7, upper: 10))
        #expect(await tree.tightenGlobal(column: 0, lower: 7, upper: 4))
        #expect(await tree.globalLower == [7])
        #expect(await tree.globalUpper == [4])
        #expect(await tree.globalVersion == 2)
    }

    /// A tree made without bounds, as every call site before the group makes it, has none.
    @Test func aTreeMadeWithoutBoundsHasNone() async {
        let tree = SearchTree<Basis>(
            columns: 2, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
        #expect(await tree.globalLower == [-Self.inf, -Self.inf])
        #expect(await tree.globalUpper == [Self.inf, Self.inf])
        #expect(await tree.globalVersion == 0)
        // Bounds of another length than the columns are not taken.
        let other = SearchTree<Basis>(
            columns: 2, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now, lower: [0], upper: [1, 1])
        #expect(await other.globalLower == [-Self.inf, -Self.inf])
        #expect(await other.globalUpper == [Self.inf, Self.inf])
    }

    // MARK: - TRE-01.3: propagation at the root

    static let on = SearchOptions(nodePropagation: true)

    /// Row TRE-01.3, its first half. `2x + 3y ≤ 6` over integers in [0, 10] gives the global
    /// upper bounds 3 and 2 before the first node (`NodePropagation.lean`, `N3_example`).
    @Test func rootPropagationTightensGlobalBounds() async throws {
        let lp = Self.problem(
            c: [-1, -1], xl: [0, 0], xu: [10, 10], integers: [0, 1], rows: [([(0, 2), (1, 3)], -Self.inf, 6)])
        let tree = Self.tree(lower: lp.xl, upper: lp.xu)
        let result = await BranchAndBound<Simplex>.propagateRoot(lp, tolerances: .default, into: tree)
        #expect(result == .consistent)
        #expect(await tree.globalUpper == [3, 2])
        #expect(await tree.globalLower == [0, 0])
        #expect(await tree.globalVersion == 2)
        #expect(await tree.nodesProcessed == 0)
        // The search with the option on has the optimum of the search without it.
        let off = try await BranchAndBound(deterministic: true).solve(lp, context: SolveContext())
        let with = try await BranchAndBound(search: Self.on, deterministic: true).solve(lp, context: SolveContext())
        #expect(with.status == .optimal)
        #expect(with.status == off.status)
        #expect(with.objectiveValue == off.objectiveValue)
    }

    /// Row TRE-01.3, its second half. x + y = 1.5 over two binaries has a relaxation with a
    /// point and no integer point; the row gives x ≥ 1 and y ≥ 1 by rounding, and then its
    /// activity is 2. The root presolve is switched off so that the search meets the model
    /// (rules M1 and M3 decide it otherwise). Without the option the tree finds it; with it
    /// the answer comes before the tree: no node, no LP iteration of the search, the root
    /// analysis of the root LP, which was optimal, and a warning that names the propagation.
    @Test func aModelInfeasibleByActivityIsAnsweredBeforeTheTree() async throws {
        let lp = Self.problem(
            c: [-1, -1], xl: [0, 0], xu: [1, 1], integers: [0, 1], rows: [([(0, 1), (1, 1)], 1.5, 1.5)])
        let off = try await BranchAndBound(deterministic: true, presolveRules: [])
            .solve(lp, context: SolveContext())
        #expect(off.status == .infeasible)
        #expect(off.nodesProcessed > 0)
        let with = try await BranchAndBound(search: Self.on, deterministic: true, presolveRules: [])
            .solve(lp, context: SolveContext())
        #expect(with.status == .infeasible)
        #expect(with.nodesProcessed == 0)
        #expect(with.nodesOpen == 0)
        #expect(with.lpIterations == 0)
        #expect(with.incumbents == 0)
        #expect(with.root.status == .optimal)
        #expect(with.base.warnings.contains { $0.contains("propagation at the root") }, "\(with.base.warnings)")
        // An infeasible propagation writes nothing into the tree's bounds.
        let tree = Self.tree(lower: lp.xl, upper: lp.xu)
        let result = await BranchAndBound<Simplex>.propagateRoot(lp, tolerances: .default, into: tree)
        #expect(result == .infeasible(row: 0))
        #expect(await tree.globalVersion == 0)
    }

    /// A propagation that its work limit ends has found fewer bounds, each valid
    /// (`NodePropagation.lean`, `N8a_stopped_anywhere`): they go to the tree and the search goes
    /// on. `2x + 2y = −9` with x ≤ 4 and y ≥ −2 moves a bound by one unit a pass without end.
    @Test func aRootPropagationEndedByItsWorkLimitKeepsWhatItFound() async {
        let inf = Self.inf
        let lp = Self.problem(
            c: [0, 0], xl: [-inf, -2], xu: [4, inf], integers: [0, 1], rows: [([(0, 2), (1, 2)], -9, -9)])
        let tree = Self.tree(lower: lp.xl, upper: lp.xu)
        let result = await BranchAndBound<Simplex>.propagateRoot(lp, tolerances: .default, into: tree)
        #expect(result == .limit)
        #expect(await tree.globalVersion == 2)
        // Every point of the relaxation's line x + y = −4.5 with x ≤ −3 and y ≥ −1 is kept:
        // the bounds found are the row's, rounded, and no tighter than a pass can give.
        let (lower, upper) = (await tree.globalLower, await tree.globalUpper)
        #expect(upper[0] <= -3 && upper[0] > -inf, "\(upper)")
        #expect(lower[1] >= -1 && lower[1] < inf, "\(lower)")
        #expect(lower[0] == -inf && upper[1] == inf)
    }

    // MARK: - TRE-01.4: reduced-cost fixing into the global bounds

    /// The root of a search on `lp` as a worker sees it: the root LP solved by the dual
    /// simplex, the tree with the problem's bounds, and the `TreeSearch` that holds the root's
    /// state. Nothing is presolved and no node exists.
    struct Rig<Engine: NodeLPStrategy> {
        let lp: CompiledLP
        let tree: SearchTree<Engine.State>
        let search: TreeSearch<Engine>
        let root: NodeLPResult<Engine.State>
        /// The root LP's objective, as the engine reported it.
        let objective: Double
    }

    struct RootNotOptimal: Error {}

    /// What the root's state carries as its checked bound.
    enum RootBound {
        /// As the search computes it: min(objective, the root LP's checked bound).
        case checked
        /// The reported objective, which is no bound (`N5_reported_rule_cuts_the_optimum`).
        case reportedObjective
        case none
    }

    static func rig(
        _ lp: CompiledLP, options: SearchOptions = on, objectiveStep: Double = 0, rootBound: RootBound = .checked
    ) async throws -> Rig<Simplex> {
        try await rig(lp, engine: Simplex(.dual), options: options, objectiveStep: objectiveStep, rootBound: rootBound)
    }

    static func rig<Engine: NodeLPStrategy>(
        _ lp: CompiledLP, engine: Engine, options: SearchOptions = on, objectiveStep: Double = 0,
        rootBound: RootBound = .checked
    ) async throws -> Rig<Engine> {
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, let d) = root.outcome else { throw RootNotOptimal() }
        let bound: Double?
        switch rootBound {
        case .checked: bound = root.dualBound.map { Swift.min(objective, $0) }
        case .reportedObjective: bound = objective
        case .none: bound = nil
        }
        let state = NodeState(
            state: root.state, objective: objective, reducedCosts: Array(d.prefix(lp.n)),
            values: Array(x.prefix(lp.n)), checkedBound: bound)
        let tree = SearchTree<Engine.State>(
            columns: lp.n, selection: .bestBound, deterministic: true, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: objectiveStep, started: Deadline.now, lower: lp.xl, upper: lp.xu)
        let search = TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .mostFractional, heuristics: .none,
            gap: Gap(), objectiveStep: objectiveStep, integrality: 1e-6, feasibility: 1e-7,
            nodeIterationLimit: 1_000, tree: tree, sink: EventSink(nil), deadline: .none, rootState: state,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1,
            options: options)
        return Rig(lp: lp, tree: tree, search: search, root: root, objective: objective)
    }

    /// A knapsack in the minimization form: 5 items of profit 10 and weight 3, 30 items of
    /// profit 1 and weight 1, capacity 10. The relaxation takes three of the first and a third
    /// of a fourth, 33⅓; against that critical item the 30 have the reduced cost 7/3 each. The
    /// optimum is 31: three of the first and one of the 30.
    static func knapsack() -> CompiledLP {
        let c = [Double](repeating: -10, count: 5) + [Double](repeating: -1, count: 30)
        let row = (0..<5).map { ($0, 3.0) } + (5..<35).map { ($0, 1.0) }
        return problem(
            c: c, xl: [Double](repeating: 0, count: 35), xu: [Double](repeating: 1, count: 35),
            integers: (0..<35).map { Int32($0) }, rows: [(row, -inf, 10)])
    }

    /// The optimum of `knapsack()`: three items of the first kind and the first of the 30.
    static var knapsackOptimum: [Double] {
        var point = [Double](repeating: 0, count: 35)
        for j in [0, 1, 2, 5] { point[j] = 1 }
        return point
    }

    /// Row TRE-01.4. On a knapsack with 30 items far worse than the critical one, the first
    /// incumbent raises `globalVersion` and fixes those 30 columns at 0. The incumbent itself
    /// has one of them at 1: it has the value of the cutoff's incumbent, not a better one, and
    /// is kept apart from the global bounds (`NodePropagation.lean`, `N1_minimum`).
    @Test func aBetterIncumbentTightensGlobalBounds() async throws {
        let lp = Self.knapsack()
        let rig = try await Self.rig(lp, objectiveStep: 1)
        let point = Self.knapsackOptimum
        #expect(IncumbentRule.admits(point, on: lp, feasibility: 1e-7))
        #expect(lp.internalObjective(at: point) == -31)
        #expect(await rig.tree.globalVersion == 0)

        await rig.search.offer(objective: -31, x: point, node: 0, source: "lp")
        #expect(await rig.tree.globalVersion == 30)
        let (lower, upper) = (await rig.tree.globalLower, await rig.tree.globalUpper)
        #expect(lower == [Double](repeating: 0, count: 35))
        #expect(Array(upper[..<5]) == [1, 1, 1, 1, 1])
        #expect(Array(upper[5...]) == [Double](repeating: 0, count: 30))
        // The incumbent stands outside the global bounds and is still the incumbent.
        #expect(point[5] > upper[5])
        #expect(await rig.tree.incumbent.x == point)
        #expect(await rig.tree.incumbent.objective == -31)
        // The snapshot says under which cutoff its bounds hold: the cutoff of the nodes.
        #expect(await rig.tree.globalBounds(ifNewerThan: -1)?.cutoff == rig.search.cutoff(for: -31))
        // An offer that does not improve fixes nothing more.
        await rig.search.offer(objective: -31, x: point, node: 0, source: "lp")
        #expect(await rig.tree.globalVersion == 30)
    }

    /// With the option off an incumbent tightens nothing.
    @Test func withTheOptionOffAnIncumbentTightensNothing() async throws {
        let rig = try await Self.rig(Self.knapsack(), options: .none, objectiveStep: 1)
        await rig.search.offer(objective: -31, x: Self.knapsackOptimum, node: 0, source: "lp")
        #expect(await rig.tree.incumbent.objective == -31)
        #expect(await rig.tree.globalVersion == 0)
        #expect(await rig.tree.globalBounds(ifNewerThan: -1)?.cutoff == Self.inf)
    }

    /// The rule is measured from the checked bound of the root LP, not from its reported
    /// objective (`N5_safe_rule` against `N5_reported_rule_cuts_the_optimum`). The model of
    /// §13.17 item 45 (c): min −1e-10·x + z, 0 ≤ x ≤ 1e9, z binary. The engine ends at x = 0
    /// with the objective 0, and the minimum is −0.1. Under the incumbent (0, 1) with 1 the
    /// point (1e9, 1) with 0.9 is worth having, and z stays free. The control shows what the
    /// reported objective does with the same call: z is fixed at 0 and the point is lost.
    @Test func theGlobalFixingStartsFromTheCheckedBound() async throws {
        let lp = Self.problem(
            c: [-1e-10, 1], xl: [0, 0], xu: [1e9, 1], integers: [1], rows: [([(0, 1), (1, 1)], -Self.inf, 2e9)])
        let rig = try await Self.rig(lp)
        #expect(abs(rig.objective) <= 1e-12)
        #expect((rig.search.rootState.checkedBound ?? 0) <= -0.1 + 1e-9, "\(String(describing: rig.search.rootState.checkedBound))")
        let better = [1e9, 1.0]
        #expect(lp.internalObjective(at: better) < rig.search.cutoff(for: 1))

        await rig.search.offer(objective: 1, x: [0, 1], node: 0, source: "lp")
        #expect(await rig.tree.incumbent.objective == 1)
        #expect(await rig.tree.globalUpper == [1e9, 1])
        #expect(await rig.tree.globalVersion == 0)

        let unsafe = try await Self.rig(lp, rootBound: .reportedObjective)
        await unsafe.search.offer(objective: 1, x: [0, 1], node: 0, source: "lp")
        #expect(await unsafe.tree.globalUpper == [1e9, 0])
    }

    /// A root without a checked bound (an engine that gives none; the last re-solve of the cut
    /// loop) gives the rule no number to start from, and the rule is skipped.
    @Test func withoutACheckedBoundNothingIsFixed() async throws {
        let rig = try await Self.rig(Self.knapsack(), objectiveStep: 1, rootBound: .none)
        await rig.search.offer(objective: -31, x: Self.knapsackOptimum, node: 0, source: "lp")
        #expect(await rig.tree.incumbent.objective == -31)
        #expect(await rig.tree.globalVersion == 0)
        #expect(rig.search.rootFixings(below: rig.search.cutoff(for: -31)).isEmpty)
    }

    /// Once the rule has written into the global bounds they hold only for points better than
    /// its cutoff, and the tree claims no more than that cutoff for what they shut out
    /// (`N6c_final_claim`; `+∞` would overclaim: `N6c_infinity_overclaims`). The tree here has
    /// no node, so its proven bound is the claim alone: the cutoff with the option on, the
    /// incumbent's objective without it.
    @Test func theTreeClaimsNoMoreThanTheCutoffOfTheFixing() async throws {
        let rig = try await Self.rig(Self.knapsack())
        await rig.search.offer(objective: -31, x: Self.knapsackOptimum, node: 0, source: "lp")
        #expect(await rig.tree.globalVersion == 30)
        #expect(await rig.tree.provenBound == rig.search.cutoff(for: -31))
        #expect(rig.search.cutoff(for: -31) < -31)

        let off = try await Self.rig(Self.knapsack(), options: .none)
        await off.search.offer(objective: -31, x: Self.knapsackOptimum, node: 0, source: "lp")
        #expect(await off.tree.provenBound == -31)
    }

    /// A bound of an integer column that is not whole is not fixed from: ⌊room⌋ added to it
    /// cuts off a point (`N4_fractional_bound_cuts_a_point`). min x over the integer column
    /// x in [0.5, 3]: the root ends at 0.5 with the reduced cost 1, and under a cutoff of 1.2
    /// the rule as the nodes apply it gives x ≤ 1, the floor of the sum. (Until 2026-12-23 it
    /// gave x ≤ 0.5, which loses x = 1 with the value 1.)
    @Test func aBoundThatIsNotWholeIsNotFixedFrom() async throws {
        let fractional = try await Self.rig(
            Self.problem(c: [1], xl: [0.5], xu: [3], integers: [0], rows: [([(0, 1)], -Self.inf, 10)]))
        var raw: [BoundChange] = []
        fractional.search.applyReducedCostFixing(
            fractional.search.rootState, into: &raw, cutoff: 1.2, skipping: nil)
        // Read again with the repair of the rule at the nodes; the old value was the defect:
        // [BoundChange(column: 0, lower: 0.5, upper: 0.5)].
        #expect(raw == [BoundChange(column: 0, lower: 0.5, upper: 1)])
        #expect(fractional.search.rootFixings(below: 1.2).isEmpty)
        // Control: from a whole bound the rule fixes.
        let whole = try await Self.rig(
            Self.problem(c: [1], xl: [0], xu: [3], integers: [0], rows: [([(0, 1)], -Self.inf, 10)]))
        #expect(whole.search.rootFixings(below: 0.7) == [BoundChange(column: 0, lower: 0, upper: 0)])
    }

    /// The whole search with the option on returns the optimum, whose point stands outside the
    /// global bounds of its own cutoff, and its bound is not above the optimum.
    @Test func theSearchReturnsAnIncumbentOutsideTheGlobalBounds() async throws {
        let lp = Self.knapsack()
        let off = try await BranchAndBound(deterministic: true).solve(lp, context: SolveContext())
        let with = try await BranchAndBound(search: Self.on, deterministic: true).solve(lp, context: SolveContext())
        #expect(off.status == .optimal && off.objectiveValue == -31)
        #expect(with.status == .optimal)
        #expect(with.objectiveValue == -31)
        #expect((with.primal ?? []).suffix(30).reduce(0, +) == 1)
        #expect((with.bound ?? Self.inf) <= -31 + 1e-9)
    }

    // MARK: - TRE-01.5: propagation at a node before its LP

    /// x and y binary with y ≥ x and x + y ≤ 1.5. Neither row gives a bound at the root. The
    /// branch x ≥ 1 gives y ≥ 1 by the first row, and the activity of the second is then 2.
    static func contradiction() -> CompiledLP {
        problem(
            c: [-1, -1], xl: [0, 0], xu: [1, 1], integers: [0, 1],
            rows: [([(0, -1), (1, 1)], 0, inf), ([(0, 1), (1, 1)], -inf, 1.5)])
    }

    /// x and y binary with y ≥ x alone: the branch x ≥ 1 has the point (1, 1).
    static func implication() -> CompiledLP {
        problem(c: [-1, -1], xl: [0, 0], xu: [1, 1], integers: [0, 1], rows: [([(0, -1), (1, 1)], 0, inf)])
    }

    /// The branch x ≥ 1 of a binary column 0.
    static let up = [BoundChange(column: 0, lower: 1, upper: 1)]

    static func node(_ changes: [BoundChange], id: Int = 1) -> Node<Basis> {
        Node(
            id: id, changes: changes, bound: -inf, depth: changes.isEmpty ? 0 : 1, estimate: 0, parentState: nil,
            branch: nil, attempt: 0)
    }

    /// Row TRE-01.5. On a model where the branch x ≥ 1 contradicts a row by activity, that
    /// child is closed with `lpIterations` unchanged and `nodesClosedByPropagation == 1`; the
    /// worker's engine has started no LP for it.
    @Test func aNodeInfeasibleByPropagationNeedsNoLP() async throws {
        let rig = try await Self.rig(Self.contradiction())
        let child = NodeDraft<Basis>(changes: Self.up, bound: -Self.inf, depth: 1, estimate: 0)
        let first = await rig.tree.begin(root: Self.node([], id: 0), children: [child], iterations: 0)
        var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
        await rig.search.workerLoop(&worker, first: first)
        let summary = await rig.tree.summary()
        #expect(summary.closeReason == .complete)
        #expect(summary.nodesProcessed == 2)
        #expect(summary.nodesClosedByPropagation == 1)
        #expect(summary.lpIterations == 0)
        #expect(worker.hotStarts + worker.coldStarts == 0)
        #expect(summary.incumbent.x == nil)

        // Control: without the option the same child goes to its LP.
        let off = try await Self.rig(Self.contradiction(), options: .none)
        let again = await off.tree.begin(root: Self.node([], id: 0), children: [child], iterations: 0)
        var other = off.search.engine.makeWorker(lp: off.lp, context: SolveContext())
        await off.search.workerLoop(&other, first: again)
        let plain = await off.tree.summary()
        #expect(plain.nodesProcessed == 2)
        #expect(plain.nodesClosedByPropagation == 0)
        #expect(other.hotStarts + other.coldStarts == 1)
    }

    /// What a node closed by propagation hands the tree (`NodePropagation.lean`, `N6c_hand_over`,
    /// `N6c_infinity_overclaims`): nothing where the global bounds hold for every point of the
    /// problem; the cutoff they were written under where they hold only below one: the node
    /// then proves "no point better than that cutoff here", as a node cut off by its LP bound.
    @Test func aNodeClosedByPropagationHandsOverTheCutoffOfTheGlobalBounds() async throws {
        var gate = WorkGate(deadline: .none)
        let rig = try await Self.rig(Self.contradiction())
        var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
        var scratch = WorkerScratch()
        let closed = try await rig.search.process(Self.node(Self.up), worker: &worker, gate: &gate, scratch: &scratch)
        #expect(closed.closedByPropagation)
        #expect(closed.children.isEmpty && closed.iterations == 0)
        #expect(closed.pruned == Self.inf)

        // y ≤ 0 is written under a cutoff of 7. The branch x ≥ 1 needs y ≥ 1.
        let under = try await Self.rig(Self.implication())
        #expect(await under.tree.tightenGlobal([BoundChange(column: 1, lower: 0, upper: 0)], below: 7) == 1)
        var second = under.search.engine.makeWorker(lp: under.lp, context: SolveContext())
        var fresh = WorkerScratch()
        let handed = try await under.search.process(Self.node(Self.up), worker: &second, gate: &gate, scratch: &fresh)
        #expect(handed.closedByPropagation)
        #expect(handed.children.isEmpty && handed.iterations == 0)
        #expect(handed.pruned == 7)
        #expect(second.hotStarts + second.coldStarts == 0)
    }

    /// A worker refreshes its propagator from the tree when the global bounds are newer than
    /// the ones it holds, and its bounds version follows. The node x ≥ 1 of y ≥ x is open
    /// until y ≤ 0 is written into the global bounds.
    @Test func aWorkerRefreshesItsBoundsFromTheTree() async throws {
        let rig = try await Self.rig(Self.implication())
        var scratch = WorkerScratch()
        #expect(scratch.boundsVersion == -1)
        #expect(await rig.search.propagationCloses(Self.up, scratch: &scratch) == false)
        #expect(scratch.boundsVersion == 0)
        #expect(scratch.boundsCutoff == Self.inf)

        await rig.tree.tightenGlobal([BoundChange(column: 1, lower: 0, upper: 0)], below: 7)
        #expect(await rig.search.propagationCloses(Self.up, scratch: &scratch))
        #expect(scratch.boundsVersion == 1)
        #expect(scratch.boundsCutoff == 7)
        // The root's own box is open under the new bounds, and the propagator is back at them:
        // y ≤ 0 as written, x ≤ 0 as the row gives it from there.
        #expect(await rig.search.propagationCloses([], scratch: &scratch) == false)
        #expect(scratch.propagator?.lower == [0, 0])
        #expect(scratch.propagator?.upper == [0, 0])
    }

    /// The propagator of a worker is reusable after a node, closed or not: every node finds
    /// the bounds of the base level, bit for bit, and the trail at its height.
    @Test func theWorkersPropagatorIsReusableAfterANode() async throws {
        let rig = try await Self.rig(Self.contradiction())
        let down = [BoundChange(column: 0, lower: 0, upper: 0)]
        var scratch = WorkerScratch()
        for changes in [Self.up, down, Self.up, [], Self.up, down] {
            var alone = WorkerScratch()
            let expected = await rig.search.propagationCloses(changes, scratch: &alone)
            #expect(await rig.search.propagationCloses(changes, scratch: &scratch) == expected, "\(changes)")
            #expect(expected == (changes == Self.up))
            #expect(scratch.propagator?.lower == rig.lp.xl)
            #expect(scratch.propagator?.upper == rig.lp.xu)
            #expect(scratch.propagator?.trail.count == 0)
            #expect(scratch.propagator?.queue.isEmpty == true)
        }
    }

    /// Bounds that pass each other in the global bounds leave no point worth having: every
    /// node is closed by its propagation, which is what ends the search then.
    @Test func crossedGlobalBoundsCloseEveryNode() async throws {
        let rig = try await Self.rig(Self.implication())
        await rig.tree.tightenGlobal([BoundChange(column: 1, lower: 1, upper: 1)], below: 7)
        await rig.tree.tightenGlobal([BoundChange(column: 1, lower: 0, upper: 0)], below: 5)
        var scratch = WorkerScratch()
        for changes in [[], Self.up, [BoundChange(column: 0, lower: 0, upper: 0)]] {
            #expect(await rig.search.propagationCloses(changes, scratch: &scratch), "\(changes)")
        }
        #expect(scratch.boundsCutoff == 5)
    }

    /// Everything a run reports, bit for bit, with the nodes that propagation closed.
    static func fingerprint(_ strategy: BranchAndBound<Simplex>, _ lp: CompiledLP, threads: Int) async throws -> [String] {
        var context = SolveContext()
        context.threads = threads
        let stream = context.makeEventStream()
        let analysis = try await strategy.solve(lp, context: context)
        var events: [String] = []
        for await event in stream {
            if case .finished(let status, _) = event { events.append("finished \(status)") } else { events.append("\(event)") }
        }
        func bits(_ value: Double?) -> String { value.map { String($0.bitPattern, radix: 16) } ?? "nil" }
        return [
            "status \(analysis.status)", "objective \(bits(analysis.objectiveValue))", "bound \(bits(analysis.bound))",
            "gap \(bits(analysis.gap))", "nodes \(analysis.nodesProcessed)", "open nodes \(analysis.nodesOpen)",
            "LP iterations \(analysis.lpIterations)", "closed by propagation \(analysis.nodesClosedByPropagation)",
            "primal \((analysis.primal ?? []).map { bits($0) })",
            "incumbent history \(analysis.incumbentHistory.map { bits($0.objective) + " node \($0.node) \($0.source)" })",
            "events \(events)",
        ]
    }

    /// A deterministic search stays one search with the option on: twenty runs over four
    /// thread counts report the same, to the bit and to the event.
    @Test func twentyRunsWithPropagationAreOneSearch() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 24, seed: 11, upper: 3)
        let strategy = BranchAndBound(search: Self.on, deterministic: true, seed: 7)
        let first = try await Self.fingerprint(strategy, lp, threads: 1)
        #expect(first[0] == "status optimal")
        for run in 1..<20 {
            let threads = [1, 2, 4, 8][run % 4]
            let other = try await Self.fingerprint(strategy, lp, threads: threads)
            #expect(other == first, "run \(run), \(threads) threads")
        }
        print("TRE-01 determinism model: \(first[4]), \(first[6]), \(first[7])")
    }

    /// Twelve small models, pure integer with whole data and mixed with fractional data: the
    /// search with the option on ends with the status and the objective of the search without
    /// it, and its bound is not on the wrong side of the better of the two. On the mixed
    /// models "the objective of the search without it" is meant within the default gap of
    /// 1e-4: two searches with different trees may keep different incumbents inside the gap
    /// (seen on "mixed 22": 531.6284533262129 without the option and 531.6464903610723 with
    /// it, 3.4e-5 apart). The pure integer models have an objective step and agree exactly.
    @Test func propagationKeepsTheOptimumOnSmallModels() async throws {
        var models: [(String, CompiledLP)] = []
        for seed in 1...8 {
            models.append(("integer \(seed)", InstanceGenerator.randomMILP(rows: 6, columns: 18, seed: UInt64(seed), upper: 2)))
        }
        for seed in 21...24 {
            models.append((
                "mixed \(seed)",
                InstanceGenerator.randomMILP(
                    rows: 6, columns: 18, seed: UInt64(seed), integerFraction: 0.6, upper: 3, integralData: false)
            ))
        }
        var nodes = (off: 0, on: 0), iterations = (off: 0, on: 0), closed = 0
        for (name, lp) in models {
            let off = try await BranchAndBound(deterministic: true).solve(lp, context: SolveContext())
            let with = try await BranchAndBound(search: Self.on, deterministic: true).solve(lp, context: SolveContext())
            #expect(off.status == .optimal, "\(name)")
            #expect(with.status == off.status, "\(name): \(with.status)")
            let (a, b) = (off.objectiveValue ?? .nan, with.objectiveValue ?? .nan)
            let agreement = name.hasPrefix("integer") ? 1e-9 : Gap().relative
            #expect(abs(a - b) <= agreement * max(1, abs(a)), "\(name): \(a) and \(b)")
            // The optimum is at least as good as both incumbents, and the bound of the search
            // with the option must not pass the better one. A maximization: the bound is an
            // upper one, and must not fall below it.
            let bound = with.bound ?? .nan
            let sign: Double = lp.sense == .maximize ? -1 : 1
            let better = Swift.min(sign * a, sign * b)
            #expect(sign * bound <= better + 1e-9 * max(1, abs(a)), "\(name): bound \(bound), incumbents \(a) and \(b)")
            #expect(off.nodesClosedByPropagation == 0)
            nodes.off += off.nodesProcessed
            nodes.on += with.nodesProcessed
            iterations.off += off.lpIterations
            iterations.on += with.lpIterations
            closed += with.nodesClosedByPropagation
        }
        print("TRE-01 small models: nodes \(nodes.off) off, \(nodes.on) on; LP iterations \(iterations.off) off, \(iterations.on) on; closed by propagation \(closed)")
    }

    // MARK: - TRE-01.6: what the propagation tightened goes to the LP and to the children

    /// x, y, w₁, w₂ binary and s continuous in [0, 1]: 0.4x + y ≤ 1, s − y ≤ 0.2,
    /// w₁ + w₂ ≤ 1.5; minimize −y − s − w₁ − w₂. In the branch x ≥ 1 the first row gives
    /// y ≤ 0.6, so y ≤ 0 for the integer column, and the second row then gives s ≤ 0.2. The
    /// LP of that node has w₁ + w₂ = 1.5 and branches on one of the two.
    static func chain() -> CompiledLP {
        problem(
            c: [0, -1, -1, -1, -1], xl: [0, 0, 0, 0, 0], xu: [1, 1, 1, 1, 1], integers: [0, 1, 3, 4],
            rows: [
                ([(0, 0.4), (1, 1)], -inf, 1), ([(2, 1), (1, -1)], -inf, 0.2), ([(3, 1), (4, 1)], -inf, 1.5),
            ])
    }

    /// Row TRE-01.6. Both children's `changes` hold the implied integer bound; an implied
    /// continuous bound is in neither, and the node's LP point respects it to 1e-9.
    @Test func integerTighteningsReachTheChildren() async throws {
        let rig = try await Self.rig(Self.chain())
        var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let expansion = try await rig.search.process(Self.node(Self.up), worker: &worker, gate: &gate, scratch: &scratch)
        #expect(expansion.closedByPropagation == false)
        #expect(expansion.children.count == 2)
        for child in expansion.children {
            #expect(child.changes.contains(BoundChange(column: 1, lower: 0, upper: 0)), "\(child.changes)")
            #expect(child.changes.contains(BoundChange(column: 0, lower: 1, upper: 1)), "\(child.changes)")
            #expect(child.changes.contains { $0.column == 2 } == false, "\(child.changes)")
            // Each child has branched on one of the two w.
            #expect(child.changes.contains { $0.column == 3 || $0.column == 4 }, "\(child.changes)")
            let point = child.parentState?.values ?? []
            #expect(point.count == 5)
            if point.count == 5 {
                #expect(point[2] <= 0.2 + 1e-9, "s = \(point[2])")
                #expect(point[1] == 0, "y = \(point[1])")
            }
        }
    }

    /// What the propagation of a node hands back: the integer bounds for the node's changes
    /// and the continuous ones for its LP, each only where it is tighter than the node's own.
    @Test func theTighteningsOfANodeAreSortedByKind() async throws {
        let rig = try await Self.rig(Self.chain())
        var scratch = WorkerScratch()
        let found = await rig.search.propagateNode(Self.up, scratch: &scratch)
        #expect(found?.integer == [BoundChange(column: 1, lower: 0, upper: 0)], "\(String(describing: found))")
        #expect(found?.continuous.count == 1)
        if let s = found?.continuous.first {
            #expect(s.column == 2 && s.lower == 0)
            // The propagator writes a derived bound of a continuous column outward by its
            // feasibility tolerance: 0.2 + 1e-7 here, measured 0.20000010000088833.
            #expect(s.upper >= 0.2 && s.upper <= 0.2 + 2e-7, "\(s.upper)")
        }
        // The node's own bound of x is not among them, and a node without changes has none.
        #expect(await rig.search.propagateNode([], scratch: &scratch) == NodeTightenings())
        // A closed node has none to give.
        let closed = try await Self.rig(Self.contradiction())
        var other = WorkerScratch()
        #expect(await closed.search.propagateNode(Self.up, scratch: &other) == nil)
    }

    /// A bound derived at a node is the node's (`NodePropagation.lean`,
    /// `N7_node_bound_is_not_global`): the tree's global bounds are as they were, and the
    /// sibling x ≤ 0, taken by the same worker afterwards, has y free and finds y = 1.
    @Test func aNodesTighteningsStayOutOfTheGlobalBounds() async throws {
        let rig = try await Self.rig(Self.chain())
        var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let first = try await rig.search.process(Self.node(Self.up), worker: &worker, gate: &gate, scratch: &scratch)
        #expect(first.children.allSatisfy { $0.changes.contains(BoundChange(column: 1, lower: 0, upper: 0)) })
        #expect(first.children.isEmpty == false)
        #expect(await rig.tree.globalVersion == 0)
        #expect(await rig.tree.globalUpper == rig.lp.xu)
        #expect(await rig.tree.globalLower == rig.lp.xl)

        let down = [BoundChange(column: 0, lower: 0, upper: 0)]
        #expect(await rig.search.propagateNode(down, scratch: &scratch) == NodeTightenings())
        let sibling = try await rig.search.process(Self.node(down, id: 2), worker: &worker, gate: &gate, scratch: &scratch)
        #expect(sibling.children.allSatisfy { $0.changes.contains { $0.column == 1 } == false })
        #expect(sibling.children.allSatisfy { ($0.parentState?.values[1] ?? 0) == 1 })
        #expect(sibling.children.isEmpty == false)
    }

    /// A node engine that keeps the bound changes of every node LP it is asked for: the dual
    /// simplex underneath.
    struct RecordingEngine: NodeLPStrategy {
        typealias State = Basis
        typealias Worker = SimplexEngine

        actor Log {
            private(set) var calls: [[BoundChange]] = []
            func add(_ changes: [BoundChange]) { calls.append(changes) }
        }

        let inner = Simplex(.dual)
        let log = Log()

        func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
            try await inner.solve(problem, context: context)
        }

        func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
            inner.makeWorker(lp: lp, context: context)
        }

        func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
            try await inner.solveRoot(&w, gate: &gate)
        }

        func solveNode(
            _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
            gate: inout WorkGate
        ) async throws -> NodeLPResult<Basis> {
            await log.add(changes)
            return try await inner.solveNode(
                &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        }

        func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
            inner.rootAnalysis(result, worker: worker)
        }
    }

    /// The tightened bound of a continuous column goes to this node's LP call, with the
    /// integer ones and the node's own, and to no child (`N6d_child_inherits`,
    /// `N6e_continuous_for_this_lp`). Without the option the LP gets the node's changes alone.
    @Test func theNodesLPTakesTheContinuousBounds() async throws {
        let engine = RecordingEngine()
        let rig = try await Self.rig(Self.chain(), engine: engine)
        var worker = engine.makeWorker(lp: rig.lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let expansion = try await rig.search.process(Self.node(Self.up), worker: &worker, gate: &gate, scratch: &scratch)
        let calls = await engine.log.calls
        #expect(calls.count == 1)
        let given = calls.first ?? []
        #expect(given.count == 3, "\(given)")
        #expect(given.contains(BoundChange(column: 0, lower: 1, upper: 1)))
        #expect(given.contains(BoundChange(column: 1, lower: 0, upper: 0)))
        let s = given.first { $0.column == 2 }
        #expect(s?.lower == 0)
        // Outward by the propagator's feasibility tolerance, as in the test above.
        #expect((s?.upper ?? 1) >= 0.2 && (s?.upper ?? 1) <= 0.2 + 2e-7, "\(given)")
        #expect(expansion.children.count == 2)
        #expect(expansion.children.allSatisfy { $0.changes.contains { $0.column == 2 } == false })

        let plain = RecordingEngine()
        let off = try await Self.rig(Self.chain(), engine: plain, options: .none)
        var second = plain.makeWorker(lp: off.lp, context: SolveContext())
        var fresh = WorkerScratch()
        _ = try await off.search.process(Self.node(Self.up), worker: &second, gate: &gate, scratch: &fresh)
        #expect(await plain.log.calls == [Self.up])
    }

    /// Bounds of a continuous column that pass each other within the propagator's tolerance
    /// are not given to the LP, which would call them infeasible: [0.30000000000000004, 0.3]
    /// is no crossing for the propagator. The node's LP then runs on the node's own bounds
    /// and finds its point. A crossing beyond the tolerance closes the node.
    @Test func continuousBoundsThatPassEachOtherAreNotGivenToTheLP() async throws {
        // min s over s in [0, 1] continuous and b binary, with a row that never binds.
        let lp = Self.problem(
            c: [1, 0], xl: [0, 0], xu: [1, 1], integers: [1], rows: [([(0, 1), (1, 1)], -Self.inf, 5)])
        let rig = try await Self.rig(lp)
        await rig.tree.tightenGlobal(column: 0, lower: -Self.inf, upper: 0.3)
        var scratch = WorkerScratch()
        // Inside the global bound: the node's LP gets the intersection.
        let inside = await rig.search.propagateNode([BoundChange(column: 0, lower: 0.2, upper: 1)], scratch: &scratch)
        #expect(inside?.continuous == [BoundChange(column: 0, lower: 0.2, upper: 0.3)])
        #expect(inside?.integer == [])
        // One step of the last place past it: open, and nothing for the LP.
        let touching = [BoundChange(column: 0, lower: 0.30000000000000004, upper: 1)]
        #expect(await rig.search.propagateNode(touching, scratch: &scratch) == NodeTightenings())
        var worker = rig.search.engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let expansion = try await rig.search.process(Self.node(touching), worker: &worker, gate: &gate, scratch: &scratch)
        #expect(expansion.closedByPropagation == false)
        #expect(await rig.tree.incumbent.x == [0.30000000000000004, 0])
        // Past the tolerance: closed.
        #expect(await rig.search.propagateNode([BoundChange(column: 0, lower: 0.4, upper: 1)], scratch: &scratch) == nil)
    }

    // MARK: - TRE-01.7: propagation keeps the optimum

    /// Model k (k = 1, 2, …) of the family of row TRE-01.7, "100 small MILPs (debug 25)": the
    /// two shapes this suite compares since step 5, in its proportion of two to one, from
    /// `InstanceGenerator.randomMILP` with the seed k, 6 rows and 18 columns. Every third
    /// model (k = 3, 6, …) is mixed: each column integer with probability 0.6, in [0, 3],
    /// with fractional data. The others are pure integer in [0, 2] with whole data. All are
    /// maximizations with the point 0.
    static func smallMILP(_ k: Int) -> (mixed: Bool, lp: CompiledLP) {
        if k % 3 == 0 {
            let lp = InstanceGenerator.randomMILP(
                rows: 6, columns: 18, seed: UInt64(k), integerFraction: 0.6, upper: 3, integralData: false)
            return (true, lp)
        }
        return (false, InstanceGenerator.randomMILP(rows: 6, columns: 18, seed: UInt64(k), upper: 2))
    }

    /// What the two deterministic searches of one model reported: `off` with `.none`, `on`
    /// with the options handed in, everything else the default.
    struct Outcome: Sendable {
        var model: Int
        var mixed: Bool
        var maximize: Bool
        var status: (off: SolveStatus, on: SolveStatus)
        var objective: (off: Double, on: Double)
        var bound: (off: Double, on: Double)
        var nodes: (off: Int, on: Int)
        /// The nodes whose LP was solved: the nodes processed less those closed by propagation.
        var nodeLPs: (off: Int, on: Int)
        var iterations: (off: Int, on: Int)
        var closed: Int
    }

    static func outcomes(_ models: ClosedRange<Int>, with options: SearchOptions) async throws -> [Outcome] {
        var result: [Outcome] = []
        for k in models {
            let (mixed, lp) = smallMILP(k)
            let off = try await BranchAndBound(search: .none, deterministic: true).solve(lp, context: SolveContext())
            let on = try await BranchAndBound(search: options, deterministic: true).solve(lp, context: SolveContext())
            result.append(
                Outcome(
                    model: k, mixed: mixed, maximize: lp.sense == .maximize, status: (off.status, on.status),
                    objective: (off.objectiveValue ?? .nan, on.objectiveValue ?? .nan),
                    bound: (off.bound ?? .nan, on.bound ?? .nan), nodes: (off.nodesProcessed, on.nodesProcessed),
                    nodeLPs: (
                        off.nodesProcessed - off.nodesClosedByPropagation, on.nodesProcessed - on.nodesClosedByPropagation
                    ), iterations: (off.lpIterations, on.lpIterations), closed: on.nodesClosedByPropagation))
        }
        return result
    }

    /// The sums of the row over the given models, as the line the tests print.
    static func sums(_ outcomes: [Outcome]) -> (nodeLPs: (off: Int, on: Int), iterations: (off: Int, on: Int), line: String) {
        var nodes = (off: 0, on: 0), nodeLPs = (off: 0, on: 0), iterations = (off: 0, on: 0), closed = 0
        for o in outcomes {
            nodes.off += o.nodes.off
            nodes.on += o.nodes.on
            nodeLPs.off += o.nodeLPs.off
            nodeLPs.on += o.nodeLPs.on
            iterations.off += o.iterations.off
            iterations.on += o.iterations.on
            closed += o.closed
        }
        let line =
            "\(outcomes.count) models: node LPs \(nodeLPs.off) off, \(nodeLPs.on) on; nodes \(nodes.off) off, \(nodes.on) on; "
            + "LP iterations \(iterations.off) off, \(iterations.on) on; closed by propagation \(closed)"
        return (nodeLPs, iterations, line)
    }

    /// The models on which twenty deterministic runs with the options, over 1, 2, 4 and 8
    /// threads, do not all report the same, to the bit and to the event (`fingerprint`: the
    /// status with its message, objective, bound, gap, nodes, open nodes, LP iterations, nodes
    /// closed by propagation, the point, the incumbent history, the events).
    static func modelsWhoseTwentyRunsDiffer(_ models: ClosedRange<Int>, with options: SearchOptions) async throws -> [Int] {
        var differing: [Int] = []
        for k in models {
            let lp = smallMILP(k).lp
            let strategy = BranchAndBound(search: options, deterministic: true)
            let first = try await fingerprint(strategy, lp, threads: 1)
            for run in 1..<20 {
                let other = try await fingerprint(strategy, lp, threads: [1, 2, 4, 8][run % 4])
                if other != first {
                    differing.append(k)
                    break
                }
            }
        }
        return differing
    }

    /// The models of the family on which the search with the option on ends
    /// `.numericalFailure` where the search without it is `.optimal`: finding F1 of step 6
    /// (the continuous bounds handed to the node's LP; models 27 and 57 are F1's seeds 27 and
    /// 57, the same two problems), measured on models 1 to 100 in debug. A model that joins
    /// or leaves this list turns `propagationKeepsTheOptimum` red. Both are outside the 25
    /// models of a debug run.
    static let numericalFailuresMeasured: [Int] = [27, 57]

    /// The models of the twenty runs: the whole family in release, the first twelve (eight
    /// integer, four mixed) in debug, where twenty runs of all 25 took 90 s on a loaded machine.
    static func twentyRunModels(of models: ClosedRange<Int>) -> ClosedRange<Int> {
        #if DEBUG
        return models.lowerBound...Swift.min(models.upperBound, 12)
        #else
        return models
        #endif
    }

    /// Row TRE-01.7, in the one form in which it holds: on 100 small MILPs (debug 25), each
    /// searched deterministic with `SearchOptions(nodePropagation: true)` and with `.none`,
    /// everything else the default.
    ///
    /// - The option never changes one definite answer into another: where the search with it
    ///   answers at all, it has the status of the search without it and, both optimal, the
    ///   same objective to 1e-9 of max(1, |objective|). The default gap is 1e-4, so two
    ///   searches of a mixed model may keep different incumbents inside it (step 6 met that
    ///   on another model); on this family none does, and the row's 1e-9 is asked as worded.
    ///   Beside it, neither search's bound is past the better of the two incumbents.
    /// - **Where the row does not hold (finding F1):** on the models of
    ///   `numericalFailuresMeasured`, and on no other, the search with the option ends
    ///   `.numericalFailure`. The row as worded is the failing test
    ///   `NodePropagationFindingTests/propagationKeepsTheOptimumOnTheWholeFamilyAsTheRowSays`.
    /// - Over the models solved both ways, the node LPs with the option are at most 1.05
    ///   times those without (the nodes whose LP was solved; the LP iterations are held to
    ///   the same line), and at least one node is closed by propagation.
    /// - Twenty runs with the option on, over 1, 2, 4 and 8 threads, are identical to the bit
    ///   and to the event on every model of `twentyRunModels`, the models of F1 among them
    ///   in release.
    @Test func propagationKeepsTheOptimum() async throws {
        #if DEBUG
        let models = 1...25
        #else
        let models = 1...100
        #endif
        let options = Self.on
        let outcomes = try await Self.outcomes(models, with: options)
        var failed: [Int] = [], solvedBothWays: [Outcome] = []
        for o in outcomes {
            #expect(o.status.off == .optimal, "model \(o.model): \(o.status.off) without the option")
            if case .numericalFailure = o.status.on, o.status.off == .optimal {
                failed.append(o.model)
                continue
            }
            #expect(o.status.on == o.status.off, "model \(o.model): \(o.status.on) with, \(o.status.off) without")
            guard o.status.on == .optimal, o.status.off == .optimal else { continue }
            solvedBothWays.append(o)
            let (a, b) = (o.objective.off, o.objective.on)
            let scale = max(1, abs(a))
            #expect(abs(a - b) <= 1e-9 * scale, "model \(o.model)\(o.mixed ? ", mixed" : ""): \(a) without, \(b) with")
            // The optimum is at least as good as both incumbents: no bound may pass the better
            // one. A maximization: the bound is an upper one and must not fall below it.
            let sign: Double = o.maximize ? -1 : 1
            let better = min(sign * a, sign * b)
            #expect(sign * o.bound.on <= better + 1e-9 * scale, "model \(o.model): bound \(o.bound.on) with, incumbents \(a), \(b)")
            #expect(sign * o.bound.off <= better + 1e-9 * scale, "model \(o.model): bound \(o.bound.off) without, incumbents \(a), \(b)")
        }
        #expect(failed == Self.numericalFailuresMeasured.filter { models.contains($0) })

        let sums = Self.sums(solvedBothWays)
        #expect(Double(sums.nodeLPs.on) <= 1.05 * Double(sums.nodeLPs.off))
        #expect(Double(sums.iterations.on) <= 1.05 * Double(sums.iterations.off))
        #expect(solvedBothWays.reduce(0) { $0 + $1.closed } > 0)

        let runs = Self.twentyRunModels(of: models)
        let differing = try await Self.modelsWhoseTwentyRunsDiffer(runs, with: options)
        #expect(differing == [])
        print("TRE-01.7 solved both ways, \(sums.line)")
        print("TRE-01.7 numerical failure with the option on: \(failed); twenty runs on models \(runs) differ on: \(differing)")
    }
}
