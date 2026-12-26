// Dual iteration (specification §7.2).
//
// 1. Row selection. The leaving row r maximizes infeasibility_r² / w_r with dual
//    steepest-edge (DSE) weights; for the all-logical starting basis the weights are exact.
// 2. Pivot row. ρ_r = B⁻ᵀe_r (BTRAN), then α_r = ρ_rᵀA_N through aT.
// 3. Dual ratio test with bound flipping (long step): take the breakpoints from a heap in the
//    order (ratio, column), flip boxed nonbasics while the dual slope stays positive, then
//    apply the Harris two-pass to pick the entering column among the remaining candidates,
//    which are not sorted. Flipped columns are applied in one FTRAN.
// 4. Update. FTRAN of the entering column, x_B update, d_N update from α_r, DSE weight update
//    (one extra FTRAN of ρ_r), eta update.
// 5. Termination. No primal-infeasible row → optimal. Infeasible row with no eligible
//    entering column → primal infeasible, with ρ_r as the dual ray.
//
// Dual phase 1 solves the boxed subproblem of specification v0.2 §4.5 (`runDualPhaseOne`)
// within a budget of its own (`phaseOneBudgetFactor`). Artificial bounds are its fallback when
// the budget ends it with iterations of the run left: the basis the start was entered with is
// put back, free and one-sided nonbasics are temporarily boxed at ±1e6, the dual method runs,
// the artificial bounds are removed, and any resulting primal infeasibility is cleaned up by
// the primal method, unless the cap of the run comes first. A subproblem that stops at the
// run's cap ends the start: nothing falls back.

import ZTronLPCore
import ZTronLPNumerics

/// One breakpoint of the dual ratio test: a nonbasic column whose reduced cost reaches 0 when
/// the dual step is `ratio`. `entry` is the pivot row's entry in the column, oriented so that a
/// column at its lower bound has a positive one (s·α_rj).
struct DualCandidate {
    var column: Int32
    var entry: Double
    var ratio: Double
}

extension SimplexEngine {
    /// The magnitude of the artificial bounds of dual phase 1, in the scaled problem.
    static var artificialBound: Double { SimplexConstants.artificialBound }

    /// The half-width of the box a free column or logical gets in dual phase 1, in the scaled
    /// problem (specification v0.2 §4.5, §4.9). It protects the size of the values the
    /// subproblem works with: a nonbasic value, and every value of a point inside the boxes,
    /// is at most max(phase1FreeBox, 1) in magnitude (`verification/lean/DualPhaseOne.lean`,
    /// `nonbasic_values_are_bounded_by_the_free_box`, `box_feasible_values_are_bounded`). The
    /// basic values of a vertex that is not inside the boxes are not bounded by it
    /// (`values_are_bounded_by_the_free_box_false`). It must be positive:
    /// `phase_one_objective_zero_iff_dual_feasible` (cᵀx at a vertex placed by
    /// `installPhaseOneBounds` is 0 exactly when its reduced costs are dual feasible for the
    /// true bounds) assumes it.
    static var phase1FreeBox: Double { SimplexConstants.phase1FreeBox }

    /// Dual phase 1's own iteration budget, as a multiple of m + n of the engine's problem,
    /// counted from the call (`runDualFromAnyStart`; a test's `faults.phaseOneIterationLimit`
    /// replaces it). It protects the run from a subproblem that stalls and would take the
    /// whole iteration cap with it: at the budget the start falls back to the ±1e6 boxes, from
    /// the basis it was entered with. The case that showed it is netlib `israel` without
    /// presolve or scaling (m + n = 316), whose subproblem stalls with its objective at −1:
    /// 1,325 iterations in phase 1 under `.onStall`, the whole cap under `.off` (STB-05.7;
    /// 1,238 since SPX-01.1, which moved this run's pivots).
    ///
    /// The number is a choice the owner can revisit. Measured on 2026-12-09 on netlib's 13
    /// models and the 20 LPs of the STB-05.3 family, two ways each (66 runs, 54 of them with
    /// phase-1 iterations): the largest share of m + n a run other than `israel` spends in
    /// phase 1 is 0.548 (stocfor1 without presolve, 125 of 228; the count includes the primal
    /// method's own phase 1 after a hand-over). With 1, and with 2, only `israel` without
    /// presolve falls back.
    ///
    /// The budget against the dual loop's stall perturbation (`runDual`, under `.onStall` and
    /// `.automatic`, `waitsForAStall`; `.automatic`'s perturbation at the start waits for the
    /// entry after phase 1). Both stall rules are read at a check made when the run's
    /// iteration count is a multiple of 100, and both count pivots without growth: 1,000
    /// (`stallWindow`) since the last check at which the subproblem's objective grew by more
    /// than 1e-9 relative (`stallProgress`), the first check after the call counting as
    /// growth; the first rule also asks that more than 0.3 of the basic variables sit on a
    /// bound. (Until the repair of `StallRuleTests` the first rule never saw growth and
    /// counted every pivot from the call.) The budget counts every pivot from the call, and is
    /// tested at the top of the loop, before the next pivot. So with m + n of at most 1,000
    /// the budget always ends phase 1 first. Above 1,000 the perturbation comes first if the
    /// subproblem goes 1,000 pivots without growth inside the budget, and the budget, which it
    /// does not reset, still ends phase 1 if the perturbed subproblem has not ended by then.
    /// On `israel` under `.onStall`, with a test's hook in place of the budget: the objective
    /// last grows at the check of pivot 100, the perturbation comes after pivot 1,100, and
    /// phase 1 ends at 1,238 (1,325 before SPX-01.1); a limit of 1,000 ends phase 1 before the perturbation, one of
    /// 1,100 right after it, and one of 1,400 lets it end on its own
    /// (`demonstration_onIsraelTheStallPerturbationComesAfterPivot1100`).
    static var phaseOneBudgetFactor: Int { SimplexConstants.phaseOneBudgetFactor }

    /// The iterations without growth of its objective after which the dual method reads its
    /// run as stalled: the 1,000 of `Simplex.Perturbation.onStall`.
    static var stallWindow: Int { SimplexConstants.stallWindow }

