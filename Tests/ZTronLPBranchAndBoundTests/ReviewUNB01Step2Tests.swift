// Review of step UNB-01.2 (the feasibility search, `BranchAndBound.feasibilitySearch`),
// specification v0.2 §9.5. Two suites: one bare failing test per finding, and the green
// confirmations of what was checked and found sound that the group's own tests do not pin.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Shared models of this review.
private enum Step2Models {
    /// A feasible model whose relaxation is unbounded, found by a seeded random search of
    /// 150 models (5 integer columns ≥ 0 without upper bounds, 3 equality rows with
    /// coefficients in −9…9, the right-hand sides A·p of a known point p): p = (4, 8, 5, 5, 9)
    /// satisfies the rows, and z ≥ 0, integer, in no row, improves forever (min −z). The
    /// integer problem is therefore unbounded, and §9.5's table answers `.unbounded`.
    static let rows: [[Double]] = [
        [5, -6, 6, -4, 2, 0], [9, 8, -6, -7, -2, 0], [-3, -1, 5, -2, -3, 0],
    ]
    static let rhs: [Double] = [0, 17, -32]
    static let knownPoint: [Double] = [4, 8, 5, 5, 9, 0]
    static let wandering = denseMIP(c: [0, 0, 0, 0, 0, -1], rows: rows, rl: rhs, ru: rhs, integer: Array(0...5))

    /// x₁…x₁₀ continuous and fixed at 1, the row Σ xⱼ ≤ 10 (which no point of the box can
    /// break, so the bounds-only presolve frees its side, rule P2), y ≥ 0 integer in no row and
    /// z ≥ 0 integer in no row, min −z: the relaxation is unbounded along z. (Columns in [0, 1]
    /// would not do: with every cost zero rule P4 fixes them at 0.)
    static let freedRow: CompiledLP = {
        let n = 12
        var xu = [Double](repeating: 1, count: 10)
        xu += [inf, inf]
        var c = [Double](repeating: 0, count: n)
        c[11] = -1
        let row = [Double](repeating: 1, count: 10) + [0, 0]
        let xl = [Double](repeating: 1, count: 10) + [0, 0]
        return denseMIP(c: c, rows: [row], rl: [-inf], ru: [10], xl: xl, xu: xu, integer: [10, 11])
    }()
}

/// `Simplex(.primal)` as a node engine whose optimal points stand `by` (0.9e-7) above the bound of 1
/// of the continuous columns 0…9: inside the bound's tolerance of 1e-7, each of them, but
/// 9e-7 over the side of Σ xⱼ ≤ 10, which the problem as given holds and the problem after the
/// bounds-only presolve has freed. A stand-in for any engine's rounding at a bound: the point
/// is one the tree admits on its presolved problem and the problem as given does not.
private struct NudgedSimplex: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    var inner = Simplex(.primal)
    var by = 0.9e-7

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func nudged(_ result: NodeLPResult<Basis>) -> NodeLPResult<Basis> {
        guard case .optimal(let objective, var x, let reducedCosts) = result.outcome, x.count >= 10 else { return result }
        for j in 0..<10 { x[j] = 1 + by }
        return NodeLPResult(
            outcome: .optimal(objective: objective, x: x, reducedCosts: reducedCosts), state: result.state,
            iterations: result.iterations, dualBound: result.dualBound)
    }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        nudged(try await inner.solveRoot(&w, gate: &gate))
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        nudged(
            try await inner.solveNode(
                &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate))
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

private let feasibility = Simplex(.primal).searchTolerances.primalFeasibility

private func zeroCost(_ lp: CompiledLP) -> CompiledLP { lp.withObjective([Double](repeating: 0, count: lp.n)) }

// MARK: - Findings

