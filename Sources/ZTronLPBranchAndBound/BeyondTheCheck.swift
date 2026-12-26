// The name of an optimum of a search whose point the independent checker refuses (specification
// v0.2 §13.4; §13.17 item 103; `BeyondTheCheck`, the switch of 2026-12-24).

import ZTronLPCore

extension FinalCheck {
    /// Whether `point` is beyond the check on `problem`: the final check's measure of the
    /// checker of specification v0.2 §13.4 does not accept it (`isAcceptedByTheChecker`, which
    /// asks a hair more than the checker does, so a point that is not beyond it here is one the
    /// checker accepts). It is the measure by which a search records `.pointRulesDisagreed`.
    /// O(stored entries + rows + columns).
    package static func isBeyondTheCheck(_ point: [Double], on problem: CompiledLP) -> Bool {
        !isAcceptedByTheChecker(point, on: problem)
    }
}

extension BranchAndBoundAnalysis {
    /// This answer of a search of `problem` under the name that the solve was asked for: with
    /// `.statusOfItsOwn`, `.feasible(stoppedBy: .pointBeyondTheCheck)` where the answer is
    /// `.optimal` and its point is beyond the check (`FinalCheck.isBeyondTheCheck`). The status
    /// is all that changes: the point, the bound and the gap are the ones the search proved, and
    /// `root` is the record of the LP solve inside and keeps its own status. With
    /// `.optimalWithWarning`, and for every answer that is not `.optimal`, the answer itself, and
    /// nothing is measured.
    func named(_ name: BeyondTheCheck, on problem: CompiledLP) -> BranchAndBoundAnalysis {
        let status = base.status.named(name) { primal.map { FinalCheck.isBeyondTheCheck($0, on: problem) } ?? false }
        guard status != base.status else { return self }
        var named = self
        named.base.status = status
        return named
    }
}