    /// The growth of the objective that counts as progress, relative to 1 + |objective|.
    /// Below it the dual steps are zero up to rounding: the pivots are dual degenerate.
    static var stallProgress: Double { SimplexConstants.stallProgress }

    /// The share of the nonbasic reduced costs of its start basis that are zero within the
    /// dual tolerance above which the dual method perturbs its costs before its first
    /// iteration, under `Simplex.Perturbation.automatic` (specification v0.2 §4.6, §4.9). It
    /// protects a run from a dual degenerate start, whose pivots leave the objective where it
    /// is from the first one on, against waiting `stallWindow` iterations for the
    /// perturbation. "More than": a share of exactly 0.30 does not perturb
    /// (`verification/lean/StartPerturbation.lean`, `share_boundary_examples`).
    static var startPerturbationShare: Double { SimplexConstants.startPerturbationShare }

    // MARK: - Dual feasibility

    /// Makes the basis dual feasible where a bound flip can do it: a boxed nonbasic whose
    /// reduced cost has the wrong sign moves to its other bound. Returns the largest dual
    /// infeasibility left on columns a flip cannot fix. `x_B` is stale afterwards when
    /// anything was flipped (the return value's `flipped`).
    mutating func restoreDualFeasibilityByFlipping() -> (remaining: Double, flipped: Bool) {
        let tolerance = tol.dualFeasibility
        var remaining = 0.0
        var flipped = false
        for j in 0..<total where pos[j] < 0 {
            let dj = d[j]
            switch status[j] {
            case .atLower where dj < -tolerance:
                if upper[j] < .infinity {
                    status[j] = .atUpper
                    basisHash ^= upperToken(j)
                    placeNonbasic(j)
                    flipped = true
                } else {
                    remaining = Swift.max(remaining, -dj)
                }
            case .atUpper where dj > tolerance:
                if lower[j] > -.infinity {
                    basisHash ^= upperToken(j)
                    status[j] = .atLower
                    placeNonbasic(j)
                    flipped = true
                } else {
                    remaining = Swift.max(remaining, dj)
                }
            case .free where Swift.abs(dj) > tolerance:
                remaining = Swift.max(remaining, Swift.abs(dj))
            default:
                break
            }
        }
        return (remaining, flipped)
    }

    /// The fallback of dual phase 1 when the subproblem stops at its own iteration limit with
    /// iterations of the run's cap left (`runDualFromAnyStart`, on the basis the start was
    /// entered with): boxes every nonbasic column
    /// that lacks a finite bound at ±1e6 and puts each nonbasic on the side its reduced cost
    /// asks for. The basis is then dual feasible.
    mutating func installArtificialBounds() {
        let big = Self.artificialBound
        for j in 0..<total where pos[j] < 0 {
            if lower[j] == -.infinity { lower[j] = Swift.min(-big, upper[j] - 1) }
            if upper[j] == .infinity { upper[j] = Swift.max(big, lower[j] + 1) }
            let before = status[j]
            let after: BasisStatus = lower[j] == upper[j] ? .fixed : (d[j] >= 0 ? .atLower : .atUpper)
            if before == .atUpper { basisHash ^= upperToken(j) }
            status[j] = after
            if after == .atUpper { basisHash ^= upperToken(j) }
            placeNonbasic(j)
        }
        artificialBounds = true
        artificialBoundInstalls += 1
    }

    /// Removes the artificial bounds. A nonbasic column resting on one moves to a real bound
    /// (or to zero when it has none); the primal method then removes whatever infeasibility
    /// that causes.
    mutating func removeArtificialBounds() {
        guard artificialBounds else { return }
        for j in 0..<total {
            lower[j] = trueLower[j]
            upper[j] = trueUpper[j]
        }
        for j in 0..<total where pos[j] < 0 {
            let before = status[j]
            let after = nonbasicStatus(j, preferred: before)
            if before == .atUpper { basisHash ^= upperToken(j) }
            status[j] = after
            if after == .atUpper { basisHash ^= upperToken(j) }
            placeNonbasic(j)
        }
        artificialBounds = false
        // The nonbasics moved: the basic values follow them, or they would satisfy no row.
        if hasFactor { computePrimals() }
    }

    /// Dual phase 1 by the boxed subproblem (specification v0.2 §4.5): replaces the working
    /// bounds of every column and logical, basic or not, by the box the table gives its true
    /// bounds (free: [−phase1FreeBox, phase1FreeBox]; lower only: [0, 1]; upper only:
    /// [−1, 0]; boxed or fixed: [0, 0]) and places each nonbasic one by its reduced cost:
    /// fixed on a [0, 0] box, else at the lower end of its box if d ≥ 0 and at the upper end
    /// if d < 0. `d` must hold the reduced costs of the basis.
    ///
    /// Any basis is then dual feasible for the boxes, with nothing left to flip
    /// (`verification/lean/DualPhaseOne.lean`, `placement_is_dual_feasible_in_the_box`), and
    /// at its vertex cᵀx = −Σ w·(true dual infeasibility) for the costs `d` belongs to, with
    /// w = `phase1FreeBox` for a free variable and 1 for a one-sided one
    /// (`phase_one_objective_formula`). `x_B` is stale afterwards. `phaseOneBounds` is up
    /// until the true bounds are back (`restoreTrueData`).
    mutating func installPhaseOneBounds() {
        let free = Self.phase1FreeBox
        for j in 0..<total {
            switch (trueLower[j] > -.infinity, trueUpper[j] < .infinity) {
            case (false, false): (lower[j], upper[j]) = (-free, free)
            case (true, false): (lower[j], upper[j]) = (0, 1)
            case (false, true): (lower[j], upper[j]) = (-1, 0)
            case (true, true): (lower[j], upper[j]) = (0, 0)
            }
            guard pos[j] < 0 else { continue }
            let before = status[j]
            let after: BasisStatus = lower[j] == upper[j] ? .fixed : (d[j] >= 0 ? .atLower : .atUpper)
            if before == .atUpper { basisHash ^= upperToken(j) }
            status[j] = after
            if after == .atUpper { basisHash ^= upperToken(j) }
            placeNonbasic(j)
        }
        phaseOneBounds = true
    }

