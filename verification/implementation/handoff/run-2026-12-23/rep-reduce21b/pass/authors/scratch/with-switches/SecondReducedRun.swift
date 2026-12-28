// The second run of a search behind `presolve: .reduce` (specification v0.2 §7.7).
//
// The presolve that removes rows and columns computes ends of columns from rows, and works with them. Where the
// numbers of a row are large beside what is left of them, such an end is known less well than a point may miss a row
// by (`PresolveWorkspace.isCoarse(_:column:)`), and it can lie inside the model's own: with
// `0.3·x3 + 3·x4 ≤ 23310000000.1125` and `15·x3 + 2·x4 = 15540000005.625` the upper end of x3 is computed as
// 0.3749974568684896, and the one value that x3 has is 0.375. What the reduced problem has for a point is one of the
// model all the same, because every point is judged on the problem as given. That the reduced problem has none, or
// none that is better, is a statement about the reduced problem alone. The presolve says that it worked with
// such an end (`Presolve.restsOnCoarseEnds`), and a search that ends behind one without a proved answer runs once
// more on the problem as given, as with `presolve: .boundsOnly`, which keeps such ends from the problem it searches.
//
// The first run is what it was before there was a second one, and where it ends `.optimal` it is the answer. What is
// taken of the two runs elsewhere is `TakenOfTwoRuns.of(first:isAdmitted:second:)`.

import ZTronLPCore
import ZTronLPNumerics

/// What the rule for two runs reads of an answer: its status, and what its point and its bound are worth in the
/// minimization form.
struct RunEnd: Equatable {
    var status: SolveStatus
    /// The objective at the point; `nil` without one.
    var value: Double? = nil
    /// The bound; `nil` without one.
    var bound: Double? = nil
}

/// Which answer a search behind `presolve: .reduce` that ran twice returns.
enum TakenOfTwoRuns: Equatable {
    /// The answer of the second run.
    case second
    /// The answer of the first run, as it was without a second one.
    case first
    /// The point of the first run, optimal by the bound of the second.
    case firstPointBySecondBound

    /// The rule. `first` is the end of the first run, which has no proved answer: `.infeasible`,
    /// `.infeasibleOrUnbounded`, or `.feasible` with a point that no limit of the caller cut short. `isAdmitted` says
    /// whether the rule for incumbents takes that point on the problem as given. `second` is the end of the run as with
    /// `.boundsOnly`.
    ///
    /// | first run | second run | taken |
    /// |---|---|---|
    /// | `.infeasible` | `.optimal`, `.feasible`, `.unbounded`, `.infeasible` | the second |
    /// | `.infeasible` | `.infeasibleOrUnbounded`, or no answer | the first |
    /// | `.infeasibleOrUnbounded` | any answer | the second |
    /// | `.infeasibleOrUnbounded` | no answer | the first |
    /// | a point | `.unbounded` | the second |
    /// | a point | a point that is as good or better | the second |
    /// | a point that is not admitted | any point | the second |
    /// | a point | `.optimal`, with a worse point and a bound that is not above the first one | the first point, optimal |
    /// | a point | any other worse point | the first |
    /// | a point | no point | the first |
    ///
    /// No answer is `.noSolution` or `.numericalFailure`. Above is by more than two objectives of one answer may
    /// differ (`FinalCheck.isBelow`, 1e-6 of the bound): a first point that is further below the bound of the second
    /// run contradicts it, one of the two is wrong, and nothing is called optimal then.
    static func of(first: RunEnd, isAdmitted: Bool, second: RunEnd) -> TakenOfTwoRuns {
        guard let held = first.value else {
            switch second.status {
            case .optimal, .feasible, .unbounded, .infeasible: return .second
            case .infeasibleOrUnbounded: return first.status == .infeasibleOrUnbounded ? .second : .first
            default: return .first
            }
        }
        if second.status == .unbounded { return .second }
        guard let value = second.value else { return ZZSwitch.on("lost-point") ? .second : .first }
        if !isAdmitted || value <= held || ZZSwitch.on("worse-point") { return .second }
        if second.status == .optimal, !FinalCheck.isBelow(held, second.bound ?? value) || ZZSwitch.on("contradiction") {
            return .firstPointBySecondBound
        }
        return .first
    }
}

