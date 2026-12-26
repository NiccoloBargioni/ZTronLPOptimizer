// The cut loop's linear programs (specification v0.2 §6.3, §6.4): the problem with a round's
// cuts as rows, the basis it is solved again from, that solve, and the loop itself.

import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex

extension Basis {
    /// The basis of the problem with `k` more rows, from this basis of the problem without
    /// them (§6.4): the logicals of the new rows follow the columns there were, all basic, and
    /// nothing else changes.
    ///
    /// **What it is good for**, in exact arithmetic (`verification/lean/ExtendedBasis.lean`),
    /// whatever the new rows are: it is a basis when this one is (`E1`); the row duals of this
    /// basis with a 0 for each new row are its duals, and they give every old column the
    /// reduced cost it had (`E2`), so a dual feasible basis stays dual feasible (`E3`); its
    /// point is the point there was (`E4`). What it can miss are the bounds of the new rows
    /// alone, which is where the dual simplex starts from.
    ///
    /// - Precondition: `k ≥ 0`, or the process stops. `self` has the `n + m` statuses of the problem without the rows:
    ///   the new logicals are numbered from there.
    func extended(byRows k: Int) -> Basis {
        let columns = status.count
        return Basis(
            status: status + [BasisStatus](repeating: .basic, count: k),
            basic: basic + (0..<k).map { Int32(columns + $0) })
    }
}

/// What the cut loop (§6.3) does to the LP in a round: rows in (`augmented`), a solve from the
/// basis at hand (`resolve`) and the bound that solve gives (`bound`).
enum CutLoop {
    /// `lp` with one row for each cut, in the order given, under the rows it has (§6.4): the
    /// cut `Σ aⱼ·xⱼ ≥ lower` is the row `lower ≤ Σ aⱼ·xⱼ ≤ +∞`. `lp` is not changed.
    ///
    /// - Parameter firstName: the number in the name of the first cut's row, `cut<firstName>`;
    ///   the others count on from it. A loop that appends in several rounds hands in one more
    ///   than the cuts it has appended, or two rows have one name.
    /// - Precondition: what `Cut.clean` leaves of a cut: columns of `lp`, finite coefficients, a
    ///   right-hand side that is neither NaN nor +∞. Anything else stops the process in
    ///   `appendingRows`. `lp` is the problem as compiled, not a scaled copy of it.
    static func augmented(_ lp: CompiledLP, with cuts: [Cut], firstName: Int) -> CompiledLP {
        lp.appendingRows(
            cuts.map { (columns: $0.columns, coefficients: $0.coefficients, lower: $0.lower, upper: .infinity) },
            names: cuts.indices.map { "cut\(firstName + $0)" })
    }

    /// The iterations one re-solve of the loop may take on `m` rows and `n` columns (§6.3):
    /// `resolveNodeBudgets` times the budget of a node LP of the search, which is
    /// max(1,000, 10·(m + n)) (`BranchAndBound.search`).
    static func resolveBudget(m: Int, n: Int) -> Int {
        resolveNodeBudgets * Swift.max(1_000, 10 * (m + n))
    }

    /// How many node budgets one re-solve has (§6.3).
    static let resolveNodeBudgets = BranchAndBoundConstants.resolveNodeBudgets

    /// How far the box of `bound` reaches, in multiples of the point (§6.3).
    static let boundBox = BranchAndBoundConstants.boundBox

    /// A lower bound on the optimum of `lp`, in its minimization form, from the row multipliers
    /// `y` and the point `x` of a solve that ended optimal (§6.3). `nil` where the numbers give
    /// none: one that is not finite, or not one for each row and column.
    ///
    /// It is `CompiledLP.dualBound(y:near:missing:)`, which leaves no term out: a row's
    /// multiplier that leans on a side the row does not have is 0, and a column's bound that is
    /// missing is read as `boundBox` times the point, or times 1 where the point is nearer to 0.
    /// The bounds that the rows imply are read for the nodes of the search and not here.
    ///
    /// **What it stands on:** some optimal solution lies in the box (`L4`). Nothing here
    /// proves that, and without one the bound can be above the optimum (`L6`): on 3 of 4,831
    /// LPs of wide scale, by 5e-5 of it at worst, where the engine ends at a point that is
    /// optimal within its tolerance and the optimum is farther out than the box
    /// (`CutReviewFindingTests`, "outside the box"; §13.17, item 44 (a)).
    static func bound(on lp: CompiledLP, y: [Double], near x: [Double]) -> Double? {
        lp.dualBound(y: y, near: x, missing: MissingColumnBounds(reach: boundBox))
    }