    /// Takes the boxes of the dual phase-1 subproblem off (specification v0.2 §4.5): the
    /// working bounds are the true ones again and every nonbasic column and logical goes to a
    /// true bound, or to 0 when it has none. A lower-only, upper-only, free or fixed one has
    /// one status to take, wherever it sat in its box: at its bound, free, fixed
    /// (`nonbasicStatus`). A boxed one, which sat at 0, takes the bound the sign of its
    /// reduced cost asks for, at lower if d ≥ 0 and at upper if d < 0
    /// (`verification/lean/DualPhaseOne.lean`, `removal_boxed_status_by_sign`): on the bound
    /// nearest to 0 it can break the sign rule of a basis that is dual feasible
    /// (`removal_status_rule_boxed_counterexample`). `d` must hold the reduced costs of the
    /// basis.
    ///
    /// If cᵀx, for the costs `d` belongs to and without the constant, is 0 at a vertex where
    /// every nonbasic sits as `installPhaseOneBounds` or an optimal dual run leaves it (each
    /// one with d ≠ 0 at the end of its box the sign of d asks for), every status given here
    /// keeps its sign rule, in exact arithmetic (`removal_keeps_dual_feasibility`,
    /// `removal_keeps_status_rule_unless_boxed`). If that cᵀx is not 0, a one-sided or free
    /// variable can be left with a reduced cost of the wrong sign: its true bounds allow no
    /// other status. `objectiveValue()` is not that number: it uses the true costs and adds
    /// the constant `lp.c0`.
    ///
    /// The basic values are recomputed for the nonbasic values as they are then. Without a
    /// factorization of the basis (`hasFactor`) they are left as they are, stale: the caller
    /// must factor the basis (`refactorize`, which may repair it) and recompute x_B and d
    /// before reading them. `computeDuals` does not check `hasFactor`: it solves with
    /// whatever factors `factor` holds, which after a failed update are not the basis's.
    /// Does nothing when the boxes are not in place.
    mutating func removePhaseOneBounds() {
        guard phaseOneBounds else { return }
        for j in 0..<total {
            lower[j] = trueLower[j]
            upper[j] = trueUpper[j]
            guard pos[j] < 0 else { continue }
            let before = status[j]
            let boxed = lower[j] > -.infinity && upper[j] < .infinity && lower[j] != upper[j]
            let after = boxed ? (d[j] >= 0 ? BasisStatus.atLower : .atUpper) : nonbasicStatus(j, preferred: before)
            if before == .atUpper { basisHash ^= upperToken(j) }
            status[j] = after
            if after == .atUpper { basisHash ^= upperToken(j) }
            placeNonbasic(j)
        }
        phaseOneBounds = false
        if hasFactor { computePrimals() }
    }

    /// What `runDualPhaseOne` found. Each case is said of the basis the engine holds when the
    /// function returns, under the true costs and the true bounds. None is a claim about the
    /// problem, and none is returned with the boxes in place.
    enum PhaseOneResult {
        /// No dual infeasibility is left after the bound flips: the dual method can go on.
        case dualFeasible
        /// The subproblem's run ended and a dual infeasibility is left that no flip repairs.
        /// If the run ended on the subproblem's optimum, no multipliers are dual feasible for
        /// the true bounds, in exact arithmetic (`verification/lean/DualPhaseOne.lean`,
        /// `negative_value_refutes_dual_feasibility`), and the problem is unbounded if it is
        /// feasible (`improving_recession_direction`). Nothing here concludes that: the
        /// primal method decides, from this basis.
        case dualInfeasible
        /// The engine's running count of iterations (`iterations`, those made before the call
        /// included) reached the limit, after no pivot if it had reached it before the call.
        /// The basis is the one the run stopped on, unless the factorization refused the last
        /// update and the refactorization that followed repaired the basis (`refactorize`:
        /// `repairBasis`, or the slack basis).
        case iterationLimit
    }

    /// Dual phase 1 by the boxed subproblem (specification v0.2 §4.5), from any basis. A
    /// perturbation or shift of the costs that the caller left is taken off first: the
    /// subproblem is solved on the true costs, on which its verdict is taken. The boxes go on
    /// (`installPhaseOneBounds`) and the dual method runs on the subproblem, with no cutoff and
    /// no perturbation at its start. What it ended on is then measured on the true data, in
    /// this order: the true costs back, if a stall inside the run perturbed them; the basis
    /// factored, if the run left it without its factors; the reduced costs of the true costs;
    /// the boxes off (`removePhaseOneBounds`, which reads those reduced costs and recomputes
    /// x_B); the bound flips, and x_B once more if one was made.
    ///
    /// `iterationLimit` is compared with the engine's running count `iterations`, which
    /// includes the iterations made before the call: it is the count at which the run stops,
    /// not a budget for this call.
    ///
    /// The verdict is what the flips leave, not the subproblem's objective. At the
    /// subproblem's optimum the two agree in exact arithmetic
    /// (`phase_one_objective_zero_iff_dual_feasible`); the flips are measured on the true
    /// costs whatever the run did. So "infeasible", which the subproblem cannot be (0 lies in
    /// every box) and which the pivot tolerances can still make the run say, is read like
    /// "optimal", and its ray, which proves nothing of the problem, is dropped. Only the
    /// iteration limit is reported as itself.
    ///
    /// A stop signal or a failure inside is thrown on with the boxes in place: `conclude`
    /// and `restoreTrueData` take them off. `phase1Iterations` counts the run's iterations,
    /// then too.
    mutating func runDualPhaseOne(iterationLimit: Int, gate: inout WorkGate) async throws -> PhaseOneResult {
        if !hasFactor { try refactorize() }
        if costsPerturbed {
            cost = trueCost
            costsPerturbed = false
        }
        await computeDualsAsync()
        installPhaseOneBounds()
        let start = iterations
        defer { phase1Iterations += iterations - start }
        let ended = try await runDual(iterationLimit: iterationLimit, cutoff: nil, gate: &gate)
        lastDualRay = nil
        if costsPerturbed {
            cost = trueCost
            costsPerturbed = false
        }
        if !hasFactor { try refactorize() }
        await computeDualsAsync()
        removePhaseOneBounds()
        if ended == .iterationLimit { return .iterationLimit }
        let flips = restoreDualFeasibilityByFlipping()
        if flips.flipped { computePrimals() }
        return flips.remaining <= tol.dualFeasibility ? .dualFeasible : .dualInfeasible
    }