extension BranchAndBound {
    /// Whether the search that ended with `first` runs once more, as with `.boundsOnly`: its presolve worked with an
    /// end that is known less well than the limit (`BranchAndBoundAnalysis.restsOnCoarseEnds`), and it ended by itself
    /// without a proved answer. A run that a limit of the caller ended is never made again.
    ///
    /// Asked of the search of a caller alone. The searches inside a search are copies of the strategy that are asked
    /// for something else than the answer of the model: any point (`stopAtFirstIncumbent`), a better one
    /// (`objectiveToBeat`), the best one in certain parts (`admittedOn`).
    func isAskedOnceMore(_ first: BranchAndBoundAnalysis<Engine.Analysis>) -> Bool {
        guard first.restsOnCoarseEnds, !stopAtFirstIncumbent, objectiveToBeat == nil, admittedOn == nil else { return false }
        switch first.status {
        case .infeasible, .infeasibleOrUnbounded, .feasible(stoppedBy: .searchExhausted): return true
        case .optimal: return ZZSwitch.on("after-optimal")
        case .feasible, .noSolution: return ZZSwitch.on("after-a-limit")
        default: return false
        }
    }

    /// The answer of a search of `problem` that ended with `first`: `first` itself, or what is taken of it and of a
    /// second run where it is asked once more (`isAskedOnceMore(_:)`). The second run is the search with
    /// `presolve: .boundsOnly`, the searches inside it too, in what is left of the caller's time (`deadline`) and
    /// nodes; where nothing is left there is none.
    ///
    /// Behind a first run without a point it reports to `sink` as that one did. Behind one with a point it is silent,
    /// and the points of it that are better are reported at its end, so that what a listener sees only gets better. The
    /// nodes and the LP iterations of the answer are those of both runs.
    ///
    /// An error in the second run leaves the answer of the first, with a warning.
    func answer(
        after first: BranchAndBoundAnalysis<Engine.Analysis>, on problem: CompiledLP, context: SolveContext, sink: EventSink,
        started: UInt64, deadline: Deadline
    ) async -> BranchAndBoundAnalysis<Engine.Analysis> {
        guard isAskedOnceMore(first), !Task.isCancelled else { return first }
        var strategy = self
        if !ZZSwitch.on("as-reduced") { strategy.presolve = .boundsOnly }
        strategy.nodeLimit = nodeLimit.map { $0 - first.nodesProcessed }
        var remaining = first.primal == nil ? context : context.silenced()
        remaining.timeLimit = deadline.remainingSeconds
        guard remaining.timeLimit != 0, strategy.nodeLimit.map({ $0 > 0 }) ?? true else { return first }

        let second: BranchAndBoundAnalysis<Engine.Analysis>
        do {
            second = try await strategy.runSearch(
                problem, context: remaining, sink: first.primal == nil ? sink : EventSink(nil), started: started)
        } catch {
            var kept = first
            kept.base.warnings.append(Self.firstRunStandsWarning(first.status, second: "\(error)"))
            kept.base.seconds = secondsSince(started)
            return kept
        }

        let isAdmitted = first.primal.map {
            IncumbentRule.takes($0, on: problem, feasibility: engine.searchTolerances.primalFeasibility)
        } ?? false
        let ends = [first, second].map { answer in
            RunEnd(
                status: answer.status, value: answer.primal.map(problem.internalObjective(at:)),
                // (`reportedObjective` is a change of sign or nothing: its own inverse.)
                bound: answer.bound.map(problem.reportedObjective))
        }
        switch TakenOfTwoRuns.of(first: ends[0], isAdmitted: isAdmitted, second: ends[1]) {
        case .first:
            let warning = Self.firstRunStandsWarning(first.status, second: "\(second.status)")
            return first.counting(second, warnings: first.warnings + [warning], started: started)
        case .second:
            // The points of the second run that are better than the one in hand; all of them where that one is nothing the
            // answer stands on.
            var best = isAdmitted && second.status != .unbounded ? ends[0].value ?? .infinity : .infinity
            var better: [IncumbentEvent] = []
            for found in second.incumbentHistory where problem.reportedObjective(found.objective) < best {
                best = problem.reportedObjective(found.objective)
                let node = first.nodesProcessed + found.node
                better.append(
                    IncumbentEvent(objective: found.objective, node: node, seconds: found.seconds, source: found.source))
                if first.primal != nil {
                    await sink.emit(.newIncumbent(objective: found.objective, node: node, source: found.source))
                }
            }
            return second.counting(
                first, history: first.incumbentHistory + better,
                warnings: [Self.secondRunWarning(first.status)] + second.warnings, started: started)
        case .firstPointBySecondBound:
            let value = ends[0].value ?? 0
            let bound = Swift.min(ends[1].bound ?? value, value)
            var proved = first
            proved.base.status = .optimal
            proved.base.bound = problem.reportedObjective(bound)
            return proved.counting(
                second, gap: (value - bound) / Swift.max(1, Swift.abs(value)),
                warnings: first.warnings + [Self.provedBySecondRunWarning], started: started)
        }
    }

