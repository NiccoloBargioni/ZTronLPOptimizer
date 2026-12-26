// What the portfolio's final check asks of a strategy's answer (specification v0.2 §13.4, row
// DEF-04.10).

import ZTronLPBranchAndBound
import ZTronLPCore

/// An analysis that counts the final checks its own strategy ran on the answer it returns.
protocol FinalCheckCounting {
    var finalChecks: Int { get }
}

extension BranchAndBoundAnalysis: FinalCheckCounting {}

extension FinalCheck {
    /// Whether an answer with this status claims a point of the problem. The portfolio's check
    /// is for those. A point that comes with another status is not the answer: it goes on as
    /// the strategy returned it, with the strategy's status and message and the `violation` of
    /// its record.
    ///
    /// - `.optimal`, `.feasible`: the point is the answer.
    /// - `.unbounded`: the point is half of it, the one the ray leaves from
    ///   (`status(withoutThePointOf:)`). It has no objective to compare.
    /// - `.infeasible`: the point the simplex ended on. The claim is that every point misses a
    ///   bound, this one too, and its proof is the engine's: a dual ray it checked, or bounds
    ///   that cross.
    /// - `.infeasibleOrUnbounded`: no strategy of the package returns a point with it.
    /// - `.noSolution`: the point an engine was at when it was stopped. The answer says itself
    ///   that it is no solution.
    /// - `.numericalFailure`: the point a failed run was at. The strategy's own message says
    ///   what failed; the message of this check would hide it.
    static func claimsAPoint(_ status: SolveStatus) -> Bool {
        switch status {
        case .optimal, .feasible, .unbounded: return true
        case .infeasible, .infeasibleOrUnbounded, .noSolution, .numericalFailure: return false
        }
    }

    /// What is left of an answer with `status` when the check refuses its point.
    ///
    /// Of `.optimal` and `.feasible` nothing is: the answer is the failure. `.unbounded` makes
    /// two claims, a point of the problem and a ray along which the objective improves forever.
    /// A refused point takes the first away and leaves the second, which the engine checked
    /// (`CompiledLP.rayCheck`): the model is unbounded if it has a point and infeasible if it
    /// has none. That is `.infeasibleOrUnbounded`, and what the search answers where it has a
    /// ray and shows no point (§9.5).
    ///
    /// Neither of the two simpler rules is right there. An engine measures the point of an
    /// "unbounded" on its scaled problem alone (finding F4 of STB-01), so the point of a right
    /// answer can miss a bound of the problem as given: of the right answers of the simplex on
    /// 600 models, 1 in 1,192 at the default tolerances and 8 in 1,194 at a hundred times them
    /// are refused here, and a failure would lose them. And a point handed on unchecked lets
    /// a wrong answer leave as right: on models with a ray and two rows that contradict each
    /// other by 1e-6 to 1e-4 of their side, the simplex says "unbounded" in 66 of 1,800 runs,
    /// and 61 of the 66 points are refused here.
    static func status(withoutThePointOf status: SolveStatus) -> SolveStatus {
        status == .unbounded ? .infeasibleOrUnbounded : .numericalFailure(failure)
    }

    /// Why a portfolio refuses the answer one of its strategies gave to `problem`, in one line;
    /// `nil` where it hands the answer on: the point passes, the status claims none
    /// (`claimsAPoint(_:)`), or the answer came without one, which leaves nothing to check.
    ///
    /// The point is held to the default feasibility tolerance, `Tolerances().primalFeasibility`:
    /// a portfolio does not know its strategies' own. A strategy that made this check itself on
    /// `problem` (`madeByTheStrategy(_:on:)`) made it at its own tolerance, and its point is not
    /// held to another. It is then asked only what no tolerance of a strategy decides: as many
    /// values as columns, all finite, whole numbers in the integer columns or the tolerances of
    /// the independent checker, and the reported objective. What passed the strategy's check
    /// passes this one: with `feasibility: .infinity` each condition is the same or weaker.
    static func refusal(of answer: AnySolutionAnalysis, on problem: CompiledLP) -> String? {
        guard claimsAPoint(answer.status), let point = answer.primal else { return nil }
        let checked = madeByTheStrategy(answer, on: problem)
        return refusal(
            of: point, objective: answer.objectiveValue, on: problem,
            feasibility: checked ? .infinity : Tolerances().primalFeasibility)
    }

    /// Whether the strategy behind `answer` made the final check itself, on `problem`: its
    /// record counts one, and the violation the record states is the one its point has on
    /// `problem`. The second part is for a strategy that hands `problem` to a search in another
    /// form and returns the search's analysis as it is: that check was made on another problem,
    /// and says nothing about this one.
    static func madeByTheStrategy(_ answer: AnySolutionAnalysis, on problem: CompiledLP) -> Bool {
        guard checksCounted(by: answer) > 0, let point = answer.primal, point.count == problem.n else { return false }
        return answer.violation == Violation(of: point, on: problem)
    }

    /// The final checks that `analysis`, or the analysis it wraps, says its strategy made; 0
    /// where none of them counts any.
    static func checksCounted(by analysis: any SolutionAnalysis) -> Int {
        if let counting = analysis as? any FinalCheckCounting { return counting.finalChecks }
        if let erased = analysis as? AnySolutionAnalysis { return checksCounted(by: erased.concrete) }
        if let decorator = analysis as? any AnalysisDecorator { return checksCounted(by: decorator.base) }
        return 0
    }
}