    /// Perturbs the costs of the nonbasic columns by a random relative 1e-6, each in the
    /// direction that keeps its reduced cost dual feasible. Removed at optimality; the primal
    /// method cleans up what the removal leaves dual infeasible.
    mutating func perturbCosts() {
        for j in 0..<total where pos[j] < 0 {
            let amount = 1e-6 * (1 + Swift.abs(cost[j])) * (0.5 + 0.5 * nextRandom())
            switch status[j] {
            case .atLower:
                cost[j] += amount
                d[j] += amount
            case .atUpper:
                cost[j] -= amount
                d[j] -= amount
            default:
                break
            }
        }
        costsPerturbed = true
    }

    /// `zero` of `nonbasic` as a share; 0 when `nonbasic` is 0: there is no share then, the
    /// quotient would be 0/0, and 0 is above no threshold
    /// (`verification/lean/StartPerturbation.lean`, the note on N = 0).
    static func share(of zero: Int, among nonbasic: Int) -> Double {
        nonbasic > 0 ? Double(zero) / Double(nonbasic) : 0
    }

    /// The share of the nonbasic columns and logicals whose reduced cost is zero within the
    /// dual tolerance, |d_j| ≤ `tol.dualFeasibility`, whatever their status; 0 when nothing
    /// is nonbasic. `d` must hold the reduced costs of the basis. For z of N > 0, "above
    /// `startPerturbationShare`" is 10·z > 3·N (`share_threshold_as_integers`).
    func zeroReducedCostShare() -> Double {
        var nonbasic = 0
        var zero = 0
        for j in 0..<total where pos[j] < 0 {
            nonbasic += 1
            if Swift.abs(d[j]) <= tol.dualFeasibility { zero += 1 }
        }
        return Self.share(of: zero, among: nonbasic)
    }

    /// Restores the true costs.
    mutating func removeCostPerturbation() async {
        guard costsPerturbed else { return }
        cost = trueCost
        costsPerturbed = false
        await computeDualsAsync()
    }

    // MARK: - The order of the ratio test (SPX-01.1)

    /// Whether the breakpoint of ratio `ratioA` in column `columnA` comes before the one of
    /// ratio `ratioB` in column `columnB` in the dual ratio test: the smaller ratio first, and
    /// at equal ratios the lower column. A column has one breakpoint, so this is a total
    /// order, and a list of breakpoints has one sorted order however it arrives.
    ///
    /// Before SPX-01.1 the loop sorted by the ratio alone, and breakpoints of equal ratio kept
    /// the order in which the pivot row listed them, which the standard library's sort keeps
    /// without promising to: ascending columns for a row computed column-wise, the order of
    /// `rowTouched` for one computed row-wise.
    ///
    /// The loop's ratios are 0 or more; +∞ is a ratio like another (a quotient that
    /// overflows). A ratio that is not a number can only come from a reduced cost that is
    /// none; it is compared with nothing, so it is put after every number, and two of them go
    /// by column: the order stays total.
    @inline(__always)
    static func breakpointPrecedes(_ ratioA: Double, _ columnA: Int32, _ ratioB: Double, _ columnB: Int32) -> Bool {
        if ratioA < ratioB { return true }
        if ratioA > ratioB { return false }
        if ratioA == ratioB { return columnA < columnB }
        if ratioA.isNaN != ratioB.isNaN { return ratioB.isNaN }
        return columnA < columnB
    }

    /// Whether the second pass of the Harris ratio test takes a candidate in place of the one
    /// it holds: the larger magnitude of the entry, then the breakpoint that comes first
    /// (`breakpointPrecedes`: the smaller ratio, then the lower column).
    ///
    /// Before SPX-01.1 the pass asked only for a larger magnitude, and walked the candidates
    /// in sorted order: of equal magnitudes the first one walked stayed. Written out, the rule
    /// does not need the walk to be in order.
    @inline(__always)
    static func harrisPrefers(
        magnitude: Double, ratio: Double, column: Int32, toMagnitude held: Double, heldRatio: Double, heldColumn: Int32
    ) -> Bool {
        magnitude > held || (magnitude == held && breakpointPrecedes(ratio, column, heldRatio, heldColumn))
    }

    // MARK: - The heap of breakpoints (SPX-01.4)

    /// Orders `candidateBuffer` as a binary heap by `breakpointPrecedes`: the entry at index
    /// k has its children at 2k + 1 and 2k + 2, and no entry comes before its parent, so the
    /// first breakpoint in the order of the ratio test is at index 0. In place, in time linear
    /// in the count, with no allocation.
    ///
    /// The order is total whatever the ratios (`breakpointPrecedes`), so the heap needs
    /// nothing of them. The loop's own are 0 or more: the entries it keeps are larger than
    /// the pivot tolerance, at least 1e-12, so a ratio is infinite only by overflow and is no
    /// number only if a reduced cost is none.
    mutating func heapifyCandidates() {
        let count = candidateBuffer.count
        guard count > 1 else { return }
        candidateBuffer.withUnsafeMutableBufferPointer { heap in
            var start = (count - 2) / 2
            while true {
                Self.siftDown(heap, from: start, count: count)
                if start == 0 { break }
                start -= 1
            }
        }
    }

