// Accepted models (specification §10.1).
//
// CP-SAT works on pure integer programs in exact Int64 arithmetic:
//
//   * every column is `.integer` or `.binary` with finite bounds; an integer column without
//     finite bounds is rejected with `SolverError.unsupported` (automatic bounding from the LP
//     relaxation is post-v1);
//   * coefficients and the objective must be integral. Rational data is scaled per row by the
//     smallest power of 10 ≤ 1e6 at which every coefficient reads as an integer: it is the
//     Double nearest to a decimal with that many places, or a computed value within four
//     units in the last place of one (`scaledInteger`); otherwise the model is rejected.
//     Nothing is rounded silently;
//   * column bounds and row sides that are integers are taken exactly; a fraction rounds
//     inward, except where the rule that admits an incumbent in branch and bound lets a point
//     at the next integer pass: 1e-7 beyond a column's bound (`wholeBound`), 1e-6 or two units in the
//     last place beyond a row's side (`wholeSide`), at the default tolerances. An empty integer
//     domain is infeasibility, a result, and so is a row whose sides leave no whole activity
//     between them;
//   * activity bounds of every row must fit in Int64 (checked with overflow-reporting
//     arithmetic at load); otherwise rejected. The check keeps two bits of headroom — the
//     activities must lie within ±2⁶¹ — so that slacks and the thresholds of explanations,
//     which are sums and differences of a few activities, cannot overflow either;
//   * rows over binaries of the form Σ ℓᵢ ≥ 1 are detected and stored as clauses, not linear rows.
//
// Loading turns a `CompiledLP` into a `CPModel`: a list of `Σ aᵢxᵢ ≤ rhs` constraints (a range
// or equality row contributes two), a list of clauses over bound literals, and the objective as
// one more `≤` row whose right-hand side the linear search tightens.

import ZTronLPCore

/// A bound literal: `[x ≥ value]` when `isLower`, `[x ≤ value]` otherwise.
///
/// This is the portable form of a literal — what clauses are made of when they travel between
/// workers or are recorded for a soundness check. Inside a worker a literal is an interned
/// integer (§10.2).
struct BoundLiteral: Sendable, Hashable {
    var variable: Int32
    var isLower: Bool
    var value: Int64

    /// `¬[x ≥ v] ≡ [x ≤ v − 1]` and `¬[x ≤ v] ≡ [x ≥ v + 1]`.
    var negated: BoundLiteral {
        isLower
            ? BoundLiteral(variable: variable, isLower: false, value: value - 1)
            : BoundLiteral(variable: variable, isLower: true, value: value + 1)
    }
}

/// The exact integer form of a pure integer program.
struct CPModel: Sendable {
    /// Structural columns.
    let variableCount: Int
    /// Root domains, rounded inward to integers.
    let lower: [Int64]
    let upper: [Int64]

    /// Constraint `c` is `Σ linCoef[t]·x[linVar[t]] ≤ linRHS[c]` for `t` in
    /// `linStart[c] ..< linStart[c + 1]`. The objective row, when there is one, is the last.
    let linStart: [Int32]
    let linVar: [Int32]
    let linCoef: [Int64]
    let linRHS: [Int64]
    /// The smallest activity of each constraint over the root domains.
    let linMinActivity: [Int64]
    /// max |a|·(ub − lb) over the terms of each constraint: when the slack is at least this,
    /// the constraint cannot tighten any bound.
    let linMaxTerm: [Int64]
    /// |a|·(ub − lb) of each term over the root domains. The terms of a constraint are stored
    /// in decreasing order of this value, so propagation can stop at the first term that is
    /// too small to be tightened by the current slack.
    let linTermMax: [Int64]
    /// The index of the objective row, or −1 for a pure feasibility problem.
    let objectiveRow: Int

