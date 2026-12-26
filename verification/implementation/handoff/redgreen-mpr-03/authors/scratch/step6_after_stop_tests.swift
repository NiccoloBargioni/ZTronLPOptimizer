
// MARK: - After the stop of MPR-03.6: what three tests of before pinned

extension PresolveMILPTests {
    /// Written after step MPR-03.6 was stopped (no kit). With the rule in the pass three
    /// tests of before fail in this suite, each on a linear program in mode `.reduceMILP`
    /// under `Rules.milp`. This one says what `aLinearProgramIsNotAskedForWholeValues`
    /// pinned: its fingerprint of the 50 planted linear programs is the one of before when
    /// the second run's rules leave the member `.doubletonEquations` out (`Rules.all` is
    /// `Rules.milp` without it), so nothing but the rule moved it; mode `.full` gives the
    /// same bits and the same steps with the member and without; and the rule fires on
    /// some of the 50.
    @Test func withoutTheDoubletonMemberTheFingerprintOfTheLinearProgramsIsTheOneOfBefore() {
        #expect(Rules.milp.subtracting(.doubletonEquations) == Rules.all)
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var firedOn = 0
        var fired = 0
        for seed in 0..<Self.plantedLPCount {
            let lp = Self.plantedLP(seed)
            for (mode, rules) in [(Presolve.Mode.full, Rules.all), (.reduceMILP, Rules.all)] {
                Self.fingerprint(Self.stepsAfterThePasses(lp, mode: mode, rules: rules), into: &hash)
                let pre = Presolve.run(lp, mode: mode, options: .init(rules: rules))
                Self.fingerprint(
                    "\(pre.outcome) \(pre.columnOrigin) \(pre.rowOrigin) \(Self.bits(pre.reduced.xl)) \(Self.bits(pre.reduced.xu)) \(Self.bits(pre.reduced.rl)) \(Self.bits(pre.reduced.ru)) \(Self.bits(pre.reduced.c)) \(pre.reduced.c0.bitPattern)",
                    into: &hash)
            }
            let fullWithTheMember = Presolve.run(lp, mode: .full, options: .init(rules: .milp))
            #expect(Self.sameBits(fullWithTheMember, Presolve.run(lp, mode: .full)), "seed \(seed): mode .full")
            #expect(
                Self.stepsAfterThePasses(lp, mode: .full, rules: .milp) == Self.stepsAfterThePasses(lp, mode: .full, rules: .all),
                "seed \(seed): the steps of mode .full")
            let count = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp)).statistics.fired(.doubletonEquations)
            fired += count
            if count > 0 { firedOn += 1 }
        }
        print(
            "MPR-03.6 (after the stop) the fingerprint of the 50 planted LPs without the member is \(hash); with it the"
                + " rule fires \(fired) times, on \(firedOn) of the 50")
        #expect(hash == 9_989_463_277_006_734_977, "the fingerprint without the member is \(hash)")
        #expect(firedOn > 0)
    }

    /// Written after the stop as well: what `theImpliedFreePromiseIsAskedInModeReduceMILP`
    /// and `reduceMILPHasNoDualPostsolve` pinned, both on `withdrawnAndFeasible(eps: 5e-8)`,
    /// a linear program. Without the member the run keeps x0 and one row, as both expect
    /// ("reduced", "x0 stays in the problem"). What is left is an equation of two columns:
    /// with the member the rule takes it, the last column has no row, and the run ends
    /// `.solved`. Its answer is the optimum: the two-column problem of the run without the
    /// member is solved here by its vertices, and the two expanded points have the same
    /// objective and violate nothing beyond the 1e-7 the model is feasible within.
    @Test func theRuleSolvesTheModelOfTheWithdrawnPromiseAndItsAnswerIsTheOptimum() {
        let lp = Self.withdrawnAndFeasible(eps: 5e-8)
        let kept = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .all))
        let solved = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
        #expect(kept.outcome == .reduced && kept.columnOrigin.contains(0), "\(kept.outcome), columns \(kept.columnOrigin)")
        #expect(kept.statistics.fired(.freeColumnSingletons) == 0)
        #expect(solved.outcome == .solved && solved.columnOrigin.isEmpty, "\(solved.outcome), columns \(solved.columnOrigin)")
        #expect(solved.statistics.fired(.doubletonEquations) == 1 && solved.statistics.fired(.freeColumnSingletons) == 0)
        #expect(!solved.hasDualPostsolve && !kept.hasDualPostsolve)
        let r = kept.reduced
        guard r.n == 2, r.m == 1, solved.outcome == .solved else {
            Issue.record("the run without the member leaves \(r.m) rows and \(r.n) columns, not the equation of two")
            return
        }
        var a = [0.0, 0.0]
        for p in r.aT.range(ofColumn: 0) { a[Int(r.aT.rowIndex[p])] = r.aT.values[p] }
        #expect(a[0] != 0 && a[1] != 0 && r.rl[0] == r.ru[0], "\(a), [\(r.rl[0]), \(r.ru[0])]")
        // The vertices of `min c·x, a0·x0 + a1·x1 = b` over the box: a column at a bound.
        var best: (value: Double, point: [Double])?
        for j in 0..<2 {
            let other = 1 - j
            for bound in [r.xl[j], r.xu[j]] where bound.isFinite {
                let rest = (r.rl[0] - a[j] * bound) / a[other]
                guard rest >= r.xl[other] - 1e-9 && rest <= r.xu[other] + 1e-9 else { continue }
                var point = [0.0, 0.0]
                point[j] = bound
                point[other] = rest
                let value = r.c[0] * point[0] + r.c[1] * point[1]
                if let current = best, current.value <= value { continue }
                best = (value, point)
            }
        }
        guard let best else {
            Issue.record("the two-column problem has no vertex")
            return
        }
        let reference = kept.expandPrimal(best.point)
        let answer = solved.expandPrimal([])
        let violation = lp.maxViolation(at: answer)
        let referenceViolation = lp.maxViolation(at: reference)
        #expect(violation.bounds <= 1e-7 && violation.rows <= 1e-7, "with the rule: \(violation)")
        #expect(referenceViolation.bounds <= 1e-7 && referenceViolation.rows <= 1e-7, "without: \(referenceViolation)")
        let value = lp.internalObjective(at: answer)
        let referenceValue = lp.internalObjective(at: reference)
        #expect(abs(value - referenceValue) <= 1e-9 * max(1, abs(referenceValue)), "\(value) against \(referenceValue)")
        print(
            "MPR-03.6 (after the stop) the model of the withdrawn promise: \(answer) with the rule (violation \(violation)),"
                + " \(reference) without it and solved by hand (violation \(referenceViolation)); objectives \(value) and"
                + " \(referenceValue)")
    }
}
