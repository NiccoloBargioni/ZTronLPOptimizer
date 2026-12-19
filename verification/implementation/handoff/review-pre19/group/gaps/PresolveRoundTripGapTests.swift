// Review of PRE-19: gaps of `PresolveRoundTripTests`. The zero-pivot oracle hands the
// postsolved basis to `Simplex(method, presolve: false)`, whose `loadBasis` repairs what it is
// given: too few basic columns are filled with logicals, too many are cut, a nonbasic status
// at a bound the column lacks is replaced. These tests ask the postsolved basis itself.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct PresolveRoundTripGapTests {
    /// The family of `PresolveRoundTripTests`, debug count.
    static var family: [PresolveRoundTripTests.Member] {
        PresolveRoundTripTests.plantedFamily(count: PresolveRoundTripTests.familyCount).members
    }

    /// Every rule of the default set fires on the family, and on how many instances.
    @Test func everyDefaultRuleFiresOnTheFamily() {
        let rules: [(String, Presolve.Options.Rules)] = [
            ("fixedColumns", .fixedColumns), ("singletonRows", .singletonRows), ("emptyRows", .emptyRows),
            ("emptyColumns", .emptyColumns), ("redundantRows", .redundantRows), ("forcingRows", .forcingRows),
            ("dominatedColumns", .dominatedColumns), ("slackColumns", .slackColumns),
            ("freeColumnSingletons", .freeColumnSingletons), ("duplicateRows", .duplicateRows),
            ("duplicateColumns", .duplicateColumns),
        ]
        var instances = [String: Int]()
        for member in Self.family {
            let pre = Presolve.run(member.planted.lp)
            for (name, rule) in rules where pre.statistics.fired(rule) > 0 { instances[name, default: 0] += 1 }
            let silent = rules.filter { pre.statistics.fired($0.1) == 0 }.map(\.0)
                .filter { !["fixedColumns", "singletonRows", "emptyRows", "emptyColumns"].contains($0) }
            if !silent.isEmpty { print("PRE-19 review, seed \(member.seed): planted rules that did not fire \(silent)") }
        }
        print("PRE-19 review, firings on the family: \(rules.map { "\($0.0) \(instances[$0.0] ?? 0)" })")
        for name in ["redundantRows", "forcingRows", "dominatedColumns", "slackColumns", "freeColumnSingletons",
                     "duplicateRows", "duplicateColumns"] {
            #expect((instances[name] ?? 0) > 0, "\(name) never fires on the family")
        }
    }

    /// The postsolved basis, as the solve with presolve returns it, is a basis of the problem as
    /// given before any loader repairs it: exactly m statuses `.basic`, the list `basic` names
    /// exactly those, and every nonbasic structural column sits on the bound its status names.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func thePostsolvedBasisIsABasisAsReturned(_ method: Simplex.Method) async throws {
        var checked = 0
        for member in Self.family {
            let lp = member.planted.lp
            let on = try await Simplex(method).solve(lp)
            guard on.status == .optimal, let x = on.primal else { continue }
            if PresolveRoundTripTests.isSecondSolve(on) { continue }
            checked += 1
            let basis = on.basis
            let basicByStatus = (0..<(lp.n + lp.m)).filter { basis.status[$0] == .basic }
            #expect(basis.status.count == lp.n + lp.m, "seed \(member.seed)")
            #expect(basicByStatus.count == lp.m, "seed \(member.seed) \(method): \(basicByStatus.count) basic for \(lp.m) rows")
            #expect(Set(basis.basic.map(Int.init)) == Set(basicByStatus), "seed \(member.seed) \(method): list and statuses differ")
            #expect(basis.basic.count == lp.m, "seed \(member.seed) \(method): list of \(basis.basic.count)")
            for j in 0..<lp.n {
                let scale = Swift.max(1, abs(x[j]))
                switch basis.status[j] {
                case .atLower: #expect(abs(x[j] - lp.xl[j]) <= 1e-9 * scale, "seed \(member.seed) \(method): column \(j) atLower, x \(x[j]), lower \(lp.xl[j])")
                case .atUpper: #expect(abs(x[j] - lp.xu[j]) <= 1e-9 * scale, "seed \(member.seed) \(method): column \(j) atUpper, x \(x[j]), upper \(lp.xu[j])")
                case .fixed: #expect(lp.xl[j] == lp.xu[j] && abs(x[j] - lp.xl[j]) <= 1e-9 * scale, "seed \(member.seed) \(method): column \(j) fixed, bounds \(lp.xl[j]) \(lp.xu[j])")
                case .free: #expect(!lp.xl[j].isFinite && !lp.xu[j].isFinite && x[j] == 0, "seed \(member.seed) \(method): column \(j) free")
                case .basic: break
                }
            }
        }
        #expect(checked > 0)
        print("PRE-19 review, basis as returned (\(method)): \(checked) checked")
    }

    /// Whether the oracle notices a basis one basic logical short: the loader fills the gap with
    /// a logical of its own choosing. Measured, not asserted beyond the count.
    @Test func theOracleOnABasisOneLogicalShort() async throws {
        var zero = 0, asked = 0
        for member in Self.family.prefix(20) {
            let lp = member.planted.lp
            let on = try await Simplex(.dual).solve(lp)
            guard on.status == .optimal else { continue }
            var basis = on.basis
            guard let k = (lp.n..<(lp.n + lp.m)).last(where: { basis.status[$0] == .basic }) else { continue }
            basis.status[k] = .atLower
            basis.basic.removeAll { Int($0) == k }
            var context = SolveContext()
            context.warmStart = .basis(basis)
            let restart = try await Simplex(.dual, presolve: false).solve(lp, context: context)
            asked += 1
            if restart.status == .optimal && restart.iterations == 0 { zero += 1 }
        }
        print("PRE-19 review, one basic logical removed: \(zero) of \(asked) still optimal in 0 iterations")
        #expect(asked > 0)
    }
    /// The design's line §10 the rows leave out: with presolve, the expanded duals are feasible
    /// and complementary on the problem as given. Minimization instances of the family (seed % 5
    /// != 4), both methods: every reduced cost and every row dual has the sign of a finite bound
    /// it rests on, and each product of a dual and the distance to that bound is at most
    /// 1e-7·max(1, |objective|).
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theExpandedDualsAreFeasibleAndComplementary(_ method: Simplex.Method) async throws {
        var checked = 0
        var worst = 0.0
        for member in Self.family where member.seed % 5 != 4 {
            let lp = member.planted.lp
            let on = try await Simplex(method).solve(lp)
            guard on.status == .optimal, let x = on.primal, let y = on.dual, let objective = on.objectiveValue else {
                Issue.record("seed \(member.seed) \(method): \(on.status) without a point or duals")
                continue
            }
            checked += 1
            let tolerance = 1e-7 * Swift.max(1, abs(objective))
            let d = lp.reducedCosts(forDuals: y)
            let act = lp.rowActivity(x)
            for j in 0..<lp.n {
                let distance = d[j] > 0 ? x[j] - lp.xl[j] : lp.xu[j] - x[j]
                let product = abs(d[j]) * distance
                if abs(d[j]) > 1e-9 { worst = Swift.max(worst, product.isNaN ? .infinity : product) }
                #expect(abs(d[j]) <= 1e-9 || product <= tolerance, "seed \(member.seed) \(method): column \(j) reduced cost \(d[j]), x \(x[j]), bounds \(lp.xl[j]) \(lp.xu[j])")
            }
            for i in 0..<lp.m {
                let distance = y[i] > 0 ? act[i] - lp.rl[i] : lp.ru[i] - act[i]
                let product = abs(y[i]) * distance
                if abs(y[i]) > 1e-9 { worst = Swift.max(worst, product.isNaN ? .infinity : product) }
                #expect(abs(y[i]) <= 1e-9 || product <= tolerance, "seed \(member.seed) \(method): row \(i) dual \(y[i]), activity \(act[i]), bounds \(lp.rl[i]) \(lp.ru[i])")
            }
        }
        #expect(checked > 0)
        print("PRE-19 review, expanded duals (\(method)): \(checked) checked, largest product \(worst)")
    }
}