    /// Solves `lp`, a problem to which rows were appended, by the dual simplex from a basis of
    /// the problem before them (§6.3).
    ///
    /// The start is `basis.extended(byRows:)`. In exact arithmetic it is dual feasible when
    /// `basis` is (`E3`). The engine scales `lp` anew, so within its tolerance the start can
    /// miss that (27 of 679 on LPs of wide scale); it then begins with a phase 1. The engine is
    /// `Simplex(.dual, presolve: false)` whatever engine the search uses: the basis it ends on
    /// and its point are then of `lp` as given, which is what the separators read and the next
    /// round starts from.
    ///
    /// **Every way the run ends comes back as the outcome's `status`**, and the caller decides:
    /// `.optimal`; `.infeasible` (the engine has checked its proof), and then the integer
    /// problem is infeasible too, the rows being cuts; `.iterationLimit` at the budget;
    /// `.numericalFailure`; `.unbounded`, which a problem that was bounded before the rows
    /// cannot be. **A stop is thrown**: a cancellation, a raised stop flag or the deadline
    /// leaves as the `StopSignal` the gate gave, so that the loop ends on it as it does on one
    /// of its own checks; the count of the run's iterations is lost with the outcome. The one
    /// other error is the engine's `SolverError.internalInconsistency`, a defect of the package.
    ///
    /// **What the numbers of an optimal outcome are good for.** It has had neither the second
    /// look at tighter tolerances nor the solve on the problem before scaling that end a whole
    /// solve (`Simplex.solve`). Measured on LPs of wide scale after the step was built
    /// (`CutReviewFindingTests`, group CUT-11):
    /// - `x` meets `lp` within the engine's tolerances on its scaled copy, which can be loose on
    ///   `lp`: the worst row of 791 re-solves missed by 9.7, 1.6e-3 of its largest term. It is a
    ///   point to separate, not one to accept.
    /// - `objective` is that of the basis, up to 1e-8 (relative) off, and no bound.
    /// - `dualBound` is the bound to use, and is not the engine's: it is `bound(on:y:near:)` of
    ///   the run's multipliers and point. An outcome that is not optimal has none, whatever
    ///   the engine gave: the box is laid around an optimal point.
    ///
    /// - Parameters:
    ///   - basis: a basis of `lp` without its last k rows, k ≥ 0; its count of statuses,
    ///     `n + m` of that problem, says what k is. A basis of some other problem with no more
    ///     statuses is not noticed: the run then starts from an arbitrary basis.
    ///   - iterationLimit: `nil` for `resolveBudget(m:n:)` of `lp`.
    /// - Precondition: `basis` has no more statuses than `lp` has columns and rows.
    static func resolve(
        lp: CompiledLP, from basis: Basis, context: SolveContext, iterationLimit: Int? = nil,
        gate: inout WorkGate
    ) async throws -> SimplexOutcome {
        let appended = lp.n + lp.m - basis.status.count
        precondition(
            appended >= 0,
            "CutLoop: the basis has \(basis.status.count) statuses, the problem \(lp.n) + \(lp.m) columns")
        var engine = Simplex(.dual, presolve: false).makeEngine(for: lp, context: context)
        var outcome = try await engine.run(
            method: .dual, warmStart: .basis(basis.extended(byRows: appended)), cutoff: nil,
            iterationLimit: iterationLimit ?? resolveBudget(m: lp.m, n: lp.n), gate: &gate)
        if case .stopped(let signal) = outcome.status { throw signal }
        outcome.dualBound = outcome.status == .optimal ? bound(on: lp, y: outcome.y, near: outcome.x) : nil
        return outcome
    }
}

