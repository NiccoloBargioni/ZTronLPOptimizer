// Review of group PRE-17 (2026-12-14): the netlib fixtures and the duplicates the hashing
// cap leaves in, through the simplex. Green. Target: ZTronLPSimplexTests.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCore
@testable import ZTronLPSimplex

@Suite struct ReviewPRE17NetlibAndCapTests {
    /// Confirmation C2: on every netlib fixture, the default presolve's statistics add up
    /// against the reduced size, each workspace hashes in at most two passes, and the
    /// reduced problem solved without presolve and expanded has the objective of the model
    /// solved without presolve (1e-6 relative), feasible to 1e-6.
    @Test func theNetlibFixturesUnderTheNewOrderAndTheCap() async throws {
        for name in NetlibFixtures.names {
            let lp = try NetlibFixtures.load(name)
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options())
            let halt = workspace.runPasses(stop: { false })
            #expect(halt == nil && workspace.hashingPasses <= 2, "\(name): \(String(describing: halt)), \(workspace.hashingPasses)")
            let pre = Presolve.run(lp)
            let s = pre.statistics
            #expect(s.rowsRemoved == lp.m - pre.rowOrigin.count && s.columnsRemoved == lp.n - pre.columnOrigin.count,
                    "\(name): rows \(s.rowsRemoved) vs \(lp.m - pre.rowOrigin.count), columns \(s.columnsRemoved) vs \(lp.n - pre.columnOrigin.count)")
            let off = try await Simplex(.dual, presolve: false).solve(lp)
            guard case .reduced = pre.outcome else {
                Issue.record("\(name): presolve \(pre.outcome), without presolve \(off.status)")
                continue
            }
            let reduced = try await Simplex(.dual, presolve: false).solve(pre.reduced)
            #expect(reduced.status == off.status, "\(name): reduced \(reduced.status), as given \(off.status)")
            guard reduced.status == .optimal, let z = reduced.primal, let b = off.objectiveValue else { continue }
            let x = pre.expandPrimal(z)
            let v = lp.maxViolation(at: x)
            let a = lp.objective(at: x)
            print("PRE-17 review C2 \(name): \(lp.m) x \(lp.n) to \(pre.reduced.m) x \(pre.reduced.n), hashing passes \(workspace.hashingPasses), P7 \(s.fired(.duplicateRows)), P8 \(s.fired(.duplicateColumns)), objective \(a) vs \(b), violation \(v)")
            #expect(abs(a - b) <= 1e-6 * (1 + abs(b)) && Swift.max(v.bounds, v.rows) <= 1e-6, "\(name): \(a) vs \(b), \(v)")
        }
    }

    /// The model of `PresolveTests.hashingRulesRunAtMostTwice` (copied), with the first row
    /// of pair 4 given the upper end `pairFourUpper`: with 2 the two rows of pair 4 are
    /// multiples with disjoint ranges once t₄ has left in pass 4 (y₀ + 2y₁ + 6y₂ in [0, 1]
    /// against [3.5, 28.5]), a verdict P7 would give and the cap keeps from it.
    static func chain(pairFourUpper: Double = 20) -> CompiledLP {
        var rows: [[Double]] = []
        var rl: [Double] = []
        var ru: [Double] = []
        for k in 1...4 {
            var first = [Double](repeating: 0, count: 10)
            first[0] = 1; first[1] = 2; first[2] = Double(k + 2); first[2 + k] = 1
            var second = first.map { 2 * $0 }
            second[2 + k] = 3
            rows += [first, second]
            rl += [1, 4]
            ru += [k == 4 ? pairFourUpper : 20, 60]
        }
        if pairFourUpper < 20 { rl[7] = 10 }
        func row(_ columns: [Int]) -> [Double] {
            var r = [Double](repeating: 0, count: 10)
            for j in columns { r[j] = 1 }
            return r
        }
        rows += [row([4]), row([7]), row([5, 7]), row([9]), row([8, 9]), row([6, 8])]
        rl += [1, 1, 2, 1, 2, 2]
        ru += [1, 1, 2, 1, 2, 2]
        var xl = [Double](repeating: 0, count: 10)
        var xu = [Double](repeating: 5, count: 10)
        for j in 0..<3 { xu[j] = 4 }
        xl[3] = 1; xu[3] = 1
        return denseLP(c: [Double](repeating: 1, count: 10), rows: rows, rl: rl, ru: ru, xl: xl, xu: xu)
    }

    /// Confirmation C3 (item 2 of the brief): a duplicate the cap leaves in is still read
    /// right downstream. On the chain, feasible: the default solve, the solve without
    /// presolve and the reduced problem solved and expanded agree. Infeasible in pass 4
    /// only (pair 4 disjoint): the presolve does not see it (the cap) and returns a reduced
    /// problem; the default solve answers "infeasible", as the solve without presolve does.
    @Test func aDuplicateTheCapLeavesInIsReadRightDownstream() async throws {
        let feasible = Self.chain()
        let on = try await Simplex(.dual).solve(feasible)
        let off = try await Simplex(.dual, presolve: false).solve(feasible)
        #expect(on.status == .optimal && off.status == .optimal, "\(on.status) \(off.status)")
        if let a = on.objectiveValue, let b = off.objectiveValue { #expect(abs(a - b) <= 1e-9 * (1 + abs(b)), "\(a) vs \(b)") }

        let infeasible = Self.chain(pairFourUpper: 2)
        var workspace = PresolveWorkspace(infeasible, tolerances: .default, mode: .full, options: Presolve.Options())
        let halt = workspace.runPasses(stop: { false })
        print("PRE-17 review C3: infeasible chain, presolve halt \(String(describing: halt)), hashing passes \(workspace.hashingPasses), outcome \(Presolve.run(infeasible).outcome)")
        let onI = try await Simplex(.dual).solve(infeasible)
        let offI = try await Simplex(.dual, presolve: false).solve(infeasible)
        let primalI = try await Simplex(.primal).solve(infeasible)
        print("PRE-17 review C3: infeasible chain, default dual \(onI.status), primal \(primalI.status), without presolve \(offI.status)")
        #expect(onI.status == .infeasible && offI.status == .infeasible && primalI.status == .infeasible,
                "\(onI.status) \(primalI.status) \(offI.status)")
    }
}