    /// Occurrences with a positive coefficient: these raise a constraint's minimum activity
    /// when the variable's lower bound rises. `occPosStart` has `variableCount + 1` entries.
    let occPosStart: [Int32]
    let occPosRow: [Int32]
    let occPosCoef: [Int64]
    /// Occurrences with a negative coefficient: these raise the minimum activity when the
    /// variable's upper bound falls.
    let occNegStart: [Int32]
    let occNegRow: [Int32]
    let occNegCoef: [Int64]

    /// Problem clauses over bound literals (rows of the form Σ ℓᵢ ≥ 1 over binaries).
    let clauses: [[BoundLiteral]]
    /// Per row of the problem as given: whether a side of it became a linear constraint — as
    /// opposed to a clause, or nothing at all because it can never bind. These are the rows
    /// the LP propagator relaxes.
    let rowHasLinearSide: [Bool]

    /// The integer objective is `objectiveScale` times the minimization-form objective without
    /// its constant: `cᵀx + c₀ = Z / objectiveScale + objectiveConstant`. The scale is the
    /// power of 10 that made the costs integral, divided by their common divisor.
    let objectiveScale: Double
    let objectiveConstant: Double
    /// True for a maximization model; reported values are negated back.
    let maximize: Bool
    /// For each variable, whether the objective would rather have it at its upper bound.
    let objectivePrefersUpper: [Bool]

    /// Set when loading already proved the model infeasible; the string says why.
    let infeasibleReason: String?
    /// Approximate bytes this value holds; shared by every worker.
    let approximateBytes: Int

    var hasObjective: Bool { objectiveRow >= 0 }
    var constraintCount: Int { linRHS.count }

    /// Converts an integer objective value to the model's own sense.
    func reportedObjective(_ value: Int64) -> Double {
        let minimization = Double(value) / objectiveScale + objectiveConstant
        return maximize ? -minimization : minimization
    }

    // MARK: - Loading

    /// The largest scale the specification allows: 10⁶.
    private static let scaleCandidates: [Double] = [1, 10, 100, 1_000, 10_000, 100_000, 1_000_000]

    /// The most a computed value may be moved to the integer it stands for, in units of that
    /// integer: four units in the last place are forgiven only while they are at most 1e-6,
    /// that is, while the scaled value is below 2³¹. It protects data such as `0.1 + 0.2`,
    /// which is one unit in the last place off 0.3; from there on a value must be exact.
    static let coefficientNoiseCeiling = CPSATConstants.coefficientNoiseCeiling

    /// The integer `k` that `value` stands for at `scale` (a power of 10), or `nil`.
    ///
    /// Exact reading: `value` is the Double nearest to the decimal `k / scale` — for scale 1,
    /// `value` is the integer `k` — with `|k|` below 2⁵³ for scale 1 and below 2⁵² for a
    /// decimal, where the decimal is still unique. Computed value: the product lies within
    /// four units in the last place of `k`, and those are at most `coefficientNoiseCeiling`.
    static func scaledInteger(_ value: Double, scale: Double) -> Int64? {
        let scaled = value * scale
        let limit = scale == 1 ? exactIntegerLimit : exactIntegerLimit / 2
        guard Swift.abs(scaled) <= limit else { return nil }
        let nearest = scaled.rounded()
        // The quotient of two exact Doubles is correctly rounded: the test has no tolerance.
        if Swift.abs(nearest) < limit, nearest / scale == value { return Int64(nearest) }
        // From 2⁵¹ on the product may be one unit off the decimal it stands for.
        if Swift.abs(nearest) >= exactIntegerLimit / 4 {
            for candidate in [nearest - 1, nearest + 1] where Swift.abs(candidate) < limit && candidate / scale == value {
                return Int64(candidate)
            }
        }
        let noise = 4 * scaled.ulp
        if noise <= coefficientNoiseCeiling, Swift.abs(scaled - nearest) <= noise { return Int64(nearest) }
        return nil
    }

    /// The smallest power of 10 ≤ 1e6 at which every value reads as an integer
    /// (`scaledInteger`), or `nil`.
    static func integralScale(for values: some Sequence<Double>) -> Double? {
        let all = Array(values)
        for scale in scaleCandidates {
            var integral = true
            for v in all {
                if scaledInteger(v, scale: scale) == nil {
                    integral = false
                    break
                }
            }
            if integral { return scale }
        }
        return nil
    }

