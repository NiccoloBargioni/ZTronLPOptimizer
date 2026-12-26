import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport
import ZTronLPBranchAndBound

// What branch and bound answers when its root LP withdraws an "unbounded" whose ray could not be
// verified (specification v0.2 §4.1, step STB-01.4). Found while the step was measured at its
// callers; nothing in `Sources/ZTronLPBranchAndBound` was changed by it. A finding is a test
// that fails on the code as it stands: its assertion is in a function of its own and the test
// runs it under `withKnownIssue`, which fails in turn once it passes. The run without the
// wrappers is `verification/implementation/handoff/redgreen-stb01/stb01.4-red-run-callers.txt`.

private let inf = Double.infinity

@Suite struct UnverifiedRootClaimTests {
    static let unverified = "an unbounded ray could not be verified"

    /// The root presolve without bound tightening by activity (rule M1, among the default
    /// rules since PRE-21.6, 2026-12-20). M1 bounds the columns of `bounded` from its row, the
    /// root LP then answers optimal, and the situation these tests are about (a root LP that
    /// claims "unbounded" on a bounded problem) no longer arises. The model and the assertions
    /// are unchanged.
    static let withoutM1 = Presolve.Options.Rules.all.subtracting(.boundTightening)

    /// P2 of section K of `verification/lean/RayCheck.lean`: min −y with x, y, w ≥ 0,
    /// x + y/1000 + 2⁴⁰·w = 1 and y ≥ −5. Bounded: the optimum is −1000 (`k2a_bounded`).
    static let bounded = denseMIP(
        c: [0, -1, 0], rows: [[1, 1e-3, 0x1p40], [0, 1, 0]], rl: [1, -5], ru: [1, inf], integer: [])