    /// Removes and returns the first breakpoint in the order of the ratio test. The buffer
    /// has to be a heap (`heapifyCandidates`, and since then only this method) and not empty;
    /// it is a heap of one entry less afterwards, with the storage it had. Logarithmic in the
    /// count.
    mutating func popMinCandidate() -> DualCandidate {
        precondition(!candidateBuffer.isEmpty, "popMinCandidate() needs a breakpoint in the buffer")
        let last = candidateBuffer.count - 1
        candidateBuffer.swapAt(0, last)
        let first = candidateBuffer.removeLast()
        if last > 1 {
            candidateBuffer.withUnsafeMutableBufferPointer { heap in
                Self.siftDown(heap, from: 0, count: last)
            }
        }
        return first
    }

    /// Moves the entry at `start` down until neither child comes before it, among the first
    /// `count` entries of `heap`, whose subtrees below `start` are heaps already.
    @inline(__always)
    static func siftDown(_ heap: UnsafeMutableBufferPointer<DualCandidate>, from start: Int, count: Int) {
        let moved = heap[start]
        var parent = start
        while true {
            var child = 2 * parent + 1
            if child >= count { break }
            let right = child + 1
            if right < count,
                breakpointPrecedes(heap[right].ratio, heap[right].column, heap[child].ratio, heap[child].column) {
                child = right
            }
            if !breakpointPrecedes(heap[child].ratio, heap[child].column, moved.ratio, moved.column) { break }
            heap[parent] = heap[child]
            parent = child
        }
        heap[parent] = moved
    }

    // MARK: - The long step and the Harris pass (SPX-01.5)

    /// The entering column of the dual ratio test, from the breakpoints in `candidateBuffer`,
    /// of which there is at least one. `gap` is how far the leaving variable is from the
    /// bound it violates; the long step reduces it by what the flipped columns give, and
    /// lists those columns in `flipBuffer`, in the order of the ratio test.
    ///
    /// The breakpoints are not sorted. The long step takes them from a heap, first in the
    /// order of the ratio test (`breakpointPrecedes`): it passes the breakpoint of a boxed
    /// column while the leaving variable would still be infeasible after the flip and more
    /// than one breakpoint is left. The Harris two-pass then scans what is left in whatever
    /// order the heap holds it. Its result does not depend on that order: the bound of the
    /// first pass is a minimum, and the second pass keeps the largest candidate of a total
    /// order (`harrisPrefers`; under Bland's rule the lowest column). It is the candidate the
    /// loop took from the sorted array until SPX-01.5, where it walked in order and kept the
    /// first of equal magnitudes.
    mutating func chooseDualEntering(gap: inout Double) -> Int {
        if ReviewSwitch.oldTieOrder {
            // The routine before SPX-01.1: a stable sort by the ratio alone, a strictly larger
            // magnitude in the Harris pass, walking in sorted order.
            let feasibility = tol.primalFeasibility
            candidateBuffer.sort { $0.ratio < $1.ratio }
            flipBuffer.removeAll(keepingCapacity: true)
            var firstRemaining = 0
            while firstRemaining < candidateBuffer.count - 1 {
                let candidate = candidateBuffer[firstRemaining]
                let j = Int(candidate.column)
                let range = upper[j] - lower[j]
                guard status[j] != .free, range < .infinity else { break }
                let reduction = Swift.abs(candidate.entry) * range
                if gap - reduction <= feasibility { break }
                gap -= reduction
                flipBuffer.append(candidate.column)
                firstRemaining += 1
            }
            let dualTolerance = tol.dualFeasibility
            var ratioMax = Double.infinity
            for k in firstRemaining..<candidateBuffer.count {
                let limit = candidateBuffer[k].ratio + dualTolerance / Swift.abs(candidateBuffer[k].entry)
                if limit < ratioMax { ratioMax = limit }
            }
            var chosen = -1
            var bestMagnitude = 0.0
            for k in firstRemaining..<candidateBuffer.count where candidateBuffer[k].ratio <= ratioMax {
                let magnitude = Swift.abs(candidateBuffer[k].entry)
                if blandRemaining > 0 {
                    if chosen < 0 || candidateBuffer[k].column < candidateBuffer[chosen].column { chosen = k }
                } else if magnitude > bestMagnitude {
                    bestMagnitude = magnitude
                    chosen = k
                }
            }
            if chosen < 0 { chosen = firstRemaining }
            return Int(candidateBuffer[chosen].column)
        }
        let feasibility = tol.primalFeasibility
        heapifyCandidates()
        flipBuffer.removeAll(keepingCapacity: true)
        while candidateBuffer.count > 1 {
            let candidate = candidateBuffer[0]
            let j = Int(candidate.column)
            let range = upper[j] - lower[j]
            guard status[j] != .free, range < .infinity else { break }
            let reduction = Swift.abs(candidate.entry) * range
            if gap - reduction <= feasibility { break }
            gap -= reduction
            flipBuffer.append(candidate.column)
            _ = popMinCandidate()
        }

        // Harris two-pass among the remaining candidates, in no order.
        let dualTolerance = tol.dualFeasibility
        let count = candidateBuffer.count
        var ratioMax = Double.infinity
        for k in 0..<count {
            let limit = candidateBuffer[k].ratio + dualTolerance / Swift.abs(candidateBuffer[k].entry)
            if limit < ratioMax { ratioMax = limit }
        }
        var chosen = -1
        var bestMagnitude = 0.0
        for k in 0..<count where candidateBuffer[k].ratio <= ratioMax {
            let magnitude = Swift.abs(candidateBuffer[k].entry)
            if blandRemaining > 0 {
                if chosen < 0 || candidateBuffer[k].column < candidateBuffer[chosen].column { chosen = k }
            } else {
                // The first candidate needs a magnitude above 0; a later one the tie rule.
                let better =
                    chosen < 0
                    ? magnitude > bestMagnitude
                    : Self.harrisPrefers(
                        magnitude: magnitude, ratio: candidateBuffer[k].ratio, column: candidateBuffer[k].column,
                        toMagnitude: bestMagnitude, heldRatio: candidateBuffer[chosen].ratio,
                        heldColumn: candidateBuffer[chosen].column)
                if better {
                    bestMagnitude = magnitude
                    chosen = k
                }
            }
        }
        // No candidate within the Harris bound (ratios that are not numbers): the first
        // breakpoint in the order of the ratio test, which is the heap's first entry.
        if chosen < 0 { chosen = 0 }
        return Int(candidateBuffer[chosen].column)
    }

