// Review of step DEF-01.6 (specification v0.2 §13.1, defense D1: the interior point certifies
// its postsolve). `ReviewDEF01Step6FindingTests` holds one failing test per finding,
// `ReviewDEF01Step6ConfirmationTests` what was checked and found right.

import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

private let inf = Double.infinity

/// `c` in the model's own sense.
private func denseLP(
    c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double]? = nil, xu: [Double]? = nil,
    sense: ObjectiveSense = .minimize
) -> CompiledLP {
    let n = c.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
    }
    let flip: Double = sense == .maximize ? -1 : 1
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: c.map { flip * $0 }, sense: sense,
        xl: xl ?? [Double](repeating: 0, count: n), xu: xu ?? [Double](repeating: .infinity, count: n),
        rl: rl, ru: ru)
}

/// The warnings a listener hears.
private final class Listener: @unchecked Sendable {
    // INVARIANT: the events of one solve arrive one at a time, and it is read after the solve.
    var warnings: [String] = []
    var context: SolveContext {
        var context = SolveContext()
        context.progress = { [self] event in if case .warning(let text) = event { warnings.append(text) } }
        return context
    }
}

/// `InteriorPoint` with the fault hook on step `step`.
private func faulty(_ crossover: InteriorPoint.Crossover, step: Int) -> InteriorPoint {
    var strategy = InteriorPoint(crossover: crossover)
    strategy.presolveOptions.postsolveFault = .flipDual(step: step)
    return strategy
}

private func faultySimplex(step: Int) -> Simplex {
    var strategy = Simplex(.dual)
    strategy.presolveOptions.postsolveFault = .flipDual(step: step)
    return strategy
}

/// An answer without a basis: the point and the duals (minimization form) as a record.
private func pointRecord(_ lp: CompiledLP, x: [Double], y: [Double]) -> InteriorPointAnalysis {
    let flip: Double = lp.sense == .maximize ? -1 : 1
    let objective = lp.objective(at: x)
    return InteriorPointAnalysis(
        base: SolveRecord(
            status: .optimal, objectiveValue: objective, bound: objective, primal: x, dual: y.map { flip * $0 },
            reducedCosts: lp.reducedCosts(forDuals: y).map { flip * $0 }),
        iterations: 1, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: nil)
}

