// Review of rows SPX-04.6 to SPX-04.9 (the conclusion on kept factors, specification v0.2
// §5.11), 2026-12-22. The first suite fails on purpose: one test per finding, saying what
// should hold. The second is green: what the review checked and no test pinned.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// The LP of `KeptFactorsWideScaleFindingTests` (18 rows, 12 columns, rows and columns scaled
/// by up to 10^±6), built with that test's draws.
private func reviewWideLP() async throws -> CompiledLP {
    var rng = SeededGenerator(seed: 12)
    let m = rng.integer(in: 4...18)
    let n = rng.integer(in: max(4, m / 2)...24)
    var options = ConstructedOptions()
    options.density = max(0.05, min(0.5, 6 / Double(m)))
    options.scaleSpread = [2, 4, 6][rng.integer(in: 0...2)]
    switch rng.integer(in: 0...3) {
    case 1: options.degenerate = true
    case 2: options.freeColumns = true
    case 3: options.rangeRows = true
    default: break
    }
    let lp = InstanceGenerator.constructedOptimum(rows: m, columns: n, seed: rng.next(), options: options).lp
    let solved = try await Simplex(.dual, presolve: false, conclusion: .afterRefactoring).solve(lp)
    let x = try #require(solved.primal)
    _ = rng.integer(in: 0...2)
    var around = lp
    for _ in 0..<4 {
        around = CompiledLP(
            a: lp.a, c: x.map { _ in rng.uniform(in: -1...1) }, c0: 0, sense: .minimize,
            xl: zip(lp.xl, x).map { max($0, $1 - 10) }, xu: zip(lp.xu, x).map { min($0, $1 + 10) },
            rl: lp.rl, ru: lp.ru)
    }
    return around
}

/// The relaxation of the plunge of `HotStartTests`, and its first child.
private func reviewPlungeModel() -> CompiledLP {
    InstanceGenerator.randomMILP(rows: 20, columns: 40, seed: 3, upper: 3)
}

/// An engine after a root and one child, and what the child returned.
private struct ReviewRun: ~Copyable {
    var engine: SimplexEngine
    let child: SimplexOutcome
}

/// Solves the plunge model's root and its first child on one engine; the child pivots.
private func reviewChild(_ strategy: Simplex) async throws -> ReviewRun {
    let lp = reviewPlungeModel()
    var engine = strategy.makeEngine(for: lp, context: SolveContext())
    var gate = WorkGate(deadline: .none)
    let root = try await engine.run(
        method: strategy.method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
    let column = try #require((0..<lp.n).first { abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 })
    let down = BoundChange(column: Int32(column), lower: lp.xl[column], upper: root.x[column].rounded(.down))
    let child = try await engine.run(
        method: strategy.method, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: nil,
        iterationLimit: 10_000, gate: &gate)
    return ReviewRun(engine: engine, child: child)
}

@Suite struct ReviewSPX04Steps6to9FindingTests {
    /// Finding 1. min z + w subject to 0.29·z + 0.5·w ≥ 290000000.25 and z + w ≥ 0, with
    /// 0 ≤ z ≤ 1e9 and 0 ≤ w ≤ 0.5: `Simplex()` as it comes, presolve on, says "infeasible".
    /// z = 1e9, w = 0.5 misses the row by less than 1e-7 (the Double 0.29 is a little below
    /// 0.29), and HiGHS 1.16.1, with the same tolerance of 1e-7, says "optimal" with both
    /// methods, presolve on and off. The row asks z to pass its bound by less than the
    /// tolerance, z is computed one unit in the last place above it, and
    /// `v - upper` is 1.19e-7: over the tolerance
    /// (`Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, line 475). HiGHS asks
    /// `v > upper + tolerance` (`HEkkDualRHS.cpp`, 424 to 428), which rounds to "no". The
    /// certificate check then accepts the ray, since any gap above rounding noise passes.
    /// Of the 99 rows with a = 0.01 … 0.99 in place of 0.29, two are lost this way on kept
    /// factors (0.29 and 0.35), and nine others after refactoring without presolve: the rule
    /// is older than the conclusion on kept factors. The cause is that of
    /// `KeptFactorsFindingTests`; what is new is that the default options meet it, and that
    /// `.afterRefactoring` does not avoid it (the second line).
    @Test func aRowThatNeedsABoundWithinTheToleranceIsNotInfeasible() async throws {
        func model(_ a: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, a), (0, 1, 0.5), (1, 0, 1), (1, 1, 1)]),
                c: [1, 1], xl: [0, 0], xu: [1e9, 0.5], rl: [(a * 1e9).rounded() + 0.25, 0],
                ru: [.infinity, .infinity])
        }
        let byDefault = try await Simplex().solve(model(0.29))
        #expect(byDefault.status == .optimal)   // today: infeasible
        let afresh = try await Simplex(.dual, conclusion: .afterRefactoring).solve(model(0.48))
        #expect(afresh.status == .optimal)   // today: infeasible
    }

    /// Finding 2. An LP of 18 rows and 12 columns costs the dual method 50,017 iterations and
    /// 49,979 factorizations, under both conclusions; HiGHS 1.16.1 needs 20. The answer is
    /// right, and it is the one of the first run (17 iterations): the second run, without
    /// scaling, repeats one pivot until the cap. Column 4 enters for column 16, the fresh
    /// factorization judges the basis singular, `SimplexEngine.repairBasis` puts 16 back for
    /// 4, and the same pivot is chosen again (200 of 200 passes watched have the same basis).
    /// HiGHS forbids a basis change that ended in a singular basis (`HEkk.cpp`, 1587 and
    /// 3162). Older than rows SPX-04.6 to SPX-04.9. The cap is set to 3,000 here to keep the
    /// test short.
    @Test func aSingularBasisIsNotVisitedUntilTheIterationCap() async throws {
        let lp = try await reviewWideLP()
        let run = try await Simplex(.dual, maxIterations: 3_000, presolve: false).solve(lp)
        #expect(run.status == .optimal)
        #expect(run.iterations <= 1_000, "\(run.iterations) iterations, \(run.refactorizations) factorizations")
    }

    /// Finding 3. The comment of `KeptFactorsWideScaleFindingTests` says that the answer on
    /// kept factors "is called optimal 3.5 % above a point of the LP". It is not: HiGHS gives
    /// −6.8680 with both methods and with presolve on and off, as the kept factors do, and in
    /// exact arithmetic the optimum with every side relaxed by 1e-12 is −6.8680. The −7.1137
    /// after refactoring needs the rows relaxed by 1e-8 and more. So the test asks the default
    /// to give the worse of the two answers.
    @Test func theWideScaleFindingDoesNotCallTheRightAnswerWrong() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(
            contentsOf: tests.appendingPathComponent("ZTronLPBranchAndBoundTests/KeptFactorsWideScaleFindingTests.swift"),
            encoding: .utf8)
        #expect(!source.contains("is called optimal 3.5 % above a point of the LP"))   // today: it does
    }
}