/// What `CutLoop.runCutLoop` hands back (§6.3): the LP with the cuts of the rounds that
/// finished, without those that are slack at the end (§6.4), the point of the last re-solve
/// and what is left of its basis. `lp`, `basis` and `cuts` always belong together; `x` is the
/// point of `basis` on `lp` as far as `CutLoop.droppingSlackCuts` says. Under
/// `Cuts.AfterDropping.solvedAgain` a loop that lost a cut hands back the point, the basis,
/// `objective` and `reducedCosts` of one more solve, that of `lp` itself (`CutLoop.solvedAgain`):
/// `x` is then that solve's point, and a cut of `lp` can be slack at `basis`, since the cuts are
/// not dropped a second time.
struct CutLoopResult: Sendable {
    /// The problem handed in with one row for each of `cuts` under its own rows.
    var lp: CompiledLP
    /// The point of the last re-solve, which had every cut of the rounds; with no round, the
    /// point handed in. In exact arithmetic it is the point of `basis` on `lp` and optimal
    /// there (`D4` and `D5` of `verification/lean/DroppedCuts.lean`); `CutLoop.droppingSlackCuts`
    /// says what that leaves out. Where `infeasible`, the point the last run ended on, which is
    /// no solution of anything. Under `Cuts.AfterDropping.solvedAgain`, where a cut went and the
    /// solve after it ended optimal: the point of that solve, which is optimal for `lp` within
    /// the engine's tolerances on its scaled copy and no more (`CutLoop.resolve` says what the
    /// point of a re-solve is good for).
    var x: [Double]
    /// A basis of `lp`, cut rows included: what the next solve of `lp` starts from.
    var basis: Basis
    /// A lower bound on the optimum of the LP with every cut of the rounds, in its minimization
    /// form, and so on the integer optimum: the largest of the bound handed in and those of the
    /// rounds. It is as good as they are: `CutLoop.bound` says what the bound of a round stands
    /// on. Of `lp`, which has lost the slack cuts, it is a lower bound in exact arithmetic
    /// (`D5b` of `verification/lean/DroppedCuts.lean`); `CutLoop.droppingSlackCuts` says what
    /// that leaves out.
    var bound: Double
    /// The cuts that are rows of `lp`, in the order of the rows: `cuts[k]` is the row
    /// `lp.m − cuts.count + k`.
    var cuts: [Cut]
    /// What the loop did, as the analysis of the search reports it.
    var summary: CutSummary
    /// `true` when the engine has proved, within its tolerances, that the LP with the last
    /// round's cuts has no point. The cuts hold at every integer point, so the integer problem
    /// has none either. `lp` is that LP.
    var infeasible: Bool
    /// The objective at the point `x`, in the minimization form, as the engine gave it; `nil`
    /// when no round finished. It is no bound (`bound` is). The search takes it as the
    /// objective of the tree's root (§6.8). By default it is the number of the last re-solve,
    /// for the LP with every cut. Under `Cuts.AfterDropping.solvedAgain`, where a cut went and
    /// the solve after it ended optimal, it is that solve's number, for `lp`.
    var objective: Double? = nil
    /// The reduced costs for the columns of `lp`: its n structural columns, then the logicals
    /// of its rows, cut rows included; `nil` when no round finished. By default they are those
    /// of the last re-solve, which had every cut of the rounds: `CutLoop.droppingSlackCuts`
    /// takes out the entries of the logicals that go; the others are the reduced costs of the
    /// smaller LP at `basis` in exact arithmetic, the multiplier of a row with a basic logical
    /// being 0 (`D2` of `verification/lean/DroppedCuts.lean`). Under
    /// `Cuts.AfterDropping.solvedAgain`, where a cut went and the solve after it ended optimal,
    /// they are that solve's, of `lp` at `basis`. Where `infeasible`, `objective` and these are
    /// of a run that ended without a point, and say nothing.
    var reducedCosts: [Double]? = nil
    /// `bound` as it stood after each round that finished, in their order: never decreasing,
    /// and its last entry is `bound`. A round that ends infeasible has an entry too, the bound
    /// of the round before. The search reports the rounds that raised it (§6.8).
    var roundBounds: [Double] = []
}

extension CutLoop {
    /// The passes over the matrix that the propagation before the first round may take.
    static let propagationPasses = BranchAndBoundConstants.cutPropagationPasses
    /// A round is stalled when it moves the bound by less than this, relative to the bound
    /// with a floor of 1 (§6.3).
    static let stallTolerance = BranchAndBoundConstants.cutStallTolerance
    /// This many stalled rounds in a row end the loop (§6.3).
    static let stalledRounds = BranchAndBoundConstants.cutStalledRounds

    /// What the separators of one round found: the cuts, in an order that is the same on every
    /// run, and the refusal of every tableau row that gave none.
    typealias Separation = (cuts: [Cut], refused: [GomoryCuts.Refusal])

    /// Column bounds for the Gomory separator: those that the rows of `lp` imply at its integer
    /// points (§6.5 step 2), from one run of the propagator.
    ///
    /// They hold at every integer point of `lp`, not at every point of its relaxation, and so at
    /// every integer point of `lp` with cuts as rows: one set does for all the rounds (`C2` of
    /// `verification/lean/CutLoopRounds.lean`). The problem's own bounds come back where the
    /// propagator finds the rows contradictory, since that is not for a separator to conclude, and
    /// for a single column whose propagated bounds cross. (§8.2 leaves a continuous column
    /// crossed within its allowance, and `GomoryCuts` refuses every row with a crossed column.)
    static func propagatedBounds(of lp: CompiledLP, tolerances: Tolerances) -> (lower: [Double], upper: [Double]) {
        var propagator = LinearPropagator(lp, tolerances: tolerances)
        if case .infeasible = propagator.propagate(workLimit: propagationPasses * lp.nnz) { return (lp.xl, lp.xu) }
        var (lower, upper) = (propagator.lower, propagator.upper)
        for j in lower.indices where lower[j] > upper[j] { (lower[j], upper[j]) = (lp.xl[j], lp.xu[j]) }
        return (lower, upper)
    }

