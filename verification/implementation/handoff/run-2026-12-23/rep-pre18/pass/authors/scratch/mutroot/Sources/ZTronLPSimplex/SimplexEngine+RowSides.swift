// What a proof of "infeasible" may not call a violation (specification v0.2 §4.3, §13.17
// item 85 (b)).
//
// A model is typed in decimals and stored in doubles. A row of large numbers is then missed, by a
// few units in the last place of its terms, at every point the model was made for, and the
// package's measure of a violation takes no excess under that floor for a property of the point
// (`CompiledLP.roundingFloors`). A Farkas certificate read in exact arithmetic has no floor: it
// proves that the numbers as stored have no point, which is less than was claimed
// (`verification/lean/SideRounding.lean`, `exact_certificate_is_no_proof`).
//
// So an "infeasible" is believed at once only where its certificate still holds with the sides of
// all rows moved out by their rounding (`moved_certificate_proves`); such a claim, and the run
// that made it, are what they were. Where it does not hold there, nothing is decided
// (`a_weak_certificate_decides_nothing`): the method that made the claim runs once more on the
// moved sides, a relaxation whose bound is a bound of the problem
// (`BoundShift.lean`, `relaxed_minimum_bounds_true_minimum`), and whatever it ends in is the
// answer. The same pass looks for the point that an "infeasible" may have overlooked which neither
// method can prove, before the run gives up on it: a certificate worth less than the rounding of
// its own check is one of these. Where it finds none either, the run fails as it would have.
//
// The limit of the check: a row's floor is read at the engine's own point and at the side. A
// point far from the engine's, where the terms of a row are larger than both, can have a larger
// floor (`the_floor_of_another_point_is_not_enough`).

import ZTronLPCore
import ZTronLPNumerics

extension Simplex {
    /// By how much a side of a row is moved out before an "infeasible" is read as proven: four
    /// units in the last place (`CompiledLP.roundingFloorUnits`) of `terms`, the sum of the
    /// magnitudes of the row's terms at a point, or of the side itself where that is larger, and
    /// at most `tolerance` · max(1, |side|). 0 for a side that is infinite, and for a side of 0
    /// of a row whose terms are all 0.
    ///
    /// The side counts because a point that needs the moved side has terms as large as the side,
    /// but for what it was moved by (`verification/lean/SideRounding.lean`,
    /// `a_moved_side_is_used_only_where_the_terms_are_as_large`). The limit protects the answer
    /// from a row whose terms cancel so far that their last places are worth more than the
    /// tolerance of its side: no point may miss a side by more than that.
    ///
    /// `unit` is what 1 in the numbers as given is in those of `side`: the row's scale factor.
    static func sideRounding(_ side: Double, terms: Double, unit: Double, tolerance: Double) -> Double {
        guard side.isFinite else { return 0 }
        let size = Swift.max(terms, Swift.abs(side))
        guard size > 0 else { return 0 }
        let floor = CompiledLP.roundingFloorUnits * size.ulp
        let limit = tolerance * Swift.max(unit, Swift.abs(side))
        // Terms that overflow have no last place: `floor` is not a number then, and the limit holds.
        return floor < limit ? floor : limit
    }

    /// `lower` and `upper`, the bounds of the `n` columns followed by those of the rows, with
    /// the sides of every row moved out by `sideRounding`. `terms` holds the size of each row's
    /// terms at a point (`CompiledLP.rowTermMagnitudes`) and `units` the rows' scale factors.
    static func withMovedSides(
        lower: [Double], upper: [Double], columns n: Int, terms: [Double], units: [Double]?, tolerance: Double
    ) -> (lower: [Double], upper: [Double]) {
        var moved = (lower: lower, upper: upper)
        for i in terms.indices {
            let unit = units?[i] ?? 1
            let j = n + i
            moved.lower[j] -= sideRounding(lower[j], terms: terms[i], unit: unit, tolerance: tolerance)
            moved.upper[j] += sideRounding(upper[j], terms: terms[i], unit: unit, tolerance: tolerance)
        }
        return moved
    }