@Suite struct ReviewUNB01Step2FindingTests {
    /// Finding 1 (high): the search for a point has no objective to steer it, and on a model
    /// that HAS a point it can walk off along the integer columns without upper bounds. With
    /// every cost zero every node's bound is 0, so best bound is a tie everywhere and the
    /// plunge goes on outward. On `Step2Models.wandering` (a known point (4, 8, 5, 5, 9)):
    /// `BranchAndBound(deterministic: true)` processed 24,856 nodes in 10 s without a point
    /// (4 nodes open), and the outer default search answered `.infeasibleOrUnbounded` after
    /// its whole 10 s; one parallel run found (200, 253, 285, 299, 2) after 4,714 nodes. The
    /// same rows under an objective that is bounded below on the box (min Σ xⱼ, z fixed at 0)
    /// are solved to optimality in 59 nodes, 10 ms. Without a caller's limit the
    /// deterministic search does not return on a model §9.5 answers `.unbounded`; before the
    /// group the answer `.infeasibleOrUnbounded` came in about a millisecond.
    ///
    /// Fails today: `.undecided` (and the outer answer `.infeasibleOrUnbounded`) after the
    /// test's own limit of 2 s each. Expected: a point, as §9.5 asks for a model that has one.
    @Test func theSearchForAPointFindsThePointOfAFeasibleModel() async throws {
        let lp = Step2Models.wandering
        #expect(IncumbentRule.admits(Step2Models.knownPoint, on: lp, feasibility: 0), "the premise: the known point")
        var limited = SolveContext()
        limited.timeLimit = 2
        let started = Date()
        let (outcome, point) = try await BranchAndBound(deterministic: true).feasibilitySearch(lp, context: limited)
        #expect(
            outcome == .feasible && point != nil,
            "the search for a point: \(outcome) after \(Date().timeIntervalSince(started)) s of a limit of 2 s")
        let answer = try await BranchAndBound(deterministic: true).solve(lp, context: limited)
        #expect(answer.status == .unbounded, "the answer: \(answer.status) after \(answer.seconds) s")
    }
}

// MARK: - Confirmations

@Suite struct ReviewUNB01Step2ConfirmationTests {
    /// The test of the point on the problem as given is not a repetition: a point that the
    /// tree admits on its presolved problem (a side freed by rule P2, a column 0.9e-7 over its
    /// bound) but the problem as given does not is refused, and the outcome is `.undecided`;
    /// the outer search then keeps the old answer and shows no point. Kills the mutant that
    /// returns `(.feasible, point)` for every point of the run (the admission check removed):
    /// it gave `.feasible` here and the outer answer `.unbounded` with a point 9e-7 over a row.
    @Test func aPointTheProblemAsGivenDoesNotAdmitIsRefused() async throws {
        let lp = Step2Models.freedRow
        let (outcome, point) = try await BranchAndBound(engine: NudgedSimplex(), deterministic: true)
            .feasibilitySearch(lp, context: SolveContext())
        #expect(outcome == .undecided && point == nil, "\(outcome), \(String(describing: point))")

        // The premise: the run itself returns that point, admitted on the presolved problem.
        var stopping = BranchAndBound(engine: NudgedSimplex(), deterministic: true)
        stopping.stopAtFirstIncumbent = true
        let run = try await stopping.solve(zeroCost(lp))
        #expect(run.primal != nil, "the premise: the run has a point (\(run.status))")
        if let x = run.primal {
            #expect(!IncumbentRule.admits(x, on: lp, feasibility: feasibility), "the premise: not admitted on lp")
        }

        let answer = try await BranchAndBound(engine: NudgedSimplex(), deterministic: true).solve(lp)
        #expect(answer.status == .infeasibleOrUnbounded && answer.primal == nil, "\(answer.status)")
        // The control: the same search on the true engine finds an admitted point.
        let control = try await BranchAndBound(deterministic: true).feasibilitySearch(lp, context: SolveContext())
        #expect(control.0 == .feasible && control.1.map { IncumbentRule.admits($0, on: lp, feasibility: feasibility) } == true)
    }

    /// The point is tested at the engine's feasibility tolerance and not at none: the same
    /// engine 0.5e-7 over the bound of 1, on the model whose row has room (Σ xⱼ ≤ 11), gives a
    /// point that the problem as given admits at 1e-7, and the outcome is `.feasible` with it.
    /// Kills the mutant that tests the point at tolerance 0 (it gave `.undecided`).
    @Test func aPointWithinTheToleranceIsTaken() async throws {
        let tight = Step2Models.freedRow
        let lp = tight.withRowBounds(rl: [-inf], ru: [11])
        let (outcome, point) = try await BranchAndBound(engine: NudgedSimplex(by: 0.5e-7), deterministic: true)
            .feasibilitySearch(lp, context: SolveContext())
        #expect(outcome == .feasible && point?.first == 1 + 0.5e-7, "\(outcome), \(String(describing: point))")
        if let point {
            #expect(IncumbentRule.admits(point, on: lp, feasibility: feasibility))
            #expect(!IncumbentRule.admits(point, on: lp, feasibility: 0), "the premise: refused at tolerance 0")
        }
    }