    /// The cuts of the families that `options` switches on, at the point `x` of `basis` on `lp`:
    /// the Gomory cuts first, then the covers, then the mixed-integer rounding cuts (§6.10; row
    /// CUT-22.2), then the clique cuts (§6.11; row CUT-23.5).
    ///
    /// The clique cuts are `CliqueCuts.cliqueCuts` with `options.maxCutsPerRound` as the most
    /// cuts it returns, each cleaned like every cut (§6.7: `Cut.clean` against `lp` with
    /// `options.minEfficacy`, which sets its efficacy and does not relax the family). They are
    /// read from `cliques`, a clique table in the column indices of `lp` that is valid for its
    /// mixed-integer points; with none handed in, from the table of the rows of `lp` as it
    /// stands (`rowCliques(of:)`), built for this call. With `clique` off no table is built
    /// and `cliques` is not read. A clique that gives no cut is not counted.
    ///
    /// The mixed-integer rounding cuts are `MIRCuts.mirCuts` with `options.maxCutsPerRound` as
    /// the most start rows it tries (§6.10: "per round at most `maxCutsPerRound` starting rows")
    /// and `options.minEfficacy` for its cleaning. They read the rows of `lp` as it stands, so
    /// from the second round on the cuts of the rounds before are rows to start from and rows to
    /// add like any other. They are cut for exact points: what a point admitted with
    /// `tolerances` can miss one by is in `MIRCuts.mirCut` (specification v0.2 §13.17, item 50
    /// (a)), and nothing of `tolerances` reaches them. A row that gives no such cut is not
    /// counted: `refused` has the Gomory rows alone.
    ///
    /// - Parameter propagated: `propagatedBounds` of the problem before any cut; read by the
    ///   Gomory separator alone. The covers and the mixed-integer rounding cuts are cut with the
    ///   bounds of `lp`.
    static func separate(
        lp: CompiledLP, x: [Double], basis: Basis, propagated: (lower: [Double], upper: [Double])?, options: Cuts,
        tolerances: Tolerances, cliques: CliqueTable? = nil
    ) -> Separation {
        var gate = WorkGate(deadline: .none)
        return separate(
            lp: lp, x: x, basis: basis, propagated: propagated, options: options, tolerances: tolerances,
            gate: &gate, cliques: cliques)
    }

    /// `separate` under a gate (row CUT-16.1): a stop that the gate reports ends the separation
    /// of the family that is running, with the cuts found so far, and no family after it is
    /// tried. The loop's next check throws the stop.
    static func separate(
        lp: CompiledLP, x: [Double], basis: Basis, propagated: (lower: [Double], upper: [Double])?, options: Cuts,
        tolerances: Tolerances, gate: inout WorkGate, cliques: CliqueTable? = nil
    ) -> Separation {
        var found: Separation = ([], [])
        if options.isOn(.gomory) {
            let bounds = GomoryCuts.bounds(of: lp, lower: propagated?.lower, upper: propagated?.upper)
            found = GomoryCuts.gomoryCuts(
                lp: lp, basis: basis, x: x, bounds: bounds, limit: options.maxCutsPerRound,
                minEfficacy: options.minEfficacy, gate: &gate)
        }
        if options.isOn(.knapsackCover), gate.pendingStop == nil {
            found.cuts += KnapsackCoverCuts.coverCuts(
                lp: lp, x: x, feasibility: tolerances.primalFeasibility, minEfficacy: options.minEfficacy,
                gate: &gate)
        }
        if options.isOn(.mir), gate.pendingStop == nil {
            found.cuts += MIRCuts.mirCuts(
                lp: lp, x: x, limit: options.maxCutsPerRound, minEfficacy: options.minEfficacy, gate: &gate)
        }
        if options.isOn(.clique), gate.pendingStop == nil {
            let table = cliques ?? rowCliques(of: lp)
            for cut in CliqueCuts.cliqueCuts(lp: lp, x: x, table: table, limit: options.maxCutsPerRound) {
                if let kept = cut.clean(against: lp, minEfficacy: options.minEfficacy, at: x) { found.cuts.append(kept) }
            }
        }
        return found
    }

    /// The clique table of the rows of `lp` (`CliqueTable.addRows(of:)`): what the loop reads
    /// its clique cuts from where no table is handed in (row CUT-23.5). Its literals are on
    /// columns that are binary in `lp`, and each clique is a row of `lp`, so it is valid for
    /// `lp` and for `lp` with cuts as rows.
    static func rowCliques(of lp: CompiledLP) -> CliqueTable {
        var table = CliqueTable()
        table.addRows(of: lp)
        return table
    }

