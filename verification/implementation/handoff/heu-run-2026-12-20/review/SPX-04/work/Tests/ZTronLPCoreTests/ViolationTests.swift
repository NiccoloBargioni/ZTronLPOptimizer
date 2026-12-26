import Testing
import ZTronLPCore
import ZTronLPTestSupport

// `Violation`, and the place every analysis has for one (specification v0.2 §4.3, step
// STB-04.1).
//
// A record says what remains of its point's infeasibility in absolute terms: the largest excess
// over a column bound and over a row bound, as `CompiledLP.maxViolation(at:)` measures them on
// the problem as given. This step builds the value and the place for it and fills no engine's
// record (steps STB-04.2 and STB-04.3 do that), so these tests set the value by hand and read
// it back through every way an analysis is read: the record, a decorator, a decorator of a
// decorator, a generic parameter, an existential, the erasure.
//
// The last two tests are demonstrations: each shows what a sentence of the comments says about
// `maxViolation`, as the step's review had them corrected
// (`verification/implementation/handoff/review-stb04-1/report.md`, findings 3 and 5). They
// pass before and after the correction, which changed no line of code.

/// A decorator of the user's, as §11.3 describes one. It declares nothing about a violation.
private struct Noted: AnalysisDecorator {
    let base: SolveRecord
    let note: String
}

/// A decorator of a decorator.
private struct Outer: AnalysisDecorator {
    let base: Noted
}

/// A decorator that reports a violation of its own in place of its base's.
private struct Remeasured: AnalysisDecorator {
    let base: SolveRecord
    var violation: Violation? { Violation(bounds: 0, rows: 0) }
}

/// An analysis written before `violation` existed: not a decorator, and it declares none.
private struct Bare: SolutionAnalysis {
    var status: SolveStatus { .optimal }
    var objectiveValue: Double? { 1 }
    var bound: Double? { 1 }
    var primal: [Double]? { [1] }
    var dual: [Double]? { nil }
    var reducedCosts: [Double]? { nil }
    var seconds: Double { 0 }
    var warnings: [String] { [] }
}

@Suite struct ViolationTests {
    static let measured = Violation(bounds: 2.5e-9, rows: 3.5e-4)

    /// What a caller that knows only the protocol reads, through a generic parameter.
    static func generic(_ analysis: some SolutionAnalysis) -> Violation? { analysis.violation }

    /// The same through an existential.
    static func existential(_ analysis: any SolutionAnalysis) -> Violation? { analysis.violation }

    // MARK: The row's test

    @Test func theRecordCarriesAViolation() {
        let plain = SolveRecord(status: .optimal, objectiveValue: 1)
        #expect(plain.violation == nil)
        #expect(Noted(base: plain, note: "none").violation == nil)

        let record = SolveRecord(status: .optimal, objectiveValue: 1, primal: [1], violation: Self.measured)
        #expect(record.violation == Self.measured)
        let decorated = Noted(base: record, note: "kept")
        #expect(decorated.violation == Self.measured)
        #expect(Self.generic(decorated) == Self.measured)
        #expect(Self.existential(decorated) == Self.measured)

        var later = plain
        later.violation = Self.measured
        #expect(later.violation == Self.measured)
        #expect(Noted(base: later, note: "set afterwards").violation == Self.measured)
    }

    // MARK: The value

    @Test func aViolationHoldsItsTwoMeasures() {
        #expect(Self.measured.bounds == 2.5e-9)
        #expect(Self.measured.rows == 3.5e-4)
        #expect(Violation.reportThreshold == 1e-6)
    }

    @Test func violationsCompareAndHashByBothMeasures() {
        let same = Violation(bounds: 2.5e-9, rows: 3.5e-4)
        #expect(same == Self.measured)
        #expect(same.hashValue == Self.measured.hashValue)
        #expect(Violation(bounds: 0, rows: 3.5e-4) != Self.measured)
        #expect(Violation(bounds: 2.5e-9, rows: 0) != Self.measured)
        let distinct: Set<Violation> = [Self.measured, same, Violation(bounds: 0, rows: 0)]
        #expect(distinct.count == 2)
    }

