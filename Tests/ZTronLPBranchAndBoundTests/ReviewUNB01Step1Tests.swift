import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

// The code review of step UNB-01.1 (the package option `stopAtFirstIncumbent`, the close
// reason `.firstIncumbent` and its status `.feasible(stoppedBy: .nodeLimit)`), on the tree
// after the whole group UNB-01. One finding (a sentence of a doc comment), and the
// confirmations of what the group's tests do not pin.

private let inf = Double.infinity

/// The 20-column knapsack of the group's tests (`UnboundedRelaxationTests.knapsack`).
private func reviewKnapsack(columns n: Int) -> CompiledLP {
    let weights = (0..<n).map { Double(11 + ($0 * 37) % 23) }
    let values = (0..<n).map { weights[$0] + Double(($0 * 17) % 7) }
    return denseMIP(
        c: values, rows: [weights], rl: [-inf], ru: [(weights.reduce(0, +) / 2).rounded(.down)],
        xu: [Double](repeating: 1, count: n), integer: Array(0..<n), sense: .maximize)
}

/// A tree with the option set and a root whose two children are open, both of bound 0.
private func reviewTreeWithOpenChildren() async -> SearchTree<Int> {
    let tree = SearchTree<Int>(
        columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
        memoryBudget: .max, objectiveStep: 0, started: Deadline.now, stopAtFirstIncumbent: true)
    let root = Node<Int>(id: 0, changes: [], bound: 0, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)
    let child = NodeDraft<Int>(changes: [], bound: 0, depth: 1, estimate: 0, parentState: nil, branch: nil)
    _ = await tree.begin(root: root, children: [child, child], iterations: 0)
    return tree
}

@Suite struct ReviewUNB01Step1FindingTests {
    /// Finding 1 (medium by the brief's scale: a false sentence in a doc comment; no effect at
    /// run time, since the one reader of the status, `feasibilitySearch`, reads the point
    /// whatever the status). The doc comment of `BranchAndBound.stopAtFirstIncumbent`
    /// (Sources/ZTronLPBranchAndBound/BranchAndBound.swift, lines 332 to 337) says, with no
    /// condition, that "the answer is that point with the status
    /// `.feasible(stoppedBy: .nodeLimit)`". It is false in two cases the code builds on
    /// purpose:
    /// - a model with integer columns whose presolve (`presolve: .reduce`) removes them all
    ///   has no tree: the answer is `.optimal` (the confirmation
    ///   `withoutATreeTheOptionLeavesTheAnswerOptimal`; the doc's last sentence covers only "a
    ///   model without integer columns");
    /// - a tree that a limit closed before the first point came keeps the limit's reason ("the
    ///   first reason wins", the code's own comment in `SearchTree.offerIncumbent`): the
    ///   status is then that limit's, e.g. `.feasible(stoppedBy: .timeLimit)` (the
    ///   confirmation `aLimitThatClosedTheTreeFirstKeepsItsReason`).
    /// The doc of `SearchTree.stopAtFirstIncumbent` ("the first incumbent closes the tree with
    /// the reason `.firstIncumbent`") says the same without the condition.
    /// Fails while the sentence stands (1 issue).
    @Test func theOptionsDocDoesNotPromiseOneStatusUnconditionally() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/BranchAndBound.swift"), encoding: .utf8)
        let flat = text.replacingOccurrences(of: "\n    /// ", with: " ")
        let sentence = "and the answer is that point with the status `.feasible(stoppedBy: .nodeLimit)`."
        let stands = flat.contains(sentence)
        #expect(
            !stands,
            "the doc of `stopAtFirstIncumbent` promises the status `.feasible(stoppedBy: .nodeLimit)` with no condition")
    }
}

