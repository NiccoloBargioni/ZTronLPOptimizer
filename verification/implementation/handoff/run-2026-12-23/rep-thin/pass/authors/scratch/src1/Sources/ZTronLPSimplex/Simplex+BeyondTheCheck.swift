// The name of an optimum of the simplex whose point the independent checker refuses
// (specification v0.2 §13.4; §13.17 item 103; `BeyondTheCheck`, the switch of 2026-12-24).

import ZTronLPCore

extension Simplex {
    /// Whether `point` is beyond the check on `problem`: it misses a bound of a column or a side
    /// of a row by more than the checker of specification v0.2 §13.4 allows there, by the measure
    /// that `withinTheCheck` decides with (`missByTheCheck`, more than 1). A point of another
    /// length or with a value that is not finite is beyond it.
    ///
    /// `false` for a problem that arrived with scale factors: its numbers are not those of the
    /// point, and `withinTheCheck` does not measure it either. A caller's tolerance is not asked:
    /// the measure is the checker's, whatever the engine was allowed.
    /// O(stored entries + rows + columns).
    package static func isBeyondTheCheck(_ point: [Double], on problem: CompiledLP) -> Bool {
        problem.scaling == nil && missByTheCheck(point, on: problem) > 1
    }
}

extension SimplexAnalysis {
    /// This answer of a solve of `problem` under the name that the solve was asked for: with
    /// `.statusOfItsOwn`, `.feasible(stoppedBy: .pointBeyondTheCheck)` where the answer is
    /// `.optimal` and its point is beyond the check (`Simplex.isBeyondTheCheck`). The status is
    /// all that changes. With `.optimalWithWarning`, and for every answer that is not `.optimal`,
    /// the answer itself, and nothing is measured.
    func named(_ name: BeyondTheCheck, on problem: CompiledLP) -> SimplexAnalysis {
        let status = base.status.named(name) { primal.map { Simplex.isBeyondTheCheck($0, on: problem) } ?? false }
        guard status != base.status else { return self }
        var named = self
        named.base.status = status
        return named
    }
}
