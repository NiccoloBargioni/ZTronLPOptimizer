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
    /// same reason and without the point, its objective and its duals. A bound the simplex
    /// proved stays. The vertex is not lost: the simplex's own analysis, with its status,
    /// point and basis, is `InteriorPointAnalysis.crossover`.
    package static func answer(forCrossover record: SolveRecord) -> (record: SolveRecord, note: String?) {
        guard case .feasible(let reason) = record.status else { return (record, nil) }
        var answer = record
        answer.status = .noSolution(stoppedBy: reason)
        answer.objectiveValue = nil
        answer.primal = nil
        answer.dual = nil
        answer.reducedCosts = nil
        return (
            answer,
            "the simplex that finishes the run was stopped (\(reason)) at a feasible vertex that is not proven optimal; the interior point answers .noSolution, and the vertex is in `crossover`"
        )
    }
}
