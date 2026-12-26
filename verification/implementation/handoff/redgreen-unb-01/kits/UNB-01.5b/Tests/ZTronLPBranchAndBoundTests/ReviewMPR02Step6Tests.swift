// Review of step MPR-02.6 (specification v0.2, group MPR-02: the outcomes of the presolve in a
// search with `BranchAndBound(presolve: .reduce)`), 2026-12-22.
// Target: ZTronLPBranchAndBoundTests.
//
// `ReviewMPR02Step6FindingTests`: one bare failing test per finding a test can show.
// `ReviewMPR02Step6ConfirmationTests`: what the review checked and found sound that the
// group's own tests (`ReducedSearchTests`) do not pin.

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// The hand-built models of the review.
enum ReviewMPR02Step6Models {
    static let inf = Double.infinity

    /// Maximize 5·x0 + x1 − x2 − x3: x0 fixed at 2, x1 in no row with no upper bound (it rises
    /// forever), x2 + x3 ≥ 1. The presolve keeps columns 2 and 3 alone and records column 1:
    /// an original index that is not a reduced one.
    static func emptyColumnInTheMiddleMaximized() -> CompiledLP {
        denseMIP(
            c: [5, 1, -1, -1], rows: [[0, 0, 1, 1]], rl: [1], ru: [inf], xl: [2, 0, 0, 0], xu: [2, inf, 3, 3],
            integer: [0, 1, 2], sense: .maximize)
    }

    /// Minimize x0 + x1 + x2: x0 in no row with no lower bound (it falls forever, direction −1),
    /// x1 + x2 ≥ 1.
    static func columnThatFallsForever() -> CompiledLP {
        denseMIP(c: [1, 1, 1], rows: [[0, 1, 1]], rl: [1], ru: [inf], xl: [-inf, 0, 0], xu: [5, 3, 3], integer: [0, 1])
    }

    /// Minimize −x0 + x2 + x3: x0 (integer) and a slack s = x1 (no cost, [0, ∞)) in
    /// x0 − s = 0; x2 + x3 ≥ 1. Rule P5 takes the slack out, x0 is left in no row and is
    /// recorded; the ray of the problem as given moves s with x0.
    static func columnWithARemovedSlack() -> CompiledLP {
        denseMIP(
            c: [-1, 0, 1, 1], rows: [[1, -1, 0, 0], [0, 0, 1, 1]], rl: [0, 1], ru: [0, inf], xl: [0, 0, 0, 0],
            xu: [inf, inf, 3, 3], integer: [0, 2])
    }

    /// Minimize 5·x0 − x1 + x2 with x0 + x1 + x2 ≥ 1, x0 fixed at 2, x1 with no upper bound:
    /// the presolve removes every row and column (outcome `.solved`) and records column 1.
    /// The model is unbounded: (2, t, 0) holds the row for every t ≥ 0, objective 10 − t.
    static func solvedWithARecord() -> CompiledLP {
        denseMIP(c: [5, -1, 1], rows: [[1, 1, 1]], rl: [1], ru: [inf], xl: [2, 0, 0], xu: [2, inf, 3], integer: [0, 1, 2])
    }

    /// An empty column that improves forever beside 2·x1 − 2·x2 + 2·x3 = 1 over integers in
    /// [0, 3]: the relaxation has points, the model none (the left side is even).
    static func recordWithoutAnIntegerPoint() -> CompiledLP {
        denseMIP(
            c: [-1, 0, 0, 0], rows: [[0, 2, -2, 2]], rl: [1], ru: [1], xl: [0, 0, 0, 0], xu: [inf, 3, 3, 3],
            integer: [0, 1, 2, 3])
    }

    /// Maximize −5·x0 + x1 + x2: x0 fixed at 2, x1 ≤ 4 integer in no row, x2 ≤ 3 in x2 ≤ 2.
    /// The presolve solves it (`.solved`): (2, 4, 2), objective −4.
    static func solvedMaximized() -> CompiledLP {
        denseMIP(
            c: [-5, 1, 1], rows: [[0, 0, 1]], rl: [-inf], ru: [2], xl: [2, 0, 0], xu: [2, 4, 3], integer: [0, 1],
            sense: .maximize)
    }

