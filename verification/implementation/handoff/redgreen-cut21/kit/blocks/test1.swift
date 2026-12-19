
    // MARK: CUT-21.1: the rows to start from

    /// z₀, z₁, z₂ and w integers in [0, 3] and t in [0, 4] (columns 0 to 4), with one row per
    /// case of row CUT-21.1. At (0.4, 0.5, 0.9, 2, 0.5):
    /// - row 0, `z₂ + t ≤ 1.4`: tight, z₂ is 0.1 from an integer;
    /// - row 1, `z₀ + t ≤ 0.9`: tight, z₀ is 0.4 from one;
    /// - row 2, `z₁ + t ≤ 1`: tight, z₁ is 0.5 from one;
    /// - row 3, `z₀ + z₁ ≤ 2`: the slack is 1.1;
    /// - row 4, `w + t ≤ 2.5`: tight, and its one integer column is at 2;
    /// - row 5, `t ≤ 0.5`: tight, without an integer column.
    static func startRowModel() -> (lp: CompiledLP, point: [Double]) {
        let lp = denseMIP(
            c: [0, 0, 0, 0, 0],
            rows: [[0, 0, 1, 0, 1], [1, 0, 0, 0, 1], [0, 1, 0, 0, 1], [1, 1, 0, 0, 0], [0, 0, 0, 1, 1], [0, 0, 0, 0, 1]],
            rl: [Double](repeating: -inf, count: 6), ru: [1.4, 0.9, 1, 2, 2.5, 0.5], xu: [3, 3, 3, 3, 4],
            integer: [0, 1, 2, 3])
        return (lp, [0.4, 0.5, 0.9, 2, 0.5])
    }

    /// Row CUT-21.1: the slack row and the row whose integer columns are all integral are left
    /// out, and so is the row without an integer column; the fractions 0.4, 0.5, 0.9 order as
    /// 0.5, 0.4, 0.9 (the distances from an integer are 0.5, 0.4 and 0.1), which is the rows
    /// 2, 1, 0.
    @Test func startRowsAreTightAndFractional() {
        let (lp, x) = Self.startRowModel()
        let starts = MIRCuts.startRows(lp: lp, x: x)
        #expect(starts.map(\.row) == [2, 1, 0])
        #expect(
            starts.map(\.base) == [
                MIRBase(columns: [1, 4], coefficients: [1, 1], rhs: 1),
                MIRBase(columns: [0, 4], coefficients: [1, 1], rhs: 0.9),
                MIRBase(columns: [2, 4], coefficients: [1, 1], rhs: 1.4),
            ])
        // Each base is a side of its row, as `mirBases` gives it.
        for start in starts { #expect(MIRCuts.mirBases(row: start.row, lp: lp).contains(start.base)) }
        // With t moved to 0.25 every row has slack and nothing starts.
        #expect(MIRCuts.startRows(lp: lp, x: [0.4, 0.5, 0.9, 2, 0.25]).isEmpty)
    }

    /// Both sides of an equality start, the upper before the lower; of a ranged row the side
    /// the point is on; a `≥` row by its lower side, negated. z₀, z₁, z₂ and t as above, at
    /// (0.4, 0.5, 0.9, 0.5):
    /// - row 0, `z₀ + t = 0.9`: `z₀ + t ≤ 0.9` and `−z₀ − t ≤ −0.9`, both tight (0.4);
    /// - row 1, `0.5 ≤ z₁ + t ≤ 1`: the activity is 1, so the upper side is tight and the
    ///   lower has the slack 0.5 (0.5);
    /// - row 2, `z₂ + t ≥ 1.4`: `−z₂ − t ≤ −1.4`, tight (0.1).
    @Test func bothSidesOfATightEqualityStart() {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 0, 0, 1], [0, 1, 0, 1], [0, 0, 1, 1]], rl: [0.9, 0.5, 1.4], ru: [0.9, 1, inf],
            xu: [3, 3, 3, 4], integer: [0, 1, 2])
        let starts = MIRCuts.startRows(lp: lp, x: [0.4, 0.5, 0.9, 0.5])
        #expect(starts.map(\.row) == [1, 0, 0, 2])
        #expect(
            starts.map(\.base) == [
                MIRBase(columns: [1, 3], coefficients: [1, 1], rhs: 1),
                MIRBase(columns: [0, 3], coefficients: [1, 1], rhs: 0.9),
                MIRBase(columns: [0, 3], coefficients: [-1, -1], rhs: -0.9),
                MIRBase(columns: [2, 3], coefficients: [-1, -1], rhs: -1.4),
            ])
    }

    /// Tight is a slack of at most 1e-6·max(1, |rhs|), on one side. z an integer in
    /// [0, 2000] with `z ≤ 0.5` (row 0) or `z ≤ 1000.5` (row 0 of the second model):
    /// - `z ≤ 0.5` at 0.5 − 8e-7: the slack 8e-7 is within 1e-6·max(1, 0.5) = 1e-6 (and above
    ///   1e-6·0.5, so the 1 of the maximum is what admits it); at 0.5 − 2e-6 it is not;
    /// - at 0.75 the row is violated by 0.25, and a violated side is tight;
    /// - `z ≤ 1000.5` at 1000.5 − 5e-4: within 1e-6·1000.5 = 1.0005e-3; at 1000.5 − 2e-3 not.
    @Test func tightIsRelativeToTheSideAndOneSided() {
        let small = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [0.5], xu: [2000], integer: [0])
        #expect(MIRCuts.startRows(lp: small, x: [0.5 - 8e-7]).map(\.row) == [0])
        #expect(MIRCuts.startRows(lp: small, x: [0.5 - 2e-6]).isEmpty)
        #expect(MIRCuts.startRows(lp: small, x: [0.75]).map(\.row) == [0])
        let large = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [1000.5], xu: [2000], integer: [0])
        #expect(MIRCuts.startRows(lp: large, x: [1000.5 - 5e-4]).map(\.row) == [0])
        #expect(MIRCuts.startRows(lp: large, x: [1000.5 - 2e-3]).isEmpty)
        // The figures themselves.
        let base = MIRBase(columns: [0], coefficients: [1], rhs: 0.5)
        #expect(MIRCuts.slack(of: base, at: [0.25]) == 0.25 && MIRCuts.slack(of: base, at: [0.75]) == -0.25)
        #expect(MIRCuts.isTight(base, at: [0.5]) && MIRCuts.isTight(base, at: [0.75]) && !MIRCuts.isTight(base, at: [0.25]))
        #expect(!MIRCuts.isTight(base, at: [.nan]))
        #expect(MIRCuts.rowTightness == 1e-6 && MIRCuts.minFractionality == 1e-6)
    }

    /// Fractional is more than 1e-6 from an integer. z an integer in [0, 3] with `z ≤ 2`, a
    /// row that every point from 2 on is tight on: at 2 + 5e-7 the row does not start, at
    /// 2 + 2e-6 it does, and at 3 − 2e-6, which is as far from 3, it does too.
    @Test func fractionalIsMoreThanTheIntegralityTolerance() {
        let lp = denseMIP(c: [0], rows: [[1]], rl: [-inf], ru: [2], xu: [3], integer: [0])
        #expect(MIRCuts.startRows(lp: lp, x: [2 + 5e-7]).isEmpty)
        #expect(MIRCuts.startRows(lp: lp, x: [2 + 2e-6]).map(\.row) == [0])
        #expect(MIRCuts.startRows(lp: lp, x: [3 - 2e-6]).map(\.row) == [0])
        #expect(MIRCuts.startRows(lp: lp, x: [2]).isEmpty)
        #expect(MIRCuts.fractionality(2.25) == 0.25 && MIRCuts.fractionality(-0.75) == 0.25 && MIRCuts.fractionality(3) == 0)
        #expect(MIRCuts.fractionality(.infinity) == nil && MIRCuts.fractionality(.nan) == nil)
    }

    /// Equally fractional rows keep the order of the rows. `z₀ ≤ 1.4` (row 0) and `z₁ ≤ 0.4`
    /// (row 1) at (1.4, 0.4): on paper both are 0.4 from an integer; as doubles 1.4 − 1 is
    /// 0.39999999999999991 and 0.4 is 0.40000000000000002, so a comparison of the doubles
    /// would put row 1 first. Counted in units of 1e-9 both are 400,000,000, and row 0 comes
    /// first. A column that is 3 units more fractional comes first whatever its row:
    /// 0.400000003 is 400,000,003 units.
    @Test func equallyFractionalRowsKeepTheirOrder() {
        let lp = denseMIP(
            c: [0, 0, 0], rows: [[1, 0, 0], [0, 1, 0], [0, 0, 1]], rl: [-inf, -inf, -inf], ru: [1.4, 0.4, 0.400000003],
            xu: [3, 3, 3], integer: [0, 1, 2])
        #expect(1.4 - 1 < 0.4)
        #expect(MIRCuts.startRows(lp: lp, x: [1.4, 0.4, 0]).map(\.row) == [0, 1])
        #expect(MIRCuts.startRows(lp: lp, x: [1.4, 0.4, 0.400000003]).map(\.row) == [2, 0, 1])
    }

    /// The row counts by its most fractional integer column, and the flags can be handed in.
    /// `z₀ + z₁ + t ≤ 1.75` (row 0) and `z₂ ≤ 0.25` (row 1) at (0.5, 1, 0.25, 0.25) with
    /// column 3 the continuous t: row 0 has z₀ at 0.5 and z₁ integral, row 1 has z₂ at 0.25.
    /// With flags that make t the one integer column, row 0 starts alone, by t's 0.25; with
    /// no column flagged, nothing starts.
    @Test func theRowCountsByItsMostFractionalColumn() {
        let lp = denseMIP(
            c: [0, 0, 0, 0], rows: [[1, 1, 0, 1], [0, 0, 1, 0]], rl: [-inf, -inf], ru: [1.75, 0.25], xu: [3, 3, 3, 4],
            integer: [0, 1, 2])
        let x = [0.5, 1, 0.25, 0.25]
        #expect(MIRCuts.startRows(lp: lp, x: x).map(\.row) == [0, 1])
        #expect(MIRCuts.startRows(lp: lp, x: x, integer: [false, false, false, true]).map(\.row) == [0])
        #expect(MIRCuts.startRows(lp: lp, x: x, integer: [false, false, false, false]).isEmpty)
        // A value that is not finite makes its rows not tight, and nothing traps.
        #expect(MIRCuts.startRows(lp: lp, x: [.nan, 1, 0.25, 0.25]).map(\.row) == [1])
    }