    // MARK: The record

    /// The parameter is the last one, after every parameter the record had, and each of the
    /// record's other fields is what it was given.
    @Test func theViolationIsTheLastParameterOfTheInit() {
        let record = SolveRecord(
            status: .feasible(stoppedBy: .timeLimit), objectiveValue: 2, bound: 1, primal: [3], dual: [4],
            reducedCosts: [5, 6], seconds: 7, warnings: ["eight"], violation: Self.measured)
        #expect(record.status == .feasible(stoppedBy: .timeLimit))
        #expect(record.objectiveValue == 2)
        #expect(record.bound == 1)
        #expect(record.primal == [3])
        #expect(record.dual == [4])
        #expect(record.reducedCosts == [5, 6])
        #expect(record.seconds == 7)
        #expect(record.warnings == ["eight"])
        #expect(record.violation == Self.measured)
    }

    /// A call written before the record had a violation: every other parameter, and none.
    @Test func aRecordBuiltAsBeforeHasNoViolation() {
        let record = SolveRecord(
            status: .optimal, objectiveValue: 2, bound: 2, primal: [3], dual: [4], reducedCosts: [5, 6],
            seconds: 7, warnings: ["eight"])
        #expect(record.violation == nil)
        #expect(Self.generic(record) == nil)
    }

    // MARK: The analyses around a record

    @Test func aDecoratorOfADecoratorForwardsTheViolation() {
        let record = SolveRecord(status: .optimal, violation: Self.measured)
        let outer = Outer(base: Noted(base: record, note: "inner"))
        #expect(outer.violation == Self.measured)
        #expect(Self.generic(outer) == Self.measured)
        #expect(Self.existential(outer) == Self.measured)
        #expect(Outer(base: Noted(base: SolveRecord(status: .optimal), note: "inner")).violation == nil)
    }

    @Test func aDecoratorMayReportAViolationOfItsOwn() {
        let record = SolveRecord(status: .optimal, violation: Self.measured)
        let remeasured = Remeasured(base: record)
        #expect(remeasured.violation == Violation(bounds: 0, rows: 0))
        #expect(Self.generic(remeasured) == Violation(bounds: 0, rows: 0))
        #expect(Self.existential(remeasured) == Violation(bounds: 0, rows: 0))
        #expect(remeasured.base.violation == Self.measured)
    }

    @Test func anAnalysisThatDeclaresNoViolationHasNone() {
        #expect(Bare().violation == nil)
        #expect(Self.generic(Bare()) == nil)
        #expect(Self.existential(Bare()) == nil)
    }

    /// `AnySolutionAnalysis` is what `Automatic` and `Portfolio` answer with: the violation of
    /// what it wraps is read through it, also when it is handed an erasure to wrap.
    @Test func theErasureForwardsTheViolation() {
        let record = SolveRecord(status: .optimal, violation: Self.measured)
        let erased = AnySolutionAnalysis(Noted(base: record, note: "erased"), engine: "test")
        #expect(erased.violation == Self.measured)
        #expect(Self.existential(erased) == Self.measured)
        #expect(AnySolutionAnalysis(erased, engine: "again").violation == Self.measured)
        #expect(AnySolutionAnalysis(SolveRecord(status: .optimal), engine: "test").violation == nil)
        #expect(AnySolutionAnalysis(Bare(), engine: "test").violation == nil)
    }

    // MARK: What the two measures are (demonstrations)

    /// One column in `[0, upper]`, in no row.
    static func oneColumn(upper: Double, integer: Bool = false) -> CompiledLP {
        CompiledLP(
            a: SparseCSC.fromTriplets(rows: 0, cols: 1, []), c: [1], c0: 0, sense: .minimize, xl: [0],
            xu: [upper], rl: [], ru: [], integerColumns: integer ? [0] : [])
    }

    /// "Integrality is not measured": a fractional value of an integer column, inside its
    /// bounds, counts nothing; the same value outside them counts its excess.
    @Test func aFractionalValueOfAnIntegerColumnCountsNothing() {
        let lp = Self.oneColumn(upper: 1, integer: true)
        let inside = lp.maxViolation(at: [0.5])
        #expect(inside.bounds == 0 && inside.rows == 0)
        #expect(lp.maxViolation(at: [1.5]).bounds == 0.5)
    }

