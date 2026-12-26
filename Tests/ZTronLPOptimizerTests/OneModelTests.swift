import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCPSAT
import ZTronLPOptimizer
import ZTronLPTestSupport

// The two members of the integer portfolio read one model (repair of the two findings of
// `ReviewAUT01FindingTests` that specification v0.2 §13.17 item 62 (a) names). What CP-SAT alone
// reads is in `SideReadingTests` and `ClosingTheGapTests` of ZTronLPCPSATTests.

private func context(threads: Int, timeLimit: Double = 20) -> SolveContext {
    var context = SolveContext()
    context.threads = threads
    context.timeLimit = timeLimit
    return context
}

/// max cost·x over integer columns in [low, high] with one row between two sides.
private func model(
    _ row: [Double], _ lower: Double, _ upper: Double, cost: [Double], low: Double = 0, high: Double = 5
) -> CompiledLP {
    let n = cost.count
    let entries = row.indices.map { (row: 0, col: $0, value: row[$0]) }
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: row.isEmpty ? 0 : 1, cols: n, entries), c: cost.map { -$0 }, sense: .maximize,
        xl: [Double](repeating: low, count: n), xu: [Double](repeating: high, count: n), rl: row.isEmpty ? [] : [lower],
        ru: row.isEmpty ? [] : [upper], integerColumns: (0..<n).map { Int32($0) })
}

/// The answers of `runs` solves by `Automatic()`, each once.
private func answers(_ lp: CompiledLP, threads: Int, runs: Int) async throws -> Set<String> {
    var seen: Set<String> = []
    for _ in 0..<runs {
        let analysis = try await Automatic().solve(lp, context: context(threads: threads))
        // 0 and -0 are one objective.
        seen.insert("\(analysis.status) \(analysis.objectiveValue.map { "\($0 + 0)" } ?? "-")")
    }
    return seen
}

@Suite(.serialized) struct OneModelTests {
    // MARK: Sides

    /// The healthy side: a model with a point that the rule for incumbents admits is answered
    /// with it, by the portfolio at 2 and at 8 threads in 100 of 100 solves and by branch and
    /// bound alone at one. HiGHS 1.16: 10 for each. (Before, of 20 solves at 8 threads the first
    /// was infeasible in 3, the second 8 in 6 at a miss of 9.9e-8, the third infeasible in 20.)
    @Test func aModelWithAPointTheRuleAdmitsHasOneAnswerAtEveryThreadCount() async throws {
        let models = [
            model([1, 1], 5 - 4e-9, 5 - 4e-9, cost: [1, 2]), model([1, 1], -.infinity, 5 - 9e-8, cost: [1, 2]),
            model([0.1, 0.1], 0.5 - 9e-9, 0.5 - 9e-9, cost: [1, 2]), model([37.3, 37.3], 186.5 - 9e-8, 186.5 - 9e-8, cost: [1, 2]),
            // Infeasible for both members until 2026-12-24, when a row's side was read within 1e-7.
            model([1, 1], 5 - 2e-7, 5 - 2e-7, cost: [1, 2]), model([0.1, 0.1], 0.5 - 2e-8, 0.5 - 2e-8, cost: [1, 2]),
        ]
        for (index, lp) in models.enumerated() {
            #expect(try await answers(lp, threads: 1, runs: 5) == ["optimal 10.0"], "model \(index), 1 thread")
            for threads in [2, 8] {
                #expect(try await answers(lp, threads: threads, runs: 100) == ["optimal 10.0"], "model \(index), \(threads) threads")
            }
        }
    }

    /// The other side: a model without a point within the rule's allowance is infeasible for
    /// each member alone and for the portfolio, 100 of 100. Exact arithmetic says infeasible too. (The
    /// misses were 2e-7 and 2e-8 until 2026-12-24, where HiGHS, with 1e-6 for the row, says 10: they stand
    /// above now.)
    @Test func aModelWithoutAPointWithinTheRuleStaysInfeasibleForBothMembers() async throws {
        for lp in [model([1, 1], 5 - 2e-6, 5 - 2e-6, cost: [1, 2]), model([0.1, 0.1], 0.5 - 2e-7, 0.5 - 2e-7, cost: [1, 2])] {
            #expect(try await BranchAndBound(engine: Simplex(.primal)).solve(lp, context: context(threads: 1)).status == .infeasible)
            #expect(try await CPSAT(deterministic: true).solve(lp, context: context(threads: 1)).status == .infeasible)
            for (threads, runs) in [(1, 5), (2, 100), (8, 100)] {
                #expect(try await answers(lp, threads: threads, runs: runs) == ["infeasible -"], "\(threads) threads")
            }
        }
    }

