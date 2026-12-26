// Review of step UNB-01.3 (specification v0.2 §9.5): in `search`, behind an unbounded root LP
// of a model with integer columns, the root's ray is checked on the problem as given and a
// search for one feasible point decides the answer. Findings first (bare failing tests), then
// confirmations (green tests the group's suite does not pin, two of which kill mutants that
// it lets pass).

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// `Simplex(.primal)` as a node engine that solves another problem than the one it is handed:
/// every row is dropped (both sides at their infinity) and the columns in `freed` lose their
/// upper bound. Its "unbounded" is verified by the engine on that looser problem, so its ray
/// is a ray of another problem (`u5b_ray_of_the_wrong_problem`), the case the step's check
/// on the problem as given is there for.
struct ReviewStep3LooseSimplex: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    var inner = Simplex(.primal)
    var freed: [Int] = []

    func loose(_ lp: CompiledLP) -> CompiledLP {
        var xu = lp.xu
        for j in freed where j < lp.n { xu[j] = inf }
        return lp.withRowBounds(rl: [Double](repeating: -inf, count: lp.m), ru: [Double](repeating: inf, count: lp.m))
            .withColumnBounds(xl: lp.xl, xu: xu)
    }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(loose(problem), context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        inner.makeWorker(lp: loose(lp), context: context)
    }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w, gate: &gate)
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

/// Hands out `true` once.
actor ReviewStep3Once {
    private var used = false
    func take() -> Bool {
        defer { used = true }
        return !used
    }
}

/// `Simplex(.primal)` as a node engine whose first root solve sleeps `seconds` before it
/// starts: the outer search's root then takes that long, and the search for a point that
/// follows has only what is left of the caller's time limit.
struct ReviewStep3SlowFirstRoot: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    var inner = Simplex(.primal)
    var seconds = 1.0
    let once = ReviewStep3Once()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        if await once.take() { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }
        return try await inner.solveRoot(&w, gate: &gate)
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

/// The package's root, from this file (`Tests/ZTronLPBranchAndBoundTests/…`).
private func reviewStep3PackageRoot() -> URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
}

// MARK: - Findings

@Suite struct ReviewUNB01Step3FindingTests {
    /// HIGH (open choice 1 of the author's report). min −x s.t. 2x − 2y = 1, x, y ≥ 0 integer
    /// without upper bounds (the group suite's `integerInfeasible`): the relaxation is
    /// unbounded, no integer point exists, and every branch leaves a box without an upper
    /// bound, so the search for a point that step 3 starts never ends; the step gives it no
    /// limit of its own. Before the group the answer `.infeasibleOrUnbounded` came in under a
    /// millisecond (author's probe: 0.14–0.49 ms). This test gives the search a limit of its
    /// own, 2 s, so that it ends; it fails because the answer did not come before that limit:
    /// measured, about 2.0 s against the 1 s allowed. Without a limit of the caller (as in
    /// `BranchAndBound().solve(lp)`, and `Automatic()` likewise) the call does not return.
    ///
    /// Since PRE-23 (2026-12-22) the default root presolve decides `integerInfeasible` itself
    /// (rule M3: 2x − 2y is even, 1 is odd), and this test was red for another reason, the
    /// status `.infeasible`. The defect is not repaired: the model is now the same one behind
    /// a continuous column (`infeasibleBehindAContinuousColumn`, 2x − 2y + s = 1, s in
    /// [0, ½]), which M3 leaves alone and on which no search for a point ends.
    @Test func theSearchForAPointEndsOnItsOwnOnAModelWithoutAnIntegerPoint() async throws {
        let lp = UnboundedRelaxationTests.infeasibleBehindAContinuousColumn
        var guarded = SolveContext()
        guarded.timeLimit = 2
        let started = Deadline.now
        let answer = try await BranchAndBound().solve(lp, context: guarded)
        let seconds = secondsSince(started)
        #expect(answer.status == .infeasibleOrUnbounded, "\(answer.status)")
        #expect(seconds < 1, "the answer came only at the test's own limit of 2 s: \(seconds) s")
    }

