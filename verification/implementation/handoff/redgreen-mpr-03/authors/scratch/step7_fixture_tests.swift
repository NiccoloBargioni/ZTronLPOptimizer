
// MARK: - MPR-03.7: planted doubletons

extension FixtureTests {
    /// MPR-03.7: a planted doubleton comes with its equation of two columns, a cost and one
    /// or two entries in rows of the base, whose bounds follow; on 100 seeds the known
    /// point violates nothing by more than 1e-9, it is with the known duals an optimal
    /// pair, and the objective is the base's. The same on a mix of every kind (20 seeds),
    /// where the doubletons are planted last and on top.
    @Test func plantedDoubletonsKeepTheKnownPoint() {
        var maximizations = 0
        var columns = 0
        var withTwoEntries = 0
        var withAnInfiniteBound = 0
        var worst = 0.0
        for seed in UInt64(0)..<100 {
            let base = Self.plantingBase(seed)
            let planted = InstanceGenerator.planted(base, columns: 4, seed: seed, kinds: [.doubleton])
            let lp = planted.lp
            Self.expectAnOptimalPair(planted, "seed \(seed)")
            let violation = lp.maxViolation(at: planted.primal)
            worst = max(worst, violation.bounds, violation.rows)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9, "seed \(seed): \(violation)")
            #expect(planted.objective == base.objective && Array(planted.primal[..<base.lp.n]) == base.primal)
            #expect(
                abs(lp.objective(at: planted.primal) - planted.objective) <= Self.plantedPointTolerance,
                "seed \(seed): \(lp.objective(at: planted.primal)) against the known \(planted.objective)")
            if lp.sense == .maximize { maximizations += 1 }
            #expect(lp.m == base.lp.m + 4 && Array(planted.dual[..<base.lp.m]) == base.dual, "seed \(seed)")
            #expect(planted.plantedColumns.map(\.index) == Array(base.lp.n..<(base.lp.n + 4)), "seed \(seed)")
            #expect(planted.plantedColumns.compactMap(\.row) == Array(base.lp.m..<(base.lp.m + 4)), "seed \(seed)")
            #expect(lp.integerColumns == base.lp.integerColumns)
            var partners = Set<Int>()
            var entered = Set<Int>()
            for column in planted.plantedColumns {
                columns += 1
                #expect(column.kind == .doubleton && column.factor == nil)
                guard let row = column.row, let partner = column.source else {
                    Issue.record("seed \(seed): a doubleton without its row or its partner")
                    continue
                }
                let t = column.index
                partners.insert(partner)
                // The equation: two columns, a column of the base and t, both entries not 0.
                let equation = Self.rowEntries(lp, row)
                #expect(equation.map(\.col) == [partner, t] && partner < base.lp.n, "seed \(seed), column \(t)")
                #expect(equation.allSatisfy { $0.value != 0 } && lp.rl[row] == lp.ru[row] && lp.rl[row].isFinite)
                #expect(base.lp.xl[partner] < base.lp.xu[partner], "seed \(seed): the partner \(partner) is fixed")
                // t: a cost, a value strictly inside its bounds, and one or two entries in
                // rows of the base beside the equation.
                let entries = Self.columnEntries(lp, t)
                let others = entries.filter { $0.row != row }
                #expect(entries.count == others.count + 1 && (1...2).contains(others.count), "seed \(seed), column \(t)")
                #expect(others.allSatisfy { $0.row < base.lp.m && $0.value != 0 }, "seed \(seed), column \(t)")
                if others.count == 2 { withTwoEntries += 1 }
                let value = planted.primal[t]
                #expect(lp.c[t] != 0 && lp.xl[t] < value && value < lp.xu[t], "seed \(seed), column \(t)")
                if lp.xl[t] == -.infinity || lp.xu[t] == .infinity { withAnInfiniteBound += 1 }
                // The bounds of those rows moved by the entry times t's value, and each row
                // of the base took one such entry at most.
                for entry in others {
                    #expect(entered.insert(entry.row).inserted, "seed \(seed): row \(entry.row) holds two planted columns")
                    let shift = entry.value * value
                    #expect(lp.rl[entry.row] == base.lp.rl[entry.row] + shift, "seed \(seed), row \(entry.row)")
                    #expect(lp.ru[entry.row] == base.lp.ru[entry.row] + shift, "seed \(seed), row \(entry.row)")
                }
            }
            // Nothing else of the base moved: the other row bounds, the bounds of every
            // column, and every cost but the partners'.
            for i in 0..<base.lp.m where !entered.contains(i) {
                #expect(lp.rl[i] == base.lp.rl[i] && lp.ru[i] == base.lp.ru[i], "seed \(seed), row \(i)")
            }
            #expect(Array(lp.xl[..<base.lp.n]) == base.lp.xl && Array(lp.xu[..<base.lp.n]) == base.lp.xu)
            for j in 0..<base.lp.n where !partners.contains(j) {
                #expect(lp.c[j] == base.lp.c[j], "seed \(seed), column \(j)")
            }
        }
        print(
            "MPR-03.7 plantedDoubletonsKeepTheKnownPoint: \(columns) doubletons on 100 bases, \(withTwoEntries) with"
                + " two entries beside the equation, \(withAnInfiniteBound) with an infinite bound; largest violation"
                + " \(worst)")
        #expect(columns == 400 && maximizations > 0 && withTwoEntries > 50 && withAnInfiniteBound > 50)

        // On top of a mix of every other kind: still an optimal pair, the plants of before
        // as they were, and each equation closed to them.
        var onTop = 0
        for seed in UInt64(0)..<20 {
            let base = Self.plantingBase(seed)
            let rows = InstanceGenerator.planted(base, rows: 4, seed: seed, kinds: PlantedRowKind.allCases)
            let mix = InstanceGenerator.planted(rows, columns: 5, seed: seed, kinds: PlantedColumnKind.everyKind)
            let planted = InstanceGenerator.planted(mix, columns: 3, seed: seed &+ 77, kinds: [.doubleton])
            Self.expectAnOptimalPair(planted, "seed \(seed), on a mix")
            #expect(planted.objective == base.objective, "seed \(seed), on a mix")
            #expect(Array(planted.plantedColumns.prefix(mix.plantedColumns.count)) == mix.plantedColumns)
            #expect(planted.plantedRows == mix.plantedRows)
            for column in planted.plantedColumns.dropFirst(mix.plantedColumns.count) {
                onTop += 1
                guard let row = column.row, let partner = column.source else { continue }
                #expect(column.kind == .doubleton && partner < base.lp.n, "seed \(seed), on a mix")
                #expect(Self.rowEntries(planted.lp, row).map(\.col) == [partner, column.index], "seed \(seed), on a mix")
                // Its entries beside the equation: in rows of the base that held no planted column.
                #expect(!mix.plantedColumns.contains { $0.source == partner }, "seed \(seed): the partner has a duplicate")
                for entry in Self.columnEntries(planted.lp, column.index) where entry.row != row {
                    guard entry.row < mix.lp.m else {
                        Issue.record("seed \(seed), on a mix: an entry in the new row \(entry.row)")
                        continue
                    }
                    #expect(Self.rowEntries(mix.lp, entry.row).allSatisfy { $0.col < base.lp.n }, "seed \(seed), on a mix")
                    #expect(!mix.plantedRows.contains { $0.index == entry.row || $0.source == entry.row })
                }
            }
            // `everyKind` does not hold the kind: a mix drawn from it has no doubleton.
            #expect(!mix.plantedColumns.contains { $0.kind == .doubleton })
        }
        print("MPR-03.7 plantedDoubletonsKeepTheKnownPoint: \(onTop) doubletons on top of 20 mixes")
        #expect(onTop > 0)
        #expect(PlantedColumnKind.plantable == PlantedColumnKind.everyKind + [.doubleton])
        #expect(!PlantedColumnKind.everyKind.contains(.doubleton) && !PlantedColumnKind.allCases.contains(.doubleton))
    }
}
