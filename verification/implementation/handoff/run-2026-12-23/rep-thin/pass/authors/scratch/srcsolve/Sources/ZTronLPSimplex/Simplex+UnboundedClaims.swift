import ZTronLPCore
import ZTronLPNumerics

// What an answer is worth beside an "unbounded" that nothing proves (specification v0.2 §4.2;
// repair of group DEF-01, finding I).
//
// The second run of a solve is there to repair an answer that misses something on the problem as
// given. Where it says instead that the problem is unbounded, and no ray proves it, the answer it
// was to repair used to be kept as optimal if it missed by less than ten tolerances. On MIPLIB
// 2017's `supportcase35` that answer was wrong: a reduced cost of -2.4e-7 on a slack column with no
// upper bound was all the measure saw of a problem that has no optimum. Such an answer says
// nothing against the claim, and is not kept beside it. One that misses on a side that has a bound
// does: its multipliers put a floor under the objective (`CompiledLP.leavesUnboundedOpen`).

extension Simplex {
    /// Whether a run that ended `status` claimed that its problem is unbounded: it ended so, or
    /// the engine withdrew the claim because no ray passed its check.
    package static func claimsUnbounded(_ status: SolveStatus) -> Bool {
        status == .unbounded || status == .numericalFailure(unverifiedRay)
    }

    /// The ray that proves `original` unbounded, beside a feasible point, from the column `pre`
    /// recorded as improving forever; `nil` where that record proves nothing, or there is none.
    ///
    /// It is the ray of the record (`Presolve.unboundedColumnRay()`) where that passes `rayCheck` at
    /// `tolerance`, the dual feasibility tolerance. Where the check refuses it for the size of its
    /// fall alone, it is the ray in whole numbers beside it (`CompiledLP.provingRay`), if that
    /// falls by more than `tolerance` for each unit of its largest entry. An engine claims
    /// "unbounded" along a column that its pricing took for one that improves; presolve records one
    /// however little it improves, and a cost within the dual tolerance is as good as none (HiGHS's
    /// presolve takes it for 0). `supportcase35` has such a record, with a fall of 7 tolerances
    /// beside terms of 39: the primal simplex ends within every tolerance on that unbounded
    /// problem, and claims nothing.
    package static func provenPresolveRay(_ pre: Presolve, on original: CompiledLP, tolerance: Double) -> [Double]? {
        guard let recorded = pre.unboundedColumnRay() else { return nil }
        if original.rayCheck(recorded, tolerance: tolerance) == nil { return recorded }
        guard let ray = original.provingRay(from: recorded, tolerance: tolerance) else { return nil }
        var fall = 0.0
        var largest = 0.0
        for j in ray.indices where ray[j] != 0 {
            fall -= original.c[j] * ray[j]
            largest = Swift.max(largest, Swift.abs(ray[j]))
        }
        return fall > tolerance * largest ? ray : nil
    }

    /// The warning of a solve whose second run, `run` in words, claimed "unbounded" with nothing
    /// that proves it, beside a near answer that leaves the claim open. `missed` is what that
    /// answer violates on the problem as given.
    package static func unboundedLeftOpenWarning(_ missed: String, by run: String = "the run without scaling") -> String {
        "\(run) concluded \"unbounded\", but no primal ray proves it on the problem as given "
            + "(CompiledLP.rayCheck, and in whole numbers with no tolerance); the answer it was to repair is not "
            + "returned as optimal in its place: it misses the problem as given (\(missed)) on a side that has no "
            + "bound, so nothing in it speaks against the claim; the status of the problem is not established"
    }
}

// MARK: - An optimal answer whose objective falls for ever

// An answer is optimal where no reduced cost has the wrong sign by more than the tolerance, and that is
// measured on the scaled copy, and on the problem as given against the terms that the reduced cost is summed
// from. A problem whose objective falls for ever by less than that for each unit has such an answer too, and
// has no optimum: min −19.5·x1 + (19.5 − 3·2⁻²²)·x2 + x3 with x1 = x2, 1e8·x2 + x3 >= 0 and x >= 0 falls by 7.2e-7 along
// (1, 1, 0), beside terms of 39, for which the measure allows 3.9e-6. A narrower measure would not settle
// it: at every tolerance above 0 there is such a problem (`no_tolerance_proves_an_optimum` in
// `verification/lean/ThinRays.lean`). A ray settles it.
//
// The reduced costs say first whether there can be one (`mayFall`). They bound what the objective falls by
// along every ray, and where that is within the dual tolerance for each unit of the ray's largest entry the answer
// stands: a fall within the tolerance is taken for none here, as presolve's record of one is
// (`provenPresolveRay`) and as HiGHS takes it. Only past that is a ray looked for, by pivots from the basis of the
// answer among the rays alone. A ray that is found is a proof or nothing: it is taken in whole numbers, which hold
// with no tolerance, beside a point that the checker accepts, the answer's own.