    /// MEDIUM. Step 3 makes a sentence false that stands in the public documentation of the
    /// status: `SolveStatus.infeasibleOrUnbounded` (`Sources/ZTronLPCore/Solve/Status.swift`)
    /// says that branch and bound answers it when the relaxation of a model with integer
    /// columns is unbounded "and the search does not decide which"; the README's limits
    /// (lines 584–585) say the same. Since the step the search decides, behind a ray that passes,
    /// unless a limit ends its search for a point. Fails while either sentence stands.
    @Test func noDocumentSaysThatTheSearchDoesNotDecide() throws {
        let root = reviewStep3PackageRoot()
        let status = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPCore/Solve/Status.swift"), encoding: .utf8)
        let readme = try String(contentsOf: root.appendingPathComponent("README.md"), encoding: .utf8)
        let sentence = "and the search does not decide which"
        let (statusSaysIt, readmeSaysIt) = (status.contains(sentence), readme.contains(sentence))
        #expect(!statusSaysIt, "Status.swift still says the search does not decide")
        #expect(!readmeSaysIt, "README.md still says the search does not decide")
    }

    /// LOW (open choice 3; the Lean file's `u5a_tolerance_proves_nothing`). The step checks
    /// the root's ray with `rayCheck` at its default tolerance (1e-7, relative to the size of
    /// each row's terms). That tolerates, on a row, an activity up to 1e-7 for a ray of
    /// largest entry 1. Model: min −x s.t. 1e-8·x − y ≤ 0, x ≥ 0 integer, y ∈ {0, 1}: its
    /// optimum is x = 1e8, y = 1, objective −1e8 (the default search finds it). A node engine
    /// that solved a looser problem (no row, so x without a bound) claims the root unbounded
    /// with the ray (1, 0): on the model the row's activity along it is 1e-8, within the
    /// tolerance, so the check on the problem as given passes, the search for a point finds
    /// (0, 0), and the answer is `.unbounded` on a model with a finite optimum. At tolerance 0
    /// the same check refuses the ray (excess 1e-8). Before the group the same engine gave
    /// `.infeasibleOrUnbounded`, false too but not a claim. Fails on the `.unbounded`.
    @Test func aRayOfAnotherProblemThatPassesOnlyWithinTheToleranceDoesNotMakeABoundedModelUnbounded()
        async throws
    {
        let lp = denseMIP(c: [-1, 0], rows: [[1e-8, -1]], rl: [-inf], ru: [0], xu: [inf, 1], integer: [0, 1])
        // The premises: the model has the finite optimum −1e8; the ray passes at the default
        // tolerance and not at 0.
        let honest = try await BranchAndBound().solve(lp)
        #expect(honest.status == .optimal, "the premise: \(honest.status)")
        #expect(honest.objectiveValue.map { abs($0 + 1e8) <= 1e-6 * 1e8 } == true, "the premise: \(String(describing: honest.objectiveValue))")
        #expect(lp.rayCheck([1, 0]) == nil, "the premise: the ray passes at the default tolerance")
        #expect(lp.rayCheck([1, 0], tolerance: 0) != nil, "the premise: the ray fails at tolerance 0")

        let loose = try await BranchAndBound(engine: ReviewStep3LooseSimplex(freed: [0]), deterministic: true).solve(lp)
        #expect(loose.root.status == .unbounded, "the premise: the root is \(loose.root.status)")
        #expect(loose.status != .unbounded, "a model with the optimum −1e8 answered \(loose.status), warnings \(loose.warnings)")
    }
}

// MARK: - Confirmations