    /// The cut loop of §6.3: rounds of separation, selection (`CutPool`) and a re-solve on the
    /// LP with the chosen cuts as rows, from an optimal basis of `lp`.
    ///
    /// **When it ends**: no cut is chosen; `options.maxRounds` rounds have run; the bound has
    /// moved by less than `stallTolerance`·max(1, |bound|) in each of the last `stalledRounds`
    /// rounds, |bound| being the bound after the round; the LP with the cuts is infeasible; a
    /// re-solve does not end optimal; or a stop. A bound handed in that no round gets above
    /// counts as one that does not move.
    ///
    /// **What comes back.** The last round that finished, without its slack cuts. A re-solve
    /// that uses up its budget, or that the simplex gives up on, leaves the LP, the point, the
    /// basis, the bound and the cuts of the round before: the cuts that made that LP are not in
    /// the result. A round that ends infeasible did finish: it is counted, its cuts are in
    /// `lp`, and `infeasible` says so.
    ///
    /// **The slack cuts are dropped once, after the last round** (§6.4, `droppingSlackCuts`):
    /// a cut whose logical is basic in the basis the loop ends on is taken out of `lp`, `cuts`
    /// and `basis`, whichever round it came from and however the loop ended, a stop included.
    /// During the rounds every cut stays a row. An infeasible result keeps them all. The bound
    /// stays that of the LP with every cut, and by default so does the point: nothing is solved
    /// after the rows go (`Cuts.AfterDropping.lastResolveStands`).
    ///
    /// **With `options.afterDropping == .solvedAgain`** a loop that lost a cut solves the smaller
    /// LP once more from the basis that is left (`solvedAgain`; specification v0.2 §13.17, item
    /// 47). Where that solve ends optimal the point, the basis, the objective and the reduced
    /// costs are its own; where it does not, or is stopped, they are the default's. The LP, the
    /// cuts and the bound are the same under both settings. A cut whose logical is basic after
    /// that solve stays a row, so the result can then hold a cut that is slack at its basis
    /// (measured: 1 of 577 loop results that lost a cut). A loop that keeps every cut
    /// (`keepingSlackCuts`) solves nothing again.
    ///
    /// **A stop is not an error** (§3.2): a cancellation, a raised stop flag or the deadline,
    /// at the check that opens each round or inside a re-solve, ends the loop with the last
    /// round that finished. Nothing in the result says that this is what happened; the caller's
    /// gate does at its next check. The one error thrown is the engine's
    /// `SolverError.internalInconsistency`.
    ///
    /// **Why the result can be trusted** (`verification/lean/CutLoopRounds.lean`). Every cut of a
    /// round holds at the integer points of that round's LP, so no round loses an integer
    /// point of `lp` (`C1`), whatever rows the cuts were read from, earlier cuts included. An LP
    /// without a point proves that there is no integer point (`C4`). A bound of one round stays
    /// one when rows are added, so the larger of two is kept (`C3`).
    ///
    /// **The summary.** `separated` counts what the separators of every round found, the last
    /// round included even where nothing was chosen, and so does `gomoryRowsRefused`; `rounds`
    /// and `applied` count the rounds that finished, so that `applied` is the number of rows
    /// added over the rounds; `kept` is the number of them that `lp` still has, `cuts.count`;
    /// `lpIterations` has every re-solve that returned, also one that was thrown away (a
    /// stopped run takes its count with it), and the solve after the dropping where there is
    /// one. The two bounds are in the sense of the
    /// model, as `objectiveValue` is: on a maximization `rootBoundAfter` is the smaller.
    ///
    /// - Parameters:
    ///   - lp: the problem as compiled, not a scaled copy.
    ///   - x: the point of `basis`.
    ///   - basis: an optimal basis of `lp`, with one status for each of its columns and rows.
    ///     Where no round finishes, a basis of another size stops the process in the dropping,
    ///     which reads the statuses whether or not there is a cut.
    ///   - objective: the bound the loop starts from, in the minimization form: the checked
    ///     bound of the root LP, or its objective where no more is known (it is a bound up to
    ///     rounding only). −∞ for none.
    ///   - options: read through `Cuts.normalized`.
    ///   - tolerances: those of the search. The covers and the propagated bounds keep every
    ///     point that the search admits with these, so a caller with looser ones must say so:
    ///     there is no default. The mixed-integer rounding cuts do not read them (`separate`).
    ///     The re-solve has tolerances of its own.
    ///   - iterationLimit: the budget of one re-solve; `nil` for `resolveBudget(m:n:)`.
    ///   - separator: in the place of `separate`, for a test that needs certain cuts. It is given
    ///     the result so far, with every cut of the rounds before; its cuts must hold at every
    ///     integer point of `lp`.
    ///   - keepingSlackCuts: `true` hands back every cut of the rounds, for a test that reads
    ///     them; `kept` is then `applied`.
    ///   - cliques: the clique table the clique cuts are read from (§6.11), in the column
    ///     indices of `lp` and valid for its mixed-integer points: the search hands in the
    ///     presolve's where it has one (`Presolve.cliqueTable`, under `presolve: .reduce`).
    ///     With `nil` the loop builds the table of the rows of `lp` (`rowCliques(of:)`) once,
    ///     before its first round, from the problem as handed in, without any cut row, and
    ///     reads it in every round. With `options.clique` off no table is built and this one
    ///     is not read.
    static func runCutLoop(
        lp: CompiledLP, x: [Double], basis: Basis, objective: Double, options: Cuts, tolerances: Tolerances,
        context: SolveContext, iterationLimit: Int? = nil,
        separator: (@Sendable (CutLoopResult) -> Separation)? = nil, keepingSlackCuts: Bool = false,
        gate: inout WorkGate, cliques: CliqueTable? = nil
    ) async throws -> CutLoopResult {
        let options = options.normalized
        let started = Deadline.now
        var result = CutLoopResult(
            lp: lp, x: x, basis: basis, bound: objective, cuts: [], summary: .empty, infeasible: false)
        var propagated: (lower: [Double], upper: [Double])?
        // The clique table of the rounds: the one handed in, or that of the rows of `lp`,
        // built once. Stays `nil` while `clique` is off.
        var table: CliqueTable?
        var stalled = 0

        /// One round; `false` when the loop ends with it.
        func nextRound() async throws -> Bool {
            try await gate.check()
            let found: Separation
            if let separator {
                found = separator(result)
            } else {
                if propagated == nil && options.isOn(.gomory) {
                    propagated = propagatedBounds(of: lp, tolerances: tolerances)
                }
                if table == nil && options.isOn(.clique) { table = cliques ?? rowCliques(of: lp) }
                found = separate(
                    lp: result.lp, x: result.x, basis: result.basis, propagated: propagated, options: options,
                    tolerances: tolerances, gate: &gate, cliques: table)
            }
            var pool = CutPool()
            for cut in found.cuts { pool.add(cut) }
            let chosen = pool.select(options)
            for cut in found.cuts { result.summary.count(cut.family, separated: 1) }
            for refusal in found.refused { result.summary.count(refused: refusal.reason) }
            if chosen.isEmpty { return false }
            let next = augmented(result.lp, with: chosen, firstName: result.cuts.count + 1)
            let outcome = try await resolve(
                lp: next, from: result.basis, context: context, iterationLimit: iterationLimit, gate: &gate)
            result.summary.lpIterations += outcome.iterations
            switch outcome.status {
            case .optimal: break
            case .infeasible: result.infeasible = true
            // The round before stays. `.unbounded` and `.cutoff` cannot come of a bounded LP that
            // is solved without a cutoff; `.stopped` was thrown.
            case .iterationLimit, .numericalFailure, .unbounded, .cutoff, .stopped: return false
            }
            (result.lp, result.x, result.basis) = (next, outcome.x, outcome.basis)
            (result.objective, result.reducedCosts) = (outcome.objective, outcome.d)
            result.cuts += chosen
            result.summary.rounds += 1
            for cut in chosen { result.summary.count(cut.family, applied: 1) }
            let before = result.bound
            if let bound = outcome.dualBound { result.bound = Swift.max(before, bound) }
            result.roundBounds.append(result.bound)
            let isStalled = result.bound - before < stallTolerance * Swift.max(1, Swift.abs(result.bound))
            stalled = isStalled ? stalled + 1 : 0
            return !result.infeasible && stalled < stalledRounds
        }

        do {
            var goesOn = true
            while goesOn && result.summary.rounds < options.maxRounds { goesOn = try await nextRound() }
        } catch is StopSignal {
            // The rounds that finished stand (§3.2).
        }
        if result.summary.rounds > 0 {
            result.summary.rootBoundBefore = lp.reportedObjective(objective)
            result.summary.rootBoundAfter = lp.reportedObjective(result.bound)
        }
        if !keepingSlackCuts {
            let rows = result.lp.m
            result = droppingSlackCuts(result, original: lp)
            switch options.afterDropping {
            case .lastResolveStands: break
            case .solvedAgain:
                // Only an LP that lost a row is another LP than the one of the last re-solve.
                if result.lp.m < rows {
                    result = try await solvedAgain(result, context: context, iterationLimit: iterationLimit, gate: &gate)
                }
            }
        }
        result.summary.kept = result.cuts.count
        result.summary.seconds = Double(Deadline.now &- started) / 1e9
        return result
    }
}

