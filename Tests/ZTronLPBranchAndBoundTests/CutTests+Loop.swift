// The cut loop's linear programs (CUT-11): `Basis.extended(byRows:)`, `CutLoop.augmented`,
// `resolveBudget` and `resolve`. The mathematics is in `verification/lean/ExtendedBasis.lean`
// (E1 to E7).

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

extension CutTests {
    // MARK: CUT-11.1: the basis of the problem with rows appended

    /// Row CUT-11.1. The count grows by k, m + k entries are basic, the new ones are the
    /// logicals n + m …, and what was there is unchanged.
    @Test func anExtendedBasisHasTheNewLogicalsBasic() async throws {
        for solved in try await solvedLPs(5, seed: 0x11_01) {
            let (m, n) = (solved.lp.m, solved.lp.n)
            for k in [0, 1, 3] {
                let extended = solved.basis.extended(byRows: k)
                #expect(extended.status.count == n + m + k)
                #expect(extended.status.filter { $0 == .basic }.count == m + k)
                #expect(Array(extended.status.prefix(n + m)) == solved.basis.status)
                #expect(extended.status.suffix(k).allSatisfy { $0 == .basic })
                #expect(extended.basic == solved.basis.basic + (0..<k).map { Int32(n + m + $0) })
            }
        }
    }

    // MARK: CUT-11.2: the cuts as rows

    /// Row CUT-11.2. Three cuts of 1, 2 and 3 terms: three rows more, with the cuts' entries,
    /// their right-hand sides as lower bounds, +∞ above, and the names from `firstName` on.
    @Test func cutsBecomeRows() throws {
        let lp = denseMIP(
            c: [1, 2, 3], rows: [[1, 1, 0], [0, 1, 1]], rl: [1, -inf], ru: [inf, 4], xu: [5, 5, 5], integer: [0, 2])
        let cuts = [
            Cut(columns: [1], coefficients: [2], atLeast: 0.5, family: .gomory),
            Cut(columns: [2, 0], coefficients: [-3, 1.5], atLeast: -7, family: .knapsackCover),
            Cut(columns: [0, 1, 2], coefficients: [1, -1, 4], atLeast: 0, family: .gomory),
        ]
        let augmented = CutLoop.augmented(lp, with: cuts, firstName: 4)
        #expect((augmented.m, augmented.n) == (lp.m + 3, lp.n))
        for (i, cut) in cuts.enumerated() {
            let row = augmented.aT.range(ofColumn: lp.m + i)
            #expect(Array(augmented.aT.rowIndex[row]) == cut.columns)
            #expect(Array(augmented.aT.values[row]) == cut.coefficients)
        }
        #expect(augmented.rl == lp.rl + [0.5, -7, 0])
        #expect(augmented.ru == lp.ru + [inf, inf, inf])
        #expect(Array(augmented.names.rows.suffix(3)) == ["cut4", "cut5", "cut6"])
        // What the problem was, it still is.
        #expect(Array(augmented.names.rows.prefix(2)) == lp.names.rows)
        #expect((augmented.c, augmented.xl, augmented.xu) == (lp.c, lp.xl, lp.xu))
        #expect(augmented.integerColumns == lp.integerColumns)
        for i in 0..<lp.m {
            let (old, new) = (lp.aT.range(ofColumn: i), augmented.aT.range(ofColumn: i))
            #expect(Array(augmented.aT.rowIndex[new]) == Array(lp.aT.rowIndex[old]))
            #expect(Array(augmented.aT.values[new]) == Array(lp.aT.values[old]))
        }
    }