    /// How the warnings of a search that ran twice begin; `first` is how its first run ended.
    private static func ranOnceMore(after first: SolveStatus) -> String {
        "the presolve worked with an end of a column that its numbers do not know well enough (presolve: .reduce), and "
            + "the search ended without a proof (\(first)); it ran once more on the problem as given, as with "
            + "presolve: .boundsOnly"
    }

    /// The warning of an answer that is the second run's.
    static func secondRunWarning(_ first: SolveStatus) -> String {
        ranOnceMore(after: first) + ", and this is the answer of that run"
    }

    /// The warning of an answer that is the first run's; `second` is how the second one ended.
    static func firstRunStandsWarning(_ first: SolveStatus, second: String) -> String {
        ranOnceMore(after: first) + ", and that run had no better answer (\(second)): this is the answer of the first"
    }

    /// The warning of an answer with the point of the first run and the bound of the second.
    static var provedBySecondRunWarning: String {
        ranOnceMore(after: .feasible(stoppedBy: .searchExhausted))
            + ": the point is the first run's, and the bound of the second shows that it is optimal"
    }
}

extension PointSearchEnd {
    /// Whether a limit of the caller, its cancellation or a failure ended the search before it decided anything.
    var isLeftOpen: Bool { outcome == .undecided && reason == nil }
}

extension BranchAndBoundAnalysis {
    /// This answer, one of two runs of a search, with the nodes and the iterations of `other`, the other run, added to its
    /// own and the time since `started`. `gap` and `history` are its own where they are not given.
    func counting(
        _ other: BranchAndBoundAnalysis, gap: Double? = nil, history: [IncumbentEvent]? = nil, warnings: [String],
        started: UInt64
    ) -> BranchAndBoundAnalysis {
        var record = base
        record.warnings = warnings
        record.seconds = secondsSince(started)
        let events = history ?? incumbentHistory
        // (A run that ended at its root has the root's iterations in its root analysis alone, which leaves with it.)
        var both = BranchAndBoundAnalysis(
            base: record, root: root, gap: gap ?? self.gap, nodesProcessed: nodesProcessed + other.nodesProcessed,
            nodesOpen: nodesOpen, lpIterations: lpIterations + Swift.max(other.lpIterations, other.root.simplexIterations),
            incumbents: events.count, incumbentHistory: events, cuts: cuts,
            nodesClosedByPropagation: nodesClosedByPropagation + other.nodesClosedByPropagation)
        both.finalChecks = finalChecks
        return both
    }
}
