import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

// Infeasible models on which the interior-point iteration "converges" (findings A3-01, B3-01).
//
// The iteration measures its primal residual relative to the largest right-hand side. A model
// that is infeasible by 1 next to right-hand sides of 1e8, or by 1e-3 in a unit row next to a
// row of 1e6, passes that test at a point that violates a row. These tests pin what the
// strategy answers then: never "optimal", and with crossover the verdict of its simplex.

private let inf = Double.infinity

private func denseLP(c: [Double], rows: [[Double]], rl: [Double], ru: [Double]) -> CompiledLP {
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
    }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c,
        xl: [Double](repeating: 0, count: c.count), xu: [Double](repeating: inf, count: c.count),
        rl: rl, ru: ru)
}

/// The Farkas value of the row multipliers r, from the model's data alone: the least value of
/// rᵀs over the row bounds minus the greatest value of (Aᵀr)ᵀx over the column bounds. A
/// positive value proves that no x satisfies the rows. A multiplier below 1e-9 of the largest
/// counts as zero, as it must for a ray that comes out of floating-point arithmetic.
private func farkasValue(_ lp: CompiledLP, _ r: [Double]) -> Double {
    var largest = 0.0
    for value in r { largest = max(largest, abs(value)) }
    var total = 0.0
    for i in 0..<lp.m where abs(r[i]) > 1e-9 * largest {
        let bound = r[i] > 0 ? lp.rl[i] : lp.ru[i]
        if bound.isInfinite { return -inf }
        total += r[i] * bound
    }
    for j in 0..<lp.n {
        var z = 0.0
        for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { z += lp.a.values[p] * r[Int(lp.a.rowIndex[p])] }
        if abs(z) <= 1e-9 * largest { continue }
        let bound = z > 0 ? lp.xu[j] : lp.xl[j]
        if bound.isInfinite { return -inf }
        total -= z * bound
    }
    return total
}

private struct InfeasibleCase {
    let name: String
    let lp: CompiledLP
    /// Row multipliers that prove the model infeasible, found by hand.
    let certificate: [Double]
    /// The findings report this very instance as answered `.optimal`.
    let reported: Bool
}

/// x + y = B and x + y = B + δ: infeasible by δ. The second shape says the same with
/// inequalities; the third has the contradiction in two unit rows beside a row of size B.
private func infeasibleCases() -> [InfeasibleCase] {
    var cases: [InfeasibleCase] = []
    for (big, delta) in [(1e8, 1.0), (1e6, 1e-2)] {
        cases.append(InfeasibleCase(
            name: "x + y = \(big), x + y = \(big) + \(delta)",
            lp: denseLP(c: [1, 1], rows: [[1, 1], [1, 1]], rl: [big, big + delta], ru: [big, big + delta]),
            certificate: [-1, 1], reported: big == 1e8))
        cases.append(InfeasibleCase(
            name: "x + 2y <= \(big), x + 2y >= \(big) + \(delta)",
            lp: denseLP(
                c: [1, 1], rows: [[1, 2], [1, 2], [1, -1]], rl: [-inf, big + delta, -inf], ru: [big, inf, big]),
            certificate: [-1, 1, 0], reported: false))
    }
    for big in [1e6, 1e9] {
        // x2 + x3 >= 1 and x2 + 2·x3 <= 1 − 1e-3 with x >= 0 contradict each other.
        cases.append(InfeasibleCase(
            name: "unit rows infeasible by 1e-3 beside a row of \(big)",
            lp: denseLP(
                c: [1, 1, 1, 1], rows: [[1, 1, 0, 0], [0, 0, 1, 1], [0, 0, 1, 2]],
                rl: [big, 1, -inf], ru: [inf, inf, 1 - 1e-3]),
            certificate: [0, 1, -1], reported: big == 1e6))
    }
    return cases
}

@Suite struct InfeasibleModelTests {
    /// The oracle: every case carries a certificate that needs no solver to check.
    @Test func everyCaseIsInfeasibleByItsCertificate() {
        for example in infeasibleCases() {
            #expect(farkasValue(example.lp, example.certificate) > 0, "\(example.name)")
        }
    }