@Suite struct ReviewUNB01Step3ConfirmationTests {
    /// The ray is checked on the problem as given and not on `lp`, the problem after the
    /// bounds-only presolve (open choice 4; the author: "no test tells the two apart"). Kills
    /// the mutant `on: problem` → `on: lp` in the call of `unverifiedRootRay`. Model: x, y ∈
    /// {0, …, 3} in the row x + y ≤ 10, which cannot bind (P2 frees it in `lp`); z ≥ 0 integer
    /// in no row, min −z. The root analysis is given the vector (9e-8, 9e-8, 1): on `lp` the
    /// row is free and the columns pass (9e-8 ≤ 1e-7); on the problem as given the row's
    /// activity 1.8e-7 exceeds 1e-7. The answer is the old one, with the reason.
    @Test func theRayIsCheckedOnTheProblemAsGivenNotOnThePresolvedOne() async throws {
        let model = denseMIP(c: [0, 0, -1], rows: [[1, 1, 0]], rl: [-inf], ru: [10], xu: [3, 3, inf], integer: [0, 1, 2])
        let ray = [9e-8, 9e-8, 1]
        let pre = BranchAndBound().rootPresolve(model, tolerances: Simplex(.primal).searchTolerances)
        #expect(pre.reduced.n == model.n && pre.reduced.ru[0] == inf, "the premise: P2 frees the row in lp")
        #expect(pre.reduced.rayCheck(ray) == nil, "the premise: the vector passes on lp")
        #expect(model.rayCheck(ray) != nil, "the premise: the vector fails on the problem as given")

        let answer = try await BranchAndBound(engine: CountedSimplex(rootRay: .replaced(ray)), deterministic: true)
            .solve(model)
        #expect(answer.status == .infeasibleOrUnbounded, "\(answer.status)")
        #expect(
            answer.warnings.contains { $0.contains("does not pass the check on the problem as given") },
            "\(answer.warnings)")
        // The control: with its own ray the same engine answers `.unbounded`.
        let control = try await BranchAndBound(engine: CountedSimplex(), deterministic: true).solve(model)
        #expect(control.status == .unbounded, "the control: \(control.status)")
    }

    /// The search for a point gets what is left of the caller's time limit, not a fresh one
    /// (the author: read, not told apart by a test). Kills the mutant that drops
    /// `remaining.timeLimit = deadline.remainingSeconds`. The outer root sleeps 1 s; with a
    /// limit of 1.5 s on the model no search for a point ends on, the whole call ends near
    /// 1.5 s (the mutant: near 2.5 s), with the old answer and its warning alone. (Since
    /// PRE-23 the root presolve decides `integerInfeasible`, rule M3; the model is the same
    /// one behind a continuous column, on which no search ends.)
    ///
    /// (Read again with the repair of the search for a point, §13.17 item 105: until then the model was
    /// `UnboundedRelaxationTests.infeasibleBehindAContinuousColumn`. Its search now ends by its own limit after 0.2
    /// to 0.3 s, sooner than the half second that is left here, so the test is asked on a tree that ends after far
    /// more nodes than any limit, `PointSearchTests.long`.)
    @Test func theSearchForAPointHasWhatIsLeftOfTheCallersTime() async throws {
        let lp = PointSearchTests.long
        var context = SolveContext()
        context.timeLimit = 1.5
        let started = Deadline.now
        let answer = try await BranchAndBound(engine: ReviewStep3SlowFirstRoot(seconds: 1), deterministic: true)
            .solve(lp, context: context)
        let seconds = secondsSince(started)
        #expect(answer.status == .infeasibleOrUnbounded, "\(answer.status)")
        #expect(answer.warnings == [UnboundedRelaxationTests.todaysWarning], "\(answer.warnings)")
        #expect(seconds >= 1.4 && seconds < 2.1, "a limit of 1.5 s, 1 s of it in the root: \(seconds) s")
    }

    /// A caller that cancels its task while the search for a point runs gets the old answer
    /// and its warning at once (the author measured it in a scratch probe; no test pins it on
    /// the outer search). A time limit of 10 s is the test's own guard. (Since PRE-23 the
    /// root presolve decides `integerInfeasible`, rule M3; the model is the same one behind a
    /// continuous column, on which no search ends.)
    ///
    /// (Read again with the repair of the search for a point, §13.17 item 105: until then the model was
    /// `UnboundedRelaxationTests.infeasibleBehindAContinuousColumn`, whose search now ends by its own limit about when
    /// the cancellation comes. The test is asked on `PointSearchTests.long`, a tree that ends after far more nodes.)
    @Test func aCancellationEndsTheSearchForAPointWithTheOldAnswer() async throws {
        let lp = PointSearchTests.long
        var guarded = SolveContext()
        guarded.timeLimit = 10
        let started = Deadline.now
        let task = Task { try await BranchAndBound().solve(lp, context: guarded) }
        try await Task.sleep(nanoseconds: 300_000_000)
        task.cancel()
        let answer = try await task.value
        let seconds = secondsSince(started)
        #expect(answer.status == .infeasibleOrUnbounded, "\(answer.status)")
        #expect(answer.warnings == [UnboundedRelaxationTests.todaysWarning], "\(answer.warnings)")
        #expect(seconds < 3, "cancelled after 0.3 s: \(seconds) s")
    }
}