extension Simplex {
    /// Whether the objective of `lp`, in the minimization form, may fall by more than `floor` along a ray whose
    /// largest entry is 1, by the reduced costs `d` of one vector of row multipliers: those of the `n` columns, and
    /// then the `m` multipliers.
    ///
    /// Along a ray the objective falls by what each column takes off by its reduced cost and each row by its
    /// multiplier (`the_cost_along_a_direction` in `verification/lean/FallBound.lean`). A column takes something
    /// off only where nothing stops it on the way on which its reduced cost falls; a row too, and it goes as far as
    /// its columns can take it. A column whose reduced cost stands against that way goes no farther than the whole
    /// fall over that cost, so the sum is taken again with the one before
    /// (`how_far_a_column_goes_against_its_cost`). Where it comes to `floor` or less there is no such ray, up to
    /// the rounding of `d` (`nothing_is_lost_within_the_floor`): `false`.
    ///
    /// Beside large terms the wrong signs are the rounding of the reduced costs. So a sum past `floor` is taken once
    /// more without what `fallRounding` units of roundoff on the terms of a column's reduced cost can be, of its own
    /// or of a row's multiplier in it. What falls by no more than that is not looked for.
    ///
    /// `true` is a reason to look for a ray and says nothing of the problem
    /// (`a_wrong_sign_need_not_fall_for_ever`). O(n + m) and the entries of the rows whose multiplier has the wrong
    /// sign, and the stored entries where the first sum is past `floor`.
    package static func mayFall(byMoreThan floor: Double, on lp: CompiledLP, reducedCosts d: [Double]) -> Bool {
        let (n, m, inf) = (lp.n, lp.m, Double.infinity)
        let columns = (0..<n).filter { d[$0] < 0 ? lp.xu[$0] == inf : d[$0] > 0 && lp.xl[$0] == -inf }
        let rows = (0..<m).filter { d[n + $0] < 0 ? lp.ru[$0] == inf : d[n + $0] > 0 && lp.rl[$0] == -inf }
        guard !columns.isEmpty || !rows.isEmpty else { return false }

        /// Whether the sum is past `floor` without what is at most `rounding[j]` on column j.
        func isPastTheFloor(without rounding: [Double]?) -> Bool {
            var most = inf
            for _ in 0..<SimplexConstants.fallBoundPasses {
                var sum = 0.0
                for j in columns where Swift.abs(d[j]) > (rounding?[j] ?? 0) { sum += Swift.abs(d[j]) }
                for i in rows {
                    for p in lp.aT.colStart[i]..<lp.aT.colStart[i + 1] {
                        let j = Int(lp.aT.rowIndex[p])
                        // What the row takes off for each unit that column j goes up by.
                        let share = -d[n + i] * lp.aT.values[p]
                        guard Swift.abs(share) > (rounding?[j] ?? 0), share > 0 ? lp.xu[j] == inf : lp.xl[j] == -inf
                        else { continue }
                        let against = share > 0 ? d[j] : -d[j]
                        sum += Swift.abs(share) * (against > 0 ? Swift.min(1, most / against) : 1)
                    }
                }
                if sum <= floor { return false }
                guard sum < most else { break }
                most = sum
            }
            return true
        }
        guard isPastTheFloor(without: nil) else { return false }
        return isPastTheFloor(
            without: (0..<n).map { j in
                var terms = Swift.abs(lp.c[j])
                for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                    terms += Swift.abs(lp.a.values[p] * d[n + Int(lp.a.rowIndex[p])])
                }
                return SimplexConstants.fallRounding * .ulpOfOne * terms
            })
    }

    /// The problem whose points are the rays of `lp`, with its objective: each bound and each side that is there is
    /// at 0. It has the point 0, at which every basis of `lp` stands, and it is unbounded where `lp` has a ray along
    /// which the objective falls.
    static func rays(of lp: CompiledLP) -> CompiledLP {
        func held(_ bounds: [Double]) -> [Double] { bounds.map { $0.isInfinite ? $0 : 0 } }
        return lp.withColumnBounds(xl: held(lp.xl), xu: held(lp.xu)).withRowBounds(rl: held(lp.rl), ru: held(lp.ru))
    }

    /// `answer`, the answer of a solve of `original`, or "unbounded" where it is optimal and the objective falls
    /// for ever from its point, by more than `floor` for each unit of the largest entry of a ray. `floor` is
    /// the dual tolerance unless the caller names another.
    ///
    /// Where `mayFall` leaves it open, the primal method looks for a ray among the rays of `original` (`rays(of:)`),
    /// from the basis of the answer, not scaled and at the tolerances of the refinement pass. One column outside
    /// the basis need not show it (`no_single_column_shows_the_ray` in `verification/lean/FallBound.lean`), so the
    /// run goes on by pivots, `rayIterations` of them at the most. Measured on 2026-12-25 on 200 seeded models that
    /// fall by 6e-11 to 7e-6 for each unit (`ThinFallRepairTests`), by both methods, with presolve and without: 141
    /// answers were optimal beside a fall past the tolerance, and 126 of them have their ray found. The columns
    /// outside the basis alone, without a pivot, showed 38 of 134 such rays on 300 models of the kind.
    ///
    /// The answer is "unbounded" only where the ray holds in whole numbers with no tolerance and falls by more than
    /// the rounding of its costs (`CompiledLP.wholeRay(near:)`), and by more than `floor`, and the checker of
    /// specification v0.2 §13.4 accepts the point of the answer: that point and that ray are a proof
    /// (`unbounded_of_exactRay` in `verification/lean/RayCheck.lean`). Coefficients typed in decimals, whose rows cancel
    /// along a ray up to a rounding, have no such ray as a rule. In every other case, a limit or a failure of the
    /// run among them, the answer is as it was, with the work of the run counted; what the run defended itself
    /// with is told only beside its ray.
    ///
    /// A problem that arrived with scale factors is left alone: its numbers are not those of the point.
    package func unlessItFallsForEver(
        _ answer: SimplexAnalysis, on original: CompiledLP, byMoreThan floor: Double? = nil, context: SolveContext,
        sink: EventSink? = nil, started: UInt64, deadline: Deadline
    ) async throws -> SimplexAnalysis {
        let floor = floor ?? tolerances.dualFeasibility
        guard case .optimal = answer.status, original.scaling == nil, let point = answer.primal,
            let costs = answer.reducedCosts, costs.count == original.n + original.m,
            Self.mayFall(
                byMoreThan: floor, on: original, reducedCosts: original.sense == .maximize ? costs.map { -$0 } : costs),
            Self.missByTheCheck(point, on: original) <= 1
        else { return answer }

        let tight = SimplexConstants.refinedTolerance
        let strategy = Simplex(
            .primal, pricing: pricing, factorization: factorization, perturbation: perturbation,
            maxIterations: Swift.min(
                SimplexConstants.rayIterations, iterationCap(rows: original.m, columns: original.n)),
            presolve: false, scaling: .none,
            tolerances: .refined(from: tolerances, primal: tight, dual: tight, pivot: tolerances.pivot),
            conclusion: conclusion, rebuildSolveErrorTolerance: rebuildSolveErrorTolerance)
        let rays = Self.rays(of: original)
        var gate = WorkGate(deadline: deadline)
        // No listener: the progress of the run would name an objective that is not the problem's.
        var engine = strategy.engine(
            on: Scaler.scale(rays, mode: .none), given: rays, context: context, sink: nil)
        let run = try await engine.run(
            method: .primal, warmStart: .incremental(parent: answer.basis, changes: []), cutoff: nil,
            iterationLimit: nil, gate: &gate)

        var base = answer.base
        var found: [Double]? = nil
        if case .unbounded = run.status, let ray = run.primalRay.flatMap({ original.wholeRay(near: $0) }) {
            var (fall, largest) = (0.0, 0.0)
            for j in ray.indices where ray[j] != 0 {
                fall -= original.c[j] * ray[j]
                largest = Swift.max(largest, Swift.abs(ray[j]))
            }
            if fall > floor * largest {
                found = ray
                let text = Self.fallsForEverWarning(by: fall / largest)
                await sink?.warn(text)
                base = SolveRecord(
                    status: .unbounded, primal: point, seconds: 0, warnings: answer.warnings + [text],
                    violation: answer.violation, defenses: answer.defenses + engine.defenseLog.events)
            }
        }
        base.seconds = secondsSince(started)
        var result = SimplexAnalysis(
            base: base, method: answer.method, basis: answer.basis, iterations: answer.iterations + run.iterations,
            phase1Iterations: answer.phase1Iterations + run.phase1Iterations,
            refactorizations: answer.refactorizations + run.refactorizations, degeneracy: answer.degeneracy,
            primalRay: found, dualRay: answer.dualRay)
        result.postsolveChecks = answer.postsolveChecks
        result.postsolveViolation = answer.postsolveViolation
        result.postsolveRepairs = answer.postsolveRepairs
        result.forcedRowRepairs = answer.forcedRowRepairs
        return result
    }

    /// The warning of a solve that ended optimal within the tolerances and is "unbounded" by a ray that holds with
    /// no tolerance, along which the objective falls by `fall` for each unit of its largest entry.
    package static func fallsForEverWarning(by fall: Double) -> String {
        "the answer was optimal within the tolerances, and the objective falls for ever from its point, by \(fall) for "
            + "each unit along a ray that holds with no tolerance: less than the measure of an optimum sees beside the "
            + "terms of the costs along it; the answer is \"unbounded\""
    }
}
