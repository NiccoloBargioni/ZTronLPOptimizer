import Testing
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport

/// The certified postsolve (specification v0.2 §13.1, defense D1) on LPs with nearly parallel
/// rows, whose multipliers reach 5e11: the rounding of such a solve leaves a dual of up to
/// 1.6e-4 on a basic row. The measure called that a violation, and the second solve, without
/// presolve and without scaling, answered less than the optimum or ran to its iteration limit
/// (2026-12-23: 24 of the reference solves of `SimplexOlderFindingTests.noNodeIsCutOffBelowItsCutoff`,
/// every one of them right to 3e-9 before that second solve). The rule and its tests on small
/// answers: `MeasuredAnswer.takeBack`, 3, and `CertifiedPostsolveBasicRowTests`.
@Suite struct CertifiedPostsolveNodeTests {
    typealias M = ReviewSPX01GroupSearchModel

    /// A node of the search of `both8Parallel` 21 with the dual engine: its number there, the
    /// bounds of the integer columns 0, 2, 4, …, 30, and the optimum of its LP in rational
    /// arithmetic, proved by its multipliers.
    struct Node: CustomTestStringConvertible, Sendable {
        var number: Int
        var lower: [Double]
        var upper: [Double]
        var optimum: Double
        var testDescription: String { "node \(number)" }

        func relaxation() -> CompiledLP {
            let model = M.hard("both8Parallel", 21)
            var xl = model.xl, xu = model.xu
            for (k, column) in model.integerColumns.enumerated() {
                xl[Int(column)] = lower[k]
                xu[Int(column)] = upper[k]
            }
            return CompiledLP(a: model.a, c: model.c, xl: xl, xu: xu, rl: model.rl, ru: model.ru, integerColumns: [])
        }
    }

    static let nodes = [
        Node(
            number: 17, lower: [6, 0, 0, 0, 1, 3, 6, 4, 0, 0, 6, 0, 0, 0, 5, 0],
            upper: [6, 2, 1, 0, 1, 3, 6, 4, 0, 1, 6, 0, 0, 0, 5, 0], optimum: 209.83606979763437),
        Node(
            number: 37, lower: [6, 2, 0, 0, 0, 3, 5, 4, 0, 0, 6, 0, 0, 0, 5, 0],
            upper: [6, 2, 0, 0, 0, 3, 5, 4, 0, 2, 6, 0, 0, 0, 5, 0], optimum: 200.340735947544),
        Node(
            number: 41, lower: [6, 1, 0, 0, 0, 3, 5, 4, 0, 0, 6, 0, 0, 0, 5, 0],
            upper: [6, 1, 0, 0, 0, 3, 5, 4, 0, 2, 6, 0, 0, 0, 5, 0], optimum: 201.55356609154532),
        Node(
            number: 51, lower: [6, 0, 0, 0, 0, 3, 4, 0, 0, 0, 6, 0, 0, 0, 5, 0],
            upper: [6, 6, 0, 0, 0, 3, 4, 4, 1, 6, 6, 0, 0, 0, 5, 0], optimum: 198.5385987731523),
        Node(
            number: 76, lower: [6, 2, 0, 0, 0, 3, 5, 4, 0, 0, 4, 0, 0, 0, 6, 0],
            upper: [6, 2, 0, 0, 0, 3, 5, 4, 0, 0, 6, 0, 0, 0, 6, 0], optimum: 198.7539914393749),
    ]

