
    // MARK: Review of CUT-20.1 (and the session's own finding of the same kind)

    /// Finding 1 (medium). A cut of `mirCut` holds at the exact points of the problem, and a
    /// point that the problem admits with a tolerance can miss it by many times that
    /// tolerance: the distance of a continuous column from its bound, taken as at least 0, is
    /// below 0 there by some E, and the cut is missed by c′·E for a term that the relaxation
    /// dropped and by E·w/(δ(1 − f)) for one that it kept (`T1_vub_tolerance`, `T2_tolerance`,
    /// `T3_plain_cut_fails` of `verification/lean/MIRRounding.lean`). The cover cuts keep a
    /// margin for the points that the enumeration oracle admits (`coverOracleFeasibility`: a
    /// column within 1e-9 of its bounds, a row within 1e-9·max(1, Σ|a·x|, |bound|)); these
    /// cuts keep none. Three points admitted that way, and the cut read as a row with the
    /// same allowance:
    ///  - `z − x ≤ 0.9`, x ≥ 0: the cut `z − 10x ≤ 0` at (0, −1e-9) is missed by 1e-8, where
    ///    1e-9 is allowed;
    ///  - `z + 1e9·x ≤ 0.5`, x ≥ 0: the cut `z ≤ 0` at (1, −1e-9), where the row is `0 ≤ 0.5`,
    ///    is missed by 1;
    ///  - `z + x ≤ 4.9` with `x ≤ 4y`: the cut `z + 10x − 36y ≤ 4` at (4, 1e-9, 0), where the
    ///    bound's row is missed by 1e-9, is missed by 1e-8, where 4e-9 is allowed.
    @Test func aPointAdmittedWithAToleranceIsNotCutOffByMoreThanThat() throws {
        /// What the oracle lets a row be missed by at a point.
        func allowance(_ cut: Cut, at point: [Double]) -> Double {
            let activity = zip(cut.columns, cut.coefficients).reduce(0.0) { $0 + abs($1.1 * point[Int($1.0)]) }
            return 1e-9 * max(1, activity, abs(cut.lower))
        }
        let kept = denseMIP(c: [-1, 0], rows: [[1, -1]], rl: [-inf], ru: [0.9], xu: [3, 4], integer: [0])
        let dropped = denseMIP(c: [-1, 0], rows: [[1, 1e9]], rl: [-inf], ru: [0.5], xu: [1, 1], integer: [0])
        let bound = denseMIP(
            c: [-1, -1, 0], rows: [[1, 1, 0], [0, 1, -4]], rl: [-inf, -inf], ru: [4.9, 0], xu: [5, inf, 1],
            integer: [0, 2])
        let cases: [(lp: CompiledLP, x: [Double], admitted: [Double])] = [
            (kept, [0.9, 0], [0, -1e-9]), (dropped, [0.5, 0], [1, -1e-9]), (bound, [0.9, 4, 1], [4, 1e-9, 0]),
        ]
        for (k, this) in cases.enumerated() {
            let base = try #require(MIRCuts.mirBases(row: 0, lp: this.lp).first)
            let vubs = MIRCuts.variableUpperBounds(of: this.lp)
            let cut = try #require(MIRCuts.mirCut(base: base, x: this.x, lp: this.lp, vubs: vubs), "case \(k)")
            #expect(cut.violation(at: this.x) > 0.1, "case \(k): violated where it is separated; this holds today")
            let (missed, allowed) = (cut.violation(at: this.admitted), allowance(cut, at: this.admitted))
            #expect(missed <= allowed, "case \(k): missed by \(missed), allowed \(allowed)")
        }
    }

    // MARK: Review of CUT-20.2

    /// Finding 3 (medium by the reviewer, "or low"). Row CUT-20.2 gives no row "unless
    /// 0.05 ≤ f ≤ 0.95", and a side whose fraction is the window's end in decimals is inside
    /// it. Read on the fraction of the double, 74 of the 100 rows `x̄ ≤ k + 0.95` with k below
    /// 100 are refused, and 74 of the 100 rows `x̄ ≤ k + 0.05`: which of them, the last bit of
    /// the stored side decides (`decimalSidesAtTheWindowsEndsAreMostlyRefused` has what is
    /// built). A window taken with a relative hair, 1e-9, would keep them all.
    @Test func aDecimalSideAtTheWindowsEndIsRounded() {
        for end in [0.05, 0.95] {
            let refused = (0..<100).filter {
                MIRCuts.mirRow(MIRCutTests.relaxedRow([1], rhs: Double($0) + end), delta: 1) == nil
            }
            #expect(refused.isEmpty, "x̄ ≤ k + \(end): \(refused.count) of 100 refused")
        }
    }

    // MARK: Review of CUT-20.3

    /// Finding 3 (low). "Strictly between its bounds" is read with no tolerance, as row
    /// CUT-20.3 has it, so a column that sits on a bound with the noise of an LP solve, 1e-12
    /// off it, gives a divisor: it comes last in the list and costs a rounding there, and in
    /// the complementation pass a whole search of the divisors for each such term. HiGHS asks
    /// for a value above its feasibility tolerance (`HighsCutGeneration.cpp`, read on
    /// 2026-12-18). `2x̄₁ + 3x̄₂` at (0.5, 1e-12) has the divisors 2 and 3, where 2 alone is
    /// what the point has to say. (`whichTermsGiveADivisor` has what is built.)
    @Test func aValueThatIsNoiseAtABoundGivesNoDivisor() {
        let relaxed = MIRCutTests.relaxedRow([2, 3], uppers: [1, 1], rhs: 1.5)
        #expect(MIRCuts.divisors(relaxed, at: MIRPoint(integer: [0.5, 1e-12], slack: [])) == [2])
        #expect(MIRCuts.divisors(relaxed, at: MIRPoint(integer: [0.5, 1 - 1e-12], slack: [])) == [2])
    }

    // MARK: Review of CUT-20.4

    /// Finding 1 (medium). "Ties to the larger δ" is decided by the last bit. The divisors
    /// 1.2 and 1 round `0.9x̄₁ − x̄₂ + 1.2x̄₃ ≤ 1.8` to the same row in decimals,
    /// `0.5x̄₁ − x̄₂ + x̄₃ ≤ 1`: a tie, and the larger is 1.2, whose parts give no row, so the
    /// rule's answer is δ = 1.2. In doubles the first coefficient comes out as
    /// 0.4999999999999997 for 1.2 and 0.5 for 1, the efficacies as 1.5833333333333328 and
    /// 1.5833333333333333, and δ = 1 is "the best one": its part 0.25 is the answer. (Here the
    /// rounding picked the more efficacious row, 1.9114 against 1.5833; what is found is that
    /// the rule as written does not decide.) A tie read to a tolerance passes; so does any
    /// rule the owner puts in its place, with this test changed to it.
    @Test func divisorsThatGiveOneRowAreATie() throws {
        let relaxed = MIRCutTests.relaxedRow([0.9, -1, 1.2], uppers: [5, 5, 5], rhs: 1.8)
        let point = MIRPoint(integer: [3.5, 0.875, 2.5], slack: [])
        #expect(MIRCuts.divisors(relaxed, at: point) == [0.9, 1.2, 1], "this holds today")
        let wide = try #require(MIRCuts.mirRow(relaxed, delta: 1.2))
        let unit = try #require(MIRCuts.mirRow(relaxed, delta: 1))
        for (a, b) in zip(wide.integerTerms, unit.integerTerms) {
            #expect(abs(a.coefficient - b.coefficient) <= 1e-12, "one row; this holds today")
        }
        let efficacies = (wide.efficacy(at: point) ?? .nan, unit.efficacy(at: point) ?? .nan)
        #expect(abs(efficacies.0 - efficacies.1) <= 1e-12 && efficacies.0 != efficacies.1, "this holds today")
        let best = try #require(MIRCuts.bestMIRRow(relaxed, at: point))
        #expect(best.delta == 1.2, "the answer is δ = \(best.delta)")
    }

    /// Finding 2 (medium). A row that needs two terms turned before a rounding of it is
    /// violated gets no cut. §6.10 step 4 keeps a change "when the efficacy rises"; row
    /// CUT-20.5 has "the efficacy of `bestMIRRow`", which is no number where no rounding is
    /// violated, and the pass counts that as 0: the first of the two changes, which raises a
    /// rounding that is not violated towards one that is, is not kept. On
    /// `−0.5x̄₁ + 1.3x̄₂ + 3x̄₃ ≤ 2.6` at (1.75, 0.875, 0.5) with the ranges 2, 1, 1 the best
    /// rounding has the efficacy −0.2376; with x̄₁ turned −0.0559; with x̄₂ turned as well
    /// 0.2652, the cut of δ = 3. The pass returns nothing. (28 of 60,000 random rows of three
    /// terms are lost this way. HiGHS does not turn anything unless a divisor gave a violated
    /// row first: `HighsCutGeneration.cpp`, read on 2026-12-18.)
    @Test func aRowThatNeedsTwoTermsTurnedGetsItsCut() throws {
        let relaxed = MIRCutTests.relaxedRow([-0.5, 1.3, 3], uppers: [2, 1, 1], rhs: 2.6)
        let point = MIRPoint(integer: [1.75, 0.875, 0.5], slack: [])
        let first = try #require(MIRCuts.complemented(relaxed, term: 0, at: point))
        let second = try #require(MIRCuts.complemented(first.row, term: 1, at: first.point))
        let there = try #require(MIRCuts.bestMIRRow(second.row, at: second.point))
        let efficacy = there.row.efficacy(at: second.point) ?? .nan
        #expect(there.delta == 3 && abs(efficacy - 0.2651650429449553) <= 1e-12, "this holds today")
        #expect(MIRCuts.bestMIRRow(relaxed, at: point) == nil, "this holds today")
        #expect(MIRCuts.bestMIRRow(first.row, at: first.point) == nil, "this holds today")
        let passed = MIRCuts.complementationPass(relaxed, at: point)
        #expect(passed.best != nil, "the pass turned \(passed.row.integerTerms.map(\.complemented))")
    }

    /// Finding 5 (low). A row with a coefficient above 1.34e154 has no efficacy, because the
    /// square overflows, and `bestMIRRow` passes it over. The quotient is a double:
    /// `x̄₁ + 1e160·x̄₂ ≤ 0` at (0.5, 0) is violated by 0.5 and its norm is 1e160, so the
    /// efficacy is 5e-161. (A norm taken after dividing by the largest coefficient has it.)
    @Test func aRowWithAHugeCoefficientHasAnEfficacy() throws {
        let relaxed = MIRCutTests.relaxedRow([1, 1e160], uppers: [3, 3], rhs: 0.5)
        let point = MIRPoint(integer: [0.5, 0], slack: [])
        let row = try #require(MIRCuts.mirRow(relaxed, delta: 1))
        #expect(row.integerTerms.map(\.coefficient) == [1, 1e160] && row.violation(at: point) == 0.5, "this holds today")
        let efficacy = row.efficacy(at: point)
        #expect(efficacy != nil && abs((efficacy ?? 0) - 5e-161) <= 1e-170, "\(String(describing: efficacy))")
    }

    // MARK: Review of CUT-20.5

    /// Finding 1 (medium). The pass costs the square of the number of terms and more, with
    /// no cap: one `bestMIRRow`, which sorts the terms and rounds the row up to nine times,
    /// for every term strictly between its bounds. Four times the terms should cost about
    /// four times as much; measured in a debug build, 100 terms take 0.11 s and 400 take
    /// 1.4 s, twelve times as much (800 take 7 s). HiGHS tries each term at the best divisor
    /// already found, one rounding a term (`HighsCutGeneration.cpp`, read on 2026-12-18).
    /// The test allows eight times. It times the long run first and takes the least of three
    /// short ones after it, so that other tests running beside it at the start can make the
    /// short run look slow only where the long one is slowed as well.
    @Test func thePassIsNotQuadraticInTheTerms() {
        func seconds(_ n: Int) -> Double {
            let coefficients = (0..<n).map { 1 + Double($0 % 97) * 0.37 + Double($0) * 1e-3 }
            let relaxed = MIRCutTests.relaxedRow(coefficients, uppers: [Double](repeating: 10, count: n), rhs: 1234.56)
            let point = MIRPoint(integer: (0..<n).map { 0.5 + Double($0 % 7) }, slack: [])
            let elapsed = ContinuousClock().measure { _ = MIRCuts.complementationPass(relaxed, at: point) }
            return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18
        }
        let large = seconds(400)
        let small = min(seconds(100), seconds(100), seconds(100))
        #expect(large <= 8 * small, "100 terms: \(small) s; 400 terms: \(large) s")
    }