    /// 2⁵³. Below it a Double holds every integer exactly, and `Double(k) / scale` is the
    /// Double nearest to the decimal `k / scale`.
    static let exactIntegerLimit = CPSATConstants.exactIntegerLimit

    /// How far short of an integer a bound may fall and still be read as that integer: 1e-9,
    /// absolute, in the integer units of the row before its common divisor is removed (for a
    /// column bound, in the units of the column). It absorbs the noise of a computed bound
    /// such as 2.9999999999 and is a hundredth of `Tolerances.primalFeasibility`. It is never
    /// relative: an integer bound is never moved, whatever its magnitude. It belongs to the
    /// arithmetic of `scaledFloor`; how far a side of a model reaches is `sideAllowance`, and a
    /// column's bound `boundAllowance`.
    static let boundSnap = CPSATConstants.boundSnap

    /// How far beyond a side a whole activity may lie and still count as within it, in the
    /// integer units of the row before its common divisor is removed; `activity` is that whole
    /// activity in those units, `scale` the power of 10 that made the row whole, `largest` the
    /// largest magnitude among its coefficients as given and `divisor` that common divisor.
    ///
    /// It is `SideReading.reach`, which the rule for an incumbent of branch and bound
    /// (`IncumbentRule.admits`, `IntegerRow.reading`) and rule M3 of the presolve ask too: 1e-6 ·
    /// min(1, largest) in the units of the row as given, or two units in the last place of the activity
    /// where that is more, and less than half of what whole points move the activity by, `divisor` here.
    ///
    /// So a side that is a whole multiple of the divisor is never moved, whatever its magnitude. In
    /// exact arithmetic (`verification/lean/SideReading.lean`): such a side stays (`a_multiple_stays`),
    /// one computed a unit in the last place short of a multiple is read as it
    /// (`a_computed_side_is_read_as_its_multiple`), and a whole point is within the side as read exactly
    /// where the rule for incumbents takes it (`taken_iff_read`).
    static func sideAllowance(at activity: Double, scale: Double, largest: Double, divisor: Int64 = 1) -> Double {
        SideReading.reach(
            at: activity / scale, step: Double(divisor) / scale, scale: scale, largest: largest,
            feasibility: Tolerances.default.primalFeasibility) * scale
    }

    /// The integer right-hand side that `Σ aᵢxᵢ ≤ bound` of a model is read as, in multiples of
    /// `divisor`: the last multiple within the bound (`scaledFloor`), or the next one where that lies
    /// within `sideAllowance` of the bound. A side that saturates is `scaledFloor` alone. The one reading
    /// of a side in this target: the rows of the search, those of its relaxation and
    /// `CPSAT.withWholeSides` take it. The lower side is `-wholeSide(-bound, …)`.
    static func wholeSide(_ bound: Double, scale: Double, largest: Double, divisor: Int64 = 1) -> Int64 {
        let floor = scaledFloor(bound, scale: scale)
        guard floor != .max, floor != .min else { return floor }
        let quotient = floorDivided(floor, by: divisor)
        let (next, overflow) = (quotient + 1).multipliedReportingOverflow(by: divisor)
        guard !overflow else { return quotient }
        // Counted from the floor, in whole numbers: from 2⁵³ on a Double misses `next` by as much as the
        // side does, and has no fraction.
        let product = bound * scale
        let fraction = Swift.abs(product) < exactIntegerLimit ? product - Double(floor) : 0
        let miss = Double(next - floor) - fraction
        let allowance = sideAllowance(at: Double(next), scale: scale, largest: largest, divisor: divisor)
        return miss <= allowance ? quotient + 1 : quotient
    }