    /// Two rounds and an empty one: each round's rows go under those before it, and a caller
    /// that counts on has no two rows of one name.
    @Test func aSecondRoundsRowsGoUnderTheFirsts() {
        let lp = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [1], ru: [inf], xu: [5, 5], integer: [0, 1])
        func cut(_ lower: Double) -> Cut { Cut(columns: [0], coefficients: [1], atLeast: lower, family: .gomory) }
        let first = CutLoop.augmented(lp, with: [cut(0.25), cut(0.5)], firstName: 1)
        let second = CutLoop.augmented(first, with: [cut(0.75)], firstName: 3)
        #expect(second.rl == [1, 0.25, 0.5, 0.75])
        #expect(second.names.rows.suffix(3) == ["cut1", "cut2", "cut3"])
        let none = CutLoop.augmented(second, with: [], firstName: 4)
        #expect(none.rl == second.rl && none.names.rows == second.names.rows && none.nnz == second.nnz)
    }

    // MARK: CUT-11.3: the budget of a re-solve

    /// Row CUT-11.3, and the sizes around which the floor of 1,000 stops deciding.
    @Test func theResolveBudgetIsFourNodeBudgets() {
        #expect(CutLoop.resolveBudget(m: 10, n: 20) == 4_000)
        #expect(CutLoop.resolveBudget(m: 500, n: 1_500) == 80_000)
        #expect(CutLoop.resolveBudget(m: 40, n: 60) == 4_000)
        #expect(CutLoop.resolveBudget(m: 41, n: 60) == 4_040)
        #expect(CutLoop.resolveBudget(m: 0, n: 0) == 4_000)
    }

    /// The engine's own cap on the iterations of a run is never below the budget (`E7`), so
    /// a re-solve has the iterations §6.3 gives it.
    @Test func theEnginesOwnCapNeverCutsTheResolveBudget() {
        let simplex = Simplex(.dual, presolve: false)
        for size in [0, 1, 99, 100, 101, 499, 500, 501, 1_249, 1_250, 1_251, 5_000, 1_000_000] {
            let (m, n) = (size / 3, size - size / 3)
            #expect(CutLoop.resolveBudget(m: m, n: n) <= simplex.iterationCap(rows: m, columns: n), "m + n = \(size)")
        }
    }

    // MARK: CUT-11.4: the re-solve

    /// z − x*, where x* is the optimum of `solved` and z the optimum of the LP within 10 of x*
    /// (so there is one) under random costs: a step to another point of the LP. An entry below
    /// 1e-6, relative to x* with a floor of 1, is 0. `nil` when ten draws of the costs all end
    /// at x*, as they do on an LP whose one point is x*.
    func loopStep(
        from solved: SolvedLP, using rng: inout SeededGenerator, conclusion: Simplex.Conclusion = Simplex().conclusion
    ) async throws -> [Double]? {
        let (lp, x) = (solved.lp, solved.x)
        for _ in 0..<10 {
            let other = CompiledLP(
                a: lp.a, c: x.map { _ in rng.uniform(in: -1...1) }, c0: 0, sense: .minimize,
                xl: zip(lp.xl, x).map { max($0, $1 - 10) }, xu: zip(lp.xu, x).map { min($0, $1 + 10) },
                rl: lp.rl, ru: lp.ru)
            let analysis = try await Simplex(.primal, presolve: false, conclusion: conclusion).solve(other)
            guard analysis.status == .optimal, let z = analysis.primal else { continue }
            let step = zip(z, x).map { abs($0 - $1) > 1e-6 * max(1, abs($1)) ? $0 - $1 : 0 }
            if step.contains(where: { abs($0) > 0.1 }) { return step }
        }
        return nil
    }

    /// A row that x* violates and that leaves the LP feasible: through the middle between x*
    /// and x* + step, along `direction`, whose entries have the signs of the step's. x* misses
    /// it by ½·Σ|directionⱼ·stepⱼ| and x* + step, a point of the LP, meets it by as much.
    func loopRow(of solved: SolvedLP, half step: [Double], along direction: [Double]) -> Cut {
        var middle = 0.0
        for (j, d) in direction.enumerated() { middle += d * (solved.x[j] + step[j] / 2) }
        return Cut(
            columns: direction.indices.map { Int32($0) }, coefficients: direction, atLeast: middle, family: .gomory)
    }

    /// `loopRow` along the step itself.
    func loopViolatedRow(of solved: SolvedLP, using rng: inout SeededGenerator) async throws -> Cut? {
        try await loopStep(from: solved, using: &rng).map { loopRow(of: solved, half: $0, along: $0) }
    }

    /// The first `count` LPs of the suite at `seed` on which there is such a row, each with one.
    func loopCases(_ count: Int, seed: UInt64) async throws -> [(solved: SolvedLP, cut: Cut)] {
        var rng = SeededGenerator(seed: seed)
        var cases: [(solved: SolvedLP, cut: Cut)] = []
        for solved in try await solvedLPs(2 * count, seed: seed) where cases.count < count {
            if let cut = try await loopViolatedRow(of: solved, using: &rng) { cases.append((solved, cut)) }
        }
        try #require(cases.count == count, "\(cases.count) LPs with a violated row")
        return cases
    }

    /// `resolve` from the basis of `solved`, after `cuts` are appended.
    func loopResolve(_ solved: SolvedLP, with cuts: [Cut], iterationLimit: Int? = nil) async throws -> SimplexOutcome {
        var gate = WorkGate(deadline: .none)
        return try await CutLoop.resolve(
            lp: CutLoop.augmented(solved.lp, with: cuts, firstName: 1), from: solved.basis, context: SolveContext(),
            iterationLimit: iterationLimit, gate: &gate)
    }

    /// `cᵀx + c₀` of the minimization form, the number `SimplexOutcome.objective` is.
    func loopObjective(_ solved: SolvedLP) -> Double {
        zip(solved.lp.c, solved.x).reduce(solved.lp.c0) { $0 + $1.0 * $1.1 }
    }

    /// Row CUT-11.4. One violated row on each of 5 solved LPs: the re-solve is optimal, the
    /// row holds at its point, the optimum has not gone down (`E5`) and the basis is of the
    /// LP with the row.
    @Test func aResolveAfterOneCutIsOptimal() async throws {
        for (k, (solved, cut)) in try await loopCases(5, seed: 0x11_04).enumerated() {
            #expect(cut.violation(at: solved.x) > 1e-3, "LP \(k)")
            let outcome = try await loopResolve(solved, with: [cut])
            guard case .optimal = outcome.status else {
                Issue.record("LP \(k): \(outcome.status)")
                continue
            }
            #expect(cut.violation(at: outcome.x) <= 1e-7, "LP \(k)")
            let before = loopObjective(solved)
            #expect(outcome.objective >= before - 1e-9 * max(1, abs(before)), "LP \(k)")
            #expect(outcome.iterations > 0, "LP \(k)")
            #expect(outcome.basis.status.count == solved.lp.n + solved.lp.m + 1, "LP \(k)")
        }
    }

    /// `E4`: where x* meets the new rows the extended basis is optimal already. No pivot, the
    /// point and the basis that were, the new logicals basic. A run that starts anywhere else
    /// pivots.
    @Test func rowsThatHoldTakeNoPivot() async throws {
        for (k, solved) in try await solvedLPs(10, seed: 0x11_05).enumerated() {
            let columns = (0..<solved.lp.n).map { Int32($0) }
            let sum = solved.x.reduce(0, +)
            let rows = [
                Cut(columns: columns, coefficients: columns.map { _ in 1 }, atLeast: sum - 1, family: .gomory),
                Cut(columns: columns, coefficients: columns.map { _ in 1 }, atMost: sum + 0.5, family: .gomory),
            ]
            let outcome = try await loopResolve(solved, with: rows)
            guard case .optimal = outcome.status else {
                Issue.record("LP \(k): \(outcome.status)")
                continue
            }
            #expect(outcome.iterations == 0, "LP \(k)")
            #expect(outcome.basis.status == solved.basis.status + [.basic, .basic], "LP \(k)")
            #expect(zip(outcome.x, solved.x).allSatisfy { abs($0 - $1) <= 1e-9 * max(1, abs($1)) }, "LP \(k)")
        }
    }

    /// A `.basis` start with no cutoff is one the simplex may perturb (`.automatic`, §4.6),
    /// where a node's start never is. On netlib's `afiro` it is perturbed, and takes the
    /// pivots the unperturbed start takes, under half those of a cold solve. Measured before
    /// the step on 13 netlib LPs, 39 rows: the same pivots in all. On LPs of wide scale the two
    /// starts part (`theResolveStartsFromABasisAndNotAsANode`).
    @Test func onAfiroThePerturbedStartCostsNoPivots() async throws {
        let lp = try NetlibFixtures.load("afiro")
        let analysis = try await Simplex(.dual, presolve: false).solve(lp)
        let solved = SolvedLP(lp: lp, basis: analysis.basis, x: try #require(analysis.primal))
        var rng = SeededGenerator(seed: 0x11_06)
        let cut = try #require(await loopViolatedRow(of: solved, using: &rng))
        let outcome = try await loopResolve(solved, with: [cut])
        let augmented = CutLoop.augmented(lp, with: [cut], firstName: 1)
        var gate = WorkGate(deadline: .none)
        var engine = Simplex(.dual, presolve: false).makeEngine(for: augmented, context: SolveContext())
        let node = try await engine.run(
            method: .dual, warmStart: .incremental(parent: solved.basis.extended(byRows: 1), changes: []), cutoff: nil,
            iterationLimit: CutLoop.resolveBudget(m: augmented.m, n: augmented.n), gate: &gate)
        #expect(engine.startPerturbations == 0)
        _ = try await engine.run(
            method: .dual, warmStart: .basis(solved.basis.extended(byRows: 1)), cutoff: nil,
            iterationLimit: CutLoop.resolveBudget(m: augmented.m, n: augmented.n), gate: &gate)
        #expect(engine.startPerturbations == 1)
        let cold = try await Simplex(.dual, presolve: false).solve(augmented)
        #expect(outcome.iterations == node.iterations)
        #expect(2 * outcome.iterations < cold.iterations, "\(outcome.iterations) against \(cold.iterations)")
        #expect(relativelyClose(outcome.objective, try #require(cold.objectiveValue), 1e-9))
    }

    // MARK: CUT-11.5: the re-solve against a cold solve

    /// Row CUT-11.5, as amended. On each of 10 solved LPs (30 in release) one violated row is
    /// appended. The re-solve and a cold `Simplex(.dual, presolve: false)` solve of the LP with
    /// the row (appended here from the cut, not by `CutLoop.augmented`) are both optimal, with
    /// one objective to 1e-9, relative with a floor of 1. Over the LPs together the re-solve
    /// takes under half the pivots, and on at most one LP in ten it does not take fewer.
    /// Measured: 21 against 53 on the 10 LPs, fewer on every one; 68 against 166 on the 30,
    /// fewer on all but one (`aResolveCanTakeMorePivotsThanAColdSolve`).
    @Test func theResolveEqualsAColdSolve() async throws {
        #if DEBUG
            let count = 10
        #else
            let count = 30
        #endif
        let cases = try await loopCases(count, seed: 0x11_09)
        var (maximizations, warmPivots, coldPivots, notFewer) = (0, 0, 0, 0)
        for (k, (solved, cut)) in cases.enumerated() {
            let warm = try await loopResolve(solved, with: [cut])
            let row = (columns: cut.columns, coefficients: cut.coefficients, lower: cut.lower, upper: Double.infinity)
            let augmented = solved.lp.appendingRows([row], names: nil)
            let cold = try await Simplex(.dual, presolve: false).solve(augmented)
            guard case .optimal = warm.status, cold.status == .optimal else {
                Issue.record("LP \(k): re-solve \(warm.status), cold \(cold.status)")
                continue
            }
            let isMaximization = solved.lp.sense == .maximize
            if isMaximization { maximizations += 1 }
            let reference = isMaximization ? -(try #require(cold.objectiveValue)) : try #require(cold.objectiveValue)
            #expect(
                abs(warm.objective - reference) <= 1e-9 * max(1, abs(reference)),
                "LP \(k): \(warm.objective) against \(reference)")
            warmPivots += warm.iterations
            coldPivots += cold.iterations
            if warm.iterations >= cold.iterations { notFewer += 1 }
        }
        #expect(2 * warmPivots < coldPivots, "\(warmPivots) pivots against \(coldPivots) cold")
        #expect(10 * notFewer <= count, "\(notFewer) of \(count) re-solves without fewer pivots")
        #expect(maximizations >= 1, "\(maximizations) maximizations")
    }

    /// "In fewer pivots", as the row first had it, does not hold on every LP: nothing bounds the
    /// length of the dual simplex's path from a dual feasible basis by that of a cold start. On
    /// the eleventh LP of the same suite (4 rows, 5 columns) the re-solve takes 4 pivots and
    /// the cold solve 3, with one objective, and 4 also from a start the simplex may not
    /// perturb. Measured before the step was closed: more pivots on 2 of 300 such rows and on
    /// none of 300 single Gomory cuts (421 pivots against 1,593); on 2 of 300 whole rounds (981
    /// against 2,038).
    @Test func aResolveCanTakeMorePivotsThanAColdSolve() async throws {
        let (solved, cut) = try #require(try await loopCases(11, seed: 0x11_09).last)
        let augmented = CutLoop.augmented(solved.lp, with: [cut], firstName: 1)
        let warm = try await loopResolve(solved, with: [cut])
        let cold = try await Simplex(.dual, presolve: false).solve(augmented)
        #expect(warm.iterations > cold.iterations, "\(warm.iterations) against \(cold.iterations)")
        #expect(relativelyClose(warm.objective, try #require(cold.objectiveValue), 1e-9))
        var gate = WorkGate(deadline: .none)
        var engine = Simplex(.dual, presolve: false).makeEngine(for: augmented, context: SolveContext())
        let node = try await engine.run(
            method: .dual, warmStart: .incremental(parent: solved.basis.extended(byRows: 1), changes: []), cutoff: nil,
            iterationLimit: CutLoop.resolveBudget(m: augmented.m, n: augmented.n), gate: &gate)
        #expect(node.iterations == warm.iterations)
    }

    // MARK: CUT-11.6: the ways a re-solve ends

    /// Row CUT-11.6. `x ≥ xu + 1` on a column with an upper bound ends `.infeasible`, with the
    /// ray that proves it, and a budget of 1 iteration ends `.iterationLimit`: both come back
    /// as outcomes.
    @Test func aContradictoryRowMakesTheResolveInfeasible() async throws {
        var rng = SeededGenerator(seed: 0x11_07)
        var (contradicted, limited) = (0, 0)
        for (k, solved) in try await solvedLPs(10, seed: 0x11_07).enumerated() {
            if let j = solved.lp.xu.firstIndex(where: \.isFinite) {
                let row = Cut(columns: [Int32(j)], coefficients: [1], atLeast: solved.lp.xu[j] + 1, family: .gomory)
                let outcome = try await loopResolve(solved, with: [row])
                guard case .infeasible = outcome.status else {
                    Issue.record("LP \(k): \(outcome.status)")
                    continue
                }
                #expect(outcome.dualRay != nil, "LP \(k)")
                contradicted += 1
            }
            guard let cut = try await loopViolatedRow(of: solved, using: &rng),
                try await loopResolve(solved, with: [cut]).iterations > 1
            else { continue }
            let outcome = try await loopResolve(solved, with: [cut], iterationLimit: 1)
            guard case .iterationLimit = outcome.status else {
                Issue.record("LP \(k), one iteration: \(outcome.status)")
                continue
            }
            #expect(outcome.iterations == 1, "LP \(k)")
            limited += 1
        }
        #expect(contradicted >= 3 && limited >= 3, "\(contradicted) contradicted, \(limited) limited")
    }

    /// A stop is the one ending that is thrown: a raised flag as `.cancelled`, a deadline that
    /// has passed as `.deadline`.
    @Test func aStopLeavesTheResolveAsItsSignal() async throws {
        let (solved, cut) = try #require(try await loopCases(1, seed: 0x11_08).first)
        let augmented = CutLoop.augmented(solved.lp, with: [cut], firstName: 1)

        let flag = StopFlag()
        flag.set()
        var stopped = WorkGate(deadline: .none, checkEvery: 1)
        stopped.stopFlag = flag
        await #expect(throws: StopSignal.cancelled) {
            _ = try await CutLoop.resolve(lp: augmented, from: solved.basis, context: SolveContext(), gate: &stopped)
        }
        var late = WorkGate(deadline: Deadline(uptimeNanoseconds: 0), checkEvery: 1)
        await #expect(throws: StopSignal.deadline) {
            _ = try await CutLoop.resolve(lp: augmented, from: solved.basis, context: SolveContext(), gate: &late)
        }
    }

    // MARK: From the group's review: what a re-solve is made of, and LPs of wide scale

    /// The loop's engine on `lp` from `start`, with the budget of a re-solve.
    func loopRun(_ lp: CompiledLP, from start: WarmStart) async throws -> SimplexOutcome {
        var gate = WorkGate(deadline: .none)
        var engine = Simplex(.dual, presolve: false).makeEngine(for: lp, context: SolveContext())
        return try await engine.run(
            method: .dual, warmStart: start, cutoff: nil,
            iterationLimit: CutLoop.resolveBudget(m: lp.m, n: lp.n), gate: &gate)
    }

    /// No row appended is a re-solve too (k = 0): the basis is optimal as it stands.
    @Test func aResolveWithoutANewRowTakesNoPivot() async throws {
        for (k, solved) in try await solvedLPs(3, seed: 0x11_10).enumerated() {
            let outcome = try await loopResolve(solved, with: [])
            guard case .optimal = outcome.status else {
                Issue.record("LP \(k): \(outcome.status)")
                continue
            }
            #expect(outcome.iterations == 0, "LP \(k)")
            #expect(outcome.basis.status == solved.basis.status, "LP \(k)")
        }
    }

    /// The start is `.basis`, which the simplex may perturb, and not a node's `.incremental`.
    /// The two take different pivots on these LPs, and the re-solve takes those of `.basis`.
    @Test func theResolveStartsFromABasisAndNotAsANode() async throws {
        var apart = 0
        for seed: UInt64 in [7, 20, 25, 52] {
            let (solved, cuts) = try #require(try await loopWideCase(seed: seed))
            let augmented = CutLoop.augmented(solved.lp, with: cuts, firstName: 1)
            let extended = solved.basis.extended(byRows: cuts.count)
            let outcome = try await loopResolve(solved, with: cuts)
            let basis = try await loopRun(augmented, from: .basis(extended))
            let node = try await loopRun(augmented, from: .incremental(parent: extended, changes: []))
            #expect(outcome.iterations == basis.iterations && outcome.x == basis.x, "seed \(seed)")
            if node.iterations != basis.iterations { apart += 1 }
        }
        #expect(apart > 0, "no LP here tells the two starts apart: take others")
    }

    /// `E3` is about one LP. The engine scales the LP with the rows anew, and a basis that is
    /// dual feasible within the tolerance in the old scaling can miss it in the new one. The
    /// run then repairs the basis in a phase 1, and the answer is the cold solve's.
    @Test func aStartThatIsNotDualFeasibleInTheNewScalingIsRepaired() async throws {
        for seed: UInt64 in [8, 55] {
            let (solved, cuts) = try #require(try await loopWideCase(seed: seed))
            let outcome = try await loopResolve(solved, with: cuts)
            guard case .optimal = outcome.status else {
                Issue.record("seed \(seed): \(outcome.status)")
                continue
            }
            #expect(outcome.phase1Iterations > 0, "seed \(seed) needs no phase 1: take another")
            let cold = try await Simplex(.dual, presolve: false).solve(
                CutLoop.augmented(solved.lp, with: cuts, firstName: 1))
            let reference = try #require(cold.objectiveValue) * (solved.lp.sense == .maximize ? -1 : 1)
            #expect(relativelyClose(outcome.objective, reference, 1e-9), "seed \(seed)")
        }
    }

    /// Without an `iterationLimit` the run has `resolveBudget` of the LP **with** the rows,
    /// and ends there as `.iterationLimit`. The dual simplex does not end on this LP (a cold
    /// solve stops at the engine's cap of 50,000). 70 empty rows make it large enough for the
    /// budget to depend on its size.
    @Test func aResolveEndsAtTheBudgetOfTheLPWithTheRows() async throws {
        let (solved, cuts) = try #require(try await loopWideCase(seed: 317))
        let none = Cut(columns: [], coefficients: [], atLeast: -inf, family: .gomory)
        let padded = CutLoop.augmented(solved.lp, with: [Cut](repeating: none, count: 70), firstName: 1)
        let augmented = CutLoop.augmented(padded, with: cuts, firstName: 71)
        let budget = CutLoop.resolveBudget(m: augmented.m, n: augmented.n)
        #expect(budget > CutLoop.resolveBudget(m: padded.m, n: padded.n))
        var gate = WorkGate(deadline: .none)
        let outcome = try await CutLoop.resolve(
            lp: augmented, from: solved.basis.extended(byRows: 70), context: SolveContext(), gate: &gate)
        #expect(outcome.status == .iterationLimit, "another LP is needed for this test when the run ends")
        #expect(outcome.iterations == budget, "\(outcome.iterations) of \(budget)")
    }

    /// The simplex can give up on an LP. That comes back as an outcome too. (The cold solve of
    /// this one gives up as well.)
    @Test func aNumericalFailureComesBackAsAnOutcome() async throws {
        let (solved, cuts) = try #require(try await loopWideCase(seed: 1136))
        let outcome = try await loopResolve(solved, with: cuts)
        guard case .numericalFailure = outcome.status else {
            Issue.record("\(outcome.status): another LP is needed for this test")
            return
        }
    }

    /// On the LPs of wide scale of 30 seeds (150 in release; a seed can have none) the re-solve
    /// says what a cold solve says, `.infeasible` among them, with one objective to 1e-7, and
    /// the same to the last bit with one thread as with all. (The review had 679 re-solves and
    /// the session 2,652 without a false `.infeasible`.)
    ///
    /// The seeds were 0 to 12 until step SPX-04.9. The one `.infeasible` among them was seed
    /// 12, and with the conclusion on kept factors, the default, seed 12 has no LP: the solves
    /// of `loopStep` find it no row (with `rows: .afterRefactoring` its LP is the one of
    /// before, and its re-solve ends `.infeasible` under both conclusions, as a cold solve
    /// does). The first seed whose re-solve ends `.infeasible` under the default is 29, so the
    /// seeds go on to there; what is asserted is unchanged.
    @Test func wideScaleResolvesSayWhatColdSolvesSay() async throws {
        #if DEBUG
            let seeds: Range<UInt64> = 0..<30
        #else
            let seeds: Range<UInt64> = 0..<150
        #endif
        var oneThread = SolveContext()
        oneThread.threads = 1
        var (optimal, infeasible) = (0, 0)
        for seed in seeds {
            guard let (solved, cuts) = try await loopWideCase(seed: seed) else { continue }
            let augmented = CutLoop.augmented(solved.lp, with: cuts, firstName: 1)
            let outcome = try await loopResolve(solved, with: cuts)
            var gate = WorkGate(deadline: .none)
            let serial = try await CutLoop.resolve(
                lp: augmented, from: solved.basis, context: oneThread, gate: &gate)
            #expect(serial.status == outcome.status && serial.iterations == outcome.iterations, "seed \(seed)")
            #expect(serial.x == outcome.x && serial.basis == outcome.basis, "seed \(seed)")
            let cold = try await Simplex(.dual, presolve: false).solve(augmented)
            switch outcome.status {
            case .optimal:
                optimal += 1
                guard cold.status == .optimal, let objective = cold.objectiveValue else { continue }
                let reference = solved.lp.sense == .maximize ? -objective : objective
                #expect(relativelyClose(outcome.objective, reference, 1e-7), "seed \(seed)")
            case .infeasible:
                infeasible += 1
                #expect(cold.status == .infeasible, "seed \(seed): \(cold.status)")
                #expect(outcome.dualRay != nil, "seed \(seed)")
            default: continue
            }
        }
        #expect(optimal > 5 && infeasible > 0, "\(optimal) optimal, \(infeasible) infeasible")
    }

    // MARK: The bound of a re-solve (repair of findings 1 and 4 of the group's review)

    /// A problem with the given rows, each entry of `rows` (column, coefficient), without names.
    func boundProblem(
        c: [Double], xl: [Double], xu: [Double], rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = [],
        c0: Double = 0
    ) -> CompiledLP {
        let triplets = rows.enumerated().flatMap { i, row in
            row.entries.map { (row: i, col: $0.0, value: $0.1) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, c0: c0,
            sense: .minimize, xl: xl, xu: xu, rl: rows.map(\.lower), ru: rows.map(\.upper))
    }

    /// The rule of the bound, by hand. A bound that is there is taken as it is; a missing one
    /// is read as 1,000 times the point, or 1,000 where the point is below 1 (`L5`).
    @Test func aMissingBoundIsReadAsABoxAroundThePoint() {
        let k = 0x1p-40  // a reduced cost within the tolerance, and exact in every product here
        #expect(CutLoop.bound(on: boundProblem(c: [-k], xl: [0], xu: [inf]), y: [], near: [5]) == -5000 * k)
        #expect(CutLoop.bound(on: boundProblem(c: [-k], xl: [0], xu: [inf]), y: [], near: [0.5]) == -1000 * k)
        #expect(CutLoop.bound(on: boundProblem(c: [k], xl: [-inf], xu: [0]), y: [], near: [-5]) == -5000 * k)
        #expect(CutLoop.bound(on: boundProblem(c: [k], xl: [-inf], xu: [inf], c0: 1), y: [], near: [4]) == 1 - 4000 * k)
        // Not small, and charged all the same: there is always a bound (`L2`).
        #expect(CutLoop.bound(on: boundProblem(c: [-1], xl: [0], xu: [inf]), y: [], near: [2]) == -2000)
        // The side that is there is not touched, however far the point is from it.
        #expect(CutLoop.bound(on: boundProblem(c: [-1], xl: [-inf], xu: [3]), y: [], near: [9]) == -3)
        #expect(CutLoop.bound(on: boundProblem(c: [2], xl: [7], xu: [inf]), y: [], near: [9]) == 14)
    }

    /// A row's multiplier that leans on a side the row does not have is 0 **before** the
    /// reduced costs are computed (`L1`), so that it costs nothing and is in no reduced cost.
    @Test func aMultiplierOnAMissingSideOfARowIsZeroInTheReducedCostsToo() {
        // min x, 0 ≤ x ≤ 10, x ≥ 1. With y = −1 the reduced cost would be 2, with 0 it is 1.
        let atLeast = boundProblem(c: [1], xl: [0.5], xu: [10], rows: [([(0, 1)], 1, inf)])
        #expect(CutLoop.bound(on: atLeast, y: [-1], near: [1]) == 0.5)
        #expect(CutLoop.bound(on: atLeast, y: [1], near: [1]) == 1)
        // The mirror: x ≤ 4 and y = 1.
        let atMost = boundProblem(c: [-1], xl: [0], xu: [10], rows: [([(0, 1)], -inf, 4)])
        #expect(CutLoop.bound(on: atMost, y: [1], near: [4]) == -10)
        #expect(CutLoop.bound(on: atMost, y: [-1], near: [4]) == -4)
    }

    /// No bound where the numbers give none: a multiplier or a point that is not a number, or
    /// one entry too few.
    @Test func aPointOrMultipliersThatAreNoNumbersGiveNoBound() {
        // The cost is small: the engine's rule would drop the term and give 0.
        let lp = boundProblem(c: [-0x1p-40], xl: [0], xu: [inf], rows: [([(0, 1)], 1, 2)])
        #expect(CutLoop.bound(on: lp, y: [.nan], near: [1]) == nil)
        #expect(CutLoop.bound(on: lp, y: [inf], near: [1]) == nil)
        #expect(CutLoop.bound(on: lp, y: [0], near: [.nan]) == nil)
        #expect(CutLoop.bound(on: lp, y: [0], near: [inf]) == nil)
        #expect(CutLoop.bound(on: lp, y: [], near: [1]) == nil)
        #expect(CutLoop.bound(on: lp, y: [0], near: []) == nil)
    }

    /// The bound costs a healthy re-solve nothing that matters: it is there, not above the
    /// cold optimum, and below it by at most 1e-9 of it (measured: 1.3e-11 at most on netlib,
    /// 7.8e-12 on the generator's LPs). A rule that gives no bound wherever a term was dropped,
    /// which was the first idea, refused all 36 bounds of the netlib re-solves and 181 of 200
    /// of these: a basic column's reduced cost is 1e-15 more often than 0.
    @Test func aHealthyResolveKeepsItsBound() async throws {
        var cases = try await loopCases(10, seed: 0x11_44)
        for file in ["afiro", "sc50a", "kb2", "israel"] {
            let lp = try NetlibFixtures.load(file)
            let analysis = try await Simplex(.dual, presolve: false).solve(lp)
            let solved = SolvedLP(lp: lp, basis: analysis.basis, x: try #require(analysis.primal))
            var rng = SeededGenerator(seed: 0x11_45)
            cases.append((solved, try #require(await loopViolatedRow(of: solved, using: &rng))))
        }
        for (k, (solved, cut)) in cases.enumerated() {
            let outcome = try await loopResolve(solved, with: [cut])
            let cold = try await Simplex(.dual, presolve: false).solve(
                CutLoop.augmented(solved.lp, with: [cut], firstName: 1))
            let optimum = try #require(cold.objectiveValue) * (solved.lp.sense == .maximize ? -1 : 1)
            let bound = try #require(outcome.dualBound, "LP \(k)")
            #expect(abs(bound - optimum) <= 1e-9 * max(1, abs(optimum)), "LP \(k): \(bound), optimum \(optimum)")
        }
    }

    /// A number the bound of multipliers `y` may not pass: the smallest objective (minimization
    /// form) of the points at which cold solves by the two methods end, each plus what its
    /// misses are worth to `y`. A point that misses rows and columns by rᵢ and sⱼ has an
    /// objective of at least the bound − Σ|yᵢ|·rᵢ − Σ|dⱼ|·sⱼ. (Without the two sums a point that
    /// misses a row by 7e-8 stands 67 below a right bound: seed 2524.) `nil` without a point.
    func loopCeiling(_ lp: CompiledLP, y: [Double]) async throws -> Double? {
        var ceiling: Double?
        for method in [Simplex.Method.dual, .primal] {
            guard let x = try await Simplex(method, presolve: false).solve(lp).primal else { continue }
            var activity = [Double](repeating: 0, count: lp.m)
            var value = lp.c0
            for j in 0..<lp.n {
                value += lp.c[j] * x[j]
                var reducedCost = lp.c[j]
                for p in lp.a.range(ofColumn: j) {
                    let i = Int(lp.a.rowIndex[p])
                    activity[i] += lp.a.values[p] * x[j]
                    reducedCost -= lp.a.values[p] * y[i]
                }
                value += abs(reducedCost) * max(0, lp.xl[j] - x[j], x[j] - lp.xu[j])
            }
            for i in 0..<lp.m { value += abs(y[i]) * max(0, lp.rl[i] - activity[i], activity[i] - lp.ru[i]) }
            ceiling = min(ceiling ?? value, value)
        }
        return ceiling
    }

    /// The re-solves of wide scale have a bound, and it is not above the value of a point
    /// (`loopCeiling`). When the small terms on missing bounds were dropped, 55, 67 and 174 had
    /// none, and 994, 1275, 1620, 2080 and 5630 had one above it. Of 4,831 such re-solves 56
    /// had none and 10 one above; with the box none and 3 (`CutReviewFindingTests`).
    @Test func theBoundOfAWideScaleResolveIsNotAboveAPoint() async throws {
        #if DEBUG
            let seeds: [UInt64] = [20, 55, 67, 174, 994, 1275, 1620, 2080, 5630]
        #else
            let seeds: [UInt64] = Array(0..<300) + [994, 1275, 1620, 2080, 5630]
        #endif
        var compared = 0
        for seed in seeds {
            guard let (solved, cuts) = try await loopWideCase(seed: seed) else { continue }
            let outcome = try await loopResolve(solved, with: cuts)
            guard outcome.status == .optimal else { continue }
            let augmented = CutLoop.augmented(solved.lp, with: cuts, firstName: 1)
            guard let value = try await loopCeiling(augmented, y: outcome.y) else { continue }
            guard let bound = outcome.dualBound else {
                Issue.record("seed \(seed): no bound")
                continue
            }
            #expect(bound <= value + 1e-9 * max(1, abs(value)), "seed \(seed): \(bound), a point with \(value)")
            compared += 1
        }
        #expect(compared >= 8, "\(compared) compared")
    }

    /// Finding 1 of the group's review, on the reviewer's LP (its 8 rows cut down to 7 short
    /// ones). The bound was 682,316.0981, where the primal simplex has a point that meets every
    /// row to 1e-10 with 682,315.4891: the multiplier 1.4e-9 on a missing bound, at a value of
    /// 4e8, was dropped. Charged against the box it puts the bound 8.5e-4 of it lower: a term
    /// that large cannot be told from a real one.
    @Test func theBoundOfAResolveIsNotAboveTheOptimum() async throws {
        var options = ConstructedOptions()
        options.density = 0.5
        options.scaleSpread = 6
        options.rangeRows = true
        let lp = InstanceGenerator.constructedOptimum(
            rows: 7, columns: 27, seed: 12_445_420_129_777_051_793, options: options
        ).lp
        let rows: [(columns: [Int32], coefficients: [Double], lower: Double)] = [
            ([2, 11, 13, 20, 25], [9.988, 0.001, -0.00037, 0.2, -5000], -3e10),
            ([9, 11, 16], [3000, 0.0004, 1000], 2e9),
            ([25, 26], [0.2, -60], 1e5),
            ([2, 5, 7, 12, 14, 25], [0.3, 40, 400, -779, 0.03, -3.7], 2e8),
            ([2, 5, 13, 25, 26], [4.6e-8, 104, 0.005409, 0.05, -4e-5], 5e8),
            ([2, 12, 13, 23, 25], [6, -5, -247, 100, -400], -2e7),
            ([2, 23], [7e-5, 1000], 5e8),
        ]
        let cuts = rows.map {
            Cut(columns: $0.columns, coefficients: $0.coefficients, atLeast: $0.lower, family: .gomory)
        }
        let solved = SolvedLP(lp: lp, basis: try await Simplex(.dual, presolve: false).solve(lp).basis, x: [])
        let outcome = try await loopResolve(solved, with: cuts)
        try #require(outcome.status == .optimal)
        let augmented = CutLoop.augmented(lp, with: cuts, firstName: 1)
        let value = try #require(try await loopCeiling(augmented, y: outcome.y))
        let old = try #require(augmented.dualBound(y: outcome.y))
        try #require(old.bound > value + 1e-7 * abs(value) && old.droppedMultipliers > 1e-9, "no longer the case")
        let bound = try #require(outcome.dualBound)
        #expect(bound <= value, "the bound \(bound), a point with \(value)")
        #expect(bound >= value - 2e-3 * abs(value), "the bound \(bound), a point with \(value)")
    }

    /// A run that does not end optimal gives the loop no bound: the box is laid around an
    /// optimal point, and there is none.
    @Test func aResolveThatIsNotOptimalHasNoBound() async throws {
        var (limited, infeasible) = (0, 0)
        for (k, (solved, cut)) in try await loopCases(5, seed: 0x11_04).enumerated() {
            let cutShort = try await loopResolve(solved, with: [cut], iterationLimit: 0)
            if cutShort.status == .iterationLimit { limited += 1 }
            #expect(cutShort.status == .optimal || cutShort.dualBound == nil, "LP \(k)")
            guard let j = solved.lp.xu.firstIndex(where: \.isFinite) else { continue }
            let row = Cut(columns: [Int32(j)], coefficients: [1], atLeast: solved.lp.xu[j] + 1, family: .gomory)
            let none = try await loopResolve(solved, with: [row])
            if none.status == .infeasible { infeasible += 1 }
            #expect(none.dualBound == nil, "LP \(k)")
        }
        #expect(limited > 0 && infeasible > 0, "\(limited) at the limit, \(infeasible) infeasible")
    }

    // MARK: LPs of wide scale, for the findings of the group's review

    /// An LP of 4 to 18 rows and 4 to 24 columns, its rows and columns scaled by up to 10^±6,
    /// solved, with 1, 3 or 8 violated rows whose coefficients are scaled by 10^±3, all from
    /// `seed`. `nil` where the simplex finds no optimum or there is no other point. The LP is
    /// solved by a simplex that concludes after a factorization built afresh
    /// (`.afterRefactoring`): the seeds the tests name were chosen on the rows such a solve
    /// gives, and the rows are made from its point. `rows` is the conclusion of the solves
    /// that make the steps the rows are laid across (`loopStep`), the engine's default unless
    /// named: with `.afterRefactoring` every solve in here concludes as it did when the seeds
    /// were chosen, and the LPs are those of that time.
    func loopWideCase(
        seed: UInt64, rows: Simplex.Conclusion = Simplex().conclusion
    ) async throws -> (solved: SolvedLP, cuts: [Cut])? {
        var rng = SeededGenerator(seed: seed)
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
        let analysis = try await Simplex(.dual, presolve: false, conclusion: .afterRefactoring).solve(lp)
        guard analysis.status == .optimal, let x = analysis.primal else { return nil }
        let solved = SolvedLP(lp: lp, basis: analysis.basis, x: x)
        var cuts: [Cut] = []
        for _ in 0..<[1, 3, 8][rng.integer(in: 0...2)] {
            guard let step = try await loopStep(from: solved, using: &rng, conclusion: rows) else { continue }
            cuts.append(loopRow(of: solved, half: step, along: step.map { $0 * pow(10, rng.uniform(in: -3...3)) }))
        }
        return cuts.isEmpty ? nil : (solved, cuts)
    }
}