extension CutLoop {
    /// The cuts of `result` that are binding at its basis (§6.4): the indices, among the rows of
    /// `result.lp` and ascending, of the rows from `m` on whose logical is not `.basic` in
    /// `result.basis`. Row `i` of the answer is the cut `result.cuts[i − m]` when `m` is the
    /// number of rows the problem had before the loop.
    ///
    /// **"Binding" is a word about the basis**, not about the point. A row whose logical is
    /// nonbasic at a bound is at that bound at the point of the basis (any status but `.basic`
    /// lists the row, `.free` too, which an engine does not give the logical of a cut). The
    /// converse does not hold: at a degenerate optimum a cut can hold with equality and have
    /// its logical basic, and it is then not listed (`D9a` of
    /// `verification/lean/DroppedCuts.lean`; in exact arithmetic dropping it is right all the
    /// same, `D5`). A listed cut need not be needed either: its multiplier can be 0 (`D9b`).
    /// The point and the tolerances are not looked at: a cut that the point misses within what
    /// the engine accepts is not listed when its logical is basic (`droppingSlackCuts` has what
    /// was measured).
    ///
    /// The statuses of a basis that has no point say nothing of the kind (`D8`): where
    /// `result.infeasible`, the answer is still the rows with a nonbasic logical, and
    /// `droppingSlackCuts` does not use it.
    ///
    /// - Precondition: `0 ≤ m ≤ result.lp.m`, and `result.basis` has one status for each column
    ///   and each row of `result.lp`, or the process stops.
    static func bindingCuts(of result: CutLoopResult, originalRows m: Int) -> [Int] {
        let (rows, n) = (result.lp.m, result.lp.n)
        precondition(0 <= m && m <= rows, "CutLoop: \(m) rows of the problem, and the LP has \(rows)")
        precondition(
            result.basis.status.count == n + rows,
            "CutLoop: the basis has \(result.basis.status.count) statuses, the LP \(n) + \(rows) columns")
        return (m..<rows).filter { result.basis.status[n + $0] != .basic }
    }
}