    /// `emptyColumnInTheMiddleMaximized` with the cost 1e-12 on column 1: recorded, and its ray
    /// does not pass the check (the fall is below the tolerance).
    static func refusedRecordMaximized() -> CompiledLP {
        denseMIP(
            c: [5, 1e-12, -1, -1], rows: [[0, 0, 1, 1]], rl: [1], ru: [inf], xl: [2, 0, 0, 0], xu: [2, inf, 3, 3],
            integer: [0, 1, 2], sense: .maximize)
    }
}

/// The warnings of step 6, by a part of their words.
private func saysTheRecord(_ warnings: [String]) -> Int {
    warnings.filter { $0.contains("improves the objective forever") }.count
}

private func saysTheRefusal(_ warnings: [String]) -> Int {
    warnings.filter { $0.contains("does not pass the check") }.count
}

@Suite("Review MPR-02.6: findings")
struct ReviewMPR02Step6FindingTests {
    /// Finding 1 (medium, doc comments). The doc of `MILPPresolve.reduce` says "a model it
    /// solves is `.optimal` at the expanded point", row MPR-02.6 says "`.solved` answers
    /// `.optimal`", and `Presolve.Outcome.solved` says "`expandPrimal([])` is an optimal
    /// solution". All three rest on a `.solved` outcome having no record of a column that
    /// improves forever, and that does not hold: on `solvedWithARecord` the presolve of
    /// `.reduce` ends `.solved` with `unboundedColumn == 1`, `expandPrimal([])` is (2, 0, 0)
    /// with the objective 10, and (2, 1e6, 0) holds every row with the objective 10 − 1e6.
    /// The search answers `.infeasibleOrUnbounded` there, which is right (the confirmation
    /// `aSolvedPresolveWithARecordAnswersTheRecord`); the sentences are what is wrong.
    /// Fails: the outcome is `.solved` and the record is set. Repair: either the presolve
    /// ends `.reduced` (not `.solved`) where it holds a record, or the three sentences say
    /// that the record comes first; with the second repair this test goes, and the
    /// confirmation stays.
    @Test func aSolvedOutcomeCarriesNoRecordOfAColumnThatImprovesForever() {
        let lp = ReviewMPR02Step6Models.solvedWithARecord()
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: Simplex(.primal).searchTolerances)
        let solvedWithRecord = pre.outcome == .solved && pre.unboundedColumn != nil
        let atSolved = pre.expandPrimal([])
        let farther = [2, 1e6, 0.0]
        #expect(!solvedWithRecord, "the presolve ends \(pre.outcome) with the record \(String(describing: pre.unboundedColumn)); expandPrimal([]) = \(atSolved), objective \(lp.objective(at: atSolved)); \(farther) misses the model by \(lp.maxViolation(at: farther)) with the objective \(lp.objective(at: farther))")
    }
}

@Suite("Review MPR-02.6: confirmations")
struct ReviewMPR02Step6ConfirmationTests {
    let tolerances = Simplex(.primal).searchTolerances