    /// Healthy, and the finding: the primal method ended node 17 at the iteration limit and
    /// answered 200.881 on node 41 and 196.923 on node 51. (HiGHS 1.16 is no judge here. It
    /// answers 196.923 on node 51 too, with a point that misses one of two nearly parallel rows
    /// by 7e-8 of its side, which is 7e-10.)
    @Test(arguments: nodes, [Simplex.Method.primal, .dual])
    func aNodeWithNearlyParallelRowsKeepsItsOptimum(_ node: Node, _ method: Simplex.Method) async throws {
        let answer = try await Simplex(method).solve(node.relaxation())
        let value = answer.objectiveValue ?? .nan
        #expect(
            answer.status == .optimal && abs(value - node.optimum) <= 1e-7 * node.optimum,
            "\(answer.status) with \(value), the optimum is \(node.optimum)")
        #expect(answer.postsolveChecks == 1 && answer.postsolveRepairs == 0, "\(String(describing: answer.postsolveViolation))")
    }

    /// Healthy: none of the 420 answers of the roots of the hard models is solved again, and each is
    /// that of the solve without presolve. As they stand, 8 of them break the measure, all of
    /// `both8Parallel`.
    @Test(arguments: M.hardKinds) func noRootOfTheHardModelsIsSolvedAgain(_ kind: String) async throws {
        var asTheyStand = 0
        for seed in 0..<30 {
            let lp = M.hard(kind, seed).relaxed()
            for method in [Simplex.Method.primal, .dual] {
                let answer = try await Simplex(method).solve(lp)
                #expect(answer.postsolveRepairs == 0, "\(kind) \(seed), \(method): \(String(describing: answer.postsolveViolation))")
                let alone = try await Simplex(method, presolve: false).solve(lp)
                guard answer.status == .optimal, alone.status == .optimal, let a = answer.objectiveValue,
                    let b = alone.objectiveValue
                else { continue }
                #expect(abs(a - b) <= 1e-6 * Swift.max(1, abs(b)), "\(kind) \(seed), \(method): \(a) and \(b)")
                if Simplex.postsolveViolation(of: answer, on: lp, tolerances: .default) != nil { asTheyStand += 1 }
            }
        }
        #expect(
            kind == "both8Parallel" ? asTheyStand >= 5 : asTheyStand == 0,
            "\(asTheyStand) answers break the measure as they stand")
    }

    /// Healthy, the interior point: its second solve is the dual simplex without presolve, whose
    /// answers of such nodes have these duals too, and it is asked by the same measure. The first
    /// answer is wrong here, the point of the optimum with the largest multiplier turned; the
    /// second is the optimum, and is taken. As it stands that of node 17 misses by more than ten
    /// tolerances, and the solve would end without an answer.
    @Test(arguments: nodes) func theSecondSolveOfTheInteriorPointIsTaken(_ node: Node) async throws {
        let lp = node.relaxation()
        let vertex = try await Simplex(.primal, presolve: false).solve(lp)
        let x = try #require(vertex.primal)
        var y = try #require(vertex.dual)
        let largest = try #require(y.indices.max { abs(y[$0]) < abs(y[$1]) })
        y[largest] = -y[largest]
        let first = InteriorPointAnalysis(
            base: SolveRecord(
                status: .optimal, objectiveValue: lp.objective(at: x), bound: lp.objective(at: x), primal: x, dual: y,
                reducedCosts: lp.reducedCosts(forDuals: y)),
            iterations: 0, finalMu: 0, primalResidual: 0, dualResidual: 0, crossover: nil)
        let answer = try await InteriorPoint().certifiedAfterPostsolve(
            first, presolve: Presolve.run(lp, tolerances: .default, mode: .full), on: lp, context: SolveContext(),
            sink: EventSink(nil), started: Deadline.now)
        let value = answer.objectiveValue ?? .nan
        #expect(
            answer.status == .optimal && abs(value - node.optimum) <= 1e-7 * node.optimum && answer.postsolveRepairs == 1,
            "\(answer.status) with \(value), the optimum is \(node.optimum)")
        let second = try #require(answer.crossover)
        #expect(Simplex.postsolveViolation(of: second, on: lp, tolerances: .default, quotients: PostsolveQuotients()) == nil)
        if node.number == 17 {
            let near = Simplex.nearTolerances(.default)
            #expect(Simplex.postsolveViolation(of: second, on: lp, tolerances: near) != nil)
        }
    }

    /// Wrong, on the same nodes: each loose basic row in turn gets a dual worth 1.5 allowances to
    /// one of its columns, beside multipliers of 1e10 and more. Each is found.
    @Test(arguments: nodes) func aDualThatIsWorthSomethingIsFoundAmongLargeMultipliers(_ node: Node) async throws {
        let lp = node.relaxation()
        let answer = try await Simplex(.primal, presolve: false).solve(lp)
        let x = try #require(answer.primal), exact = try #require(answer.dual)
        #expect((exact.map(abs).max() ?? 0) >= 1e10)
        let quotients = PostsolveQuotients()
        var asked = 0
        for i in 0..<lp.m where answer.basis.status[lp.n + i] == .basic {
            let terms = MeasuredAnswer(
                of: lp, x: x, y: exact, d: lp.reducedCosts(forDuals: exact), status: answer.basis.status, tolerances: .default)
            let row = lp.aT.colStart[i]..<lp.aT.colStart[i + 1]
            let most = row.map { 1e-7 * Swift.max(1, terms.columnTerms[Int(lp.aT.rowIndex[$0])]) / abs(lp.aT.values[$0]) }.min() ?? 0
            for sign in [1.0, -1.0] where 1.5 * most > 1.1e-7 {
                var y = exact
                y[i] = sign * 1.5 * most
                let named = sign > 0 ? lp.rl[i] : lp.ru[i]
                guard abs(terms.activity[i] - named) > 2e-7 * Swift.max(1, terms.rowTerms[i]) else { continue }
                let found = lp.optimalityViolation(
                    x: x, y: y, d: lp.reducedCosts(forDuals: y), status: answer.basis.status, tolerances: .default,
                    quotients: quotients)
                #expect((found?.complementarity ?? 0) >= abs(y[i]), "row \(i), dual \(y[i]): \(String(describing: found))")
                asked += 1
            }
        }
        #expect(asked >= 4, "\(asked) rows asked")
    }
}