    // MARK: - The rows set aside (SPX-01.3)

    /// Sets row r aside for the dual loop's choice of the leaving row, and lists it once.
    mutating func rejectRow(_ r: Int) {
        if !rejectedRows[r] {
            rejectedRows[r] = true
            rejectedList.append(Int32(r))
        }
    }

    /// Takes every row back: walks the list of the flags set, and keeps the list's storage.
    mutating func clearRejectedRows() {
        for k in 0..<rejectedList.count { rejectedRows[Int(rejectedList[k])] = false }
        rejectedList.removeAll(keepingCapacity: true)
    }

    // MARK: - The breakpoints of a pivot row (SPX-01.3)

    /// Adds nonbasic column j to `candidateBuffer` if the pivot row, oriented by `s`, has a
    /// breakpoint in it, and keeps the row's largest magnitude over the nonbasic columns in
    /// `rowMax`. A column at its lower bound needs a positive entry, one at its upper bound a
    /// negative one, a free column any; the ratio is 0 or more, a reduced cost on the wrong
    /// side counting as 0.
    @inline(__always)
    mutating func considerDualCandidate(_ j: Int, sign s: Double, rowMax: inout Double) {
        guard pos[j] < 0 else { return }
        let entry = s * rowAlpha[j]
        let magnitude = Swift.abs(entry)
        if magnitude > rowMax { rowMax = magnitude }
        switch status[j] {
        case .atLower where entry > 0:
            candidateBuffer.append(DualCandidate(column: Int32(j), entry: entry, ratio: Swift.max(d[j], 0) / entry))
        case .atUpper where entry < 0:
            candidateBuffer.append(DualCandidate(column: Int32(j), entry: entry, ratio: Swift.min(d[j], 0) / entry))
        case .free where entry != 0:
            candidateBuffer.append(DualCandidate(column: Int32(j), entry: entry, ratio: 0))
        default:
            break
        }
    }

    // MARK: - The dual loop