extension CutLoop {
    /// `result` without its slack cuts (§6.4): the problem `original` with the cuts of
    /// `bindingCuts` under its rows, in their order, and the basis of `result` without the
    /// logicals of the cuts that went.
    ///
    /// **The LP** is `augmented(original, with:firstName: 1)` of the binding cuts: a kept row has
    /// the entries and the bound it had, and the rows are named anew from `cut1` on, so a kept
    /// cut can change its name. **The basis** has the statuses of the `n + m` columns and rows
    /// of `original` as they were, then those of the kept logicals, none of them basic; its
    /// `basic` is the list there was, in its order, without the logicals of the cuts that went.
    /// `x`, `bound`, `objective`, `roundBounds`, `summary` and `infeasible` come back as they
    /// are (`runCutLoop` counts `summary.kept`). **The reduced costs** lose the entries of the
    /// logicals that went, as the statuses do; a list that has not one entry for each column
    /// and row of `result.lp` comes back as `nil`. A result with no slack cut comes back as it
    /// is, names included.
    ///
    /// **Why the smaller LP will do**, in exact arithmetic and for any set of rows whose
    /// logicals are basic (`verification/lean/DroppedCuts.lean`): the basis without them is a
    /// basis (`D1`, `D6`); a multiplier of a row with a basic logical is 0, so the multipliers
    /// that are left give every column the reduced cost it had (`D2`); the point of the basis is
    /// the point there was (`D4`). When the basis of `result` is optimal, the smaller one is
    /// optimal for the smaller LP, with the same point and the same optimum (`D5`), and
    /// `result.bound`, a lower bound on the LP with every cut, is one on the smaller LP too
    /// (`D5b`). Of the integer optimum it is a lower bound as far as the bounds of the rounds
    /// are (`CutLoop.bound`), whichever cuts go: they are valid.
    ///
    /// **What that leaves out.** A basis is optimal within the engine's tolerances, and a solve
    /// of the smaller LP scales it anew. Measured on loop results (row CUT-13.3 and §13.17,
    /// item 47): the multipliers of the rows that go are rounding errors (4.1e-14 at worst on
    /// 599 results, 5.8e-5 on LPs of wide scale), so the reduced costs do not move; what is
    /// lost is on the side of the point. A cut whose logical is basic can be one that the point
    /// misses within what the engine accepts (283 of 5,343 cuts that went, by 2.3e-6 of the
    /// cut's bound at worst). Such a cut binds at the true optimum, and without it the LP is a
    /// wider one: its optimum was below that of the LP with every cut by more than 1e-9 on 9 of
    /// 599 results, by 4.2e-7 at worst, and it is then the value of the loop's point, not that
    /// of the LP with every cut solved afresh. The engine's own run from the basis handed back
    /// was optimal on every result and took a pivot on 4 of 599; on one other it took two and
    /// ended at a vertex 1.75 away, where the last basis held a column whose reduced cost had
    /// the wrong sign within the tolerance and the cut that went had kept it in place. `x` is
    /// the point of the LP with every cut all the same: nothing is solved here (HiGHS solves
    /// again after it removes rows). `bound` was never above the optimum of the smaller LP by
    /// more than 1e-9.
    ///
    /// **An infeasible result comes back as it is.** The basis of an LP without a point is not
    /// optimal, and the row that leaves no point can have its logical basic there: without it
    /// the LP has a point again (`D8`).
    ///
    /// - Parameter original: the problem that the loop was given, before any cut.
    /// - Precondition: `original` has as many columns as `result.lp`, and its rows and
    ///   `result.cuts` together are as many as the rows of `result.lp`, or the process stops;
    ///   nothing else of `original` is compared. Where the result is not infeasible,
    ///   `result.basis` has one status for each column and row of `result.lp`, or the process
    ///   stops in `bindingCuts`.
    static func droppingSlackCuts(_ result: CutLoopResult, original: CompiledLP) -> CutLoopResult {
        let (m, n) = (original.m, original.n)
        precondition(
            n == result.lp.n && m + result.cuts.count == result.lp.m,
            "CutLoop: the problem has \(m) rows and \(n) columns; the LP has \(result.lp.m) and \(result.lp.n), with \(result.cuts.count) cuts"
        )
        if result.infeasible { return result }
        let binding = bindingCuts(of: result, originalRows: m)
        if binding.count == result.cuts.count { return result }
        var reduced = result
        reduced.cuts = binding.map { result.cuts[$0 - m] }
        reduced.lp = augmented(original, with: reduced.cuts, firstName: 1)
        reduced.basis = Basis(
            status: Array(result.basis.status[..<(n + m)]) + binding.map { result.basis.status[n + $0] },
            basic: result.basis.basic.filter { Int($0) < n + m })
        reduced.reducedCosts = result.reducedCosts.flatMap { d in
            d.count == n + result.lp.m ? Array(d[..<(n + m)]) + binding.map { d[n + $0] } : nil
        }
        return reduced
    }
}