    /// A bounded problem is not answered "unbounded". With one equilibration pass the engine's
    /// copy hides the fall of x, the root LP claims "unbounded" along (0, 1, 0), and the check
    /// on the problem as given withdraws the claim (`k2b_fails_given`, `k2c_passes_scaled`).
    /// Until STB-01.4 the answer of the search was `.unbounded`.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aBoundedProblemIsNotAnsweredUnbounded(_ method: Simplex.Method) async throws {
        let analysis = try await BranchAndBound(
            engine: Simplex(method, scaling: .equilibration), presolveRules: Self.withoutM1
        ).solve(Self.bounded)
        #expect(analysis.status != .unbounded, "\(analysis.status)")
        #expect(analysis.root.status == .numericalFailure(Self.unverified), "\(analysis.root.status)")
        #expect(analysis.primal == nil && analysis.objectiveValue == nil)
        // What the problem is: with the default scaling the search solves it.
        let solved = try await BranchAndBound(engine: Simplex(method)).solve(Self.bounded)
        #expect(solved.status == .optimal)
        #expect(abs((solved.objectiveValue ?? 0) + 1000) < 1e-6, "\(String(describing: solved.objectiveValue))")
    }

    static func theReasonIsTheRoots(_ status: SolveStatus, _ label: String) {
        guard case .numericalFailure(let reason) = status else {
            Issue.record("\(label): \(status)")
            return
        }
        #expect(reason.contains(unverified), "\(label): \(reason)")
    }

    /// A finding on `BranchAndBound`, older than the step and now reached by a new cause: a
    /// root LP that ends as a numerical failure is reported as "the root LP did not finish
    /// within its iteration limit", whatever its reason was. The root's own status says what
    /// happened; the answer of the search does not, and carries no warning of it.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func findingTheReasonOfTheRootsFailureIsLost(_ method: Simplex.Method) async throws {
        let analysis = try await BranchAndBound(
            engine: Simplex(method, scaling: .equilibration), presolveRules: Self.withoutM1
        ).solve(Self.bounded)
        #expect(analysis.root.status == .numericalFailure(Self.unverified), "\(analysis.root.status)")
        withKnownIssue("a root LP's numerical failure is reported as an iteration limit, whatever its reason") {
            Self.theReasonIsTheRoots(analysis.status, "\(method)")
        }
    }

    static func theAnswerIs(_ expected: SolveStatus, _ status: SolveStatus, _ label: String) {
        #expect(status == expected, "\(label): \(status)")
    }

    /// Finding F1 of STB-01 (`c3_incomplete`) at branch and bound. `min −c·x` with `y = k·x`
    /// (or `y ≥ k·x`) and x, y ≥ 0 is unbounded along (1, k) from (0, 0). Until STB-01.4 the
    /// search answered `.unbounded`, or `.infeasibleOrUnbounded` with an integer column, on all
    /// 24 runs (four models, with and without an integer column, three node engines). The rule
    /// of §4.1 refuses the true ray, and since STB-01.4 the root LP withdraws the claim: every
    /// answer is a numerical failure.
    @Test func findingF1BranchAndBoundWithdrawsATrueClaim() async throws {
        let models: [(c: Double, k: Double, equality: Bool)] = [
            (1e-5, 1e3, true), (1e-5, 1e3, false), (1e-3, 1e5, true), (0.05, 1e6, true),
        ]
        for (c, k, equality) in models {
            for integer in [[], [1]] as [[Int]] {
                let lp = denseMIP(c: [-c, 0], rows: [[-k, 1]], rl: [0], ru: [equality ? 0 : inf], integer: integer)
                let expected: SolveStatus = integer.isEmpty ? .unbounded : .infeasibleOrUnbounded
                let answers: [(String, SolveStatus)] = [
                    ("primal", try await BranchAndBound().solve(lp).status),
                    ("dual", try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp).status),
                    ("interior point", try await BranchAndBound(engine: InteriorPoint()).solve(lp).status),
                ]
                for (engine, status) in answers {
                    let label = "cost \(c), ratio \(k), integer \(integer), \(engine)"
                    // The claim or a failure: never a solution, never "infeasible".
                    if case .numericalFailure = status {} else { #expect(status == expected, "\(label): \(status)") }
                    withKnownIssue("STB-01 finding F1 (c3_incomplete): §4.1 refuses a true ray of the root LP, and the claim is withdrawn") {
                        Self.theAnswerIs(expected, status, label)
                    }
                }
            }
        }
    }

    /// The 20 generated unbounded models of `UnboundedClaimTests` in the simplex tests
    /// (unbounded by construction: `unbounded_of_appended_column`), each with a feasible point.
    static let family = InstanceGenerator.unboundedSuite(count: 20, seed: 1301, maxSize: (30, 60))

    /// Step STB-01.5, at the search: a true claim of the root LP stands. On the 20 models every
    /// node engine's search answers `.unbounded`, and the simplex engines' root analysis has
    /// the ray, which passes `rayCheck` on the problem as given. With the appended column
    /// integer, along which every model is unbounded, the answer is `.unbounded` too: since
    /// group UNB-01 (specification v0.2 §9.5) the search looks for a feasible point behind a
    /// root ray that passes, and finds one on each model. Until then the answer was
    /// `.infeasibleOrUnbounded`, as it was for any unbounded relaxation.
    @Test func aTrueClaimOfTheRootStands() async throws {
        #expect(Self.family.count == 20)
        for (k, member) in Self.family.enumerated() {
            let lp = member.lp
            let primal = try await BranchAndBound().solve(lp)
            let dual = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
            let interior = try await BranchAndBound(engine: InteriorPoint()).solve(lp)
            #expect(primal.status == .unbounded, "model \(k), primal: \(primal.status)")
            #expect(dual.status == .unbounded, "model \(k), dual: \(dual.status)")
            #expect(interior.status == .unbounded, "model \(k), interior point: \(interior.status)")
            for (name, root) in [("primal", primal.root), ("dual", dual.root)] {
                #expect(root.status == .unbounded, "model \(k), \(name): \(root.status)")
                if let ray = root.primalRay {
                    #expect(lp.rayCheck(ray) == nil, "model \(k), \(name): excess \(String(describing: lp.rayCheck(ray)))")
                } else {
                    Issue.record("model \(k), \(name): no ray")
                }
            }

            let mixed = CompiledLP(
                a: lp.a, c: lp.c, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru,
                integerColumns: [Int32(lp.n - 1)])
            let answers: [(String, SolveStatus)] = [
                ("primal", try await BranchAndBound().solve(mixed).status),
                ("dual", try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(mixed).status),
                ("interior point", try await BranchAndBound(engine: InteriorPoint()).solve(mixed).status),
            ]
            for (name, status) in answers {
                #expect(status == .unbounded, "model \(k), \(name), integer column: \(status)")
            }
        }
    }
}