    /// How far beyond its bound a whole value of a column may lie and still count as within it: what the
    /// rule for incumbents lets a point miss a bound by there, the feasibility tolerance and for rounding
    /// `CPSATConstants.roundoff` of the value, up to the integrality tolerance. At most 1e-6, so an
    /// integer bound is never moved (`verification/lean/WholeSides.lean`, `a_whole_side_stays`,
    /// `admitted_iff_read`). A column's bound is not read as a row's side is (`sideAllowance`), here as in
    /// branch and bound, whose presolve rounds it inward at the feasibility tolerance.
    static func boundAllowance(at value: Double) -> Double {
        let tolerances = Tolerances.default
        let feasibility = tolerances.primalFeasibility
        return Swift.max(
            feasibility, Swift.min(feasibility + CPSATConstants.roundoff * Swift.abs(value), tolerances.integrality))
    }

    /// The whole number that the upper bound `bound` of a column is read as: the last one within it, or
    /// the next one where that lies within `boundAllowance` of it. The lower bound is
    /// `-wholeBound(-bound)`.
    static func wholeBound(_ bound: Double) -> Int64 {
        let floor = scaledFloor(bound, scale: 1)
        guard Swift.abs(bound) < exactIntegerLimit else { return floor }
        let next = Double(floor + 1)
        return next - bound <= boundAllowance(at: next) ? floor + 1 : floor
    }

    /// ⌊a / divisor⌋ for a divisor > 0.
    private static func floorDivided(_ a: Int64, by divisor: Int64) -> Int64 {
        let quotient = a / divisor
        return a % divisor < 0 ? quotient - 1 : quotient
    }

    /// The largest magnitude among the coefficients at `range`; 1 where there is none that is
    /// not zero, the unit of an empty row in the rule for incumbents.
    static func largestMagnitude(_ values: [Double], _ range: Range<Int>) -> Double {
        let largest = range.reduce(0.0) { Swift.max($0, Swift.abs(values[$1])) }
        return largest > 0 ? largest : 1
    }

    /// The integer right-hand side of `Σ aᵢxᵢ ≤ bound` once the coefficients were multiplied
    /// by `scale` (a power of 10) and divided by `divisor` > 0: the largest `T` with
    /// `T · divisor / scale ≤ bound`. Exact for an integer bound of any magnitude; a fraction
    /// rounds inward, except one within `boundSnap` of the next integer. A decimal activity
    /// counts as within the bound when the Double nearest to it is. Saturates at `.max` and
    /// `.min` beyond Int64 (`.min` for NaN). The lower side is `-scaledFloor(-bound, …)`.
    static func scaledFloor(_ bound: Double, scale: Double, divisor: Int64 = 1) -> Int64 {
        let product = bound * scale
        var a: Int64
        if Swift.abs(product) < exactIntegerLimit {
            a = Int64(product.rounded(.down))
            // The product was rounded once. The quotients below are correctly rounded, so
            // these two tests settle it without a tolerance; for scale 1 they change nothing.
            while Double(a + 1) / scale <= bound { a += 1 }
            while Double(a) / scale > bound { a -= 1 }
            if Double(a + 1) - product <= boundSnap { a += 1 }
        } else {
            // From 2⁵³ on the product is not exact in Double: integer arithmetic. The
            // fraction of such a bound has at most 19 bits, so its product is exact.
            let whole = bound.rounded(.down)
            guard let integer = Int64(exactly: whole) else { return bound > 0 ? .max : .min }
            let (multiple, overflow) = integer.multipliedReportingOverflow(by: Int64(scale))
            if overflow { return bound > 0 ? .max : .min }
            let (sum, overflowSum) = multiple.addingReportingOverflow(Int64(((bound - whole) * scale).rounded(.down)))
            if overflowSum { return .max }
            a = sum
        }
        return floorDivided(a, by: divisor)
    }

    /// The greatest common divisor of the magnitudes; 1 for an empty list.
    static func commonDivisor(_ values: [Int64]) -> Int64 {
        var g: Int64 = 0
        for v in values {
            var a = g
            var b = v < 0 ? -v : v
            while b != 0 { (a, b) = (b, a % b) }
            g = a
            if g == 1 { break }
        }
        return g == 0 ? 1 : g
    }