extension CutLoop {
    /// `result`, which has lost its slack cuts, with its LP solved once more from its basis:
    /// what `runCutLoop` ends with under `Cuts.AfterDropping.solvedAgain` (specification v0.2
    /// §13.17, item 47).
    ///
    /// **Why.** The point, the objective and the reduced costs of `result` are those of the LP
    /// with every cut, and its basis is what the dropping left of an optimal basis of that LP.
    /// In exact arithmetic that basis is optimal for the smaller LP at the same point (`D4` and
    /// `D5` of `verification/lean/DroppedCuts.lean`). The engine's basis is optimal within its
    /// tolerances only: a cut that went can be one the point misses by a little, and the
    /// engine, which scales the smaller LP anew, can find the basis not optimal and move.
    /// After this solve the tree starts from one solve's numbers for the LP it searches.
    ///
    /// **What changes**, where the solve ends optimal: `x`, `basis`, `objective` and
    /// `reducedCosts` are the solve's. `summary.lpIterations` has its pivots, also where it
    /// does not end optimal.
    ///
    /// **What does not**: `lp`, `cuts`, `infeasible`, the rest of the summary, and `bound` with
    /// `roundBounds`. Which cuts stay is not decided again: a cut whose logical is basic after
    /// this solve stays a row. The bound stays that of the rounds, a bound on the LP with every
    /// cut and so on the integer optimum; the solve's own bound is not taken, so that
    /// `roundBounds` and the summary's `rootBoundAfter` still end on `bound`. The point can
    /// miss a cut that went: such a cut is no row of the LP the tree searches.
    ///
    /// **A solve that does not end optimal** leaves the result as it was handed in, which is
    /// what the default hands back: one that uses up its budget, one the simplex gives up on,
    /// and one that ends `.infeasible`, which the LP with every cut, a problem with more rows
    /// and a point, contradicts. **A stop is not thrown** (§3.2): the gate is asked before the
    /// solve and inside it, and a cancellation, a raised flag or the deadline leaves the result
    /// as it was. The one error thrown is the engine's `SolverError.internalInconsistency`.
    ///
    /// - Parameters:
    ///   - result: a result of `droppingSlackCuts`; `basis` is a basis of `lp`.
    ///   - iterationLimit: the budget of the solve; `nil` for `resolveBudget(m:n:)`.
    /// - Precondition: `result.basis` has no more statuses than `result.lp` has columns and rows.
    static func solvedAgain(
        _ result: CutLoopResult, context: SolveContext, iterationLimit: Int? = nil, gate: inout WorkGate
    ) async throws -> CutLoopResult {
        var result = result
        do {
            try await gate.check()
            let outcome = try await resolve(
                lp: result.lp, from: result.basis, context: context, iterationLimit: iterationLimit, gate: &gate)
            result.summary.lpIterations += outcome.iterations
            switch outcome.status {
            case .optimal:
                (result.x, result.basis) = (outcome.x, outcome.basis)
                (result.objective, result.reducedCosts) = (outcome.objective, outcome.d)
            // The result of the dropping stays. `.stopped` was thrown.
            case .infeasible, .iterationLimit, .numericalFailure, .unbounded, .cutoff, .stopped: break
            }
        } catch is StopSignal {
            // The result of the dropping stands, as the rounds that finished do (§3.2).
        }
        return result
    }
}