    /// Whether an "infeasible" of the presolved problem is no proof for `original`, the problem
    /// as given: its ray, mapped back, is no certificate there once the sides of the rows are
    /// moved out by their rounding at the point the run ended on, mapped back too.
    ///
    /// The engine has asked the same of the reduced rows. They do not show it: presolve took
    /// columns out of them, and the side that is left is the difference of two numbers that were
    /// known to their own last places
    /// (`verification/lean/SideRounding.lean`, `the_reduced_row_does_not_know_its_floor`).
    /// False for any other status, for a claim without a ray (a crossed bound, which the
    /// engine's warning names), and for the identity presolve, which took nothing out.
    static func reducedClaimIsWithinRounding(
        _ outcome: SimplexOutcome, presolve pre: Presolve, original: CompiledLP, tolerance: Double
    ) -> Bool {
        guard case .infeasible = outcome.status, let ray = outcome.dualRay else { return false }
        return reducedClaimIsWithinRounding(
            ray: ray, at: outcome.x, presolve: pre, original: original, tolerance: tolerance)
    }

    /// The same question of the claim whose ray is `reducedRay` and whose run ended on `point`, both
    /// of the problem `pre` left and in its units: a search on a reduced problem asks it of its
    /// root LP (`BranchAndBound(presolve: .reduce)`), where it has these two and no outcome.
    ///
    /// The presolve of that search tightens the bounds of columns it keeps and records no step for
    /// it (rule M1, probing), so a ray that leans on such a bound has nothing on the model that
    /// takes its place. The bounds of the reduced problem are read there, where they are the
    /// tighter ones: they hold at every point the presolve kept. `true` says that the ray proves
    /// nothing beyond the last places, and not that there is a point
    /// (`a_weak_certificate_decides_nothing`).
    package static func reducedClaimIsWithinRounding(
        ray reducedRay: [Double], at point: [Double], presolve pre: Presolve, original: CompiledLP, tolerance: Double
    ) -> Bool {
        guard !pre.isIdentityMapping, reducedRay.count == pre.reduced.m, point.count == pre.reduced.n else { return false }
        let ray = pre.expandDual(reducedRay, objective: false)
        var (xl, xu) = (original.xl, original.xu)
        if !pre.hasDualPostsolve {
            for (k, origin) in pre.columnOrigin.enumerated() {
                xl[Int(origin)] = Swift.max(xl[Int(origin)], pre.reduced.xl[k])
                xu[Int(origin)] = Swift.min(xu[Int(origin)], pre.reduced.xu[k])
            }
        }
        let moved = withMovedSides(
            lower: xl + original.rl, upper: xu + original.ru, columns: original.n,
            terms: original.rowTermMagnitudes(at: pre.expandPrimal(point)), units: original.scaling?.rows,
            tolerance: tolerance)
        func holds(_ ray: [Double]) -> Bool {
            CompiledLP.farkasCheck(ray, matrix: original.a, lower: moved.lower, upper: moved.upper).certifies
        }
        return !holds(ray) && !holds(ray.map { -$0 })
    }

    /// The warning of a solve whose reduced problem ended "infeasible" with a ray that is no
    /// certificate on the problem as given beyond the rounding of its rows
    /// (`reducedClaimIsWithinRounding`).
    static let reducedClaimIsWithinRoundingWarning =
        "the presolved problem was concluded infeasible, but its dual ray proves nothing on the problem as given beyond "
        + "the last places its rows are known to; it is solved again without presolve"

    /// The warning of a run whose "infeasible" has no proof beyond the rounding of the numbers as
    /// they are stored (`SimplexEngine.decideOnMovedSides`).
    static let claimIsWithinRoundingWarning =
        "the problem was concluded infeasible without a proof beyond the last places its rows are known to; the method "
        + "runs once more from the same basis with the sides of the rows moved out by that much"