    /// The record answers in the columns of the problem as given, under maximization: the
    /// warning names column 1 (an original index; the reduced problem keeps columns 2 and 3),
    /// with the primal simplex, the dual simplex and the interior point. The default search
    /// has none of step 6's words: until group UNB-01 it answered `.infeasibleOrUnbounded`
    /// with "the LP relaxation is unbounded", as before this group; since then (specification
    /// v0.2 §9.5) `.unbounded` with the warning of its proof, a feasible point and the root's
    /// ray, and no other.
    @Test func theRecordIsReadInTheOriginalColumnsUnderMaximization() async throws {
        let lp = ReviewMPR02Step6Models.emptyColumnInTheMiddleMaximized()
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: tolerances)
        #expect(pre.unboundedColumn == 1 && pre.columnOrigin == [2, 3] && pre.unboundedDirection == 1, "record \(String(describing: pre.unboundedColumn)), kept \(pre.columnOrigin)")
        #expect(Simplex.presolveRayHolds(pre, on: lp, tolerance: tolerances.dualFeasibility))
        let answers = [
            try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp).base,
            try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true).solve(lp).base,
            try await BranchAndBound(engine: InteriorPoint(), presolve: .reduce, deterministic: true).solve(lp).base,
        ]
        for answer in answers {
            #expect(answer.status == .infeasibleOrUnbounded && answer.primal == nil && answer.objectiveValue == nil && answer.bound == nil, "\(answer.status)")
            #expect(answer.warnings.filter { $0.hasPrefix("presolve found that column 1 improves") }.count == 1, "warnings: \(answer.warnings)")
            #expect(!answer.warnings.contains("the LP relaxation is unbounded"), "warnings: \(answer.warnings)")
        }
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(plain.status == .unbounded && plain.warnings == [BranchAndBound<Simplex>.unboundedProofWarning], ".boundsOnly: \(plain.status), \(plain.warnings)")
    }

    /// A column that falls forever (direction −1), and a column whose ray moves a slack that
    /// rule P5 removed: the ray the search checks is the problem's as given (the column alone
    /// does not pass, the column with its slack does), and the answer is the record's.
    @Test func theRecordsRayIsThatOfTheProblemAsGiven() async throws {
        let falls = ReviewMPR02Step6Models.columnThatFallsForever()
        let fallsPre = BranchAndBound(presolve: .reduce).rootPresolve(falls, tolerances: tolerances)
        #expect(fallsPre.unboundedColumn == 0 && fallsPre.unboundedDirection == -1)
        let first = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(falls)
        #expect(first.status == .infeasibleOrUnbounded && saysTheRecord(first.warnings) == 1, "\(first.status), \(first.warnings)")

        let slack = ReviewMPR02Step6Models.columnWithARemovedSlack()
        let slackPre = BranchAndBound(presolve: .reduce).rootPresolve(slack, tolerances: tolerances)
        #expect(slackPre.unboundedColumn == 0 && slackPre.unboundedColumnRay() == [1, 1, 0, 0], "record \(String(describing: slackPre.unboundedColumn)), ray \(String(describing: slackPre.unboundedColumnRay()))")
        #expect(slack.rayCheck([1, 0, 0, 0], tolerance: tolerances.dualFeasibility) != nil, "the column alone passes the check")
        #expect(Simplex.presolveRayHolds(slackPre, on: slack, tolerance: tolerances.dualFeasibility))
        let second = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(slack)
        #expect(second.status == .infeasibleOrUnbounded && saysTheRecord(second.warnings) == 1 && saysTheRefusal(second.warnings) == 0, "\(second.status), \(second.warnings)")
    }

    /// A presolve that ends `.solved` and holds a record: the record comes first, and the
    /// answer is `.infeasibleOrUnbounded`, not `.optimal` at `expandPrimal([])`, which would
    /// be a wrong answer: (2, t, 0) holds the model's row for every t with the objective
    /// 10 − t. With the three engines. (Finding 1 is about the sentences that say otherwise.)
    @Test func aSolvedPresolveWithARecordAnswersTheRecord() async throws {
        let lp = ReviewMPR02Step6Models.solvedWithARecord()
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: tolerances)
        #expect(pre.outcome == .solved && pre.unboundedColumn == 1, "\(pre.outcome), \(String(describing: pre.unboundedColumn))")
        let far = [2, 1e6, 0.0]
        #expect(lp.maxViolation(at: far).rows == 0 && lp.objective(at: far) < -1e5)
        let answers = [
            try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp).base,
            try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true).solve(lp).base,
            try await BranchAndBound(engine: InteriorPoint(), presolve: .reduce, deterministic: true).solve(lp).base,
        ]
        for answer in answers {
            #expect(answer.status == .infeasibleOrUnbounded && answer.primal == nil, "\(answer.status) at \(String(describing: answer.primal))")
            #expect(saysTheRecord(answer.warnings) == 1, "warnings: \(answer.warnings)")
        }
    }

    /// A refused record under maximization, after a fixed column: the search is the
    /// `.boundsOnly` search to the last bit (status, objective, bound, point, nodes,
    /// iterations) with the primal simplex and the interior point, plus one warning.
    @Test func aRefusedRecordUnderMaximizationIsTheBoundsOnlySearch() async throws {
        let lp = ReviewMPR02Step6Models.refusedRecordMaximized()
        let pre = BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: tolerances)
        #expect(pre.unboundedColumn == 1 && !Simplex.presolveRayHolds(pre, on: lp, tolerance: tolerances.dualFeasibility))
        let reduced = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        let reducedInterior = try await BranchAndBound(engine: InteriorPoint(), presolve: .reduce, deterministic: true).solve(lp)
        let plainInterior = try await BranchAndBound(engine: InteriorPoint(), deterministic: true).solve(lp)
        let pairs: [(SolveRecord, SolveRecord, [Int], String)] = [
            (reduced.base, plain.base, [reduced.nodesProcessed, plain.nodesProcessed, reduced.lpIterations, plain.lpIterations], "primal simplex"),
            (reducedInterior.base, plainInterior.base,
             [reducedInterior.nodesProcessed, plainInterior.nodesProcessed, reducedInterior.lpIterations, plainInterior.lpIterations],
             "interior point"),
        ]
        let refused = BranchAndBound<Simplex>.refusedUnboundedColumnWarning
        for (r, p, counts, label) in pairs {
            #expect(r.status == p.status && r.objectiveValue == p.objectiveValue && r.bound == p.bound, "\(label): \(r.status) \(String(describing: r.objectiveValue)) against \(p.status) \(String(describing: p.objectiveValue))")
            #expect(ReducedSearchModels.bits(r.primal) == ReducedSearchModels.bits(p.primal), "\(label): \(String(describing: r.primal)) against \(String(describing: p.primal))")
            #expect(counts[0] == counts[1] && counts[2] == counts[3], "\(label): nodes and iterations \(counts)")
            #expect(r.warnings == [refused] + p.warnings, "\(label): \(r.warnings)")
        }
        #expect(reduced.status == .optimal && reduced.objectiveValue == 9 && reduced.primal == [2, 0, 1, 0], "\(reduced.status), \(String(describing: reduced.objectiveValue)) at \(String(describing: reduced.primal))")
    }

    /// A record beside a model with no integer point that the presolve does not see through
    /// and the relaxation does not show: no point and no "optimal"; `.infeasibleOrUnbounded`
    /// is a true answer (the model is infeasible).
    @Test func aRecordBesideAModelWithoutAnIntegerPointClaimsNoPoint() async throws {
        let lp = ReviewMPR02Step6Models.recordWithoutAnIntegerPoint()
        let answer = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
        #expect(answer.status == .infeasibleOrUnbounded || answer.status == .infeasible, "\(answer.status)")
        #expect(answer.primal == nil && answer.objectiveValue == nil && answer.incumbentHistory.isEmpty, "\(String(describing: answer.primal))")
    }

    /// A presolve that solves a maximization: `.optimal`, the objective and the bound in the
    /// model's sense (−4), the point (2, 4, 2) admitted, one history entry, the same answer
    /// as `.boundsOnly`, with the three engines.
    @Test func aSolvedMaximizationIsTheModelsOptimum() async throws {
        let lp = ReviewMPR02Step6Models.solvedMaximized()
        #expect(BranchAndBound(presolve: .reduce).rootPresolve(lp, tolerances: tolerances).outcome == .solved)
        let answers = [
            try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp),
            try await BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true).solve(lp),
        ]
        let interior = try await BranchAndBound(engine: InteriorPoint(), presolve: .reduce, deterministic: true).solve(lp)
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        for answer in answers.map(\.base) + [interior.base] {
            #expect(answer.status == .optimal && answer.objectiveValue == -4 && answer.bound == -4 && answer.primal == [2, 4, 2], "\(answer.status), \(String(describing: answer.objectiveValue)), bound \(String(describing: answer.bound)) at \(String(describing: answer.primal))")
            #expect(answer.objectiveValue == plain.objectiveValue && answer.primal == plain.primal)
        }
        for answer in answers {
            #expect(answer.incumbentHistory.map(\.objective) == [-4], "\(answer.incumbentHistory)")
        }
        if let x = answers[0].primal {
            #expect(IncumbentRule.admits(x, on: lp, feasibility: tolerances.primalFeasibility))
        }
    }

    /// A presolve of `.reduce` that finds the model infeasible reduces nothing: the search
    /// answers on the problem as given, as `.boundsOnly` does, with the same warnings (no
    /// "the root analysis describes the presolved relaxation") and the same root: its basis
    /// and its dual ray, which an expanded root would not keep. Kills the mutant
    /// `let reduction: Presolve? = reducing ? pre : nil` (line 413 without
    /// `&& presolveInfeasible == nil`), which the group's 17 tests let pass.
    @Test func anInfeasiblePresolveLeavesTheRootAsGiven() async throws {
        let lp = ReducedSearchModels.presolveInfeasible()
        let reduced = try await BranchAndBound(presolve: .reduce, deterministic: true).solve(lp)
        let plain = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(reduced.status == .infeasible && reduced.warnings == plain.warnings, "\(reduced.status), \(reduced.warnings) against \(plain.warnings)")
        #expect(reduced.root.basis == plain.root.basis && reduced.root.dualRay == plain.root.dualRay, "the root: basis \(reduced.root.basis.status) against \(plain.root.basis.status), dual ray \(String(describing: reduced.root.dualRay)) against \(String(describing: plain.root.dualRay))")
    }
}