    /// Where the tolerances of branch and bound and the rule for incumbents part, the portfolio
    /// has one answer all the same, the rule's, at every thread count: a large side (the presolve
    /// has no term for its size; HiGHS 100000000), a decimal row with coefficients above 1 (short of an
    /// activity by 1e-6; exact arithmetic 8, HiGHS 10), and a bound of a column (HiGHS 1000005 and 1000004).
    @Test func theMembersReadOneModelWhereTheirTolerancesPart() async throws {
        let cases: [(lp: CompiledLP, answer: String)] = [
            (model([1, 1], 1e8 - 5e-7, 1e8 - 5e-7, cost: [1, 0], high: 2e8), "optimal 100000000.0"),
            (model([37.3, 37.3], -.infinity, 186.5 - 1e-6, cost: [1, 2]), "optimal 10.0"),              // was 8, with 1e-7
            (model([37.3, 37.3], 186.5 - 1e-6, 186.5 - 1e-6, cost: [1, 2]), "optimal 10.0"),            // was infeasible
            (model([37.3, 37.3], -.infinity, 186.5 - 2e-6, cost: [1, 2]), "optimal 8.0"),
            (model([37.3, 37.3], 186.5 - 2e-6, 186.5 - 2e-6, cost: [1, 2]), "infeasible -"),
            (model([], 0, 0, cost: [1], low: 1e6, high: 1e6 + 5 - 9e-7), "optimal 1000005.0"),
            (model([], 0, 0, cost: [1], low: 1e6, high: 1e6 + 5 - 1.5e-6), "optimal 1000004.0"),
        ]
        for (lp, answer) in cases {
            for (threads, runs) in [(1, 3), (2, 50), (8, 50)] {
                #expect(try await answers(lp, threads: threads, runs: runs) == [answer], "\(threads) threads")
            }
        }
    }

