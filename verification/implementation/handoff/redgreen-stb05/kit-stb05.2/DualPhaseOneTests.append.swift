
// MARK: - Taking the boxes off (STB-05.2)

extension DualPhaseOneTests {
    /// The row's test (STB-05.2), on nonbasic columns and on nonbasic logicals of the five
    /// kinds. The first two cases are the nonbasics that sat at 0: a lower-only one (d ≥ 0), an
    /// upper-only one (d < 0), a boxed and a fixed one. The boxed one takes the bound the sign
    /// of d asks for, at lower for d = 0 and at upper for d = −1e-9
    /// (`removal_boxed_status_by_sign`). The third case is the others, placed away from 0 (free
    /// at 1000, lower-only at 1, upper-only at −1) on reduced costs that the pivots since then
    /// have brought to 0. In all three the objective of the subproblem is 0 at the removal, so
    /// the basis is dual feasible for the true bounds with nothing to flip
    /// (`removal_keeps_status_rule_unless_boxed`, `removal_boxed_status_by_sign`): a boxed one
    /// left on the bound nearest to 0 would need the flip
    /// (`removal_status_rule_boxed_counterexample`).
    @Test func removingRestoresTheTrueBounds() throws {
        let lp = Self.fiveKinds(c: [0, 0, 0, 0, 0])
        let (lower, upper) = (lp.xl + lp.rl, lp.xu + lp.ru)
        // By kind: the reduced costs at the install, those at the removal, the statuses after it.
        let cases: [(installed: [Double], removed: [Double], status: [BasisStatus])] = [
            ([0, 2, -3, 0, -3], [0, 2, -3, 0, -3], [.free, .atLower, .atUpper, .atLower, .fixed]),
            ([0, 0, -3, -1e-9, 2], [0, 0, -3, -1e-9, 2], [.free, .atLower, .atUpper, .atUpper, .fixed]),
            ([-3, -3, 2, -3, 2], [0, 0, 0, -3, 2], [.free, .atLower, .atUpper, .atUpper, .fixed]),
        ]
        for (number, example) in cases.enumerated() {
            for logicals in [false, true] {
                var engine = try Self.engine(on: lp, structuralBasis: logicals)
                let first = logicals ? 5 : 0
                for kind in 0..<5 { engine.d[first + kind] = example.installed[kind] }
                engine.installPhaseOneBounds()
                // Σ d·x over the nonbasics is the objective (`objective_is_reduced_cost_sum`).
                var objective = 0.0
                for kind in 0..<5 {
                    engine.d[first + kind] = example.removed[kind]
                    objective += example.removed[kind] * engine.x[first + kind]
                }
                engine.removePhaseOneBounds()
                let name = "case \(number), \(logicals ? "logicals" : "columns")"
                let (status, x, flag) = (engine.status, engine.x, engine.phaseOneBounds)
                #expect(objective == 0 && !flag, "\(name): objective \(objective), flag \(flag)")
                #expect(engine.lower == lower && engine.upper == upper, "\(name)")
                for kind in 0..<5 {
                    let j = first + kind
                    let expected = example.status[kind]
                    let value = expected == .atUpper ? upper[j] : (expected == .free ? 0 : lower[j])
                    #expect(status[j] == expected && x[j] == value, "\(name), kind \(kind): \(status[j]) at \(x[j])")
                }
                let hash = engine.basisHash
                engine.rebuildHash()
                #expect(engine.basisHash == hash, "\(name)")
                let flips = engine.restoreDualFeasibilityByFlipping()
                #expect(flips.remaining == 0 && !flips.flipped, "\(name): \(flips)")
            }
        }
    }

    /// The others when the objective of the subproblem is negative: on the costs
    /// (3, −2, 5, 1, −1) a free one sits at −1000 with d = 3, a lower-only one at 1 with d = −2,
    /// an upper-only one at −1 with d = 5 (on the structural basis the logicals: 3, −5, 15). The
    /// true bounds leave each a single status: free at 0, at its lower bound, at its upper
    /// bound, and the dual infeasibility it had before the boxes, the largest 5 (15), with
    /// nothing a flip repairs. Install and removal together give the start back: statuses,
    /// bounds, hash, and the basic values, which are recomputed.
    @Test func removingFromANegativeObjectiveGivesTheStartBack() throws {
        for (logicals, infeasibility) in [(false, 5.0), (true, 15.0)] {
            var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]), structuralBasis: logicals)
            let start = (status: engine.status, x: engine.x, lower: engine.lower, upper: engine.upper, hash: engine.basisHash)
            engine.installPhaseOneBounds()
            engine.computePrimals()
            let objective = engine.objectiveValue()
            engine.removePhaseOneBounds()
            let moved = zip(engine.x, start.x).map { abs($0 - $1) }.max() ?? .infinity
            #expect(objective < 0 && moved <= 1e-9, "logicals \(logicals): objective \(objective), moved \(moved)")
            #expect(engine.status == start.status && engine.basisHash == start.hash, "logicals \(logicals)")
            #expect(engine.lower == start.lower && engine.upper == start.upper, "logicals \(logicals)")
            let flips = engine.restoreDualFeasibilityByFlipping()
            #expect(abs(flips.remaining - infeasibility) <= 1e-9 && !flips.flipped, "logicals \(logicals): \(flips)")
        }
    }

    /// "Recompute x_B" needs the factorization of the basis. Without one the bounds, the
    /// statuses and the nonbasic values are restored all the same, and the basic values are
    /// left as they are: those of the vertex inside the boxes, stale, and not the result of a
    /// solve with factors that are not the basis's.
    @Test func withoutAFactorizationTheBasicValuesAreLeftAsTheyAre() throws {
        var engine = try Self.engine(on: Self.fiveKinds(c: [3, -2, 5, 1, -1]))
        engine.installPhaseOneBounds()
        engine.computePrimals()
        engine.hasFactor = false
        let basic = Array(engine.x[5...])
        engine.removePhaseOneBounds()
        let (x, flag) = (engine.x, engine.phaseOneBounds)
        #expect(Array(x[5...]) == basic && basic == [-999, -1, -1, 0, 0] && !flag, "\(x), flag \(flag)")
        #expect(Array(x[..<5]) == [0, 2, 3, -4, 5], "\(x)")
        #expect(engine.lower == engine.trueLower && engine.upper == engine.trueUpper)
    }

    /// Without the boxes in place the removal changes nothing: a boxed column at its lower
    /// bound with d = −3 stays there (the flip is the dual method's to make).
    @Test func removingWithoutTheBoxesChangesNothing() throws {
        var engine = try Self.engine(on: Self.fiveKinds(c: [0, 0, 0, -3, 0]))
        let start = (status: engine.status, x: engine.x)
        engine.removePhaseOneBounds()
        #expect(engine.status == start.status && engine.x == start.x)
    }
}