@Suite struct ReviewUNB01Step1ConfirmationTests {
    /// Several workers, no heuristics: the first incumbent comes from a node LP while other
    /// workers are running (the group's test with several workers takes its point from the
    /// root's rounding, before a worker starts). Five runs with 8 threads: one incumbent, one
    /// `.newIncumbent` event, `.finished` last with the answer's status
    /// `.feasible(stoppedBy: .nodeLimit)`, a point the incumbent rule admits whose objective is
    /// the history's.
    @Test func severalWorkersWithoutHeuristicsTakeOnePoint() async throws {
        let lp = reviewKnapsack(columns: 20)
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        for run in 0..<5 {
            var strategy = BranchAndBound(heuristics: .none, deterministic: false)
            strategy.stopAtFirstIncumbent = true
            let tap = EventTap()
            var context = SolveContext()
            context.threads = 8
            context.progress = tap.callback
            let answer = try await strategy.solve(lp, context: context)
            let events = await tap.finish()
            #expect(answer.status == .feasible(stoppedBy: .nodeLimit), "run \(run): \(answer.status)")
            #expect(answer.incumbents == 1 && answer.incumbentHistory.count == 1, "run \(run): \(answer.incumbents)")
            let point = try #require(answer.primal, "run \(run)")
            #expect(IncumbentRule.admits(point, on: lp, feasibility: feasibility), "run \(run)")
            #expect(answer.objectiveValue == answer.incumbentHistory.first?.objective, "run \(run)")
            let found = events.filter { if case .newIncumbent = $0 { true } else { false } }
            #expect(found.count == 1, "run \(run): \(found.count) incumbent events")
            if case .finished(let status, _) = events.last {
                #expect(status == answer.status, "run \(run): \(status)")
            } else {
                Issue.record("run \(run): the last event is not `.finished`")
            }
            #expect(events.filter { if case .finished = $0 { true } else { false } }.count == 1, "run \(run)")
        }
    }

    /// The order in `offerIncumbent` the author's report states: the close comes before the
    /// gap test, so a first point that closes the gap still ends the tree with
    /// `.firstIncumbent`. Kills the mutant that moves the close after `checkGapAndMemory`
    /// (the reason is then `.gapReached`, an `.optimal` answer), which the group's tests let
    /// pass: their tree has no open node, and their searches either keep a gap open at the
    /// first point or carry no checked bound.
    @Test func theFirstIncumbentClosesBeforeTheGapTest() async {
        let tree = await reviewTreeWithOpenChildren()
        let events = await tree.offerIncumbent(objective: 0, x: [0], node: 1, source: "test", reportedObjective: 0)
        #expect(events?.count == 1)
        let reason = await tree.closeReason
        #expect(reason == .firstIncumbent, "\(String(describing: reason))")
    }

    /// A tree that a limit closed before its first point keeps the limit's reason, and still
    /// takes that point (a node in flight that finds it: the search for a point reads it
    /// whatever the status); a second point is refused. Kills the mutant that refuses every
    /// point of a closed tree (`if stopAtFirstIncumbent, closed { return nil }`), which the
    /// group's tests let pass.
    @Test func aLimitThatClosedTheTreeFirstKeepsItsReason() async {
        let tree = await reviewTreeWithOpenChildren()
        await tree.close(.timeLimit)
        let first = await tree.offerIncumbent(objective: 3, x: [1], node: 1, source: "test", reportedObjective: 3)
        #expect(first?.count == 1, "the point is taken")
        let reason = await tree.closeReason
        #expect(reason == .timeLimit, "\(String(describing: reason))")
        let second = await tree.offerIncumbent(objective: 1, x: [0], node: 2, source: "test", reportedObjective: 1)
        #expect(second == nil, "a second point is not taken")
        let summary = await tree.summary()
        #expect(summary.incumbentHistory.count == 1 && summary.incumbent.x == [1])
    }

    /// A model with integer columns whose integer column `.reduce` removes (x fixed at 2):
    /// no tree, so the option changes nothing and the answer is `.optimal` with one
    /// incumbent and an admitted point; with `.boundsOnly` the column stays, the tree takes
    /// the root's point and the answer is `.feasible(stoppedBy: .nodeLimit)`. The point is
    /// there either way, which is what the search for a point reads.
    @Test func withoutATreeTheOptionLeavesTheAnswerOptimal() async throws {
        // min −y  s.t.  x + y ≤ 6, x ∈ [2, 2] integer, y ∈ [0, 5]: optimum −4 at (2, 4).
        let lp = denseMIP(c: [0, -1], rows: [[1, 1]], rl: [-inf], ru: [6], xl: [2, 0], xu: [2, 5], integer: [0])
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        for (presolve, expected) in [
            (MILPPresolve.reduce, SolveStatus.optimal), (.boundsOnly, .feasible(stoppedBy: .nodeLimit)),
        ] {
            var strategy = BranchAndBound(presolve: presolve, deterministic: true)
            strategy.stopAtFirstIncumbent = true
            let answer = try await strategy.solve(lp)
            #expect(answer.status == expected, "\(presolve): \(answer.status)")
            #expect(answer.incumbents == 1, "\(presolve): \(answer.incumbents)")
            #expect(answer.primal.map { IncumbentRule.admits($0, on: lp, feasibility: feasibility) } == true, "\(presolve)")
        }
    }
}