    /// "`+∞` where a coordinate, a row's activity or a bound is NaN": a NaN coordinate counts
    /// `+∞`. An infinite coordinate at an infinite bound does not exceed it and counts nothing,
    /// though the difference of the two is NaN: the sentence this one replaced ("where a NaN
    /// leaves a comparison undecided") said more than the measure does.
    @Test func aNaNCoordinateCountsInfinityAndAnInfiniteOneAtItsInfiniteBoundNothing() {
        let lp = Self.oneColumn(upper: .infinity)
        #expect(lp.maxViolation(at: [.nan]).bounds == .infinity)
        #expect((Double.infinity - lp.xu[0]).isNaN)
        #expect(lp.maxViolation(at: [.infinity]).bounds == 0)
    }

    // MARK: The rounding floor of a row (step STB-04.4)

    /// `roundingFloors(at:)` is, per row, four units in the last place of the sum of the
    /// magnitudes of the row's terms (specification v0.2 §4.3).
    @Test func theRoundingFloorOfARowIsFourUlpsOfTheSumOfItsTermsMagnitudes() {
        // Row 0: 1e12·x − 1e12·y. Row 1: x + 2y. Row 2: 3x. Row 3: no term.
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 4, cols: 2,
                [
                    (row: 0, col: 0, value: 1e12), (row: 0, col: 1, value: -1e12), (row: 1, col: 0, value: 1),
                    (row: 1, col: 1, value: 2), (row: 2, col: 0, value: 3),
                ]),
            c: [0, 0], xl: [-10, -10], xu: [10, 10], rl: [0, 0, 0, 0], ru: [1, 1, 1, 1])
        let floors = lp.roundingFloors(at: [1, 1])
        #expect(floors.count == 4)
        // The terms of row 0 cancel, and its floor is that of their magnitudes: the sum is
        // 2e12, between 2⁴⁰ and 2⁴¹, whose unit in the last place is 2⁻¹².
        #expect(lp.rowActivity([1, 1])[0] == 0)
        #expect(floors[0] == 4 * (2e12).ulp)
        #expect(floors[0] == 0x1p-10)
        #expect(floors[1] == 4 * (3.0).ulp)
        #expect(floors[1] == 0x1p-49)
        #expect(floors[2] == 4 * (3.0).ulp)
        // No term: four times the smallest positive double.
        #expect(floors[3] == 4 * Double.leastNonzeroMagnitude)

        // Magnitudes: the signs of the point change nothing, its size does.
        #expect(lp.roundingFloors(at: [-1, 1]) == floors)
        #expect(lp.roundingFloors(at: [1, -1]) == floors)
        #expect(lp.roundingFloors(at: [4, 4]) == [0x1p-8, 0x1p-47, 0x1p-47, 4 * Double.leastNonzeroMagnitude])
        // At the origin every row has the floor of a row with no term.
        #expect(lp.roundingFloors(at: [0, 0]) == [Double](repeating: 4 * Double.leastNonzeroMagnitude, count: 4))
    }
}

// The review of STB-04.4 (`verification/implementation/handoff/review-stb04-4/report.md`, the
// item at an edge it did not count): a demonstration, shown as the code is.
extension ViolationTests {
    /// A row whose sum of term magnitudes overflows, 1e308·x − 1e308·y at (1, 1), has an
    /// activity of 0, a sum of +∞, and a rounding floor of NaN, the `ulp` of +∞. The
    /// documentation's "4·ulp(Σ…)" is silent on it. Whether that is acceptable is the owner's
    /// decision; the warning that prints it is shown in `RoundingFloorWarningTests`.
    @Test func demonstration_aRowWhoseTermsOverflowHasARoundingFloorOfNaN() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 1, cols: 2, [(row: 0, col: 0, value: 1e308), (row: 0, col: 1, value: -1e308)]),
            c: [0, 0], xl: [1, 1], xu: [1, 1], rl: [1e-3], ru: [.infinity])
        #expect(lp.rowActivity([1, 1]) == [0])
        #expect(lp.rowTermMagnitudes(at: [1, 1]) == [.infinity])
        #expect(Double.infinity.ulp.isNaN)
        let floors = lp.roundingFloors(at: [1, 1])
        #expect(floors.count == 1)
        let allNaN = floors.allSatisfy { $0.isNaN }
        #expect(allNaN, "\(floors)")
    }
}

