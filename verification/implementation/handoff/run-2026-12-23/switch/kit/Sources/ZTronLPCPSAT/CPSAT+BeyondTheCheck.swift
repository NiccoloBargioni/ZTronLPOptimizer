// The name of an optimum of CP-SAT whose point the independent checker refuses (specification
// v0.2 §13.4; §13.17 item 103; `BeyondTheCheck`, the switch of 2026-12-24).

import ZTronLPCore
import ZTronLPSimplex

extension CPSAT {
    /// `status`, the status of an answer of a solve of `problem` whose point is `point`, under the
    /// name that the solve was asked for: with `.statusOfItsOwn`,
    /// `.feasible(stoppedBy: .pointBeyondTheCheck)` where the status is `.optimal` and the point
    /// is beyond the check by the measure of the simplex (`Simplex.isBeyondTheCheck`). In every
    /// other case the status itself, and nothing is measured.
    ///
    /// CP-SAT returns whole values that hold its own reading of the rows, in whole numbers, and
    /// it checks its point before it returns it (`violation(of:in:)`). No answer of it is known
    /// that this renames. The name is given here so that no strategy of the package calls a
    /// point optimal that its measure of the checker's rule refuses, once it is asked not to.
    static func named(
        _ status: SolveStatus, _ name: BeyondTheCheck, at point: [Double]?, on problem: CompiledLP
    ) -> SolveStatus {
        status.named(name) { point.map { Simplex.isBeyondTheCheck($0, on: problem) } ?? false }
    }
}