    /// Runs the dual method from the current basis, which must be dual feasible (after
    /// flips). Returns `.optimal`, `.infeasible`, `.cutoff` or `.iterationLimit`.
    mutating func runDual(iterationLimit: Int, cutoff: Double?, gate: inout WorkGate) async throws -> SimplexOutcome.Status {
        lastMethod = .dual
        if !hasFactor { try refactorize() }
        computePrimals()
        await computeDualsAsync()
        phase1Pricing = false
        if restoreDualFeasibilityByFlipping().flipped { computePrimals() }
        // Not under the boxes of dual phase 1: its subproblem is solved on the costs as they are.
        if config.perturbation == .always && !costsPerturbed && !phaseOneBounds { perturbCosts() }
        // `.automatic` (specification v0.2 §4.6): once in a run, at the dual method's start. An
        // entry under the boxes of dual phase 1 is not the start; the entry that follows it is:
        // phase 2, or the fallback inside the ±1e6 boxes, from the basis the start was entered
        // with. An entry under `suppressPerturbation`, a clean-up, ends the wait unperturbed.
        // A start that is dual feasible stays so (`verification/lean/StartPerturbation.lean`,
        // `perturbation_keeps_dual_feasibility`); one that is so only within the tolerance
        // becomes exactly so while `tol.dualFeasibility` is at most half the 1e-6 of
        // `perturbCosts` (`perturbation_within_tolerance_start_true_form`): the default 1e-7
        // is, a caller's tolerance above 5e-7 is not, and a reduced cost can then stay on the
        // wrong side, inside that tolerance, as it was before.
        if dualStartPending && !phaseOneBounds {
            dualStartPending = false
            if config.perturbation == .automatic, !costsPerturbed, !suppressPerturbation,
                zeroReducedCostShare() > Self.startPerturbationShare {
                perturbCosts()
                startPerturbations += 1
            }
        }
        var verifications = 0
        var forceRefactor = false
        // A conclusion on kept factors (`Simplex.Conclusion.onKeptFactors`): whether the next
        // pass computes the iterate through the factorization as it is, and the iteration
        // count at which that was last done. Every pivot moves the count on, so in a pass with
        // `keptAt == iterations` the iterate is the one computed through the kept factors.
        var recomputeOnKeptFactors = false
        var keptAt = -1
        var shifts = 0
        bestProgressValue = -.infinity
        lastProgressIteration = iterations
        clearCycleHistory()
        // No row is set aside when a run starts, whatever the last one left.
        clearRejectedRows()
        // A pivot row has at most one breakpoint for each nonbasic column, n of them, and the
        // long step flips fewer. With room for n from the engine's first run of this loop, no
        // ratio test allocates: grown on demand, the buffer of degen2 still grew after its
        // iteration 100 (capacity 148 there, 596 at the end).
        if candidateBuffer.capacity < n { candidateBuffer.reserveCapacity(n) }
        if flipBuffer.capacity < n { flipBuffer.reserveCapacity(n) }
        // Dual stalling: the objective at the last check that showed growth, the iteration of
        // that check, and whether this run has already been perturbed for a stall.
        var stallReference = -Double.infinity
        var stallSince = iterations
        var stallAnswered = false
        let started = iterations

        while true {
            try await gate.tick()
            if iterations >= iterationLimit { return .iterationLimit }

            if forceRefactor || !hasFactor || factor.needsRefactor {
                forceRefactor = false
                recomputeOnKeptFactors = false
                try refactorize()
                computePrimals()
                _ = try checkResidual()
                await computeDualsAsync()
                // Drift can leave a reduced cost on the wrong side. A boxed column flips; any
                // other one has its cost shifted so that d_j = 0, which is a perturbation and
                // is cleaned up like one.
                if restoreDualFeasibilityByFlipping().flipped { computePrimals() }
                shifts += shiftCostsToDualFeasibility()
            } else if recomputeOnKeptFactors {
                // What follows a factorization above, through the factorization as it is, with
                // its updates: the values, their residual check, which builds the factorization
                // afresh when it fails, the duals, the flips and the shifts (in HiGHS, the
                // rebuild that does not reinvert, `HEkkDual::rebuild`).
                recomputeOnKeptFactors = false
                computePrimals()
                _ = try checkResidual()
                await computeDualsAsync()
                if restoreDualFeasibilityByFlipping().flipped { computePrimals() }
                shifts += shiftCostsToDualFeasibility()
                keptAt = iterations
            } else if ReviewSwitch.oldDualCheck == 2 && !residualCheckDue && iterationsSinceResidualCheck >= 50 {
                reviewLook()
            } else if residualCheckDue || (ReviewSwitch.oldDualCheck == 1 && iterationsSinceResidualCheck >= 50) {
                // A check a small pivot made due (§6.3). Until SPX-01.6 the loop also checked
                // every 50 iterations; the checks that remain are this one, the one after each
                // factorization and the one of a conclusion on kept factors.
                if try checkResidual() {
                    await computeDualsAsync()
                    if restoreDualFeasibilityByFlipping().flipped { computePrimals() }
                    shifts += shiftCostsToDualFeasibility()
                }
            }

            // The dual objective only grows; once it reaches the cutoff the node is done. Not
            // under the boxes of dual phase 1: the objective there is the subproblem's.
            if let cutoff, !costsPerturbed, !artificialBounds, !phaseOneBounds, objectiveValue() >= cutoff {
                ReviewSwitch.cutoffs += 1
                ReviewSwitch.cutoffUpdates += factor.updatesSinceRefactor
                ReviewSwitch.cutoffMostUpdates = Swift.max(ReviewSwitch.cutoffMostUpdates, factor.updatesSinceRefactor)
                return .cutoff
            }

            // 1. Leaving row: largest infeasibility² / weight.
            var r = -1
            var bestScore = 0.0
            var infeasibilitySum = 0.0
            let feasibility = tol.primalFeasibility
            for k in 0..<m {
                let j = Int(head[k])
                let v = x[j]
                let violation = Swift.max(lower[j] - v, v - upper[j])
                if violation <= feasibility { continue }
                infeasibilitySum += violation
                if rejectedRows[k] { continue }
                let score = violation * violation / dse[k]
                if blandRemaining > 0 {
                    if r < 0 || j < Int(head[r]) { r = k }
                } else if score > bestScore {
                    bestScore = score
                    r = k
                }
            }
            await report(phase: 2, infeasibility: infeasibilitySum)
            if r < 0 {
                if factor.updatesSinceRefactor > 0 && verifications < 8 && keptAt != iterations {
                    verifications += 1
                    if keepsFactorsToConclude() {
                        recomputeOnKeptFactors = true
                    } else {
                        forceRefactor = true
                    }
                    continue
                }
                if !rejectedList.isEmpty {
                    // Rows whose pivot was numerically unusable are still infeasible.
                    if verifications < 12 {
                        verifications += 1
                        clearRejectedRows()
                        forceRefactor = true
                        continue
                    }
                    throw EngineFailure.numerical("the dual method found no stable pivot for an infeasible row")
                }
                return .optimal
            }

            let p = Int(head[r])
            let below = x[p] < lower[p]
            // The leaving variable must move by `gap` to reach the bound it violates.
            var gap = below ? lower[p] - x[p] : x[p] - upper[p]
            // s orients the pivot row so that a candidate at its lower bound has a positive entry.
            let s: Double = below ? -1 : 1

            // 2. Pivot row.
            await computePivotRow(r)

            // 3. Ratio test with bound flipping.
            // The breakpoints go to the engine's buffer, emptied here with its storage kept.
            candidateBuffer.removeAll(keepingCapacity: true)
            var rowMax = 0.0
            if rowIsSparse {
                for t in 0..<rowTouched.count { considerDualCandidate(Int(rowTouched[t]), sign: s, rowMax: &rowMax) }
            } else {
                for j in 0..<total { considerDualCandidate(j, sign: s, rowMax: &rowMax) }
            }
            let pivotTolerance = Swift.max(tol.pivot * rowMax, 1e-12)
            // Entries too small for a stable pivot are set aside, not forgotten: a row that no
            // usable entry can repair proves infeasibility only if no entry can.
            var fragile = false
            if !candidateBuffer.contains(where: { Swift.abs($0.entry) > pivotTolerance }) {
                // Dual unbounded, as far as usable pivots go.
                if factor.updatesSinceRefactor > 0 && verifications < 8 && keptAt != iterations {
                    verifications += 1
                    if keepsFactorsToConclude() {
                        recomputeOnKeptFactors = true
                    } else {
                        forceRefactor = true
                    }
                    continue
                }
                let floor = Swift.max(Self.fragilePivotFactor * pivotTolerance, 1e-12)
                candidateBuffer.removeAll { Swift.abs($0.entry) <= floor }
                if candidateBuffer.isEmpty {
                    // The row cannot be repaired by any nonbasic column.
                    lastDualRay = farkasRay(from: rho)
                    return .infeasible
                }
                // A column with a small entry can still repair the row. Calling the problem
                // infeasible would be wrong, so the pivot is taken, and the factorization is
                // rebuilt right after it.
                if fragilePivots >= fragilePivotLimit {
                    throw EngineFailure.numerical(
                        "the dual method found only pivots below the pivot tolerance for an infeasible row, \(fragilePivots) times")
                }
                fragile = true
            } else {
                candidateBuffer.removeAll { Swift.abs($0.entry) <= pivotTolerance }
            }
            // Long step and Harris two-pass. The breakpoints are taken from a heap in the order
            // of the ratio test and are not sorted (SPX-01.5).
            let q = chooseDualEntering(gap: &gap)

            // 4. FTRAN of the entering column and the consistency check on the pivot element.
            ftranColumn(q)
            let alphaR = alpha[r]
            // A small pivot must be well determined: the two computations agree on its digits.
            let agreement = fragile ? 1e-3 * Swift.abs(alphaR) : 1e-6 * (1 + Swift.abs(alphaR))
            if Swift.abs(alphaR) < 1e-11 || Swift.abs(alphaR - rowAlpha[q]) > agreement {
                if factor.updatesSinceRefactor > 0 {
                    forceRefactor = true
                } else {
                    // A fresh factorization disagrees with itself on this row: skip the row
                    // for now and come back to it after other pivots.
                    rejectRow(r)
                }
                continue
            }

            // Flipped columns: one FTRAN of A_F·Δx_F updates the basic values.
            if !flipBuffer.isEmpty {
                for i in 0..<m { work[i] = 0 }
                for f in 0..<flipBuffer.count {
                    let j = Int(flipBuffer[f])
                    let delta = status[j] == .atLower ? upper[j] - lower[j] : lower[j] - upper[j]
                    if j < n {
                        lp.a.axpy(column: j, delta, into: &work)
                    } else {
                        work[j - n] -= delta
                    }
                    basisHash ^= upperToken(j)
                    status[j] = status[j] == .atLower ? .atUpper : .atLower
                    placeNonbasic(j)
                }
                factor.ftran(&work)
                for k in 0..<m { x[Int(head[k])] -= work[k] }
            }

            // Primal step: the leaving variable lands exactly on the bound it violated.
            let target = below ? lower[p] : upper[p]
            let thetaP = (x[p] - target) / alphaR
            if thetaP != 0 {
                for i in 0..<m where alpha[i] != 0 { x[Int(head[i])] -= thetaP * alpha[i] }
                x[q] += thetaP
            }
            x[p] = target

            // DSE weights: w_r is known exactly as ‖ρ‖²; the others need τ = B⁻¹ρ.
            var exactWeight = 0.0
            for i in 0..<m { exactWeight += rho[i] * rho[i] }
            for i in 0..<m { tau[i] = rho[i] }
            factor.ftran(&tau)
            // w_i ← max(w_i − 2κ_iτ_i + κ_i²·w_r, 1e-4) with κ = α/α_r, vectorized through
            // vDSP (§7.5); position r is overwritten with its exact value afterwards.
            Vec.scaledAdd(1 / alphaR, alpha, plus: zeros, into: &work)          // κ
            Vec.multiply(work, tau, into: &tau)                                 // κ ⊙ τ
            Vec.addScaled(-2, tau, to: &dse)
            Vec.multiply(work, work, into: &work)                               // κ²
            Vec.addScaled(exactWeight, work, to: &dse)
            Vec.clip(dse, low: 1e-4, high: .greatestFiniteMagnitude, into: &dse)
            dse[r] = Swift.max(exactWeight / (alphaR * alphaR), 1e-4)

            // Dual step and basis exchange.
            updateDuals(q: q, r: r, leaving: p)
            if !exchange(q: q, r: r, leavingStatus: below ? .atLower : .atUpper) { forceRefactor = true }
            iterations += 1
            iterationsSinceResidualCheck += 1
            if faults.costPerturbationAfter == iterations - started {
                faults.costPerturbationAfter = nil
                perturbCosts()
            }
            if !rejectedList.isEmpty { clearRejectedRows() }
            if blandRemaining > 0 { blandRemaining -= 1 }
            // A small pivot is checked at the top of the next iteration (§6.3).
            if Swift.abs(alphaR) < Self.smallPivot { residualCheckDue = true }
            if fragile {
                fragilePivots += 1
                forceRefactor = true
            }

            if noteBasisAndDetectCycle() && blandRemaining == 0 {
                blandRemaining = 50
                forceRefactor = true
                clearCycleHistory()
            }

            // Stall detection, every 100 iterations: the dual objective should keep growing.
            if iterations % 100 == 0 {
                let progress = objectiveValue()
                // Progress is growth by more than 1e-9 relative since the last check that
                // showed it. As in the second rule below, the comparison is written so that
                // the first check (no reference yet: −∞ + ∞ is NaN, and nothing is ≤ NaN)
                // counts as progress. Written `progress > threshold` it never did: the
                // reference stayed at −∞, and the rule counted every pivot from the call,
                // progress or not (`StallRuleTests`).
                if !(progress <= bestProgressValue + 1e-9 * (1 + Swift.abs(bestProgressValue))) {
                    bestProgressValue = progress
                    lastProgressIteration = iterations
                } else if iterations - lastProgressIteration >= 1_000, config.perturbation.waitsForAStall,
                          !costsPerturbed, degeneracyFraction() > 0.3 {
                    perturbCosts()
                    lastProgressIteration = iterations
                    stallAnswered = true
                }
                // A dual stall is a run of pivots with a zero dual step: the basis changes and
                // the objective does not, whatever share of the basic variables sits on a
                // bound, and whether or not a cost was shifted on the way. The comparison is
                // written so that the first check (no reference yet) and a NaN count as
                // growth: −∞ + ∞ is NaN, and nothing is ≤ NaN.
                let threshold = stallReference + Self.stallProgress * (1 + Swift.abs(stallReference))
                if !(progress <= threshold) {
                    stallReference = progress
                    stallSince = iterations
                } else if iterations - stallSince >= Self.stallWindow, config.perturbation.waitsForAStall,
                          !stallAnswered, !suppressPerturbation {
                    perturbCosts()
                    stallAnswered = true
                    stallSince = iterations
                    lastProgressIteration = iterations
                }
            }
            if shifts > 0 { costsPerturbed = true }
        }
    }

    /// Shifts the cost of every nonbasic column whose reduced cost is on the wrong side (and
    /// cannot be fixed by a flip) so that the reduced cost becomes zero. Returns how many
    /// costs were shifted.
    mutating func shiftCostsToDualFeasibility() -> Int {
        let tolerance = tol.dualFeasibility
        var shifted = 0
        for j in 0..<total where pos[j] < 0 {
            let dj = d[j]
            var wrong = false
            switch status[j] {
            case .atLower: wrong = dj < -tolerance
            case .atUpper: wrong = dj > tolerance
            case .free: wrong = Swift.abs(dj) > tolerance
            default: break
            }
            if wrong {
                cost[j] -= dj
                d[j] = 0
                shifted += 1
            }
        }
        if shifted > 0 { costsPerturbed = true }
        return shifted
    }
}