    /// The warning of a run whose pass on the moved sides ended in a numerical failure.
    static func movedSidesFailedWarning(_ reason: String) -> String {
        "the pass on the moved sides ended in a numerical failure (\(reason)); the answer is \"infeasible\", which is "
            + "proven on the numbers as they are stored and not beyond the last places of the rows"
    }
}

extension SimplexEngine {
    /// The bounds with every row's sides moved out by their rounding at the engine's point, where
    /// the run's dual ray, or its negative, is no certificate on them; `nil` where one is, and
    /// without a ray.
    ///
    /// Everything is in the engine's space. Its scale factors are powers of two, so a last place
    /// of the scaled row is the last place of the row as given, scaled.
    func sidesThatUndoTheClaim() -> (lower: [Double], upper: [Double])? {
        guard let ray = lastDualRay else { return nil }
        let moved = Simplex.withMovedSides(
            lower: trueLower, upper: trueUpper, columns: n, terms: lp.rowTermMagnitudes(at: Array(x[0..<n])),
            units: lp.scaling?.rows, tolerance: config.tolerances.primalFeasibility)
        func holds(_ ray: [Double]) -> Bool {
            CompiledLP.farkasCheck(ray, matrix: lp.a, lower: moved.lower, upper: moved.upper).certifies
        }
        return holds(ray) || holds(ray.map { -$0 }) ? nil : moved
    }

    /// What the run does with an "infeasible" that has no proof beyond the rounding of the
    /// numbers as stored: the rows take the sides `moved` and `method`, whose claim it was,
    /// runs once more from the basis it ended on, factored afresh, under the run's cap and gate.
    /// The columns' bounds stay as they are (a branch-and-bound node keeps its bound changes).
    ///
    /// The run keeps the moved sides to its end, the refinement pass and the bound of its
    /// outcome included, and `conclude` puts the sides back. An "infeasible" on them is checked
    /// on them, and not used where the claim had no proof at all: on nearly parallel rows the
    /// ones measured stood against a point within the tolerance. Where the claim is proven on the
    /// numbers as stored the run keeps its ray (`claimAsStored`): a pass that ends in a numerical
    /// failure has settled nothing, and the run then answers as it would have without it.
    mutating func decideOnMovedSides(
        _ moved: (lower: [Double], upper: [Double]), method: Simplex.Method, cutoff: Double?, cap: Int,
        gate: inout WorkGate
    ) async throws -> SimplexOutcome.Status {
        await warn(Simplex.claimIsWithinRoundingWarning)
        restoreTrueData()
        lastPrimalRay = nil
        lastDualRay = nil
        consecutiveResidualFailures = 0
        blandRemaining = 0
        fragilePivots = 0
        clearTaboo()
        for j in n..<total where moved.lower[j] != trueLower[j] || moved.upper[j] != trueUpper[j] {
            sidesAsGiven.append(
                (logical: Int32(j), lower: trueLower[j], upper: trueUpper[j], modified: isModified[j]))
            setTrueBounds(column: j, lower: moved.lower[j], upper: moved.upper[j])
        }
        if faults.failOnMovedSides { throw EngineFailure.numerical("planted by the fault hook") }
        if faults.stopOnMovedSides { throw StopSignal.cancelled }
        try refactorize()
        return try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)
    }

    /// Gives the rows the sides back that `decideOnMovedSides` moved. The basic values stay those
    /// of the moved sides: every run computes them anew.
    mutating func putSidesBack() {
        guard !sidesAsGiven.isEmpty else { return }
        for side in sidesAsGiven {
            let j = Int(side.logical)
            setTrueBounds(column: j, lower: side.lower, upper: side.upper)
            isModified[j] = side.modified
        }
        modifiedColumns.removeAll { !isModified[Int($0)] }
        sidesAsGiven.removeAll(keepingCapacity: true)
    }
}