@Suite struct ReviewSPX04Steps6to9ConfirmationTests {
    /// On the LP of wide scale the default gives the optimum of HiGHS 1.16.1, −6.8680 to 1e-4
    /// (dual −6.8680025, primal −6.8679968), with both methods.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theDefaultGivesTheOptimumOfHiGHSOnTheLPOfWideScale(_ method: Simplex.Method) async throws {
        let lp = try await reviewWideLP()
        let run = try await Simplex(method, maxIterations: 3_000, presolve: false).solve(lp)
        #expect(run.status == .optimal)
        #expect(abs((run.objectiveValue ?? .nan) + 6.8680) <= 1e-4, "\(run.objectiveValue ?? .nan)")
        // The user's last defense runs on that point: it exceeds a bound by about 1e-6, and
        // the record and a warning say so.
        let violation = try #require(run.violation)
        #expect(violation.bounds > 1e-7 && violation.bounds < 1e-5, "\(violation.bounds)")
        #expect(run.warnings.contains { $0.contains("a violation remains on the problem as given") })
    }

    /// The tolerance belongs to the errors that keep the factors: with the tolerance at the
    /// solve error the child ends with, the child builds no factorization; one step below it,
    /// one (kills `<` for `<=` in `keepsFactorsToConclude`).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aSolveErrorAtTheToleranceKeepsTheFactors(_ method: Simplex.Method) async throws {
        let usual = try await reviewChild(Simplex(method))
        #expect(usual.child.iterations > 0 && usual.child.refactorizations == 0)
        let error = usual.engine.factorSolveError()
        #expect(error > 0 && error < 1e-10, "\(error)")
        let at = try await reviewChild(Simplex(method, rebuildSolveErrorTolerance: error))
        #expect(at.child.refactorizations == 0)
        let same = at.engine.factorSolveError()
        #expect(same == error)
        let below = try await reviewChild(Simplex(method, rebuildSolveErrorTolerance: error.nextDown))
        #expect(below.child.refactorizations == 1)
    }

    /// With `.afterRefactoring` the tolerance is not read: any value gives the same run.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func afterRefactoringDoesNotReadTheTolerance(_ method: Simplex.Method) async throws {
        let usual = try await reviewChild(Simplex(method, conclusion: .afterRefactoring))
        #expect(usual.child.refactorizations == 1)
        for tolerance in [-1.0, .infinity] {
            let other = try await reviewChild(
                Simplex(method, conclusion: .afterRefactoring, rebuildSolveErrorTolerance: tolerance))
            #expect(other.child.refactorizations == 1)
            #expect(other.child.iterations == usual.child.iterations)
            #expect(other.child.x.map(\.bitPattern) == usual.child.x.map(\.bitPattern))
        }
    }

    /// The reduced costs of a conclusion on kept factors are computed through them, as the
    /// basic values are: computing them again changes no bit.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aConclusionOnKeptFactorsIsTakenOnRecomputedReducedCosts(_ method: Simplex.Method) async throws {
        var run = try await reviewChild(Simplex(method, perturbation: .off))
        #expect(run.child.refactorizations == 0 && run.child.iterations > 1)
        let updates = run.engine.factor.updatesSinceRefactor
        #expect(updates > 0)
        let ended = run.engine.d.map(\.bitPattern)
        await run.engine.computeDualsAsync()
        let again = run.engine.d.map(\.bitPattern)
        #expect(again == ended)
    }

    /// Both solves count in the solve error. One wrong column of `head` is seen by the forward
    /// solve only when its position is among the sampled ones, about half of them; the backward
    /// solve sees most of the others. Of 60 wrong columns (the ones of
    /// `HotStartFindingTests.theSolveErrorSeesOneColumnTheFactorsWereNotBuiltFrom`) at least 50
    /// are above 1e-8 (today 57; a measure of the forward solve alone falls below 50).
    @Test func theSolveErrorReadsBothSolves() async throws {
        var seen = 0
        for index in 0..<20 {
            let seed = UInt64(100 + index)
            let lp =
                index >= 18
                ? InstanceGenerator.randomMILP(rows: 104 + index, columns: 180, seed: seed, upper: 3)
                : InstanceGenerator.randomMILP(rows: 6 + index, columns: 12 + 2 * index, seed: seed, upper: 3)
            let method: Simplex.Method = index % 2 == 0 ? .dual : .primal
            var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            _ = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            try engine.refactorize()
            let was = engine.head
            let other = try #require((0..<lp.n).first { !was.contains(Int32($0)) })
            for position in [0, lp.m / 2, lp.m - 1] {
                engine.head = was
                engine.head[position] = Int32(other)
                if engine.factorSolveError() > 1e-8 { seen += 1 }
            }
        }
        #expect(seen >= 50, "\(seen) of 60")
    }

    /// The dual loop's "infeasible" is concluded on kept factors as its "optimal" is: a cold run
    /// that pivots first builds the factorization of its start and no other, one more with
    /// `.afterRefactoring`. x1 + x2 ≥ 4 beside the rows x1 ≤ 1 and x2 ≤ 1, x ≥ 0.
    @Test func theDualLoopConcludesInfeasibleOnKeptFactors() async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 2, [(0, 0, 1), (0, 1, 1), (1, 0, 1), (2, 1, 1)]), c: [1, 1],
            xl: [0, 0], xu: [.infinity, .infinity], rl: [4, -.infinity, -.infinity], ru: [.infinity, 1, 1])
        var counts: [Int] = []
        for conclusion in [Simplex.Conclusion.onKeptFactors, .afterRefactoring] {
            var engine = Simplex(.dual, conclusion: conclusion).makeEngine(for: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let run = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            #expect(run.status == .infeasible && run.iterations > 0)
            counts.append(run.refactorizations)
        }
        #expect(counts == [1, 2], "\(counts)")
    }

    /// With scales up to 10^±4 the two conclusions agree on every one of 40 LPs, with both
    /// methods. (The review's release scan: 3,000 LPs at 10^±4, no difference; 2,400 at
    /// 10^±6, 24 runs differ, neither conclusion nearer to HiGHS as a rule.)
    @Test func theTwoConclusionsAgreeUpToTenToTheFourth() async throws {
        for seed in 0..<40 as Range<UInt64> {
            var options = ConstructedOptions()
            options.density = 0.4
            options.scaleSpread = 4
            options.rangeRows = seed % 2 == 0
            let lp = InstanceGenerator.constructedOptimum(rows: 12, columns: 16, seed: 500 + seed, options: options).lp
            for method in [Simplex.Method.dual, .primal] {
                let afresh = try await Simplex(method, presolve: false, conclusion: .afterRefactoring).solve(lp)
                let kept = try await Simplex(method, presolve: false).solve(lp)
                #expect(afresh.status == .optimal && kept.status == .optimal)
                let (before, now) = (afresh.objectiveValue ?? .nan, kept.objectiveValue ?? .nan)
                #expect(abs(now - before) <= 1e-6 * max(1, abs(before)), "seed \(seed), \(method): \(before), \(now)")
            }
        }
    }
}
