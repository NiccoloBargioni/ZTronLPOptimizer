// The name of an optimum of the interior point whose point the independent checker refuses
// (specification v0.2 §13.4; §13.17 item 103; `BeyondTheCheck`, the switch of 2026-12-24).

import ZTronLPCore
import ZTronLPSimplex

extension InteriorPointAnalysis {
    /// This answer of a solve of `problem` under the name that the solve was asked for: with
    /// `.statusOfItsOwn`, `.feasible(stoppedBy: .pointBeyondTheCheck)` where the answer is
    /// `.optimal` and its point is beyond the check, by the measure of the simplex
    /// (`Simplex.isBeyondTheCheck`), which the vertex of the crossover is asked with by default.
    /// The status is all that changes: `crossover` is the record of the run inside and keeps its
    /// own. An interior point without a vertex is measured like any other point. With
    /// `.optimalWithWarning`, and for every answer that is not `.optimal`, the answer itself, and
    /// nothing is measured.
    func named(_ name: BeyondTheCheck, on problem: CompiledLP) -> InteriorPointAnalysis {
        let status = base.status.named(name) { primal.map { Simplex.isBeyondTheCheck($0, on: problem) } ?? false }
        guard status != base.status else { return self }
        var named = self
        named.base.status = status
        return named
    }
}