    /// On 150 random models with sides 1e-10 to 1e-4 off a whole activity, the answer at 2 and at
    /// 8 threads is the best whole point that the rule for incumbents admits, found by listing
    /// them. (Before, on 600 such models: another answer on 83 and 85.)
    @Test func theAnswerIsTheBestPointTheRuleAdmitsOnRandomSides() async throws {
        var rng = SeededGenerator(seed: 0x0E0D_E100)
        var wrong: [String] = []
        for _ in 0..<150 {
            let unit = [1.0, 1, 10, 100, 4][rng.integer(in: 0...4)]
            var row = (0..<3).map { _ in Double(rng.integer(in: -9...9)) }
            if row.allSatisfy({ $0 == 0 }) { row[0] = 1 }
            row = row.map { $0 / unit }
            let at = (0..<3).map { _ in Double(rng.integer(in: 0...3)) }
            let exponent = rng.integer(in: -10 ... -4)
            let off = Double(rng.integer(in: 1...9)) * (rng.chance(0.5) ? 1 : -1)
            let side = (zip(row, at).reduce(0) { $0 + $1.0 * $1.1 } * unit).rounded() / unit + off * tenTo(exponent)
            let equation = rng.chance(0.5)
            let cost = (0..<3).map { _ in Double(rng.integer(in: -5...5)) }
            let lp = model(row, equation ? side : -.infinity, side, cost: cost, high: 3)
            var best: Double?
            for code in 0..<64 {
                let point = [Double(code % 4), Double(code / 4 % 4), Double(code / 16)]
                let terms = zip(row, point).map { $0 * $1 }
                let activity = terms.reduce(0, +)
                // Was 1e-7 · min(1, largest) and 1e4 units in the last place of the terms until 2026-12-24.
                let read = min(1e-6, 0.99999e-6 * max(1, abs(activity) - 1)) * min(1, row.map { abs($0) }.max() ?? 1)
                let isWhole = row.allSatisfy { $0 == $0.rounded() }
                let slack = read + (isWhole ? 0 : 4 * Double.ulpOfOne * terms.reduce(0) { $0 + abs($1) })
                guard activity - side <= slack, !equation || side - activity <= slack else { continue }
                best = max(best ?? -.infinity, zip(cost, point).reduce(0) { $0 + $1.0 * $1.1 })
            }
            let expected = best.map { "optimal \($0 + 0)" } ?? "infeasible -"
            for threads in [2, 8] {
                let got = try await answers(lp, threads: threads, runs: 2)
                if got != [expected] { wrong.append("\(row) \(equation ? "=" : "<=") \(side), cost \(cost), \(threads) threads: \(got), the rule: \(expected)") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(3))")
    }

    /// The allowance stands twice, because CP-SAT does not see the rule: with one number, and
    /// what CP-SAT searches is what `IncumbentRule.admits` admits, point by point, on 200 random
    /// models with one row (`SideReadingTests` has the same against the rule written again).
    @Test func whatCPSATSearchesIsWhatTheIncumbentRuleAdmits() throws {
        #expect(CPSATConstants.roundoff == IncumbentRule.roundoff)
        var rng = SeededGenerator(seed: 0x0E0D_E101)
        var wrong: [String] = []
        for _ in 0..<200 {
            let unit = [1.0, 10, 100, 4, 0.5][rng.integer(in: 0...4)]
            var row = (0..<3).map { _ in Double(rng.integer(in: -9...9)) }
            if row.allSatisfy({ $0 == 0 }) { row[1] = 7 }
            row = row.map { $0 / unit }
            let at = (0..<3).map { _ in Double(rng.integer(in: 0...3)) }
            let off = Double(rng.integer(in: 1...9)) * (rng.chance(0.5) ? 1 : -1) * tenTo(rng.integer(in: -10 ... -4))
            let side = (zip(row, at).reduce(0) { $0 + $1.0 * $1.1 } * unit).rounded() / unit + off
            let lp = model(row, rng.chance(0.5) ? side : -.infinity, side, cost: [1, 1, 1], high: 3)
            let loaded = try CPModel(lp)
            for code in 0..<64 {
                let point = [Double(code % 4), Double(code / 4 % 4), Double(code / 16)]
                let searched = loaded.infeasibleReason == nil && loaded.isSatisfied(by: point.map { Int64($0) })
                let admitted = IncumbentRule.admits(point, on: lp, feasibility: Tolerances().primalFeasibility)
                if searched != admitted { wrong.append("\(row), \(lp.rl[0]) to \(side), at \(point): searched \(searched)") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(3))")
    }

    private func tenTo(_ exponent: Int) -> Double {
        (0..<abs(exponent)).reduce(1.0) { value, _ in value / 10 }
    }

    /// The members solve the model with whole sides; what the analysis says of its point is
    /// measured on the model as given.
    @Test func theViolationIsTheOneOnTheModelAsGiven() async throws {
        let lp = model([1, 1], 5 - 5e-8, 5 - 5e-8, cost: [1, 2])
        for threads in [1, 2, 8] {
            for _ in 0..<5 {
                let analysis = try await Automatic().solve(lp, context: context(threads: threads))
                let violation = try #require(analysis.violation)
                #expect(violation.bounds == 0 && abs(violation.rows - 5e-8) <= 1e-15, "\(threads) threads: \(violation)")
                #expect(analysis.primal == [0, 5])
            }
        }
    }

    // MARK: The gap

    /// Large objectives over boxes and one row, 20 of 20 at 2 and at 8 threads: the optimum that
    /// branch and bound alone gives. HiGHS 1.16: low + 100, 2·low + 150, 10¹² + 10⁷, 3.5002.
    @Test func theOptimumOfALargeObjectiveIsNotLostToTheGap() async throws {
        var cases: [(name: String, lp: CompiledLP, optimum: Double)] = [
            ("ten million steps", model([], 0, 0, cost: [1], low: 1e12, high: 1e12 + 1e7), 1e12 + 1e7),
            ("steps of 1e-6", model([], 0, 0, cost: [0.000001], high: 200).withObjective([0.000001], constant: 3.5), 3.5 + 200.0 / 1e6),
        ]
        for low in [1e6, 1e9, 1e10, 1e12] {
            cases.append(("box at \(low)", model([], 0, 0, cost: [1], low: low, high: low + 100), low + 100))
            cases.append((
                "row at \(low)", model([1, 1], -.infinity, 2 * low + 150, cost: [1, 1], low: low, high: low + 100), 2 * low + 150))
        }
        for (name, lp, optimum) in cases {
            let search = try await BranchAndBound(engine: Simplex(.primal)).solve(lp, context: context(threads: 1))
            #expect(search.status == .optimal && search.objectiveValue == optimum, "\(name), branch and bound alone")
            for threads in [2, 8] {
                #expect(try await answers(lp, threads: threads, runs: 20) == ["optimal \(optimum)"], "\(name), \(threads) threads")
            }
        }
    }
}