@Suite struct ReviewDEF01Step6FindingTests {
    /// Finding 1 (high). `K x <= 0`, `x >= 5e-8`: no point holds both rows. The presolve
    /// answers x = 5e-8, which misses the first row by 5e-8 K (500 and 500,000 tolerances).
    /// The interior point measures that and solves again; the second solve, made here by
    /// itself as the step makes it, proves the model infeasible with a certificate that
    /// passes the check on the problem as given, and the step throws the proof away: the
    /// answer stays `.optimal`, with the point that misses the row. The table of §4.2
    /// ("infeasible or unbounded with a verified certificate: that answer"), which §13.1
    /// names as the rule of the repair and step DEF-01.4 follows, returns the infeasibility.
    /// The third model is one of the seeded family of the review.
    @Test func aSecondSolveThatProvesTheModelInfeasibleIsTheAnswer() async throws {
        func model(_ k: Double) -> CompiledLP {
            denseLP(c: [0], rows: [[k], [1]], rl: [-inf, 5e-8], ru: [0, inf], xl: [-inf], xu: [1])
        }
        let third = denseLP(
            c: [1e-3, 2], rows: [[1e3, 1e6], [1e6, 2]], rl: [1e-7, -1], ru: [inf, -5e-8], xl: [0, -1], xu: [0, inf],
            sense: .maximize)
        for (name, lp, point) in [("K 1e3", model(1e3), [5e-8]), ("K 1e6", model(1e6), [5e-8]), ("seeded", third, [0, -2.5e-8])] {
            var context = SolveContext()
            context.warmStart = .primalPoint(point)
            let second = try await Simplex(.dual, presolve: false).solve(lp, context: context)
            let proof = second.dualRay.map { lp.farkasCheck($0).certifies } ?? false
            #expect(second.status == .infeasible && proof, "\(name): the second solve ends \(second.status)")
            let answer = try await InteriorPoint().solve(lp)
            let plain = try await Simplex(.dual).solve(lp)
            print("F1 \(name): second solve \(second.status), certificate \(proof); Simplex(.dual) \(plain.status); interior point \(answer.status) at \(answer.primal ?? []), violation \(String(describing: answer.postsolveViolation))")
            #expect(
                answer.status == .infeasible,
                "\(name): \(answer.status) at \(answer.primal ?? []), which misses the problem by \(answer.postsolveViolation?.primal ?? 0)")
        }
    }

    /// Finding 2 (high). A model that presolve solves alone, every column and row with two
    /// bounds: the hook turns the dual of the ranged row 2 <= x <= 8 to -1, so that the
    /// answer holds x = 2 with the reduced cost 2 and a dual that leans on the upper side of a
    /// row at its lower one (proven bound -8, objective 2). A column or a row with two finite
    /// bounds is read as `.fixed`, for which no sign is wrong, and complementarity is not
    /// asked: the measure passes the answer, and the wrong duals come back as optimal. The
    /// simplex, with the same hook on the same model, measures dual 1 and complementarity 2
    /// and repairs. The point is a vertex and its basis is at hand
    /// (`Presolve.expandBasis`, as `Simplex.solve` takes it).
    @Test func aWrongDualOfAModelThatPresolveSolvesAloneIsFound() async throws {
        let models: [(String, CompiledLP)] = [
            ("min", denseLP(c: [1], rows: [[1]], rl: [2], ru: [8], xu: [10])),
            ("max", denseLP(c: [1], rows: [[1]], rl: [2], ru: [8], xu: [10], sense: .maximize)),
            ("two rows", denseLP(c: [1, -1], rows: [[1, 0], [0, 1]], rl: [2, 1], ru: [8, 7], xu: [10, 10])),
        ]
        for (name, lp) in models {
            let simplex = try await faultySimplex(step: 0).solve(lp)
            #expect(simplex.postsolveRepairs == 1, "\(name): the simplex does not see the fault either")
            for crossover in [InteriorPoint.Crossover.lite, .none] {
                let answer = try await faulty(crossover, step: 0).solve(lp)
                #expect(
                    answer.postsolveRepairs == 1 && answer.dual == simplex.dual,
                    "\(name), \(crossover): optimal with duals \(answer.dual ?? []), reduced costs \(answer.reducedCosts ?? []); the simplex's duals \(simplex.dual ?? [])")
            }
        }
    }

    /// Finding 3 (medium). Without crossover a wrong postsolve is never repaired: the test of
    /// an iterate that is older than the step (`answerRejection`, asked of the expanded point
    /// and duals) refuses every iterate, the iterations go on for ten more and the solve ends
    /// as a numerical failure that blames the problem's conditioning. The measure of the step
    /// comes after that test and asks less, so for an interior point it cannot find anything.
    @Test func withoutCrossoverAWrongPostsolveIsRepaired() async throws {
        var hooked = 0
        var repaired = 0
        var ends: [String] = []
        for member in InteriorPointPresolveRoundTripTests.plantedFamily(count: 12).members {
            let lp = member.planted.lp
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            guard let step = try await CertifiedPostsolveInteriorPointTests.stepWithTheLargestDual(pre, of: lp) else { continue }
            hooked += 1
            let answer = try await faulty(.none, step: step).solve(lp)
            if answer.status == .optimal && answer.postsolveRepairs == 1 { repaired += 1 } else { ends.append("seed \(member.seed): \(answer.status)") }
        }
        #expect(hooked > 0 && repaired == hooked, "\(repaired) of \(hooked) repaired; \(ends)")
    }

    /// Finding 4 (medium). `Crossover.none` is documented as "a point, with no vertex and no
    /// basis", and `InteriorPointAnalysis.crossover` as what is there "when crossover ran".
    /// After a repair the answer without crossover is a vertex, with a `crossover` and a basis.
    @Test func withoutCrossoverTheAnswerHasNoVertexAndNoBasis() async throws {
        let lp = denseLP(c: [1], rows: [[1]], rl: [2], ru: [inf], xu: [10])
        let answer = try await faulty(.none, step: 0).solve(lp)
        #expect(answer.crossover == nil && answer.finalBasis == nil, "repairs \(answer.postsolveRepairs), basis \(String(describing: answer.finalBasis))")
    }

    /// Finding 5 (low). Where the first answer is kept, the warnings of the second solve reach
    /// the listener and not the record (§4.2: "whichever answer is returned carries … the
    /// warnings of both engines"; the simplex's repair lists them). The function is called by
    /// itself: the bounds 2 <= x <= 1 make the second solve warn.
    @Test func theKeptAnswerListsTheWarningsOfTheSecondSolve() async throws {
        let model = denseLP(c: [1], rows: [[1]], rl: [2], ru: [inf], xu: [10])
        let crossed = denseLP(c: [1], rows: [[1]], rl: [2], ru: [inf], xl: [2], xu: [1])
        let listener = Listener()
        let kept = try await InteriorPoint().certifiedAfterPostsolve(
            pointRecord(crossed, x: [2], y: [1]), presolve: Presolve.run(model, tolerances: .default, mode: .full),
            on: crossed, context: listener.context, sink: EventSink(listener.context.progress), started: Deadline.now)
        let missing = listener.warnings.filter { !kept.warnings.contains($0) }
        #expect(kept.postsolveRepairs == 1 && missing.isEmpty, "heard and not in the record: \(missing)")
    }
}

