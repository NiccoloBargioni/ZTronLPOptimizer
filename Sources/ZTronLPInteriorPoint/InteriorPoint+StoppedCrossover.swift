// What `InteriorPoint` answers when a limit or a cancellation stops the simplex that finishes
// its run (crossover-lite, or the run that decides a stall).
//
// README §2.5: the strategy never returns `.feasible`; a limit or a cancellation gives
// `.noSolution`. The simplex, stopped at a primal-feasible vertex, reports
// `.feasible(stoppedBy:)`. This is the one place that turns its record into the strategy's.

import ZTronLPCore

extension InteriorPoint {
    /// The record this strategy answers with when the simplex that finishes its run ended
    /// with `record`, and the warning that goes with it (nil when the record is unchanged).
    ///
    /// Only `.feasible(stoppedBy:)` is changed: it becomes `.noSolution(stoppedBy:)` with the
    /// same reason and without the point, its objective, its duals and its violation (the
    /// simplex's record carries the violation of its point; an answer without a point has
    /// none: specification v0.2 §4.3, row STB-04.3). The record's bound is not touched here.
    /// `solve` then replaces the bound of an answer of `.noSolution` with the checked bound,
    /// on the problem as given, of the interior iterate's duals
    /// (specification v0.2 §4.4, row STB-03.4), so the simplex's own bound is in `crossover`
    /// alone. The vertex is not lost: the simplex's own analysis, with its status, point and
    /// basis, is `InteriorPointAnalysis.crossover`.
    package static func answer(forCrossover record: SolveRecord) -> (record: SolveRecord, note: String?) {
        guard case .feasible(let reason) = record.status else { return (record, nil) }
        var answer = record
        answer.status = .noSolution(stoppedBy: reason)
        answer.objectiveValue = nil
        answer.primal = nil
        answer.dual = nil
        answer.reducedCosts = nil
        answer.violation = nil
        return (
            answer,
            "the simplex that finishes the run was stopped (\(reason)) at a feasible vertex that is not proven optimal; the interior point answers .noSolution, and the vertex is in `crossover`"
        )
    }
}