    /// The zero-cost problem is the problem with its costs, constant and nothing else changed:
    /// the same matrix, bounds, row sides, integer columns, sense and names, under a
    /// maximisation as under a minimisation.
    @Test func theZeroCostProblemHasTheSameFeasibleSet() {
        for lp in [UnboundedRelaxationTests.knapsackWithAFreeColumn(columns: 6), UnboundedRelaxationTests.continuousUnbounded] {
            let given = CompiledLP(
                a: lp.a, c: lp.c, c0: 3.5, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru,
                integerColumns: lp.integerColumns)
            let zero = zeroCost(given)
            #expect(zero.c.allSatisfy { $0 == 0 } && zero.c0 == 0 && zero.sense == given.sense)
            #expect(zero.a.colStart == given.a.colStart && zero.a.rowIndex == given.a.rowIndex && zero.a.values == given.a.values)
            #expect(zero.xl == given.xl && zero.xu == given.xu && zero.rl == given.rl && zero.ru == given.ru)
            #expect(zero.integerColumns == given.integerColumns && zero.names.columns == given.names.columns)
        }
    }

    /// A mixed model (a continuous column without an upper bound, a maximisation), several
    /// workers without `deterministic`, and `.reduce` with several workers: a point that the
    /// problem as given admits, every time. The group's tests run the search on pure-integer
    /// models, and on one worker or the default threads.
    @Test func theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers() async throws {
        let mixed = UnboundedRelaxationTests.continuousUnbounded
        for strategy in [BranchAndBound(), BranchAndBound(presolve: .reduce), BranchAndBound(engine: Simplex(.dual))] {
            let (outcome, point) = try await strategy.feasibilitySearch(mixed, context: SolveContext())
            #expect(outcome == .feasible && point.map { IncumbentRule.admits($0, on: mixed, feasibility: feasibility) } == true)
        }
        let subset = UnboundedRelaxationTests.knapsackWithAFreeColumn(columns: 30, equality: true)
        for threads in [2, 8] {
            var context = SolveContext()
            context.threads = threads
            context.timeLimit = 30
            for strategy in [BranchAndBound(), BranchAndBound(heuristics: .none), BranchAndBound(presolve: .reduce)] {
                let (outcome, point) = try await strategy.feasibilitySearch(subset, context: context)
                #expect(
                    outcome == .feasible && point.map { IncumbentRule.admits($0, on: subset, feasibility: feasibility) } == true,
                    "\(threads) threads: \(outcome)")
            }
        }
    }

    /// Models the group's tests do not run that the search decides, each with its engine:
    /// 2x − 2y − w = 1 with x, y ≥ 0 integer without upper bounds and w ∈ {0, 1} (the parity
    /// of the old suite's third model, made feasible by w), its 3x − 3y − w = 1 twin with
    /// w ∈ {0…5}, the interior point with no presolve rule, cuts on and `.reduce`.
    @Test func theSearchForAPointFindsThePointOfParityModels() async throws {
        let parity = denseMIP(
            c: [0, 0, 0, -1], rows: [[2, -2, -1, 0]], rl: [1], ru: [1], xu: [inf, inf, 1, inf], integer: [0, 1, 2, 3])
        let three = denseMIP(
            c: [0, 0, 0, -1], rows: [[3, -3, -1, 0]], rl: [1], ru: [1], xu: [inf, inf, 5, inf], integer: [0, 1, 2, 3])
        var context = SolveContext()
        context.timeLimit = 10
        for (name, lp) in [("parity", parity), ("three", three)] {
            let runs: [(String, (FeasibilityOutcome, [Double]?))] = [
                ("default", try await BranchAndBound().feasibilitySearch(lp, context: context)),
                ("plain", try await BranchAndBound(heuristics: .none, deterministic: true, presolveRules: [])
                    .feasibilitySearch(lp, context: context)),
                ("interior point", try await BranchAndBound(engine: InteriorPoint(), presolveRules: [])
                    .feasibilitySearch(lp, context: context)),
                ("cuts", try await BranchAndBound(heuristics: .none, cuts: .default, deterministic: true)
                    .feasibilitySearch(lp, context: context)),
                ("reduce", try await BranchAndBound(presolve: .reduce).feasibilitySearch(lp, context: context)),
            ]
            for (label, (outcome, point)) in runs {
                #expect(
                    outcome == .feasible && point.map { IncumbentRule.admits($0, on: lp, feasibility: feasibility) } == true,
                    "\(name), \(label): \(outcome)")
            }
        }
    }
}