    /// Loads a compiled problem. Throws `SolverError.unsupported` for a model outside §10.1.
    init(_ lp: CompiledLP) throws {
        let n = lp.n
        let m = lp.m

        // Columns: all integer, all finitely bounded.
        let isInteger = lp.integerMask()
        var lower = [Int64](repeating: 0, count: n)
        var upper = [Int64](repeating: 0, count: n)
        var infeasible: String? = nil
        for j in 0..<n {
            guard isInteger[j] else {
                throw SolverError.unsupported(
                    "CP-SAT accepts pure integer models: column \(lp.names.column(j)) is continuous (route the model to branch and bound)")
            }
            guard lp.xl[j].isFinite, lp.xu[j].isFinite else {
                throw SolverError.unsupported(
                    "CP-SAT needs finite bounds on every column: integer column \(lp.names.column(j)) is unbounded")
            }
            // The limit is tested on the bounds as given: below 2⁵³ every integer is exact.
            guard Swift.abs(lp.xl[j]) < Self.exactIntegerLimit, Swift.abs(lp.xu[j]) < Self.exactIntegerLimit else {
                throw SolverError.unsupported(
                    "the bounds of column \(lp.names.column(j)) are too large for exact integer arithmetic")
            }
            let lowerBound = -Self.wholeBound(-lp.xl[j])
            let upperBound = Self.wholeBound(lp.xu[j])
            lower[j] = lowerBound
            upper[j] = upperBound
            if lowerBound > upperBound && infeasible == nil {
                infeasible = "column \(lp.names.column(j)) has no integer value between its bounds"
            }
        }
        // An empty domain makes the activity computations below meaningless; keep going with a
        // harmless domain so that the unsupported checks still run, and report infeasibility.
        if infeasible != nil {
            for j in 0..<n where lower[j] > upper[j] { upper[j] = lower[j] }
        }

        var linStart: [Int32] = [0]
        var linVar: [Int32] = []
        var linCoef: [Int64] = []
        var linRHS: [Int64] = []
        var linMinActivity: [Int64] = []
        var linMaxTerm: [Int64] = []
        var linTermMax: [Int64] = []
        var clauses: [[BoundLiteral]] = []
        var rowHasLinearSide = [Bool](repeating: false, count: m)

        /// Appends one stored constraint, its terms sorted by decreasing |a|·(ub − lb).
        func store(_ vars: [Int32], _ coefs: [Int64], rhs: Int64, bounds: (min: Int64, max: Int64, maxTerm: Int64)) {
            let spans = zip(vars, coefs).map { v, a in (a < 0 ? -a : a) * (upper[Int(v)] - lower[Int(v)]) }
            let order = vars.indices.sorted { spans[$0] != spans[$1] ? spans[$0] > spans[$1] : vars[$0] < vars[$1] }
            for k in order {
                linVar.append(vars[k])
                linCoef.append(coefs[k])
                linTermMax.append(spans[k])
            }
            linStart.append(Int32(linVar.count))
            linRHS.append(rhs)
            linMinActivity.append(bounds.min)
            linMaxTerm.append(bounds.maxTerm)
        }

        /// Smallest and largest activity of Σ aᵢxᵢ over the root domains, with every
        /// intermediate result checked for overflow.
        func activityBounds(_ vars: [Int32], _ coefs: [Int64]) -> (min: Int64, max: Int64, maxTerm: Int64)? {
            var lo: Int64 = 0
            var hi: Int64 = 0
            var largestTerm: Int64 = 0
            for (v, a) in zip(vars, coefs) {
                let x = Int(v)
                let (atLower, overflowLower) = a.multipliedReportingOverflow(by: lower[x])
                let (atUpper, overflowUpper) = a.multipliedReportingOverflow(by: upper[x])
                if overflowLower || overflowUpper { return nil }
                let termMin = Swift.min(atLower, atUpper)
                let termMax = Swift.max(atLower, atUpper)
                let (span, overflowSpan) = termMax.subtractingReportingOverflow(termMin)
                if overflowSpan { return nil }
                if span > largestTerm { largestTerm = span }
                let (newLo, overflowLo) = lo.addingReportingOverflow(termMin)
                let (newHi, overflowHi) = hi.addingReportingOverflow(termMax)
                if overflowLo || overflowHi { return nil }
                lo = newLo
                hi = newHi
            }
            // Slacks are differences of activities; they must be representable too, with room
            // for the "+ 1" of the explanation thresholds.
            let (range, overflowRange) = hi.subtractingReportingOverflow(lo)
            if overflowRange || range > Int64.max / 4 || lo < Int64.min / 4 || hi > Int64.max / 4 { return nil }
            return (lo, hi, largestTerm)
        }

        /// Adds `Σ coefs·vars ≤ rhs`, as a clause when it is one.
        func addLessEqual(_ vars: [Int32], _ coefs: [Int64], rhs: Int64, bounds: (min: Int64, max: Int64, maxTerm: Int64), row: Int) {
            if rhs >= bounds.max { return }   // never binding
            if rhs < bounds.min {
                if infeasible == nil {
                    infeasible = "row \(lp.names.row(row)) cannot be satisfied within the column bounds"
                }
                return
            }
            // A clause: unit coefficients over binaries, forbidding exactly the one assignment
            // that reaches the maximum activity (all positive terms at 1, all negative at 0).
            var isClause = !vars.isEmpty
            var positives: Int64 = 0
            for (v, a) in zip(vars, coefs) {
                let x = Int(v)
                guard (a == 1 || a == -1), lower[x] == 0, upper[x] == 1 else {
                    isClause = false
                    break
                }
                if a == 1 { positives += 1 }
            }
            if isClause && rhs == positives - 1 {
                // ∨ over positive terms of [x ≤ 0], over negative terms of [x ≥ 1].
                clauses.append(zip(vars, coefs).map { v, a in
                    a == 1
                        ? BoundLiteral(variable: v, isLower: false, value: 0)
                        : BoundLiteral(variable: v, isLower: true, value: 1)
                })
                return
            }
            rowHasLinearSide[row] = true
            store(vars, coefs, rhs: rhs, bounds: bounds)
        }

        // Rows.
        let aT = lp.aT
        // A row without variables has the activity 0: the rule for incumbents allows it to miss
        // a side by the feasibility tolerance.
        let feasibility = Tolerances.default.primalFeasibility
        var rowVars: [Int32] = []
        var rowCoefs: [Int64] = []
        for i in 0..<m {
            let range = aT.colStart[i]..<aT.colStart[i + 1]
            let rl = lp.rl[i]
            let ru = lp.ru[i]
            if range.isEmpty {
                if (rl > feasibility || ru < -feasibility) && infeasible == nil {
                    infeasible = "row \(lp.names.row(i)) has no variables and its bounds exclude zero"
                }
                continue
            }
            guard let scale = Self.integralScale(for: range.lazy.map { aT.values[$0] }) else {
                throw SolverError.unsupported(
                    "row \(lp.names.row(i)) has coefficients that no power of 10 up to 1e6 makes integral")
            }
            rowVars.removeAll(keepingCapacity: true)
            rowCoefs.removeAll(keepingCapacity: true)
            for p in range {
                guard let a = Self.scaledInteger(aT.values[p], scale: scale) else {
                    throw SolverError.unsupported("a coefficient of row \(lp.names.row(i)) is too large for exact integer arithmetic")
                }
                if a == 0 { continue }
                rowVars.append(aT.rowIndex[p])
                rowCoefs.append(a)
            }
            if rowVars.isEmpty {
                if (rl > feasibility || ru < -feasibility) && infeasible == nil {
                    infeasible = "row \(lp.names.row(i)) has no variables and its bounds exclude zero"
                }
                continue
            }
            // The activity is a multiple of the coefficients' common divisor: divide it out.
            // The row bounds are divided with it and then rounded inward, which is what makes
            // 2x + 2y ≥ 3 the stronger x + y ≥ 2, and a scaled clause a clause again.
            let divisor = Self.commonDivisor(rowCoefs)
            if divisor > 1 {
                for k in rowCoefs.indices { rowCoefs[k] /= divisor }
            }
            guard let bounds = activityBounds(rowVars, rowCoefs) else {
                throw SolverError.unsupported("the activity bounds of row \(lp.names.row(i)) do not fit in Int64")
            }
            // The activity is an integer, so fractional row bounds round inward, but for what
            // the rule for incumbents allows (`wholeSide`). `addLessEqual` drops a side that no
            // activity reaches and reports one that no activity satisfies. A NaN side fails
            // both comparisons.
            let largest = Self.largestMagnitude(aT.values, range)
            var upperSide = Int64.max
            if ru < .infinity {
                upperSide = Self.wholeSide(ru, scale: scale, largest: largest, divisor: divisor)
                addLessEqual(rowVars, rowCoefs, rhs: upperSide, bounds: bounds, row: i)
            }
            if rl > -.infinity {
                // Σ a·x ≥ L  ⇔  Σ (−a)·x ≤ −L, and −⌈L⌉ = ⌊−L⌋.
                let rhs = Self.wholeSide(-rl, scale: scale, largest: largest, divisor: divisor)
                addLessEqual(
                    rowVars, rowCoefs.map { -$0 }, rhs: rhs,
                    bounds: (-bounds.max, -bounds.min, bounds.maxTerm), row: i)
                // No whole activity between the two sides: found here, where it is one
                // comparison (`nothing_between_the_sides` in `verification/lean/WholeSides.lean`).
                // The search has to refute the two rows against each other, which it does not
                // do within 2 s for 2·Σ xᵢ = 41 over 40 binaries.
                if rhs > .min, upperSide < -rhs, infeasible == nil {
                    infeasible = "row \(lp.names.row(i)) has no whole activity between its sides"
                }
            }
        }

        // Objective, in the minimization form; the constant stays outside the integer row.
        var objectiveRow = -1
        var objectiveScale = 1.0
        var prefersUpper = [Bool](repeating: false, count: n)
        if lp.c.contains(where: { $0 != 0 }) {
            guard let scale = Self.integralScale(for: lp.c) else {
                throw SolverError.unsupported("the objective has coefficients that no power of 10 up to 1e6 makes integral")
            }
            var vars: [Int32] = []
            var coefs: [Int64] = []
            for j in 0..<n where lp.c[j] != 0 {
                guard let c = Self.scaledInteger(lp.c[j], scale: scale) else {
                    throw SolverError.unsupported("an objective coefficient is too large for exact integer arithmetic")
                }
                if c == 0 { continue }
                vars.append(Int32(j))
                coefs.append(c)
                prefersUpper[j] = c < 0
            }
            if !vars.isEmpty {
                // Dividing out the common divisor makes "objective ≤ z − 1" the smallest
                // improvement that exists, so the linear search takes no empty steps.
                let divisor = Self.commonDivisor(coefs)
                if divisor > 1 {
                    for k in coefs.indices { coefs[k] /= divisor }
                }
                guard let bounds = activityBounds(vars, coefs) else {
                    throw SolverError.unsupported("the range of the objective does not fit in Int64")
                }
                objectiveScale = scale / Double(divisor)
                objectiveRow = linRHS.count
                // No incumbent yet: the row starts out non-binding.
                store(vars, coefs, rhs: bounds.max, bounds: bounds)
            }
        }

        // Occurrence lists, split by coefficient sign.
        var posCount = [Int32](repeating: 0, count: n + 1)
        var negCount = [Int32](repeating: 0, count: n + 1)
        for t in linVar.indices {
            if linCoef[t] > 0 { posCount[Int(linVar[t]) + 1] += 1 } else { negCount[Int(linVar[t]) + 1] += 1 }
        }
        for j in 0..<n {
            posCount[j + 1] += posCount[j]
            negCount[j + 1] += negCount[j]
        }
        var occPosRow = [Int32](repeating: 0, count: Int(posCount[n]))
        var occPosCoef = [Int64](repeating: 0, count: Int(posCount[n]))
        var occNegRow = [Int32](repeating: 0, count: Int(negCount[n]))
        var occNegCoef = [Int64](repeating: 0, count: Int(negCount[n]))
        var nextPos = posCount
        var nextNeg = negCount
        for c in 0..<linRHS.count {
            for t in Int(linStart[c])..<Int(linStart[c + 1]) {
                let x = Int(linVar[t])
                if linCoef[t] > 0 {
                    let q = Int(nextPos[x])
                    nextPos[x] += 1
                    occPosRow[q] = Int32(c)
                    occPosCoef[q] = linCoef[t]
                } else {
                    let q = Int(nextNeg[x])
                    nextNeg[x] += 1
                    occNegRow[q] = Int32(c)
                    occNegCoef[q] = linCoef[t]
                }
            }
        }

        self.variableCount = n
        self.lower = lower
        self.upper = upper
        self.linStart = linStart
        self.linVar = linVar
        self.linCoef = linCoef
        self.linRHS = linRHS
        self.linMinActivity = linMinActivity
        self.linMaxTerm = linMaxTerm
        self.linTermMax = linTermMax
        self.objectiveRow = objectiveRow
        self.occPosStart = posCount
        self.occPosRow = occPosRow
        self.occPosCoef = occPosCoef
        self.occNegStart = negCount
        self.occNegRow = occNegRow
        self.occNegCoef = occNegCoef
        self.clauses = clauses
        self.rowHasLinearSide = rowHasLinearSide
        self.objectiveScale = objectiveScale
        self.objectiveConstant = lp.c0
        self.maximize = lp.sense == .maximize
        self.objectivePrefersUpper = prefersUpper
        self.infeasibleReason = infeasible
        let clauseLiterals = clauses.reduce(0) { $0 + $1.count }
        self.approximateBytes =
            n * (2 * MemoryLayout<Int64>.size + 1 + 2 * MemoryLayout<Int32>.size)
            + linVar.count * (2 * (MemoryLayout<Int32>.size + MemoryLayout<Int64>.size) + MemoryLayout<Int64>.size)
            + linRHS.count * (3 * MemoryLayout<Int64>.size + MemoryLayout<Int32>.size)
            + clauseLiterals * MemoryLayout<BoundLiteral>.stride + clauses.count * 32 + m
    }

    /// The integer objective `Σ cᵢxᵢ` of an assignment; 0 for a feasibility problem.
    func objectiveValue(of values: [Int64]) -> Int64 {
        guard objectiveRow >= 0 else { return 0 }
        var total: Int64 = 0
        for t in Int(linStart[objectiveRow])..<Int(linStart[objectiveRow + 1]) {
            total += linCoef[t] * values[Int(linVar[t])]
        }
        return total
    }

    /// Whether an assignment satisfies every constraint and clause of the model, the objective
    /// row excepted. Used by the tests and by debug assertions.
    func isSatisfied(by values: [Int64]) -> Bool {
        for j in 0..<variableCount where values[j] < lower[j] || values[j] > upper[j] { return false }
        for c in 0..<linRHS.count where c != objectiveRow {
            var activity: Int64 = 0
            for t in Int(linStart[c])..<Int(linStart[c + 1]) {
                activity += linCoef[t] * values[Int(linVar[t])]
            }
            if activity > linRHS[c] { return false }
        }
        for clause in clauses {
            let satisfied = clause.contains { literal in
                let v = values[Int(literal.variable)]
                return literal.isLower ? v >= literal.value : v <= literal.value
            }
            if !satisfied { return false }
        }
        return true
    }
}