    /// With crossover the simplex runs inside the solve and proves the model infeasible. That
    /// verdict is the answer, and it comes with a ray that is a certificate.
    @Test func crossoverLiteNeverCallsAnInfeasibleModelOptimal() async throws {
        do {
            for example in infeasibleCases() {
                for presolve in [true, false] {
                    let analysis = try await InteriorPoint(presolve: presolve).solve(example.lp)
                    let label = "\(example.name), presolve \(presolve)"
                    #expect(!analysis.status.hasSolution && analysis.objectiveValue == nil, "\(label): \(analysis.status)")
                    #expect(
                        analysis.status == .infeasible || analysis.status == .infeasibleOrUnbounded,
                        "\(label): \(analysis.status)")
                    if example.reported { #expect(analysis.status == .infeasible, "\(label): \(analysis.status)") }
                    if analysis.status == .infeasible, !presolve {
                        let ray = try #require(analysis.crossover?.dualRay, "\(label): no dual ray")
                        #expect(farkasValue(example.lp, ray) > 0, "\(label): the ray is not a certificate")
                    }
                }
            }
        }
    }

    /// An empty column that improves forever makes a model unbounded only if the rest of it is
    /// feasible. Here the rest is the first case above.
    @Test func anImprovingEmptyColumnDoesNotMakeAnInfeasibleModelUnbounded() async throws {
        let lp = denseLP(c: [1, 1, -1], rows: [[1, 1, 0], [1, 1, 0]], rl: [1e8, 1e8 + 1], ru: [1e8, 1e8 + 1])
        #expect(farkasValue(lp, [-1, 1]) > 0)
        do {
            let analysis = try await InteriorPoint().solve(lp)
            #expect(analysis.status == .infeasible, "\(analysis.status)")
            // Since rule P8 is among the default rules (PRE-16.6, 2026-12-14) the presolve makes
            // one column of the two and finds the two rows on it contradictory itself: the
            // verdict comes without a crossover, so without a ray, like any verdict of the
            // presolve. The ray is the engine's, without presolve.
            #expect(analysis.crossover == nil)
            let engine = try await InteriorPoint(presolve: false).solve(lp)
            #expect(engine.status == .infeasible, "\(engine.status)")
            let ray = try #require(engine.crossover?.dualRay)
            #expect(farkasValue(lp, ray) > 0)
        }
    }

    /// Without crossover nothing in the solve can prove infeasibility, but "optimal" is a claim
    /// about the point, and the point violates a row. Open until IP-06 … IP-08 decide what
    /// `crossover: .none` may call optimal; the wrapper is then to be removed.
    @Test func withoutCrossoverAnInfeasibleModelIsNotCalledOptimal() async throws {
        do {
            for example in infeasibleCases() {
                let analysis = try await InteriorPoint(crossover: .none).solve(example.lp)
                #expect(!analysis.status.hasSolution, "\(example.name): \(analysis.status)")
            }
        }
    }

    /// Controls: the same shapes made feasible keep their answers.
    @Test func theFeasibleTwinsAreSolvedAsBefore() async throws {
        // x + y = 1e8, stated twice: every point of the row is optimal, with value 1e8.
        let twice = denseLP(c: [1, 1], rows: [[1, 1], [1, 1]], rl: [1e8, 1e8], ru: [1e8, 1e8])
        // x2 + x3 >= 1 and 3·x2 + x3 <= 3 beside x0 + x1 >= 1e6: optimum at x2 = 1, value 1e6 + 1.
        let beside = denseLP(
            c: [1, 1, 1, 2], rows: [[1, 1, 0, 0], [0, 0, 1, 1], [0, 0, 3, 1]], rl: [1e6, 1, -inf], ru: [inf, inf, 3])
        for (lp, optimum) in [(twice, 1e8), (beside, 1e6 + 1)] {
            for presolve in [true, false] {
                let analysis = try await InteriorPoint(presolve: presolve).solve(lp)
                #expect(analysis.status == .optimal, "\(analysis.status)")
                #expect(abs(try #require(analysis.objectiveValue) - optimum) <= 1e-9 * optimum)
                let x = try #require(analysis.primal)
                let violation = lp.maxViolation(at: x)
                #expect(x.allSatisfy(\.isFinite) && violation.bounds <= 1e-6 && violation.rows <= 1e-6, "\(violation)")
            }
        }
        // The first twin with an improving empty column is unbounded, as it was.
        let open = denseLP(c: [1, 1, -1], rows: [[1, 1, 0], [1, 1, 0]], rl: [1e8, 1e8], ru: [1e8, 1e8])
        #expect(try await InteriorPoint().solve(open).status == .unbounded)
    }
}
