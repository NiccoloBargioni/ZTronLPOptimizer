
// A PROBE, not part of kit MPR-04.4: appended for one run and taken out again.
extension DoubletonRoundTripTests {
    static func onePassOfTheRule(
        _ lp: CompiledLP, tolerances: Tolerances
    ) -> (substituted: Int, refusedByTheLimit: Int, refusedAsNotFinite: Int, infeasible: Int) {
        var ws = PresolveWorkspace(lp, tolerances: tolerances, mode: .full, options: .init(rules: .all))
        guard ws.runPasses(stop: { false }) == nil else { return (0, 0, 0, 0) }
        var counts = (substituted: 0, refusedByTheLimit: 0, refusedAsNotFinite: 0, infeasible: 0)
        var work = 0
        for i in 0..<lp.m where ws.rowActive[i] && ws.rowCount[i] == 2 {
            guard let found = ws.doubleton(row: i) else { continue }
            switch ws.substitute(doubleton: found, work: &work) {
            case .substituted: counts.substituted += 1
            case .refused(.coefficientRatio): counts.refusedByTheLimit += 1
            case .refused(.notFinite): counts.refusedAsNotFinite += 1
            case .infeasible: counts.infeasible += 1
            }
        }
        return counts
    }

    @Test func netlibWithTheDoubletonRuleProbe() async throws {
        for name in NetlibFixtures.names {
            let lp = try NetlibFixtures.load(name)
            let pass = Self.onePassOfTheRule(lp.relaxed(), tolerances: Simplex(.dual).tolerances)
            for method in [Simplex.Method.dual, .primal] {
                let on = try await Self.solve(lp, method, rules: Self.rules)
                let before = try await Self.solve(lp, method, rules: .all)
                let off = try await Simplex(method, presolve: false).solve(lp)
                var restart = "-"
                var extreme = 0
                var smallest = Double.infinity
                var largest = 0.0
                for step in on.doubletons {
                    let q = abs(step.record.ratio)
                    smallest = min(smallest, q)
                    largest = max(largest, q)
                    if q >= 1e4 || q <= 1e-4 { extreme += 1 }
                }
                var outside = 0.0
                if let x = on.primal { outside = max(lp.relaxed().maxViolation(at: x).bounds, lp.relaxed().maxViolation(at: x).rows) }
                if on.optimal {
                    var context = SolveContext()
                    context.warmStart = .basis(on.basis)
                    let again = try await Simplex(method, presolve: false).solve(lp, context: context)
                    restart = "\(again.status) in \(again.iterations)"
                }
                let b = off.objectiveValue ?? .nan
                let a = on.objective ?? .nan
                print(
                    "PROBE netlib \(name) \(method): doubletons \(on.doubletons.count) (|q| \(smallest) to \(largest), extreme \(extreme)); "
                        + "status \(on.status) / \(before.status) / \(off.status); objective \(a) / \(before.objective ?? .nan) / \(b), "
                        + "relative difference \(abs(a - b) / max(1, abs(b))); iterations \(on.iterations) / \(before.iterations) / "
                        + "\(off.iterations); factorizations \(on.refactorizations) / \(before.refactorizations) / \(off.refactorizations); "
                        + "reduced \(on.reducedRows)x\(on.reducedColumns) / \(before.reducedRows)x\(before.reducedColumns); presolve "
                        + "\(on.presolveSeconds) / \(before.presolveSeconds) s; from the postsolved basis: \(restart); the point misses "
                        + "the problem by \(outside); refused record: \(on.refused ?? "none"); one pass after the other rules: "
                        + "\(pass.substituted) substituted, \(pass.refusedByTheLimit) refused by the 1e8 limit, \(pass.refusedAsNotFinite) "
                        + "not finite, \(pass.infeasible) infeasible")
            }
        }
    }
}
