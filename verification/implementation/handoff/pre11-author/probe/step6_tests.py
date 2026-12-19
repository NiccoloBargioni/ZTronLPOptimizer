p='Tests/ZTronLPCoreTests/PresolveTests.swift'
s=open(p).read()
body = r'''
    /// PRE-11.6. A free column with one entry in a row that is not an equation is not P6's:
    /// the row does not define it.
    ///
    ///     min x − t    r0: x + t ≤ 5    x ≥ 0, t free
    ///
    /// With P6 alone nothing is removed, for `≤ 5`, for `≥ −5` (with the cost +1 on t) and
    /// for the range `[1, 5]`. With the default rules the model is solved without P6: P4
    /// fixes x at 0 (cost 1, nothing below it to violate), the row becomes t ≤ 5, a
    /// singleton row, and t, in no row, goes to 5: the value −5.
    ///
    /// The same model with `= 5` is P6's, by default: t leaves with the row (q = −1/1 = −1):
    /// c_x ← 1 + 1 = 2, c0 ← −5; x, in no row, goes to 0; t = (5 − 0)/1 = 5; the value −5.
    @Test func aSingletonInAnInequalityRowIsLeftAlone() {
        for (lower, upper, cost) in [(-inf, 5.0, -1.0), (-5.0, inf, 1.0), (1.0, 5.0, -1.0)] {
            let lp = denseLP(rows: [[1, 1]], rl: [lower], ru: [upper], c: [1, cost], xl: [0, -inf], xu: [inf, inf])
            let alone = Presolve.run(lp, options: Self.onlyFreeSingletons)
            #expect(alone.statistics.fired(.freeColumnSingletons) == 0 && alone.isIdentityMapping, "[\(lower), \(upper)]")
            #expect(alone.reduced.c == lp.c && alone.reduced.c0 == 0, "[\(lower), \(upper)]")
            let byDefault = Presolve.run(lp)
            #expect(byDefault.statistics.fired(.freeColumnSingletons) == 0, "[\(lower), \(upper)]")
        }
        let inequality = denseLP(rows: [[1, 1]], rl: [-inf], ru: [5], c: [1, -1], xl: [0, -inf], xu: [inf, inf])
        let solved = Presolve.run(inequality)
        #expect(solved.outcome == .solved && solved.expandPrimal([]) == [0, 5] && solved.unboundedColumn == nil)

        let equation = denseLP(rows: [[1, 1]], rl: [5], ru: [5], c: [1, -1], xl: [0, -inf], xu: [inf, inf])
        let taken = Presolve.run(equation)
        #expect(taken.statistics.fired(.freeColumnSingletons) == 1 && taken.outcome == .solved && taken.unboundedColumn == nil)
        #expect(taken.expandPrimal([]) == [0, 5] && taken.expandDual([]) == [-1] && taken.reduced.c0 == -5)
    }

    /// PRE-11.6. The rule is among the default rules, and they take every planted free
    /// singleton of the 100 instances: no other rule gets there first (P5 takes a column
    /// without cost and a planted singleton has one; an equation locks its column for P4).
    @Test func freeSingletonsAreInTheDefaultRules() {
        #expect(Presolve.Options.Rules.all.contains(.freeColumnSingletons) && Presolve.Options().rules == .all)
        #expect(!Presolve.Options.Rules.v01.contains(.freeColumnSingletons))
        var fired = 0
        for seed in UInt64(0)..<100 {
            let planted = Self.freeInstance(seed)
            let pre = Presolve.run(planted.lp)
            fired += pre.statistics.fired(.freeColumnSingletons)
            #expect(pre.statistics.fired(.freeColumnSingletons) >= 4, "seed \(seed)")
            let kept = Set(pre.columnOrigin)
            for column in planted.plantedColumns where column.kind == .freeSingleton {
                #expect(!kept.contains(Int32(column.index)), "seed \(seed), column \(column.index)")
            }
        }
        #expect(fired >= 400)
    }
}
'''
i = s.rstrip().rfind('}')
s = s[:i].rstrip('\n') + '\n' + body
open(p,'w').write(s)