// MARK: - The closing review of group STB-04, finding 2 (2026-12-09)

// The record's row measure was a plain sum: each product rounded, each addition rounded. Its own
// rounding could exceed the row's rounding floor and `Violation.reportThreshold`, so that a row
// that holds was reported missed, a row missed by 1e-3 was reported met, and the warning named
// the wrong row (`verification/implementation/handoff/review-stb04-group/models/
// measure_noise.py`). What should hold: the measure is right to the row's rounding floor. The
// exact value the accumulation rests on is proved in `CompensatedRowActivity.lean`
// (`row_value_is_exact`, `holding_row_measured_within_error`, `missed_row_measured_within_error`);
// the rounding of the doubles is measured here against `ExactSum`, which does not round.

extension ViolationTests {
    /// The reviewer's model: 47 columns fixed at 1 and the row `wide`,
    /// 1e12·x0 + 0.1·x1 + … + 0.1·x45 − 1e12·x46, between `lower` and `upper`. Its exact activity
    /// at the point of ones is 4.5 + 2.5e-16 (each double 0.1 is above a tenth by 5.6e-18); its
    /// terms sum to 2e12 + 4.5 in magnitude, so its rounding floor is 2⁻¹⁰. With `pair`, a second
    /// row 1e12·x0 − 1e12·x46 ≥ `pair`, whose activity is exactly 0.
    static func wide(lower: Double, upper: Double, pair: Double? = nil) -> CompiledLP {
        let n = 47
        var entries: [(row: Int, col: Int, value: Double)] = [(row: 0, col: 0, value: 1e12)]
        for j in 1...45 { entries.append((row: 0, col: j, value: 0.1)) }
        entries.append((row: 0, col: 46, value: -1e12))
        var rl = [lower]
        var ru = [upper]
        var names = ["wide"]
        if let pair {
            entries += [(row: 1, col: 0, value: 1e12), (row: 1, col: 46, value: -1e12)]
            rl.append(pair)
            ru.append(.infinity)
            names.append("pair")
        }
        let ones = [Double](repeating: 1, count: n)
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rl.count, cols: n, entries), c: [Double](repeating: 0, count: n),
            xl: ones, xu: ones, rl: rl, ru: ru, names: LPNames(columns: (0..<n).map { "x\($0)" }, rows: names))
    }

    /// The review's test, in its three parts, at the point of ones.
    @Test func theRowMeasureIsRightToTheRowsRoundingFloor() {
        let x = [Double](repeating: 1, count: 47)
        // The row that holds: `wide` ≥ 4.5. The plain sum gave 4.4989013671875 and reported
        // the row missed by 0.0010986328125, above both the floor and 1e-6.
        let holds = Self.wide(lower: 4.5, upper: .infinity)
        let floor = holds.roundingFloors(at: x)[0]
        #expect(floor == 0x1p-10)
        let measured = Violation(of: x, on: holds)
        #expect(measured.rows <= floor, "a row that holds is reported missed by \(measured.rows); the floor is \(floor)")
        #expect(measured.bounds == 0)

        // The mirror row: `wide` ≤ 4.499, missed by 1.0000000000005838e-3 in exact arithmetic.
        // The plain sum reported it met.
        let mirror = Self.wide(lower: -.infinity, upper: 4.499)
        var exact = ExactSum()
        for _ in 1...45 { exact.add(0.1) }
        exact.add(-4.499)
        let missedBy = exact.estimate
        #expect(abs(missedBy - 1.0000000000005838e-3) <= 1e-18)
        let reported = Violation(of: x, on: mirror).rows
        #expect(reported >= missedBy - floor, "a row missed by \(missedBy) is reported missed by \(reported)")
        #expect(reported <= missedBy + floor, "a row missed by \(missedBy) is reported missed by \(reported)")

        // The wrong row: `pair`, 1e12·x0 − 1e12·x46 ≥ 5e-4, is missed by exactly 5e-4 and
        // `wide` holds. The largest row violation is `pair`'s; the plain sum's was `wide`'s.
        let both = Self.wide(lower: 4.5, upper: .infinity, pair: 5e-4)
        #expect(Violation(of: x, on: both).rows == 5e-4, "\(Violation(of: x, on: both))")
    }

    /// The measure against an exact oracle, in doubles. Rows with up to three pairs of terms of
    /// about 1e12 that cancel, and up to 150 small terms between them, the order in which a
    /// plain sum loses the most: the row's lower bound is set within four floors of its exact
    /// activity, so that some rows hold and some are missed. The excess the measure reports is
    /// the exact excess (`ExactSum`) to within half the row's rounding floor on every row; a
    /// plain sum is off by more on rows of eight small terms or more.
    ///
    /// What this tests and the Lean file does not prove: the additions of the low part, and the
    /// final sum of the two parts, round in doubles. The assumption is that they cost at most a
    /// rounding of the activity and a term of second order, under a quarter of the floor.
    @Test func theRowMeasureIsTheExactExcessToHalfTheFloor() {
        var rng = SeededGenerator(seed: 0x5B04_0002)
        var plainOff = 0
        for trial in 0..<400 {
            let pairs = rng.integer(in: 1...3)
            let small = rng.integer(in: 0...150)
            var a: [Double] = []
            var x: [Double] = []
            var big: [(Double, Double)] = []
            for _ in 0..<pairs {
                let coefficient = (rng.chance(0.5) ? 1 : -1) * rng.uniform(in: 1...9) * 1e11
                let value = rng.uniform(in: 0.5...2)
                big.append((coefficient, value))
                a.append(coefficient)
                x.append(value)
            }
            for _ in 0..<small {
                a.append((rng.chance(0.5) ? 1 : -1) * rng.uniform(in: 0.01...1))
                x.append(rng.uniform(in: 0.5...2))
            }
            for (coefficient, value) in big {
                a.append(-coefficient)
                x.append(value)
            }
            var exact = ExactSum()
            for j in a.indices { exact.add(a[j], times: x[j]) }
            let n = a.count
            let probe = CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: n, a.indices.map { (row: 0, col: $0, value: a[$0]) }),
                c: [Double](repeating: 0, count: n), xl: x, xu: x, rl: [-.infinity], ru: [.infinity])
            let floor = probe.roundingFloors(at: x)[0]
            let lower = exact.estimate + rng.uniform(in: -4...4) * floor
            let lp = probe.withRowBounds(rl: [lower], ru: [.infinity])
            var below = exact
            below.add(-lower)
            let excess = below.sign >= 0 ? 0 : -below.estimate
            let measured = lp.maxViolation(at: x).rows
            #expect(
                abs(measured - excess) <= floor / 2,
                "trial \(trial), \(small) small terms: measured \(measured), exact \(excess), floor \(floor)")
            let plain = Swift.max(0, lower - lp.rowActivity(x)[0])
            if abs(plain - excess) > floor / 2 { plainOff += 1 }
        }
        #expect(plainOff > 0, "the plain sum is within half the floor on every row: the oracle sees nothing")
    }

    /// The tolerance of §4.3's rounding floor is a named constant (closing review of group
    /// STB-04, finding 6): `CompiledLP.roundingFloorUnits`, 4, the units in the last place of a
    /// row's terms below which a violation is rounding.
    @Test func theRoundingFloorIsTheNamedNumberOfUnits() {
        #expect(CompiledLP.roundingFloorUnits == 4)
        let lp = Self.wide(lower: 4.5, upper: .infinity, pair: 5e-4)
        let x = [Double](repeating: 1, count: 47)
        #expect(lp.roundingFloors(at: x) == lp.rowTermMagnitudes(at: x).map { CompiledLP.roundingFloorUnits * $0.ulp })
    }
}
