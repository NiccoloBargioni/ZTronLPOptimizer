
    // MARK: Closing review of CUT-21 (the group)

    /// Finding 3: a residue whose sign is not known is paid for at the larger of the two
    /// bounds. The model of `aResidueOfUnknownSignNeedsBothBounds`: the residue is 0 give or
    /// take the smallest double u = 2⁻¹⁰⁷⁴, so with c in [−2, 8] and with c in [−8, 2] the
    /// side must be at least 8u; it is stored as 10u (8u and what the upward roundings of
    /// the accounting add below `Tableau.smallestCertifiedProduct`). Mutants: the smaller of
    /// the two bounds for the larger (the side is then 4u, below what is owed); the upper
    /// bound alone; the lower bound alone.
    ///
    /// A fourth mutant, the upper end of the range alone for the size of the residue,
    /// cannot be told from the code: the sign is unknown only where the residue is held as 0
    /// give or take u, and the two ends are then u each. The attempt is the residues next to
    /// that, of exactly u and −u (`2u·c` against `−u·c`, and `u·c` against `−2u·c`): they
    /// are held as [0, 2u] and [−2u, 0], their sign is known, and one bound pays, the lower
    /// one u·2 at least and the upper one u·8 at least.
    @Test func aResidueOfUnknownSignIsPaidAtTheLargerBound() throws {
        let (tiny, least) = (0x1p-1000, Double.leastNonzeroMagnitude)
        func side(own: Double, entry: Double, c: ClosedRange<Double>) throws -> Double {
            let lp = denseMIP(
                c: [0, 0, 0], rows: [[entry, 3, 0]], rl: [-inf], ru: [0], xl: [c.lowerBound, 0, 0],
                xu: [c.upperBound, 8, 3], integer: [2])
            let base = MIRBase(columns: [0, 2], coefficients: [own, 1], rhs: 0)
            return try #require(MIRCuts.aggregate(base, row: 0, multiplier: 1, cancelling: 0, lp: lp)).rhs
        }
        for range in [-2.0...8.0, -8.0...2.0] {
            let both = try side(own: tiny, entry: -tiny, c: range)
            #expect(both >= 8 * least && both == 10 * least, "c in \(range): \(both / least) units")
        }
        let above = try side(own: 2 * least, entry: -least, c: -2...8)
        #expect(above >= 2 * least && above < 16 * least, "\(above / least) units")
        let below = try side(own: least, entry: -2 * least, c: -2...8)
        #expect(below >= 8 * least && below < 32 * least, "\(below / least) units")
    }

    /// Finding 4: a residue that is no double is paid for at the end of its range that is
    /// farther from 0. (With the multiplier of `partner` a residue is the remainder of a
    /// division and a double, which is why no test of the steps has one; `aggregate` takes
    /// any multiplier above 0.)
    /// - Base `c + z ≤ 0`, row `−2⁻⁶⁰·c + 3t ≤ 0`, multiplier 1: δ = 1 − 2⁻⁶⁰, between the
    ///   doubles 1 − 2⁻⁵³ and 1. With c in [−2, 8] the lower bound owes δ·2 = 2 − 2⁻⁵⁹, and
    ///   the least double that is not below it is 2.
    /// - Base `−c + z ≤ 0`, row `2⁻⁶⁰·c + 3t ≤ 0`: δ = −(1 − 2⁻⁶⁰), and the upper bound owes
    ///   |δ|·8 = 8 − 2⁻⁵⁷: the least double not below it is 8.
    /// Mutants: the near end of the range for the far one, in each of the two prices (the
    /// sides are then 2 − 2⁻⁵² and 8 − 2⁻⁵⁰, below what is owed).
    @Test func aResidueThatIsNoDoubleIsPaidAtItsFarEnd() throws {
        func side(own: Double, entry: Double) throws -> Double {
            let lp = denseMIP(
                c: [0, 0, 0], rows: [[entry, 3, 0]], rl: [-inf], ru: [0], xl: [-2, 0, 0], xu: [8, 8, 3], integer: [2])
            let base = MIRBase(columns: [0, 2], coefficients: [own, 1], rhs: 0)
            let got = try #require(MIRCuts.aggregate(base, row: 0, multiplier: 1, cancelling: 0, lp: lp))
            #expect(got.columns == [1, 2] && got.coefficients == [3, 1])
            return got.rhs
        }
        #expect((1.0).addingProduct(1, -0x1p-60) == 1 && (1.0).nextDown == 1 - 0x1p-53, "1 − 2⁻⁶⁰ is no double")
        #expect(try side(own: 1, entry: -0x1p-60) == 2)
        #expect(try side(own: -1, entry: 0x1p-60) == 8)
    }

    /// Finding 5: the flags handed in are the ones read, by `mirCut` and by `columnToCancel`.
    /// On the chain of one link (`z − c₁ ≤ 0`, `c₁ − w = 0`, every column at 0.5, w at its
    /// upper bound) the aggregate `z − w ≤ 0` gives `z ≤ 0` with the problem's own flags.
    /// - With c₁ handed in as an integer column no continuous column of `z − c₁ ≤ 0` is left
    ///   to cancel (w is not in it), and the base alone has the side 0: nothing.
    /// - With no column handed in as an integer nothing is rounded: nothing.
    /// On `z − 0.5c₁ ≤ 0`, `c₁ − w = 0` with w in [0, 1], at (0.5, 1, 1), c₁ is farther from
    /// its bounds than z and is the column to cancel whatever the flags; the aggregate
    /// `z − 0.5w ≤ 0` gives `z ≤ 0` while z is an integer, and nothing when no column is.
    /// Mutants: the argument ignored for the problem's flags; the problem's flags handed to
    /// `mirCut` (which the second model alone tells); the problem's flags handed to
    /// `columnToCancel` (which the first alone tells).
    @Test func theFlagsHandedInAreTheOnesRead() throws {
        let (lp, x) = Self.chainModel(links: 1)
        let start = (row: 0, base: try #require(MIRCuts.mirBases(row: 0, lp: lp).first))
        #expect(lp.integerMask() == [true, false, false])
        #expect(MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: [:]).count == 1)
        #expect(MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: [:], integer: [true, false, false]).count == 1)
        #expect(MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: [:], integer: [true, true, false]).isEmpty)
        #expect(MIRCuts.aggregatedMIRCuts(start: start, x: x, lp: lp, vubs: [:], integer: [false, false, false]).isEmpty)
        let scaled = denseMIP(
            c: [0, 0, 0], rows: [[1, -0.5, 0], [0, 1, -1]], rl: [-inf, 0], ru: [0, 0], xu: [3, 10, 1], integer: [0])
        let at = [0.5, 1, 1]
        let first = (row: 0, base: try #require(MIRCuts.mirBases(row: 0, lp: scaled).first))
        #expect(MIRCuts.columnToCancel(first.base, x: at, lp: scaled, integer: [false, false, false]) == 1)
        let cuts = MIRCuts.aggregatedMIRCuts(start: first, x: at, lp: scaled, vubs: [:])
        #expect(cuts.count == 1 && cuts.first?.columns == [0] && cuts.first?.violation(at: at) == 0.5)
        #expect(MIRCuts.aggregatedMIRCuts(start: first, x: at, lp: scaled, vubs: [:], integer: [false, false, false]).isEmpty)
    }

    /// Finding 6 (a): a row counts by its entries that are not 0. c in [0, 10], z an integer
    /// in [0, 3], t, u and v in [0, 10] (columns 0 to 4), the matrix by its arrays so that
    /// the zeros are stored: `c − 4z ≤ 0` (row 0), `−c + t + 0·u + 0·v ≤ 0` (row 1) and
    /// `−c + t + u ≤ 0` (row 2), both tight at (2, 0.5, 2, 0, 0). Row 1 has two entries and
    /// row 2 three; with the stored zeros row 1 would have four. Mutant: every stored entry
    /// of the row counted.
    @Test func aStoredZeroIsNoEntryOfThePartner() {
        let a = SparseCSC(
            rows: 3, cols: 5, colStart: [0, 3, 4, 6, 8, 9], rowIndex: [0, 1, 2, 0, 1, 2, 1, 2, 1],
            values: [1, -1, -1, -4, 1, 1, 0, 1, 0])
        let lp = CompiledLP(
            a: a, c: [0, 0, 0, 0, 0], xl: [0, 0, 0, 0, 0], xu: [10, 3, 10, 10, 10], rl: [-inf, -inf, -inf], ru: [0, 0, 0],
            integerColumns: [1])
        #expect(lp.aT.values.count == 9, "both zeros are stored")
        let base = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        let found = MIRCuts.partner(for: 0, in: base, used: [0], x: [2, 0.5, 2, 0, 0], lp: lp)
        #expect(found?.row == 1 && found?.multiplier == 1)
    }

    /// Finding 6 (b): among rows with as few entries the lower row is the partner. The
    /// comparison of the row numbers cannot be told from "the row met first" on a matrix that
    /// keeps the contract of `SparseCSC` (the rows of a column in ascending order). The
    /// initializer does not ask for it, and on a matrix that lists the column of c as rows
    /// 0, 2, 1 the rule still holds: rows 1 and 2 are both `−c + t ≤ 0`, and row 1 is the
    /// partner. Mutant: among equal counts the row that is met first.
    @Test func amongEqualRowsTheLowerOneAlsoOutOfOrder() {
        let a = SparseCSC(
            rows: 3, cols: 3, colStart: [0, 3, 4, 6], rowIndex: [0, 2, 1, 0, 2, 1], values: [1, -1, -1, -4, 1, 1])
        let lp = CompiledLP(
            a: a, c: [0, 0, 0], xl: [0, 0, 0], xu: [10, 3, 10], rl: [-inf, -inf, -inf], ru: [0, 0, 0], integerColumns: [1])
        #expect(Array(lp.a.rowIndex[0..<3]) == [0, 2, 1], "the order as it was given")
        let base = MIRBase(columns: [0, 1], coefficients: [1, -4], rhs: 0)
        #expect(MIRCuts.partner(for: 0, in: base, used: [0], x: [2, 0.5, 2], lp: lp)?.row == 1)
    }

    /// Finding 9 (b): `aggregate` takes any multiplier above 0, and what the multiplier
    /// leaves on the column is dropped for a price whatever its size: the result is the
    /// aggregate without the column only where the multiplier is the quotient. Base
    /// `c + z ≤ 0`, row `−2c + 3t ≤ 0`, c in [l, u]:
    /// - multiplier 0.25, `0.5c + 0.75t + z ≤ 0`: the term 0.5c is dropped for nothing where
    ///   l is 0, for 0.5·2 = 1 where l is −2, and there is no aggregate where c has no lower
    ///   bound;
    /// - multiplier 1, `−c + 3t + z ≤ 0`: the term −c is dropped for 1·8 where u is 8, and
    ///   there is no aggregate where c has no upper bound.
    @Test func aMultiplierThatDoesNotCancelLeavesTheRestToABound() {
        func aggregate(_ multiplier: Double, _ c: ClosedRange<Double>) -> MIRBase? {
            let lp = denseMIP(
                c: [0, 0, 0], rows: [[-2, 3, 0]], rl: [-inf], ru: [0], xl: [c.lowerBound, 0, 0], xu: [c.upperBound, 8, 3],
                integer: [2])
            return MIRCuts.aggregate(MIRBase(columns: [0, 2], coefficients: [1, 1], rhs: 0), row: 0, multiplier: multiplier, cancelling: 0, lp: lp)
        }
        #expect(aggregate(0.25, 0...8) == MIRBase(columns: [1, 2], coefficients: [0.75, 1], rhs: 0))
        #expect(aggregate(0.25, 0...inf) == MIRBase(columns: [1, 2], coefficients: [0.75, 1], rhs: 0))
        #expect(aggregate(0.25, -2...8) == MIRBase(columns: [1, 2], coefficients: [0.75, 1], rhs: 1))
        #expect(aggregate(0.25, -inf...8) == nil)
        #expect(aggregate(1, 0...8) == MIRBase(columns: [1, 2], coefficients: [3, 1], rhs: 8))
        #expect(aggregate(1, -inf...8) == MIRBase(columns: [1, 2], coefficients: [3, 1], rhs: 8))
        #expect(aggregate(1, 0...inf) == nil)
    }

    /// Finding 9 (c): a coefficient that is a double is stored as it is only where its
    /// product is large enough to be certified. Base `c + z ≤ 0`, row `−c + 2⁻¹⁰⁰⁰·t ≤ 0`,
    /// multiplier 1: the coefficient of t is 2⁻¹⁰⁰⁰ exactly, a product below 2⁻⁹⁶⁸
    /// (`Tableau.smallestCertifiedProduct`), whose remainder the accounting does not trust.
    /// With t in [0, 8] it is stored as the double below, for nothing; with t in (−∞, 0] as
    /// the double above, for nothing; with t free there is no aggregate.
    @Test func aProductTooSmallToCertifyIsStoredOnASideThoughExact() throws {
        let tiny = 0x1p-1000
        func aggregate(_ t: ClosedRange<Double>) -> MIRBase? {
            let lp = denseMIP(
                c: [0, 0, 0], rows: [[-1, tiny, 0]], rl: [-inf], ru: [0], xl: [0, t.lowerBound, 0], xu: [8, t.upperBound, 3],
                integer: [2])
            return MIRCuts.aggregate(MIRBase(columns: [0, 2], coefficients: [1, 1], rhs: 0), row: 0, multiplier: 1, cancelling: 0, lp: lp)
        }
        #expect(aggregate(0...8) == MIRBase(columns: [1, 2], coefficients: [tiny.nextDown, 1], rhs: 0))
        #expect(aggregate(-inf...0) == MIRBase(columns: [1, 2], coefficients: [tiny.nextUp, 1], rhs: 0))
        #expect(aggregate(-inf...inf) == nil)
    }
