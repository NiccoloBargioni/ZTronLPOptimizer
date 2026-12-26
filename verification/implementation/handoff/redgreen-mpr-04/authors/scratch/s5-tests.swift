
// MARK: - MPR-04.5: the rule among the default rules

extension DoubletonRoundTripTests {
    /// One pass of the doubleton rule over the problem that the default rules without it
    /// leave at their fixed point: how many equations it substitutes, and how many
    /// substitutions it refuses, by the 1e8 limit on a new coefficient and as not finite.
    /// (A measurement beside the real run, in which the rule's passes alternate with the
    /// other rules': the pass loop does not say what it refused.)
    static func onePassOfTheRule(
        _ lp: CompiledLP, tolerances: Tolerances
    ) -> (substituted: Int, refusedByTheLimit: Int, refusedAsNotFinite: Int) {
        let without = Rules.all.subtracting(.doubletonEquations)
        var ws = PresolveWorkspace(lp, tolerances: tolerances, mode: .full, options: .init(rules: without))
        guard ws.runPasses(stop: { false }) == nil else { return (0, 0, 0) }
        var substituted = 0
        var byTheLimit = 0
        var notFinite = 0
        var work = 0
        for i in 0..<lp.m where ws.rowActive[i] && ws.rowCount[i] == 2 {
            guard let found = ws.doubleton(row: i) else { continue }
            switch ws.substitute(doubleton: found, work: &work) {
            case .substituted: substituted += 1
            case .refused(.coefficientRatio): byTheLimit += 1
            case .refused(.notFinite): notFinite += 1
            case .infeasible: break
            }
        }
        return (substituted, byTheLimit, notFinite)
    }

    /// Row MPR-04.5, the measurement on the 13 netlib instances: with the rule among the
    /// rules (`Rules.all` with `.doubletonEquations`, the default since this step), with
    /// the default of before (`Rules.all` without the member) and without presolve, for
    /// both methods. Required: the three statuses are optimal, the objective with the rule
    /// agrees with the one without presolve to 1e-9 relative, and the postsolved basis
    /// starts a solve without presolve at an optimum. Printed, one line per instance and
    /// method: the doubleton equations taken, the three objectives, iterations and
    /// factorizations with the rule, without it and without presolve, the size of the
    /// reduced problem and the seconds of the presolve with and without the rule, the
    /// iterations from the postsolved basis, and what one pass of the rule refuses.
    @Test func netlibWithTheDoubletonRule() async throws {
        #expect(NetlibFixtures.names.count == 13)
        let without = Rules.all.subtracting(.doubletonEquations)
        var taken = 0
        var instancesWithTheRule = 0
        var largestDifference = 0.0
        var mostIterations = 0
        for name in NetlibFixtures.names {
            let lp = try NetlibFixtures.load(name)
            let pass = Self.onePassOfTheRule(lp.relaxed(), tolerances: Simplex(.dual).tolerances)
            for method in [Simplex.Method.dual, .primal] {
                let label = "\(name) \(method)"
                let on = try await Self.solve(lp, method, rules: Self.rules)
                let before = try await Self.solve(lp, method, rules: without)
                let off = try await Simplex(method, presolve: false).solve(lp)
                #expect(on.optimal, "\(label): with the rule \(on.status)")
                #expect(before.optimal, "\(label): without the rule \(before.status)")
                #expect(off.status == .optimal, "\(label): without presolve \(off.status)")
                if method == .dual {
                    taken += on.doubletons.count
                    if !on.doubletons.isEmpty { instancesWithTheRule += 1 }
                }
                guard on.optimal, let a = on.objective, let b = off.objectiveValue else { continue }
                let difference = abs(a - b) / max(1, abs(b))
                largestDifference = max(largestDifference, difference)
                #expect(abs(a - b) <= 1e-9 * max(1, abs(b)), "\(label): \(a) with the rule, \(b) without presolve, relative difference \(difference)")
                var context = SolveContext()
                context.warmStart = .basis(on.basis)
                let restart = try await Simplex(method, presolve: false).solve(lp, context: context)
                #expect(restart.status == .optimal, "\(label): started from the postsolved basis \(restart.status)")
                #expect(restart.iterations == 0, "\(label): started from the postsolved basis, \(restart.iterations) iterations")
                mostIterations = max(mostIterations, restart.iterations)
                print(
                    "MPR-04.5 netlib \(label): doubletons \(on.doubletons.count); objective \(a) with the rule, "
                        + "\(before.objective.map { "\($0)" } ?? "none") without it, \(b) without presolve (relative difference "
                        + "\(difference)); iterations \(on.iterations) / \(before.iterations) / \(off.iterations); factorizations "
                        + "\(on.refactorizations) / \(before.refactorizations) / \(off.refactorizations); reduced problem "
                        + "\(on.reducedRows) x \(on.reducedColumns) with the rule, \(before.reducedRows) x \(before.reducedColumns) "
                        + "without; presolve \(on.presolveSeconds) s with the rule, \(before.presolveSeconds) s without; "
                        + "\(restart.iterations) iterations from the postsolved basis; one pass of the rule after the other rules: "
                        + "\(pass.substituted) substituted, \(pass.refusedByTheLimit) refused by the 1e8 limit, "
                        + "\(pass.refusedAsNotFinite) as not finite")
            }
        }
        print(
            "MPR-04.5 netlib: \(taken) doubleton equations taken on \(instancesWithTheRule) of \(NetlibFixtures.names.count) "
                + "instances; largest relative difference of the objectives \(largestDifference); most iterations from the "
                + "postsolved basis \(mostIterations)")
    }

    /// Row MPR-04.5: the member is in the default rules, so `Simplex(method).solve` takes
    /// doubleton equations without being told. On the planted instances the default solve
    /// agrees with the solve of row MPR-04.4, which names the member: the same objective
    /// to the last bit, the same basis.
    @Test func theDefaultSolveTakesDoubletonEquations() async throws {
        #expect(Rules.all.contains(.doubletonEquations))
        #expect(Presolve.Options().rules.contains(.doubletonEquations))
        var same = 0
        for seed in 0..<Self.instanceCount {
            let lp = Self.plantedDoubletons(seed).lp
            let named = try await Self.solve(lp, .dual, rules: Self.rules)
            let byDefault = try await Simplex(.dual).solve(lp)
            #expect(byDefault.status == .optimal, "seed \(seed): \(byDefault.status)")
            #expect(!named.doubletons.isEmpty, "seed \(seed): the rule took no equation")
            let secondSolve = byDefault.warnings.contains { $0.contains("without presolve") }
            if secondSolve { continue }
            #expect(byDefault.objectiveValue == named.objective, "seed \(seed): \(String(describing: byDefault.objectiveValue)) by default, \(String(describing: named.objective)) with the member named")
            #expect(byDefault.basis == named.basis, "seed \(seed): the two bases differ")
            same += 1
        }
        print("MPR-04.5 theDefaultSolveTakesDoubletonEquations: \(same) of \(Self.instanceCount) default solves compared with the solve that names the member")
        #expect(same > 0)
    }
}
