
// MARK: - MPR-03.7: the planted doubletons and the rule

extension PresolveMILPTests {
    /// The base of `seed` with four planted doubletons and nothing else (the bases of
    /// `plantedInstance(_:)`).
    static func plantedDoubletons(_ seed: UInt64) -> (base: ConstructedInstance, planted: PlantedInstance) {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        return (base, InstanceGenerator.planted(base, columns: 4, seed: seed, kinds: [.doubleton]))
    }

    /// The row of the specification: on 100 planted instances under the doubleton rule
    /// alone (explicit `rules`), the planted equations are removed. Counted: the plants,
    /// those whose equation left (and with which of its two columns), those the rule
    /// refused and why; it fails if none is removed. The whole run removes what the count
    /// says, and the known point comes back from the reduced problem.
    @Test func plantedDoubletonsAreRemoved() {
        var plants = 0
        var removed = 0
        var withThePlantedColumn = 0
        var withTheOther = 0
        var refusals: [String: Int] = [:]
        var firedInTheRuns = 0
        var goneInTheRuns = 0
        var worstViolation = 0.0
        var worstPoint = 0.0
        for seed in UInt64(0)..<100 {
            let (base, planted) = Self.plantedDoubletons(seed)
            let lp = planted.lp
            // Plant by plant, on one workspace: recognised, then substituted or refused.
            var ws = Self.overlayWorkspace(lp, mode: .reduceMILP, rules: [.doubletonEquations])
            for column in planted.plantedColumns {
                guard column.kind == .doubleton, let row = column.row, let partner = column.source else {
                    Issue.record("seed \(seed): not a doubleton plant, \(column)")
                    continue
                }
                plants += 1
                guard let found = ws.doubleton(row: row) else {
                    refusals["not recognised", default: 0] += 1
                    continue
                }
                // The planted column and its partner, or, where the partner left by an
                // earlier plant's equation, the column that stands for it.
                #expect([found.removed, found.kept].contains(column.index), "seed \(seed), row \(row)")
                if ws.columnActive[partner] {
                    #expect(Set([found.removed, found.kept]) == Set([column.index, partner]), "seed \(seed), row \(row)")
                }
                var work = 0
                switch ws.substitute(doubleton: found, work: &work) {
                case .substituted:
                    removed += 1
                    if found.removed == column.index { withThePlantedColumn += 1 } else { withTheOther += 1 }
                case .refused(.coefficientRatio):
                    refusals["the 1e8 limit", default: 0] += 1
                case .refused(.notFinite):
                    refusals["a number that is not finite", default: 0] += 1
                case .infeasible(let reason):
                    Issue.record("seed \(seed), row \(row): \(reason)")
                }
            }
            // The whole run under the rule alone.
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: [.doubletonEquations]))
            #expect(pre.outcome == .reduced, "seed \(seed): \(pre.outcome)")
            let fired = pre.statistics.fired(.doubletonEquations)
            firedInTheRuns += fired
            let keptRows = Set(pre.rowOrigin)
            let gone = planted.plantedColumns.filter { !keptRows.contains(Int32($0.row ?? -1)) }.count
            goneInTheRuns += gone
            #expect(fired >= gone && pre.reduced.n == lp.n - fired && pre.reduced.m == lp.m - fired, "seed \(seed)")
            // The known point: reduced, a point of the reduced problem with the known
            // objective; expanded, itself.
            let reduced = pre.reducePrimal(planted.primal)
            let inReduced = pre.reduced.maxViolation(at: reduced)
            #expect(inReduced.bounds <= 1e-9 && inReduced.rows <= 1e-9, "seed \(seed): \(inReduced)")
            let scale = max(1, abs(base.objective))
            #expect(abs(pre.reduced.objective(at: reduced) - planted.objective) <= 1e-9 * scale, "seed \(seed)")
            let back = pre.expandPrimal(reduced)
            let violation = lp.maxViolation(at: back)
            worstViolation = max(worstViolation, violation.bounds, violation.rows, inReduced.bounds, inReduced.rows)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed): \(violation)")
            for j in 0..<lp.n {
                worstPoint = max(worstPoint, abs(back[j] - planted.primal[j]))
                #expect(abs(back[j] - planted.primal[j]) <= 1e-9 * max(1, abs(planted.primal[j])), "seed \(seed), column \(j)")
            }
        }
        print(
            "MPR-03.7 plantedDoubletonsAreRemoved: \(plants) plants on 100 instances, \(removed) removed"
                + " (\(withThePlantedColumn) with the planted column, \(withTheOther) with the other column of the row), refused"
                + " \(refusals.sorted { $0.key < $1.key }); the whole runs fired \(firedInTheRuns) times and removed"
                + " \(goneInTheRuns) planted equations; largest"
                + " violation \(worstViolation), distance from the known point \(worstPoint)")
        #expect(plants == 400 && removed > 0 && goneInTheRuns > 0)
        #expect(removed + refusals.values.reduce(0, +) == plants)
    }
}
