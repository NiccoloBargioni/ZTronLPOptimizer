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
