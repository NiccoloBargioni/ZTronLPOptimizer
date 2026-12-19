
    // MARK: CUT-21.6: the cuts of an aggregation hold

    /// Small mixed model k of row CUT-21.6: 2 to 5 integer columns of at most 4 values each
    /// (the first is binary; at most 128 assignments in all) and 2 to 4 continuous ones, of
    /// which the first is at least 0 and, on two models of three, has a variable upper bound
    /// on the binary; the others are in [0, u], in [l, u] with l below 0, in [0, ∞) or in
    /// (−∞, u]. 2 to 4 rows, each an equality, `≤`, `≥` or ranged, are built around a mixed
    /// point of the box, so that the model has a point; on the continuous columns their
    /// entries are mostly ±1, ±2 and ±0.5, so that rows cancel one another's columns exactly,
    /// and otherwise fractional. Minimized, with costs that keep the relaxation bounded.
    static func aggregationModel(_ k: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(0x21_06_00 + k))
        let integers = 2 + k % 4
        let continuous = 2 + (k / 4) % 3
        let n = integers + continuous
        var (xl, xu, inside, cost): ([Double], [Double], [Double], [Double]) = ([], [], [], [])
        var assignments = 1
        for j in 0..<integers {
            var span = j == 0 || rng.chance(0.5) ? 1 : rng.integer(in: 2...3)
            if assignments * (span + 1) * (1 << (integers - 1 - j)) > 128 { span = 1 }
            assignments *= span + 1
            let low = j == 0 ? 0 : rng.integer(in: -1...1)
            xl.append(Double(low))
            xu.append(Double(low + span))
            inside.append(Double(low + rng.integer(in: 0...span)))
            cost.append(rng.uniform(in: -10...10))
        }
        let hasVariableBound = k % 3 != 0
        let variableBound = Double(rng.integer(in: 2...8))
        for q in 0..<continuous {
            switch q == 0 ? 0 : rng.integer(in: 0...4) {
            case 0, 1:
                let high = q == 0 ? inf : rng.uniform(in: 1...8)
                xl.append(0)
                xu.append(high)
                if q == 0 {
                    inside.append(hasVariableBound ? variableBound * inside[0] * rng.uniform() : rng.uniform(in: 0...6))
                } else {
                    inside.append(high * rng.uniform())
                }
                cost.append(q == 0 ? rng.uniform(in: 0...10) : rng.uniform(in: -10...10))
            case 2:
                let (low, span) = (rng.uniform(in: -3...(-0.5)), rng.uniform(in: 1...6))
                xl.append(low)
                xu.append(low + span)
                inside.append(low + span * rng.uniform())
                cost.append(rng.uniform(in: -10...10))
            case 3:
                xl.append(0)
                xu.append(inf)
                inside.append(rng.uniform(in: 0...6))
                cost.append(rng.uniform(in: 0...10))
            default:
                let high = rng.uniform(in: -2...5)
                xl.append(-inf)
                xu.append(high)
                inside.append(high - rng.uniform(in: 0...6))
                cost.append(rng.uniform(in: -10...0))
            }
        }
        var (rows, rl, ru): ([[Double]], [Double], [Double]) = ([], [], [])
        if hasVariableBound {
            // x ≤ u·y on the first continuous column and the binary.
            var row = [Double](repeating: 0, count: n)
            row[integers] = 1
            row[0] = -variableBound
            rows.append(row)
            rl.append(-inf)
            ru.append(0)
        }
        for _ in 0..<(2 + (k / 2) % 3) {
            var row = [Double](repeating: 0, count: n)
            for j in 0..<integers where rng.chance(0.6) {
                row[j] = rng.chance(0.6) ? Double(rng.integer(in: 1...4)) * (rng.chance(0.5) ? 1 : -1) : rng.uniform(in: -4.5...4.5)
            }
            for j in integers..<n where rng.chance(0.75) {
                row[j] = rng.chance(0.7) ? [1, -1, 2, -2, 0.5, -0.5][rng.integer(in: 0...5)] : rng.uniform(in: -5...5)
            }
            if row.allSatisfy({ $0 == 0 }) { row[integers] = 1 }
            var activity = 0.0
            for j in 0..<n { activity += row[j] * inside[j] }
            switch rng.integer(in: 0...9) {
            case 0...3:
                rl.append(activity)
                ru.append(activity)
            case 4...6:
                rl.append(-inf)
                ru.append(activity + rng.uniform(in: 0...1.5))
            case 7...8:
                rl.append(activity - rng.uniform(in: 0...1.5))
                ru.append(inf)
            default:
                rl.append(activity - rng.uniform(in: 0...1.5))
                ru.append(activity + rng.uniform(in: 0...1.5))
            }
            rows.append(row)
        }
        return denseMIP(c: cost, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: Array(0..<integers))
    }

    /// Every cut of every start row of `lp` at `x`, in the order of the start rows.
    static func aggregatedCuts(of lp: CompiledLP, at x: [Double]) -> (cuts: [Cut], starts: Int, aggregated: Int) {
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        var (cuts, aggregated): ([Cut], Int) = ([], 0)
        let starts = MIRCuts.startRows(lp: lp, x: x)
        for start in starts {
            let own = MIRCuts.mirCut(base: start.base, x: x, lp: lp, vubs: vubs)
            let ownIsReturned = own.map { $0.violation(at: x) > MIRCuts.minViolation } ?? false
            let found = MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: vubs)
            aggregated += found.count - (ownIsReturned ? 1 : 0)
            cuts += found
        }
        return (cuts, starts.count, aggregated)
    }

    /// Row CUT-21.6 (§6.10, last paragraph, with the oracle of CUT-19.2). On 100 small mixed
    /// models (20 in a debug build), from every start row at the optimum of the relaxation:
    /// every cut is violated there by more than 1e-6 and by no point of the model by more
    /// than 1e-7, whatever the assignment of the integer columns; and a second run returns
    /// the same cuts, number for number.
    @Test func aggregatedCutsAreValidByMixedEnumeration() async throws {
        #if DEBUG
            let models = 20
        #else
            let models = 100
        #endif
        var (solved, starts, cuts, aggregated, withAggregated, tight, worst) = (0, 0, 0, 0, 0, 0, -inf)
        for k in 0..<models {
            let lp = Self.aggregationModel(k)
            let relaxation = try await Self.simplex.solve(lp)
            guard relaxation.status == .optimal, let x = relaxation.primal else {
                Issue.record("model \(k): the relaxation is \(relaxation.status)")
                continue
            }
            solved += 1
            let first = Self.aggregatedCuts(of: lp, at: x)
            let second = Self.aggregatedCuts(of: lp, at: x)
            #expect(first.cuts.count == second.cuts.count, "model \(k)")
            for (one, other) in zip(first.cuts, second.cuts) {
                #expect(
                    one.columns == other.columns && one.coefficients == other.coefficients && one.lower == other.lower
                        && one.family == other.family, "model \(k): the two runs differ")
            }
            starts += first.starts
            cuts += first.cuts.count
            aggregated += first.aggregated
            if first.aggregated > 0 { withAggregated += 1 }
            for cut in first.cuts {
                #expect(cut.family == .mir && cut.isFinite && cut.violation(at: x) > 1e-6, "model \(k)")
                let violation = try await IntegerEnumeration.worstCutViolation(
                    columns: cut.columns, coefficients: cut.coefficients, atLeast: cut.lower, on: lp, lp: Self.solveLP)
                guard let violation else {
                    Issue.record("model \(k): the oracle gives no number")
                    continue
                }
                #expect(violation <= 1e-7, "model \(k): violated by \(violation) at a point of the model")
                worst = max(worst, violation)
                if violation >= -1e-7 { tight += 1 }
            }
        }
        print(
            "aggregatedCutsAreValidByMixedEnumeration: \(solved) of \(models) models solved, \(starts) start rows, \(cuts) cuts, "
                + "\(aggregated) of them of aggregated bases on \(withAggregated) models, \(tight) tight at a point, the worst \(worst)")
        #expect(solved == models && cuts >= models / 2 && aggregated >= models / 5, "\(solved), \(cuts), \(aggregated)")
    }