@Suite struct ReviewDEF01Step6ConfirmationTests {
    /// No healthy answer is measured as wrong: planted instances over tolerances from 1e-9 to
    /// 1e-4, unequal ones too, with and without crossover, with and without scaling.
    @Test func noHealthyAnswerIsRepairedAtOtherTolerances() async throws {
        var checks = 0
        for (p, d, r) in [(1e-9, 1e-9, 1e-10), (1e-4, 1e-4, 1e-5), (1e-5, 1e-9, 1e-8), (1e-9, 1e-5, 1e-8)] {
            var tolerances = Tolerances.default
            tolerances.primalFeasibility = p
            tolerances.dualFeasibility = d
            tolerances.ipmResidual = r
            for crossover in [InteriorPoint.Crossover.lite, .none] {
                for scaling in [ScalingMode.geometricEquilibration, .none] {
                    for member in InteriorPointPresolveRoundTripTests.plantedFamily(count: 10).members {
                        let answer = try await InteriorPoint(crossover: crossover, scaling: scaling, tolerances: tolerances)
                            .solve(member.planted.lp)
                        checks += answer.postsolveChecks
                        #expect(
                            answer.status == .optimal && answer.postsolveRepairs == 0 && answer.defenses.isEmpty,
                            "seed \(member.seed), \(p), \(d), \(crossover), \(scaling): \(answer.status), \(String(describing: answer.postsolveViolation))")
                    }
                }
            }
        }
        #expect(checks >= 140, "\(checks) measured")
    }

    /// The sign rule of a point without a basis, by the bounds, in both senses, at the edges
    /// of the limits: the dual part, column and row.
    @Test func theSignsOfAPointWithoutABasis() {
        func dual(_ c: Double, _ xl: Double, _ xu: Double, x: Double) -> Double {
            let lp = denseLP(c: [c], rows: [], rl: [], ru: [], xl: [xl], xu: [xu])
            return InteriorPoint.postsolveViolation(of: pointRecord(lp, x: [x], y: []), on: lp, tolerances: .default)?.dual ?? 0
        }
        // Only a lower bound: negative is wrong. Only an upper one: positive. Free: both.
        #expect(dual(-1, 0, inf, x: 0) == 1 && dual(1, 0, inf, x: 0) == 0)
        #expect(dual(1, -inf, 0, x: 0) == 1 && dual(-1, -inf, 0, x: 0) == 0)
        #expect(dual(1, -inf, inf, x: 0) == 1 && dual(-1, -inf, inf, x: 0) == 1)
        #expect(dual(1, 3, 3, x: 3) == 0 && dual(-1, 3, 3, x: 3) == 0)
        // The edge: just inside the limit is clean, just outside is caught.
        #expect(dual(-0.99e-7, 0, inf, x: 0) == 0 && dual(-1.01e-7, 0, inf, x: 0) == 1.01e-7)
        // A row: 0 x in its bounds, the dual by itself, minimization form whatever the sense.
        for sense in [ObjectiveSense.minimize, .maximize] {
            func row(_ y: Double, _ rl: Double, _ ru: Double) -> Double {
                let lp = denseLP(c: [0], rows: [[1]], rl: [rl], ru: [ru], xl: [0], xu: [0], sense: sense)
                return InteriorPoint.postsolveViolation(of: pointRecord(lp, x: [0], y: [y]), on: lp, tolerances: .default)?.dual ?? 0
            }
            #expect(row(-1, 0, inf) == 1 && row(1, 0, inf) == 0, "\(sense)")
            #expect(row(1, -inf, 0) == 1 && row(-1, -inf, 0) == 0, "\(sense)")
            #expect(row(1, -inf, inf) == 1 && row(1, 0, 0) == 0, "\(sense)")
        }
    }

    /// The primal part of a point without a basis at the edge, absolute up to 1 and relative
    /// beyond, and a value that is not finite.
    @Test func theBoundsOfAPointWithoutABasis() {
        func primal(_ x: Double, _ xl: Double, _ xu: Double) -> Double {
            let lp = denseLP(c: [0], rows: [], rl: [], ru: [], xl: [xl], xu: [xu])
            return InteriorPoint.postsolveViolation(of: pointRecord(lp, x: [x], y: []), on: lp, tolerances: .default)?.primal ?? 0
        }
        #expect(primal(-0.99e-7, 0, 10) == 0 && primal(-1.01e-7, 0, 10) == 1.01e-7)
        #expect(primal(1000 + 0.9e-4, 0, 1000) == 0 && primal(1000 + 1.1e-4, 0, 1000) > 1e-4)
        #expect(primal(.nan, 0, 10) == inf)
    }

    /// A vertex is measured with its basis: a basis without basic entries is found by the
    /// count, and the bounds alone would pass the same answer.
    @Test func aVertexIsMeasuredWithItsBasis() async throws {
        let lp = InteriorPointPresolveRoundTripTests.plantedFamily(count: 1).members[0].planted.lp
        let answer = try await InteriorPoint().solve(lp)
        guard let vertex = answer.crossover else { Issue.record("no vertex"); return }
        let status = vertex.basis.status.map { $0 == .basic ? BasisStatus.fixed : $0 }
        let broken = SimplexAnalysis(
            base: vertex.base, method: vertex.method, basis: Basis(status: status, basic: []), iterations: 0,
            phase1Iterations: 0, refactorizations: 0, degeneracy: 0, primalRay: nil, dualRay: nil)
        func measured(_ crossover: SimplexAnalysis?) -> OptimalityViolation? {
            InteriorPoint.postsolveViolation(
                of: InteriorPointAnalysis(
                    base: answer.base, iterations: 1, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: crossover),
                on: lp, tolerances: .default)
        }
        #expect(measured(vertex) == nil && measured(nil) == nil)
        #expect(measured(broken) == OptimalityViolation(basicCount: -lp.m))
    }

    /// The second solve has the time this solve has left: with none it stops at once, the
    /// first answer comes back as it was, with one warning and one event.
    @Test func withoutTimeLeftTheFirstAnswerIsKept() async throws {
        let lp = denseLP(c: [1], rows: [[1]], rl: [2], ru: [inf], xu: [10])
        var context = SolveContext()
        context.timeLimit = 5
        let wrong = pointRecord(lp, x: [2], y: [-1])
        let pre = Presolve.run(lp, tolerances: .default, mode: .full)
        let late = try await InteriorPoint().certifiedAfterPostsolve(
            wrong, presolve: pre, on: lp, context: context, sink: EventSink(nil), started: Deadline.now - 6_000_000_000)
        #expect(late.status == .optimal && late.primal == [2] && late.dual == [-1] && late.crossover == nil)
        #expect(late.postsolveRepairs == 1 && late.defenses.map(\.kind) == [.postsolveRepaired], "\(late.defenses)")
        #expect(late.warnings.contains { $0.contains("which is no better") }, "\(late.warnings)")
        let inTime = try await InteriorPoint().certifiedAfterPostsolve(
            wrong, presolve: pre, on: lp, context: context, sink: EventSink(nil), started: Deadline.now)
        #expect(inTime.dual == [1] && inTime.crossover?.status == .optimal, "\(inTime.warnings)")
    }

    /// A maximization through the repair: the duals come back in the model's own sense.
    @Test func aMaximizationIsRepairedInItsOwnSense() async throws {
        let lp = denseLP(c: [-1], rows: [[1]], rl: [2], ru: [inf], xu: [10], sense: .maximize)
        let clean = try await Simplex(.dual).solve(lp)
        for crossover in [InteriorPoint.Crossover.lite, .none] {
            let answer = try await faulty(crossover, step: 0).solve(lp)
            #expect(answer.postsolveRepairs == 1 && answer.status == .optimal, "\(answer.postsolveRepairs)")
            #expect(answer.dual == clean.dual && answer.objectiveValue == clean.objectiveValue && answer.dual == [-1], "\(answer.dual ?? [])")
        }
    }

    /// Not measured: a solve without presolve, and a presolve that recorded nothing.
    @Test func anAnswerThatWasNotPostsolvedIsNotMeasured() async throws {
        let removable = denseLP(c: [1], rows: [[1]], rl: [2], ru: [inf], xu: [10])
        let off = try await InteriorPoint(presolve: false).solve(removable)
        #expect(off.status == .optimal && off.postsolveChecks == 0)
        let whole = denseLP(c: [1, 2], rows: [[1, 1]], rl: [5], ru: [5], xu: [10, 10])
        #expect(Presolve.run(whole, tolerances: .default, mode: .full).isIdentityMapping)
        let same = try await InteriorPoint().solve(whole)
        #expect(same.status == .optimal && same.postsolveChecks == 0)
    }

    /// A difference from the simplex, not a finding: an answer the table of §4.2 kept as near,
    /// whose miss the postsolve did not make, is solved again here (step DEF-01.4 does not).
    /// Reached by handing the function such an answer; no solve of the interior point that
    /// ends so was found.
    @Test func demonstration_aNearAnswerIsSolvedAgain() async throws {
        let lp = denseLP(c: [-1, -5e-7, 1], rows: [[1e-20, 1, 0]], rl: [-inf], ru: [1], xu: [10, 10, 10])
        let kept = try await Simplex(.dual, maxIterations: 1).solve(lp)
        #expect(kept.status == .optimal && kept.postsolveViolation != nil && kept.postsolveRepairs == 0)
        let answer = InteriorPointAnalysis(
            base: kept.base, iterations: 1, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: kept)
        let got = try await InteriorPoint().certifiedAfterPostsolve(
            answer, presolve: Presolve.run(lp, tolerances: .default, mode: .full), on: lp, context: SolveContext(),
            sink: EventSink(nil), started: Deadline.now)
        #expect(got.postsolveRepairs == 1 && got.status == .optimal)
        #expect(InteriorPoint.postsolveViolation(of: got, on: lp, tolerances: .default) == nil)
    }

    /// Why the row's test needs the basis: of the hooked answers of its family, how many the
    /// bounds alone would pass.
    @Test func demonstration_whatTheBoundsAloneWouldPass() async throws {
        var seen = 0
        var passedByTheBounds = 0
        for member in InteriorPointPresolveRoundTripTests.plantedFamily(count: 30).members {
            let lp = member.planted.lp
            let clean = try await InteriorPoint().solve(lp)
            guard clean.postsolveChecks == 1, let x = clean.primal else { continue }
            let pre = Presolve.run(lp, tolerances: .default, mode: .full)
            guard let step = try await CertifiedPostsolveInteriorPointTests.stepWithTheLargestDual(pre, of: lp) else { continue }
            let flip: Double = lp.sense == .maximize ? -1 : 1
            var wrong = pre
            wrong.postsolveFault = .flipDual(step: step)
            let y = wrong.expandDual(try await Simplex(.dual, presolve: false).solve(pre.reduced).dual.map { $0.map { flip * $0 } } ?? [])
            seen += 1
            if InteriorPoint.postsolveViolation(of: pointRecord(lp, x: x, y: y), on: lp, tolerances: .default) == nil {
                passedByTheBounds += 1
            }
        }
        print("REVIEW DEF-01.6: \(seen) wrong duals, \(passedByTheBounds) passed by the bounds alone")
        #expect(seen >= 25)
    }
}
