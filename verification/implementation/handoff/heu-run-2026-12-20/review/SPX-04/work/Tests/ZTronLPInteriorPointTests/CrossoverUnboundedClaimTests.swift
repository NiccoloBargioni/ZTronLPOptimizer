import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPInteriorPoint
@testable import ZTronLPSimplex

// The engine of crossover-lite checks an "unbounded" on the presolved problem (specification
// v0.2 §4.1, step STB-01.4). `InteriorPoint.runCrossover` is handed the interior point's scaled
// copy, so a test can choose the copy's factors: the rule of §4.1 has a tolerance, and what
// passes it depends on the space it is asked in. The exact mathematics is in section K of
// `verification/lean/RayCheck.lean`; a test names the theorems it rests on.

private let inf = Double.infinity

@Suite struct CrossoverUnboundedClaimTests {
    static func dense(c: [Double], rows: [[Double]], rl: [Double], ru: [Double]) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c,
            xl: [Double](repeating: 0, count: c.count), xu: [Double](repeating: inf, count: c.count),
            rl: rl, ru: ru)
    }

    /// The crossover of an interior point that names `point` and no face, on `copy`, the scaled
    /// copy of `lp`, with no presolve.
    static func crossover(of lp: CompiledLP, on copy: CompiledLP, from point: [Double]) async throws -> SimplexAnalysis {
        let interior = IPMOutcome(
            status: .converged, x: point, y: [Double](repeating: 0, count: lp.m), objective: lp.objective(at: point),
            iterations: 0, mu: 0, primalResidual: 0, dualResidual: 0, gap: 0, warnings: [])
        var gate = WorkGate(deadline: .none)
        return try await InteriorPoint().runCrossover(
            on: copy, outcome: interior, presolve: .identity(lp), original: lp, context: SolveContext(), sink: nil,
            gate: &gate)
    }

    /// The step's second check, through the crossover: its engine checks a claim on the
    /// presolved problem, not on the copy it works on and not on nothing.
    ///
    /// P3 of section K: min −x with x, y ≥ 0 and −x + y = 0, unbounded along (1, 1)
    /// (`k3a_unbounded`). On a copy whose second column is scaled by 2⁻³⁰ the direction is
    /// (2⁻³⁰, 1) and the objective falls by 9.3e-10 for each unit of its largest entry: the
    /// rule accepts the ray as given (`k3b_passes_given`) and refuses it on the copy
    /// (`k3c_fails_scaled`). The answer is `.unbounded`.
    ///
    /// P4: min −y with x, y ≥ 0 and x + 10·y = 5·2⁴⁴, whose optimum is −2⁴³ (`k4a_bounded`). On
    /// a copy scaled by 2⁴⁴ the engine does not see x fall, by 5.7e-13 for each unit of y, and
    /// claims "unbounded" along (−10, 1). The rule refuses that direction as given
    /// (`k4b_fails_given`: x crosses its bound) and accepts it on the copy
    /// (`k4c_passes_scaled`). The claim is withdrawn.
    @Test func theEngineOfACrossoverChecksOnThePresolvedProblem() async throws {
        let first = Self.dense(c: [-1, 0], rows: [[-1, 1]], rl: [0], ru: [0])
        let copy = Scaler.apply(Scaling(rows: [1], columns: [1, 0x1p-30]), to: first)
        #expect(first.rayCheck([1, 1]) == nil)
        #expect(copy.rayCheck(copy.scaling!.scalePrimal([1, 1])) == 0)
        // From a point where y is off its bound, y is basic and x enters.
        let claimed = try await Self.crossover(of: first, on: copy, from: [0, 1])
        #expect(claimed.status == .unbounded, "\(claimed.status)")
        let ray = try #require(claimed.primalRay)
        #expect(ray == [1, 1], "ray \(ray)")

        let b = 5 * 0x1p44
        let second = Self.dense(c: [0, -1], rows: [[1, 10]], rl: [b], ru: [b])
        let other = Scaler.apply(Scaling(rows: [0x1p-44], columns: [0x1p44, 1]), to: second)
        #expect(second.rayCheck([-10, 1]) == 1)
        #expect(other.rayCheck(other.scaling!.scalePrimal([-10, 1])) == nil)
        let withdrawn = try await Self.crossover(of: second, on: other, from: [b, 0])
        #expect(withdrawn.status == .numericalFailure("an unbounded ray could not be verified"), "\(withdrawn.status)")
        #expect(withdrawn.primalRay == nil)
        #expect(withdrawn.objectiveValue == nil)
    }

    /// A true claim of a crossover on a problem that arrived scaled stands. Such a problem is
    /// not one before scaling and counts as none (`Simplex.engine(on:given:context:sink:)`,
    /// whose own tests are in `UnboundedClaimTests`): the engine checks on its copy. (A healthy
    /// path: the ray comes back in the space before every scaling, where it is no ray of the
    /// problem that arrived, so an engine that asked that problem would withdraw the claim.)
    @Test func aTrueClaimOfACrossoverOnAProblemThatArrivedScaledStands() async throws {
        let plain = Self.dense(c: [-1, 0], rows: [[-1024, 1]], rl: [0], ru: [0])
        let arrived = Scaler.scale(plain, mode: .geometricEquilibration)
        #expect(arrived.scaling != nil)
        let copy = Scaler.scale(arrived, mode: .geometricEquilibration)
        let analysis = try await Self.crossover(of: arrived, on: copy, from: [0, 0])
        #expect(analysis.status == .unbounded, "\(analysis.status)")
        let ray = try #require(analysis.primalRay)
        #expect(plain.rayCheck(ray) == nil, "ray \(ray)")
        #expect(arrived.rayCheck(ray) != nil, "ray \(ray)")
    }

    /// Review finding 1. "The presolved problem" is not the original one: where presolve removes
    /// a column or a row the two have other shapes, and a crossover engine that asked the
    /// original would verify nothing and withdraw every claim (mutant C3: `given: original`).
    /// min −x − y with x − y + z ≤ 4, −x + y ≤ 2 and z fixed at 3 loses z; with x − y ≤ 1,
    /// −x + y ≤ 2 and the row x ≥ −7 it loses that row. Both are unbounded along (1, 1).
    @Test func theInteriorPointChecksOnWhatPresolveLeft() async throws {
        var fixed = Self.dense(c: [-1, -1, 2], rows: [[1, -1, 1], [-1, 1, 0]], rl: [-inf, -inf], ru: [4, 2])
        fixed = fixed.withColumnBounds(xl: [0, 0, 3], xu: [inf, inf, 3])
        let singleton = Self.dense(c: [-1, -1], rows: [[1, -1], [-1, 1], [1, 0]], rl: [-inf, -inf, -7], ru: [1, 2, inf])
        for (k, (lp, exact)) in [(fixed, [1.0, 1, 0]), (singleton, [1, 1])].enumerated() {
            let reduced = Presolve.run(lp, mode: .full).reduced
            #expect(reduced.n < lp.n || reduced.m < lp.m, "model \(k): \(reduced.m) × \(reduced.n)")
            #expect(lp.rayCheck(exact) == nil, "model \(k)")
            let analysis = try await InteriorPoint().solve(lp)
            #expect(analysis.status == .unbounded, "model \(k): \(analysis.status)")
            // The simplex decided: the claim is the crossover engine's.
            let ray = try #require(analysis.crossover?.primalRay, "model \(k)")
            #expect(lp.rayCheck(ray) == nil, "model \(k): ray \(ray)")
        }
    }

    static func theAnswerIsUnbounded(_ status: SolveStatus, _ label: String) {
        #expect(status == .unbounded, "\(label): \(status)")
    }

    /// Finding F1 of STB-01 (`c3_incomplete` in `verification/lean/RayCheck.lean`) at the
    /// interior point. `min −c·x` with `y = k·x` (or `y ≥ k·x`) and x, y ≥ 0 is unbounded along
    /// (1, k) from (0, 0). The iterations do not converge on it and the simplex decides: until
    /// STB-01.4 its "unbounded" was the answer, on all eight runs (four models, presolve on and
    /// off). The rule of §4.1 refuses the true ray, where the objective falls by c/k for each
    /// unit of its largest entry, and since STB-01.4 the crossover's engine acts on the check:
    /// the answer is `numericalFailure("an unbounded ray could not be verified")`
    /// (`handoff/redgreen-stb01/stb01.4-red-run-callers.txt`).
    @Test func findingF1TheInteriorPointWithdrawsATrueClaim() async throws {
        let models: [(c: Double, k: Double, equality: Bool)] = [
            (1e-5, 1e3, true), (1e-5, 1e3, false), (1e-3, 1e5, true), (0.05, 1e6, true),
        ]
        for (c, k, equality) in models {
            let lp = Self.dense(c: [-c, 0], rows: [[-k, 1]], rl: [0], ru: [equality ? 0 : inf])
            for presolve in [true, false] {
                let analysis = try await InteriorPoint(presolve: presolve).solve(lp)
                let label = "cost \(c), ratio \(k), presolve \(presolve)"
                // The claim or its withdrawal: no other answer is one §4.1 allows.
                #expect(
                    analysis.status == .unbounded
                        || analysis.status == .numericalFailure("an unbounded ray could not be verified"),
                    "\(label): \(analysis.status)")
                withKnownIssue("STB-01 finding F1 (c3_incomplete): §4.1 refuses a true ray of the crossover's engine, and the claim is withdrawn") {
                    Self.theAnswerIsUnbounded(analysis.status, label)
                }
            }
        }
    }

    /// Review finding 2, at the interior point. P5 of section L of
    /// `verification/lean/RayCheck.lean`: min −1e-5·x − z with x, y, z ≥ 0 and −1000·x + y = 0,
    /// where z is in no row. Presolve removes z and remembers that it improves forever; the
    /// crossover's engine withdraws its own "unbounded" on what is left (finding F1), from a
    /// feasible vertex, and the answer is `.unbounded` along z
    /// (`l2a_unbounded_along_the_empty_column`), as it was before the step.
    @Test func aWithdrawnClaimOfTheCrossoverLeavesPresolvesOwnProof() async throws {
        let lp = Self.dense(c: [-1e-5, 0, -1], rows: [[-1e3, 1, 0]], rl: [0], ru: [0])
        #expect(Presolve.run(lp, mode: .full).unboundedColumn == 2)
        #expect(lp.rayCheck([0, 0, 1]) == nil)
        let analysis = try await InteriorPoint().solve(lp)
        #expect(analysis.status == .unbounded, "\(analysis.status)")
        if let crossover = analysis.crossover {
            #expect(crossover.primalRay == [0, 0, 1], "\(String(describing: crossover.primalRay))")
        }
    }

    /// Step STB-01.5, at the interior point: a true claim stands. On the 20 generated unbounded
    /// models of `UnboundedClaimTests` in the simplex tests (unbounded by construction:
    /// `unbounded_of_appended_column`) the answer is `.unbounded`, presolve on and off. Where
    /// the simplex decided, its analysis has the ray, which passes `rayCheck` on the problem as
    /// given; where presolve left nothing the proof is presolve's own, along the appended
    /// column, and no simplex ran (`InteriorPointAnalysis` has no ray of its own).
    @Test func theInteriorPointAnswersTheUnboundedFamily() async throws {
        let family = InstanceGenerator.unboundedSuite(count: 20, seed: 1301, maxSize: (30, 60))
        #expect(family.count == 20)
        var decidedBySimplex = 0
        for (k, member) in family.enumerated() {
            let lp = member.lp
            for presolve in [true, false] {
                let label = "model \(k), presolve \(presolve)"
                let analysis = try await InteriorPoint(presolve: presolve).solve(lp)
                #expect(analysis.status == .unbounded, "\(label): \(analysis.status)")
                #expect(analysis.objectiveValue == nil, "\(label)")
                if let crossover = analysis.crossover {
                    decidedBySimplex += 1
                    #expect(crossover.status == .unbounded, "\(label): \(crossover.status)")
                    if let ray = crossover.primalRay {
                        #expect(lp.rayCheck(ray) == nil, "\(label): excess \(String(describing: lp.rayCheck(ray)))")
                    } else {
                        Issue.record("\(label): the simplex decided, and no ray")
                    }
                } else {
                    // Presolve's own proof: nothing is left for an engine.
                    let pre = Presolve.run(lp, mode: .full)
                    #expect(presolve && pre.unboundedColumn == lp.n - 1 && pre.reduced.n == 0, "\(label)")
                }
            }
        }
        // What makes the test say something: the simplex's claim is what most answers rest on.
        #expect(decidedBySimplex >= 20, "\(decidedBySimplex)")
    }

    /// Closing review of the group, finding 3: not reproduced, and left as a question on §4.1.
    /// Where its iterations converged, `InteriorPoint.solve` keeps the interior solution, as
    /// `.optimal`, unless the crossover proved the model infeasible or the interior point
    /// violates the problem as given: also beside an "unbounded" of the crossover, which since
    /// STB-01.4 comes with a ray that passed the check. §4.1 does not say which of the two is
    /// the answer. On the model the review proposed (P10 of section M12 of
    /// `verification/lean/RayCheck.lean`: min 1e8·w − 1e-3·x with x − y = 0, w + v = 1.5,
    /// w in [1, 2], v in [0, 1] and x, y ≥ 0, unbounded with a ray the rule passes:
    /// `m12_unbounded_and_verified`) and on eleven more with other costs the iterations do not
    /// converge, the simplex decides, and the answer is `.unbounded`, presolve on and off: that
    /// place is not reached, and no model was found that reaches it with a true claim.
    @Test func onTheReviewsModelTheInteriorPointAnswersUnbounded() async throws {
        for big in [1e8, 1e6, 1e4, 1.0] {
            for small in [1e-3, 1e-2, 1.0] {
                // Columns w, v, x, y.
                let lp = Self.dense(c: [big, 0, -small, 0], rows: [[0, 0, 1, -1], [1, 1, 0, 0]], rl: [0, 1.5], ru: [0, 1.5])
                    .withColumnBounds(xl: [1, 0, 0, 0], xu: [2, 1, inf, inf])
                let label = "costs \(big) and \(-small)"
                #expect(lp.rayCheck([0, 0, 1, 1]) == nil, "\(label)")
                #expect(lp.rayCheck([0, 0, 1, 1], tolerance: 0) == nil, "\(label)")
                for presolve in [true, false] {
                    let analysis = try await InteriorPoint(presolve: presolve).solve(lp)
                    #expect(analysis.status == .unbounded, "\(label), presolve \(presolve): \(analysis.status)")
                    let ray = try #require(analysis.crossover?.primalRay, "\(label), presolve \(presolve)")
                    #expect(lp.rayCheck(ray) == nil, "\(label), presolve \(presolve): ray \(ray)")
                }
            }
        }
    }
}
