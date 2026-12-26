// Review of group PRE-18 (2026-12-14, Opus 5.5 at high effort): what the reviewer
// confirmed, kept as green tests. Compiles inside pkg/Tests/ZTronLPSimplexTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

/// The events of one solve in the order the listener heard them. The listener is
/// synchronous, so it yields into an unbounded stream (the session replaced the reviewer's
/// collector, a class with a lock, which the project's lint refuses: rules C3 and C6).
private final class ReviewPRE18Events: Sendable {
    private let stream: AsyncStream<SolverEvent>
    private let continuation: AsyncStream<SolverEvent>.Continuation

    init() {
        var created: AsyncStream<SolverEvent>.Continuation?
        stream = AsyncStream<SolverEvent>(bufferingPolicy: .unbounded) { created = $0 }
        continuation = created!
    }

    var callback: @Sendable (SolverEvent) -> Void {
        let continuation = self.continuation
        return { event in continuation.yield(event) }
    }

    /// Ends the recording and returns everything recorded, in order.
    func finish() async -> [SolverEvent] {
        continuation.finish()
        var all: [SolverEvent] = []
        for await event in stream { all.append(event) }
        return all
    }
}

@Suite struct ReviewPRE18SimplexConfirmationTests {
    /// No wrong answer: 600 small random models (2 to 5 rows, 2 to 6 columns, entries in
    /// −2…2, a row duplicated at twice its entries with a range of its own, a column
    /// duplicated, a slack column), both methods with the default presolve against the same
    /// method without presolve. Measured: 0 differences of status or of objective (1e-6
    /// relative), every "infeasible" ray passes `farkasCheck` and every "unbounded" ray
    /// `rayCheck` on the model as given; 696 infeasible, 356 unbounded, 148 optimal answers;
    /// 162 solves solved twice.
    @Test func theDefaultSolveAgreesWithTheSolveWithoutPresolve() async throws {
        let marker = "presolve used rules whose rays are not mapped back"
        var twice = 0
        for seed in UInt64(0)..<600 {
            let lp = Self.randomModel(seed)
            for method in [Simplex.Method.dual, .primal] {
                let answer = try await Simplex(method).solve(lp)
                let plain = try await Simplex(method, presolve: false).solve(lp)
                if answer.warnings.contains(where: { $0.contains(marker) }) { twice += 1 }
                if case .optimal = plain.status, let a = answer.objectiveValue, let b = plain.objectiveValue {
                    #expect(answer.status == .optimal && abs(a - b) <= 1e-6 * (1 + abs(b)), "seed \(seed), \(method)")
                } else {
                    #expect(answer.status == plain.status, "seed \(seed), \(method): \(answer.status) against \(plain.status)")
                }
                if answer.status == .infeasible, let ray = answer.dualRay {
                    #expect(lp.farkasCheck(ray).certifies, "seed \(seed), \(method)")
                }
                if answer.status == .unbounded {
                    let ray = try #require(answer.primalRay, "seed \(seed), \(method)")
                    #expect(lp.rayCheck(ray) == nil, "seed \(seed), \(method)")
                }
            }
        }
        #expect(twice == 162)
    }

    /// The second solve and its caller: one `.finished`, the certificate warning once on the
    /// listener and once in the record; a basis that fits goes through to the run without
    /// presolve (the plain solve's own final basis: 0 iterations, the ray passes); the
    /// iterations reported are the second run's alone (as the code's comment says) and the
    /// seconds those of both. The bases the tests leave out (22, 27, 29): default and
    /// without presolve give the same status on both plants and on the base.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theSecondSolveAndItsCaller(_ method: Simplex.Method) async throws {
        let lp = InstanceGenerator.plantedInfeasible(InstanceGenerator.certificateBase(0), seed: 0).lp
        let warning = Simplex.certificateSolveWarning(reducedEnded: "infeasible")
        let box = ReviewPRE18Events()
        var context = SolveContext()
        context.progress = box.callback
        let answer = try await Simplex(method).solve(lp, context: context)
        let plain = try await Simplex(method, presolve: false).solve(lp)
        let heard = await box.finish()
        #expect(heard.filter(\.isFinished).count == 1)
        #expect(heard.filter { $0 == .warning(warning) }.count == 1)
        #expect(answer.warnings.filter { $0 == warning }.count == 1)
        #expect(answer.iterations == plain.iterations)

        var warm = SolveContext()
        warm.warmStart = .basis(plain.basis)
        let started = try await Simplex(method).solve(lp, context: warm)
        #expect(started.status == .infeasible && started.iterations == 0)
        #expect(started.dualRay.map { lp.farkasCheck($0).certifies } == true)

        for seed: UInt64 in [22, 27, 29] {
            let base = InstanceGenerator.certificateBase(seed)
            for model in [InstanceGenerator.plantedInfeasible(base, seed: seed).lp,
                          InstanceGenerator.plantedUnbounded(base, seed: seed).lp, base.lp] {
                let d = try await Simplex(method).solve(model)
                let p = try await Simplex(method, presolve: false).solve(model)
                #expect(d.status == p.status, "seed \(seed): \(d.status) against \(p.status)")
            }
        }
    }

    static func randomModel(_ seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: 90_000 + seed)
        let m = Int.random(in: 2...5, using: &rng), n = Int.random(in: 2...6, using: &rng)
        var rows: [[Double]] = (0..<m).map { _ in
            (0..<n).map { _ in Bool.random(using: &rng) ? Double(Int.random(in: -2...2, using: &rng)) : 0 }
        }
        var rl: [Double] = [], ru: [Double] = []
        for _ in 0..<m {
            let b = Double(Int.random(in: -3...4, using: &rng))
            switch Int.random(in: 0..<3, using: &rng) {
            case 0: rl.append(b); ru.append(.infinity)
            case 1: rl.append(-.infinity); ru.append(b)
            default: rl.append(b); ru.append(b + Double(Int.random(in: 0...2, using: &rng)))
            }
        }
        if Bool.random(using: &rng), m > 0 {
            let k = Int.random(in: 0..<m, using: &rng)
            rows.append(rows[k].map { 2 * $0 })
            let b = Double(Int.random(in: -6...8, using: &rng))
            if Bool.random(using: &rng) { rl.append(b); ru.append(.infinity) } else { rl.append(-.infinity); ru.append(b) }
        }
        var nn = n
        if Bool.random(using: &rng) {
            let k = Int.random(in: 0..<n, using: &rng)
            for i in rows.indices { rows[i].append(rows[i][k]) }
            nn += 1
        }
        if Bool.random(using: &rng) {
            let i = Int.random(in: 0..<rows.count, using: &rng)
            for r in rows.indices { rows[r].append(r == i ? 1 : 0) }
            nn += 1
        }
        var c = (0..<nn).map { _ in Double(Int.random(in: -2...2, using: &rng)) }
        var xl = [Double](repeating: 0, count: nn), xu = [Double](repeating: .infinity, count: nn)
        for j in 0..<nn {
            switch Int.random(in: 0..<4, using: &rng) {
            case 0: xl[j] = -.infinity
            case 1: xu[j] = Double(Int.random(in: 1...3, using: &rng))
            default: break
            }
        }
        if nn > n, Bool.random(using: &rng) { c[nn - 1] = 0 }
        var t: [(row: Int, col: Int, value: Double)] = []
        for (i, r) in rows.enumerated() { for (j, v) in r.enumerated() where v != 0 { t.append((row: i, col: j, value: v)) } }
        return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: nn, t), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }
}
