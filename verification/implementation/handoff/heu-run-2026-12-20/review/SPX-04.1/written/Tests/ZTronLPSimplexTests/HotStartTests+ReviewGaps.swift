import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

/// What the review of step SPX-04.1 found the step's own test does not see, and what it checked
/// of the state `holdsBasicSet(of:)` will be trusted on (specification v0.2 §5.11).
extension HotStartTests {
    /// How far the engine's factorization is from solving with the basis matrix of the columns
    /// `head`: for a fixed right-hand side v, w = B⁻¹v by `factor.ftran`, and the result is
    /// ‖B·w − v‖∞ / (1 + ‖v‖∞), with B the columns `head` of [A −I] of the engine's (scaled)
    /// problem. Rounding gives about 1e-13 on these models; a factorization of another basis
    /// misses by a quantity of the size of v.
    static func factorizationMisfit(_ engine: borrowing SimplexEngine) -> Double {
        let lp = engine.lp
        let m = lp.m
        let n = lp.n
        guard m > 0 else { return 0 }
        let v = (0..<m).map { Double($0 % 7) - 2.5 }
        var w = v
        engine.factor.ftran(&w)
        var bw = [Double](repeating: 0, count: m)
        for k in 0..<m {
            let j = Int(engine.head[k])
            if j < n {
                for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { bw[Int(lp.a.rowIndex[p])] += lp.a.values[p] * w[k] }
            } else {
                bw[j - n] -= w[k]
            }
        }
        var misfit = 0.0
        var size = 0.0
        for i in 0..<m {
            misfit = Swift.max(misfit, Swift.abs(bw[i] - v[i]))
            size = Swift.max(size, Swift.abs(v[i]))
        }
        return misfit / (1 + size)
    }

    /// Gap 1. The row's third case ("false on an engine without a factorization") is tried only
    /// on an engine that has never run. An engine that held a factorization and was then given
    /// another basis (`loadBasis`, `SimplexEngine+Driver.swift` line 133, `hasFactor = false`)
    /// must not hold the new basis, nor the one it held before.
    @Test(arguments: bothMethods)
    func aBasisLoadedOverAFactorizationOfAnotherIsNotHeld(_ method: Simplex.Method) async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        let heldAfterTheRun = engine.holdsBasicSet(of: root.basis)
        #expect(heldAfterTheRun)
        let other = Basis.allLogical(for: lp)
        // The two bases differ: the root basis has a structural column basic.
        #expect((0..<lp.n).contains { root.basis.status[$0] == .basic })

        engine.prepare(.basis(other))
        let heldLoaded = engine.holdsBasicSet(of: other)
        let heldBefore = engine.holdsBasicSet(of: root.basis)
        #expect(!heldLoaded, "the loaded basis is taken as held on the factorization of the root basis")
        #expect(!heldBefore)
    }

    /// Confirmation. Wherever a run ends — optimal, at an iteration limit with updates in the
    /// factorization, at a cutoff, infeasible, stopped, at a limit of 0 from a basis loaded over
    /// another one's factorization — a "yes" of `holdsBasicSet(of:)` for the basis the run
    /// returned means that the factorization solves with exactly that basis matrix. The cases
    /// that must be held are asserted to be held, so the test is not vacuous.
    @Test(arguments: bothMethods)
    func aHeldBasisIsTheOneTheFactorizationSolvesWith(_ method: Simplex.Method) async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 14, seed: 11, upper: 3)
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var seen: [String] = []

        func record(_ name: String, _ outcome: SimplexOutcome, _ engine: borrowing SimplexEngine, mustHold: Bool) {
            let held = engine.holdsBasicSet(of: outcome.basis)
            seen.append("\(name): \(outcome.status), held \(held)")
            if mustHold { #expect(held, "\(name): the basis the run returned is not held") }
            if held {
                let misfit = Self.factorizationMisfit(engine)
                #expect(misfit <= 1e-8, "\(name): held, and the factorization misses the basis by \(misfit)")
            }
        }

        // An iteration limit: the factorization carries the updates of the pivots.
        let limited = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: 3, gate: &gate)
        #expect(limited.status == .iterationLimit)
        #expect(engine.factor.updatesSinceRefactor > 0)
        record("limit 3", limited, engine, mustHold: true)

        let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(root.status == .optimal)
        record("root", root, engine, mustHold: true)

        // A child on a fractional column, with a cutoff just above the root's objective.
        let fractional = try #require((0..<lp.n).first { Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 })
        let down = BoundChange(column: Int32(fractional), lower: 0, upper: root.x[fractional].rounded(.down))
        let cutoff = root.objective + 1e-9 * (1 + Swift.abs(root.objective))
        let child = try await engine.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: [down]),
            cutoff: method == .dual ? cutoff : nil, iterationLimit: 10_000, gate: &gate)
        record("child", child, engine, mustHold: true)

        // Every column fixed at its upper bound: the knapsack rows cannot hold.
        let allUp = (0..<lp.n).map { BoundChange(column: Int32($0), lower: 3, upper: 3) }
        let infeasible = try await engine.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: allUp), cutoff: nil,
            iterationLimit: 10_000, gate: &gate)
        #expect(infeasible.status == .infeasible)
        record("all fixed up", infeasible, engine, mustHold: false)

        // Stopped at the first check of the gate.
        let flag = StopFlag()
        flag.set()
        var stopping = WorkGate(deadline: .none, checkEvery: 1)
        stopping.stopFlag = flag
        let stopped = try await engine.run(
            method: method, warmStart: .incremental(parent: root.basis, changes: [down]), cutoff: nil,
            iterationLimit: 10_000, gate: &stopping)
        if case .stopped = stopped.status {} else { Issue.record("not stopped: \(stopped.status)") }
        record("stopped", stopped, engine, mustHold: false)

        // A basis loaded over the factorization of another, and a run that makes no pivot.
        let again = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(again.status == .optimal)
        let zero = try await engine.run(
            method: method, warmStart: .basis(Basis.allLogical(for: lp)), cutoff: nil, iterationLimit: 0, gate: &gate)
        record("limit 0 from a loaded basis", zero, engine, mustHold: true)

        #expect(seen.count == 6, "\(seen)")
    }
}
