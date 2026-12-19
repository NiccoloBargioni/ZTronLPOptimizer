
    // MARK: CUT-21.5: the cuts of an aggregation

    /// The rows of a three-period lot-sizing model with the capacity M and the demands d.
    /// Columns: x₁, x₂, x₃ produced (0 to 2), s₁, s₂ in stock at the end of periods 1 and 2
    /// (3 and 4), y₁, y₂, y₃ binary (5 to 7); nothing is in stock before period 1 or after
    /// period 3. Rows 0 to 2: `x_t − M·y_t ≤ 0`. Rows 3 to 5, the balances: `x₁ − s₁ = d₁`,
    /// `s₁ + x₂ − s₂ = d₂`, `s₂ + x₃ = d₃`.
    static func lotSizingRows(capacity m: Double, demand d: [Double]) -> (rows: [[Double]], rl: [Double], ru: [Double]) {
        (
            [
                [1, 0, 0, 0, 0, -m, 0, 0], [0, 1, 0, 0, 0, 0, -m, 0], [0, 0, 1, 0, 0, 0, 0, -m],
                [1, 0, 0, -1, 0, 0, 0, 0], [0, 1, 0, 1, -1, 0, 0, 0], [0, 0, 1, 0, 1, 0, 0, 0],
            ],
            [-inf, -inf, -inf, d[0], d[1], d[2]], [0, 0, 0, d[0], d[1], d[2]]
        )
    }

    /// The lot-sizing model of `lotSizingRows`, minimized under `cost`, with the rows `only`
    /// (all six where it is `nil`): x and s at least 0, y binary.
    static func lotSizing(
        capacity: Double, demand: [Double], cost: [Double] = [Double](repeating: 0, count: 8), only: [Int]? = nil
    ) -> CompiledLP {
        let all = lotSizingRows(capacity: capacity, demand: demand)
        let kept = only ?? Array(0..<6)
        return denseMIP(
            c: cost, rows: kept.map { all.rows[$0] }, rl: kept.map { all.rl[$0] }, ru: kept.map { all.ru[$0] },
            xu: [inf, inf, inf, inf, inf, 1, 1, 1], integer: [5, 6, 7])
    }

    /// Lot-sizing model k of row CUT-21.5: demands of 1 to 6 in halves, a capacity of 6.5 to
    /// 20 in halves (every period can produce its own demand), and costs per unit produced
    /// (1 to 3), per unit in stock (0.5 to 2) and per period that produces (5 to 40).
    static func lotSizingModel(_ k: Int) -> (capacity: Double, demand: [Double], cost: [Double]) {
        var rng = SeededGenerator(seed: UInt64(0x21_05_00 + k))
        let demand = (0..<3).map { _ in Double(rng.integer(in: 2...12)) / 2 }
        let capacity = Double(rng.integer(in: 13...40)) / 2
        let cost =
            (0..<3).map { _ in rng.uniform(in: 1...3) } + (0..<2).map { _ in rng.uniform(in: 0.5...2) }
            + (0..<3).map { _ in rng.uniform(in: 5...40) }
        return (capacity, demand, cost)
    }

    /// Row CUT-21.5. On 100 three-period lot-sizing models (20 in a debug build), at the
    /// optimum of the relaxation and from every start row, a cut that needs at least one
    /// aggregation is found on at least 10 (2). Such a cut is one of an aggregated base
    /// (after the start row's own, where that is returned) that
    /// - holds at every point of the model: the mixed enumeration finds no point that
    ///   violates it by more than 1e-7; and
    /// - no row gives alone: on each of the six models that keep one row, with the bounds
    ///   and the integrality, some point violates it by more than 1e-6 (`E5a_first_row_alone`,
    ///   `E5b_balance_alone` of `verification/lean/MIRAggregation.lean` for the example).
    /// The test prints the count.
    @Test func aggregationFindsWhatOneRowCannot() async throws {
        #if DEBUG
            let (models, least) = (20, 2)
        #else
            let (models, least) = (100, 10)
        #endif
        var (found, solved, cuts, needing) = (0, 0, 0, 0)
        for k in 0..<models {
            let (capacity, demand, cost) = Self.lotSizingModel(k)
            let lp = Self.lotSizing(capacity: capacity, demand: demand, cost: cost)
            let relaxation = try await Self.simplex.solve(lp)
            guard relaxation.status == .optimal, let x = relaxation.primal else {
                Issue.record("model \(k): the relaxation is \(relaxation.status)")
                continue
            }
            solved += 1
            let vubs = MIRCuts.variableUpperBounds(of: lp)
            #expect(vubs.count == 3, "model \(k)")
            var modelHasOne = false
            for start in MIRCuts.startRows(lp: lp, x: x) {
                let own = MIRCuts.mirCut(base: start.base, x: x, lp: lp, vubs: vubs)
                let ownIsReturned = own.map { $0.violation(at: x) > MIRCuts.minViolation } ?? false
                let all = MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: vubs)
                for cut in all.dropFirst(ownIsReturned ? 1 : 0) {
                    cuts += 1
                    #expect(cut.family == .mir && cut.violation(at: x) > 1e-6, "model \(k), row \(start.row)")
                    let worst = try await IntegerEnumeration.worstCutViolation(
                        columns: cut.columns, coefficients: cut.coefficients, atLeast: cut.lower, on: lp, lp: Self.solveLP)
                    guard let worst, worst <= 1e-7 else {
                        Issue.record("model \(k), row \(start.row): violated by \(String(describing: worst)) at a point of the model")
                        continue
                    }
                    var givenByOneRow = false
                    for i in 0..<6 {
                        let alone = Self.lotSizing(capacity: capacity, demand: demand, only: [i])
                        let violation = try await IntegerEnumeration.worstCutViolation(
                            columns: cut.columns, coefficients: cut.coefficients, atLeast: cut.lower, on: alone, lp: Self.solveLP)
                        if let violation, violation > 1e-6 { continue }
                        givenByOneRow = true
                    }
                    if !givenByOneRow {
                        needing += 1
                        modelHasOne = true
                    }
                }
            }
            if modelHasOne { found += 1 }
        }
        print(
            "aggregationFindsWhatOneRowCannot: a cut that needs an aggregation on \(found) of \(models) models "
                + "(\(solved) solved; \(cuts) cuts of aggregated bases, \(needing) of them given by no row alone)")
        #expect(solved == models && found >= least, "\(found) of \(models)")
    }

    /// One aggregation, by hand (`E1_aggregate` to `E4_violated`). M = 8 and d = (2, 2, 1), at
    /// the point of the relaxation that produces each demand in its period:
    /// x = (2, 2, 1), s = (0, 0), y = (2/8, 2/8, 1/8).
    ///
    /// From row 1, `x₂ − 8y₂ ≤ 0`. Alone it gives nothing: x₂ is on its variable bound, and
    /// `x₂ = 8y₂ − t` leaves `−t ≤ 0`. x₂ is 2 from its bound; the balance `s₁ + x₂ − s₂ = 2`
    /// cancels it by its lower side `−s₁ − x₂ + s₂ ≤ −2` with the multiplier 1:
    /// `−8y₂ − s₁ + s₂ ≤ −2`. s₂ has a coefficient above 0 and is dropped. δ = 8: β = −2/8,
    /// f = 6/8; y₂ gets −1 and s₁ gets 1/(8·(1 − 6/8)) = 1/2: `−y₂ − s₁/2 ≤ −1`, which is
    /// `s₁/2 + y₂ ≥ 1` (the (l, S) inequality `s₁ + 2y₂ ≥ 2`), violated by 1 − 2/8. The stocks
    /// are at their bounds and nothing more is cancelled.
    ///
    /// From row 0, `x₁ − 8y₁ ≤ 0`, the balance `x₁ − s₁ = 2` leaves `−8y₁ + s₁ ≤ −2`, and with
    /// s₁ dropped `y₁ ≥ 1`. From row 2 the balance `s₂ + x₃ = 1` leaves `−8y₃ − s₂ ≤ −1`:
    /// β = −1/8, f = 7/8, s₂ gets 1/(8·(1/8)) = 1: `s₂ + y₃ ≥ 1`.
    @Test func theLotSizingCutOfOneAggregation() throws {
        let lp = Self.lotSizing(capacity: 8, demand: [2, 2, 1])
        let x = [2, 2, 1, 0, 0, 0.25, 0.25, 0.125]
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        let starts = MIRCuts.startRows(lp: lp, x: x)
        // The three rows of the variable bounds, equally fractional first (0.25, 0.25), then
        // 0.125; the balances hold no integer column.
        #expect(starts.map(\.row) == [0, 1, 2])
        func cuts(_ row: Int) throws -> [Cut] {
            let start = try #require(starts.first { $0.row == row })
            #expect(MIRCuts.mirCut(base: start.base, x: x, lp: lp, vubs: vubs) == nil, "row \(row) alone")
            return MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: vubs)
        }
        let second = try cuts(1)
        #expect(second.count == 1)
        #expect(second.first?.columns == [3, 6] && second.first?.coefficients == [0.5, 1] && second.first?.lower == 1)
        #expect(second.first?.violation(at: x) == 0.75 && second.first?.family == .mir && second.first?.efficacy == 0)
        let first = try cuts(0)
        #expect(first.count == 1 && first.first?.columns == [5] && first.first?.coefficients == [1] && first.first?.lower == 1)
        let third = try cuts(2)
        #expect(third.count == 1 && third.first?.columns == [4, 7] && third.first?.coefficients == [1, 1] && third.first?.lower == 1)
        #expect(third.first?.violation(at: x) == 0.875)
    }

    /// Two aggregations through the stock (`E6_two_periods`). The model above at the point
    /// that produces the first two demands in period 1: x = (4, 0, 1), s = (2, 0),
    /// y = (4/8, 0, 1/8). From row 0, `x₁ − 8y₁ ≤ 0`:
    /// - alone, nothing (x₁ is on its variable bound);
    /// - x₁ is cancelled by `x₁ − s₁ = 2`: `−8y₁ + s₁ ≤ −2`, and with s₁ dropped `y₁ ≥ 1`,
    ///   violated by 1/2;
    /// - s₁ is 2 from its bound and is cancelled by `s₁ + x₂ − s₂ = 2`, by its lower side:
    ///   `−8y₁ − x₂ + s₂ ≤ −4`. x₂ is on its variable bound 8y₂ (both are 0): `x₂ = 8y₂ − t`
    ///   gives `−8y₁ − 8y₂ + t + s₂ ≤ −4`, t and s₂ are dropped, and δ = 8 gives
    ///   `y₁ + y₂ ≥ 1`, violated by 1/2: one of the first two periods produces;
    /// - x₂ and s₂ are at their bounds, and the aggregation ends.
    @Test func twoAggregationsThroughTheStock() throws {
        let lp = Self.lotSizing(capacity: 8, demand: [2, 2, 1])
        let x = [4, 0, 1, 2, 0, 0.5, 0, 0.125]
        let vubs = MIRCuts.variableUpperBounds(of: lp)
        let start = try #require(MIRCuts.startRows(lp: lp, x: x).first)
        #expect(start.row == 0 && MIRCuts.mirCut(base: start.base, x: x, lp: lp, vubs: vubs) == nil)
        let cuts = MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: vubs)
        #expect(cuts.count == 2)
        #expect(cuts.first?.columns == [5] && cuts.first?.coefficients == [1] && cuts.first?.lower == 1)
        #expect(cuts.last?.columns == [5, 6] && cuts.last?.coefficients == [1, 1] && cuts.last?.lower == 1)
        #expect(cuts.allSatisfy { $0.violation(at: x) == 0.5 })
    }

    /// z an integer in [0, 3] (column 0), c₁ to c_K in [0, 10] (columns 1 to K) and w in
    /// [0, 0.5] (column K + 1), with the rows `z − c₁ ≤ 0` (row 0), `c_k − c_{k+1} = 0`
    /// (rows 1 to K − 1) and `c_K − w = 0` (row K); and the point with every column at 0.5.
    static func chainModel(links: Int) -> (lp: CompiledLP, point: [Double]) {
        let n = links + 2
        var rows: [[Double]] = []
        for i in 0...links {
            var row = [Double](repeating: 0, count: n)
            row[i] = 1
            row[i + 1] = -1
            rows.append(row)
        }
        let lp = denseMIP(
            c: [Double](repeating: 0, count: n), rows: rows, rl: [-inf] + [Double](repeating: 0, count: links),
            ru: [Double](repeating: 0, count: links + 1), xu: [3] + [Double](repeating: 10, count: links) + [0.5],
            integer: [0])
        return (lp, [Double](repeating: 0.5, count: n))
    }

    /// At most 4 rows are added. On the chain of K links the base after k aggregations is
    /// `z − c_{k+1} ≤ 0`, which gives no cut (its side is 0), and after K it is `z − w ≤ 0`:
    /// w is at its upper bound 0.5, `z ≤ 0.5` is rounded to `z ≤ 0`, and the point is cut off
    /// by 0.5. Each c_k is cancelled by the one row that holds it and is not used: the row
    /// before holds it too, tight and with as few entries, and is the lower.
    /// - K = 1 to 4: the cut is found, after K rows.
    /// - K = 5: nothing is found; the fifth row, added by hand, gives the cut.
    @Test func atMostFourRowsAreAdded() throws {
        #expect(MIRCuts.maxAggregation == 4)
        for links in 1...4 {
            let (lp, x) = Self.chainModel(links: links)
            let start = (row: 0, base: try #require(MIRCuts.mirBases(row: 0, lp: lp).first))
            let cuts = MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: [:])
            #expect(cuts.count == 1, "\(links) links")
            #expect(cuts.first?.columns == [0] && cuts.first?.coefficients == [-1] && cuts.first?.lower == 0, "\(links) links")
            #expect(cuts.first?.violation(at: x) == 0.5, "\(links) links")
        }
        let (lp, x) = Self.chainModel(links: 5)
        var base = try #require(MIRCuts.mirBases(row: 0, lp: lp).first)
        #expect(MIRCuts.aggregatedMIRCuts(start: (row: 0, base: base), x: x, lp: lp, vubs: [:]).isEmpty)
        var used: Set<Int> = [0]
        for step in 1...5 {
            #expect(MIRCuts.mirCut(base: base, x: x, lp: lp, vubs: [:]) == nil, "before row \(step)")
            let column = try #require(MIRCuts.columnToCancel(base, x: x, lp: lp))
            let found = try #require(MIRCuts.partner(for: column, in: base, used: used, x: x, lp: lp))
            #expect(column == Int32(step) && found.row == step && found.multiplier == 1)
            base = try #require(MIRCuts.aggregate(base, row: found.row, multiplier: found.multiplier, cancelling: column, lp: lp))
            used.insert(found.row)
        }
        #expect(base == MIRBase(columns: [0, 6], coefficients: [1, -1], rhs: 0))
        let cut = try #require(MIRCuts.mirCut(base: base, x: x, lp: lp, vubs: [:]))
        #expect(cut.columns == [0] && cut.coefficients == [-1] && cut.lower == 0 && cut.violation(at: x) == 0.5)
    }

    /// A cut is returned where the point violates it by more than 1e-6. z an integer in
    /// [0, 3] with `z ≤ 2.5`, which is rounded to `z ≤ 2`: at 2 + 5e-7 the cut exists and is
    /// not returned, at 2 + 2e-6 it is.
    @Test func aCutViolatedByNoMoreThanTheThresholdIsNotReturned() throws {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [2.5], xu: [3], integer: [0])
        let start = (row: 0, base: try #require(MIRCuts.mirBases(row: 0, lp: lp).first))
        let near = try #require(MIRCuts.mirCut(base: start.base, x: [2 + 5e-7], lp: lp, vubs: [:]))
        #expect(near.columns == [0] && near.coefficients == [-1] && near.lower == -2)
        #expect(near.violation(at: [2 + 5e-7]) > 0 && near.violation(at: [2 + 5e-7]) <= 1e-6)
        #expect(MIRCuts.aggregatedMIRCuts(start: start, x: [2 + 5e-7], lp: lp, vubs: [:]).isEmpty)
        let far = MIRCuts.aggregatedMIRCuts(start: start, x: [2 + 2e-6], lp: lp, vubs: [:])
        #expect(far.count == 1 && far.first?.lower == -2 && far.first?.coefficients == [-1])
        #expect(MIRCuts.minViolation == 1e-6)
    }

    /// Where the farthest column has no row, the aggregation ends: the next farthest is not
    /// tried (the row's letter; §13.17, item 51). z an integer in [0, 3], c₁ and c₂ in
    /// [0, 10], w in [0, 0.375] (columns 0 to 3), with `z + c₁ − c₂ ≤ 0.375` (row 0) and
    /// `c₂ − w = 0` (row 1), at (0.25, 0.5, 0.375, 0.375).
    /// - c₁ is 0.5 from its bound and c₂ 0.375: c₁ is named, no other row holds it, and
    ///   nothing is returned (the start row alone gives `z − 1.6c₂ ≤ 0`, which the point
    ///   satisfies).
    /// - c₂ has a row: `z + c₁ − w ≤ 0.375`, and with w at its upper bound and c₁ dropped
    ///   `z ≤ 0.75`, rounded to `z ≤ 0`, which the point violates by 0.25.
    @Test func whenTheFarthestColumnHasNoRowTheAggregationEnds() throws {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 1, -1, 0], [0, 0, 1, -1]], rl: [-inf, 0], ru: [0.375, 0], xu: [3, 10, 10, 0.375],
            integer: [0])
        let x = [0.25, 0.5, 0.375, 0.375]
        let base = try #require(MIRCuts.mirBases(row: 0, lp: lp).first)
        #expect(MIRCuts.columnToCancel(base, x: x, lp: lp) == 1)
        #expect(MIRCuts.partner(for: 1, in: base, used: [0], x: x, lp: lp) == nil)
        #expect(MIRCuts.aggregatedMIRCuts(start: (row: 0, base: base), x: x, lp: lp, vubs: [:]).isEmpty)
        let found = try #require(MIRCuts.partner(for: 2, in: base, used: [0], x: x, lp: lp))
        let next = try #require(MIRCuts.aggregate(base, row: found.row, multiplier: found.multiplier, cancelling: 2, lp: lp))
        #expect(next == MIRBase(columns: [0, 1, 3], coefficients: [1, 1, -1], rhs: 0.375))
        let cut = try #require(MIRCuts.mirCut(base: next, x: x, lp: lp, vubs: [:]))
        #expect(cut.columns == [0] && cut.coefficients == [-1] && cut.lower == 0 && cut.violation(at: x) == 0.25)
    }
