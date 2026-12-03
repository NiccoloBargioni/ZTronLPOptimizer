// The linear propagator (specification v0.2 §8.2): bound propagation over the rows of a
// compiled problem.
//
// The propagator owns working column bounds, the activities of every row over those bounds
// (`RowActivity`) and a first-in-first-out queue of the rows that are still to be examined.
// What puts a row on the queue: at the start every row is on it; later a row is queued when
// a bound of one of its columns is changed from outside the row, by the tightening of
// another row or by a caller that sets or fixes the column's bounds, and when its own
// tightening has left it more to find (`tighten(row:)` says when).

/// Bound propagation over the rows `rl ≤ Ax ≤ ru` of a compiled problem (§8.2).
///
/// It holds the problem, working bounds of every column, the minimum and the maximum activity
/// of every row over those bounds, the queue of the rows still to be examined, and the work
/// done so far.
///
/// A new propagator has the problem's own column bounds, those of an integer column rounded
/// inward to integers and those of a continuous column that cross by no more than rounding
/// made one fixed value, every row on the queue in ascending order, and no work done.
/// Nothing is tested when it is made, and no bound is refused. Finite bounds that cross by
/// more (`lower > upper`) are kept and are reported as infeasibility when the rows are
/// propagated. A NaN bound is kept too and is never reported: every comparison with it is
/// false, and in the row activities it acts as no bound at all.
///
/// Bounds are tightened by the rows (`tighten(row:)`, `propagate(workLimit:)`) and by the
/// caller (`setBounds(column:lower:upper:)`, `fix(column:value:)`); nothing loosens one.
///
/// A value type, `Sendable` by its stored properties, and deterministic: the same calls give
/// the same bounds, the same queue order and the same work count. A copy shares the storage
/// of the problem's matrix and copies the working arrays on the first write.
public struct LinearPropagator: Sendable {
    /// A first-in-first-out queue of rows that holds a row at most once.
    ///
    /// One flag per row says whether the row is on the queue. A row that is on it is not put
    /// on it again, so the queue never holds more rows than the problem has, and its storage
    /// is a ring with one slot per row, allocated once.
    public struct RowQueue: Sendable {
        /// The ring, one slot per row of the problem. The queued rows are `ring[head]`,
        /// `ring[head + 1]`, … — `count` of them, the indices taken modulo the ring's length.
        /// A slot outside that run holds a row that left the queue, or nothing of meaning.
        private var ring: [Int32]
        /// The slot of the row that leaves the queue next; 0 when the ring has no slot.
        private var head: Int
        /// Per row: whether the row is on the queue.
        private var isQueued: [Bool]
        /// The number of rows on the queue, between 0 and the number of rows of the problem.
        public private(set) var count: Int

        /// The queue of a problem with `rowCount` rows that holds every row, in ascending
        /// order: row 0 leaves first. Empty when `rowCount` is 0.
        ///
        /// - Precondition: `0 ≤ rowCount ≤ Int32.max` (what `SparseCSC.rows` guarantees).
        init(allOf rowCount: Int) {
            ring = (0..<rowCount).map { Int32($0) }
            head = 0
            isQueued = [Bool](repeating: true, count: rowCount)
            count = rowCount
        }

        /// True when no row is on the queue.
        public var isEmpty: Bool { count == 0 }

        /// Whether row `row` is on the queue. O(1).
        ///
        /// - Precondition: `row` is a row of the problem, `0 ≤ row < m`.
        public func contains(_ row: Int) -> Bool {
            isQueued[row]
        }

        /// The rows on the queue in the order they leave it, the next one first; empty for an
        /// empty queue. A new array on every call, O(`count`): for tests and diagnostics.
        public var rows: [Int] {
            var result: [Int] = []
            result.reserveCapacity(count)
            var slot = head
            for _ in 0..<count {
                result.append(Int(ring[slot]))
                slot += 1
                if slot == ring.count { slot = 0 }
            }
            return result
        }

        /// The row at the front of the queue, the one that leaves it next, without taking
        /// it off; `nil` when the queue is empty. O(1).
        public var first: Int? {
            count == 0 ? nil : Int(ring[head])
        }

        /// Puts `row` at the end of the queue, unless it is on the queue already: then
        /// nothing changes and the row keeps its place. Returns whether it was put on. O(1).
        ///
        /// The flag keeps every row on the queue at most once, so a row that is not on it
        /// finds a free slot: the one after the last queued row, round the end of the ring.
        ///
        /// - Precondition: `row` is a row of the problem, `0 ≤ row < m`. A problem without
        ///   rows has no row to give, so the ring of no slots is never written.
        @discardableResult
        mutating func enqueue(_ row: Int) -> Bool {
            if isQueued[row] { return false }
            // `head < ring.count` and `count < ring.count` here, so one subtraction wraps.
            var tail = head + count
            if tail >= ring.count { tail -= ring.count }
            ring[tail] = Int32(row)
            isQueued[row] = true
            count += 1
            return true
        }

        /// Takes the row at the front off the queue and returns it; `nil` when the queue is
        /// empty. The row may be put on again afterwards. O(1).
        mutating func dequeue() -> Int? {
            if count == 0 { return nil }
            let row = Int(ring[head])
            head += 1
            if head == ring.count { head = 0 }
            isQueued[row] = false
            count -= 1
            return row
        }
    }

    /// The problem whose rows are propagated. Its matrix, row bounds and integer columns are
    /// read. Its column bounds `xl`, `xu` are where `lower` and `upper` start (rounded inward
    /// for an integer column, a crossing by rounding taken out of a continuous one: see
    /// `init`); the problem itself is never changed.
    public let lp: CompiledLP
    /// The tolerances the propagator was made with (`Tolerances.default` unless given).
    public let tolerances: Tolerances
    /// Per column: whether it is an integer column. `lp.integerMask()`, built once from the
    /// sorted list `lp.integerColumns`, so that a column is asked in O(1).
    private let isInteger: [Bool]
    /// The working lower bound of every column, `lp.n` entries in the problem's own column
    /// space and units; `-.infinity` for a column with none. In a new propagator `lp.xl`,
    /// with the bound of an integer column rounded up to an integer (see `init`).
    public private(set) var lower: [Double]
    /// The working upper bound of every column, `lp.n` entries; `.infinity` for a column with
    /// none. In a new propagator `lp.xu`, with the bound of an integer column rounded down
    /// to an integer, and that of a continuous column set to the column's lower bound when
    /// it is below it by no more than rounding (see `init`).
    public private(set) var upper: [Double]
    /// The minimum and the maximum activity of every row of `lp.a` over `lower` and `upper`.
    /// An infinite side (`-∞` minimum, `+∞` maximum) means "unknown", not "unbounded": a
    /// contribution too large to be summed reads the same as an infinite one (`RowActivity`).
    public private(set) var activity: RowActivity
    /// The rows still to be examined, first in first out. Every row of the problem, in
    /// ascending order, in a new propagator — a row with no entries included.
    public private(set) var queue: RowQueue
    /// The work done so far, counted in matrix nonzeros visited (§8.2). 0 in a new
    /// propagator: building the activities, which costs O(nonzeros), is not counted.
    public private(set) var work: Int
    /// The first row of the problem whose own sides contradict each other
    /// (`sidesContradict`): no value lies between them, whatever the columns do. `nil` when
    /// there is none. The row sides never change, so it is looked for once, in `init`.
    private let contradictingRow: Int?
    /// The number of columns whose working bounds cross (`crosses`), kept current by
    /// `install`. While it is 0, which is the usual case, no column has to be looked at to
    /// know that none is empty.
    private var crossedColumns: Int
    /// The row whose tightening crossed a column, as `propagate(workLimit:)` reported it, so
    /// that a later call names the same row. `nil` while no tightening has crossed one. It
    /// is never taken back: nothing loosens a bound, so a column that is crossed stays
    /// crossed.
    private var crossingRow: Int?

    /// A propagator over the rows of `lp` that starts from the problem's own column bounds.
    ///
    /// `lower` and `upper` are copies of `lp.xl` and `lp.xu`, except for the integer
    /// columns and for a continuous column whose bounds cross by rounding, as said below;
    /// `activity` is measured over them as they then are, every row is on the queue
    /// (row 0 first) and `work` is 0. O(nonzeros + m + n).
    ///
    /// **Integer columns.** A finite bound of an integer column is rounded inward to an
    /// integer (rule 6 of §5.3) with the integrality tolerance of `tolerances`, in the
    /// column's units, by the rounding `accepted` uses: a lower bound `l` becomes
    /// `ceil(l − tolerance)` and an upper bound `u` becomes `floor(u + tolerance)`, so that
    /// a bound within the tolerance of an integer is that integer. [0.5, 3.0000000001]
    /// starts as [1, 3]. No integer value of the column is lost by it. When no integer lies
    /// between the bounds they cross, [3.2, 3.8] starts as [4, 3], and are left crossed for
    /// the propagation to report. From then on the working bounds of an integer column are
    /// integers, and a bound that rounds to zero is +0, never −0. A tolerance that is
    /// negative, NaN or infinite rounds nothing (`accepted` takes no integer bound with it
    /// either), and a bound whose rounding would not be finite is kept as given.
    ///
    /// **Rows.** The rows are looked at once for sides that contradict each other
    /// (`rl − ru` above the feasibility tolerance, or a side that is infinite the wrong
    /// way). Nothing is refused: the first such row is remembered, and
    /// `propagate(workLimit:)` reports it before any bound moves.
    ///
    /// **Continuous columns.** The bounds of a continuous column are kept bit for bit, with
    /// one exception: an upper bound that is below the column's lower bound by no more than
    /// τ·max(1, abs(lower)), in the column's units, τ being the feasibility tolerance of
    /// `tolerances`, is set to the lower bound. A crossing by rounding is a fixed column,
    /// here as in `tighten(row:)` and in `setBounds(column:lower:upper:)`, which judges the
    /// same bounds by the same helper, so that the two ways of giving bounds agree:
    /// [0.30000000000000004, 0.3] starts fixed at 0.30000000000000004. Bounds that cross by
    /// more are kept, [0.4, 0.3], for the propagation to report. With a τ that is NaN or
    /// negative no crossing is within it and nothing is set. An integer column is not
    /// treated this way: its bounds are rounded, and when they then cross they stay crossed.
    ///
    /// Every infinite or NaN bound is kept bit for bit. There is no precondition on the
    /// bounds and nothing is validated: infinite, crossing and NaN bounds are all accepted.
    /// A NaN bound is not reported by anything: `RowActivity` counts
    /// its contribution like an infinite one, so it acts as no bound on the row sides it
    /// enters, and a comparison of the column's bounds never sees it.
    ///
    /// - Parameters:
    ///   - lp: The problem. A problem with no rows gives an empty queue; one with no columns
    ///     gives empty bounds.
    ///   - tolerances: Kept as `tolerances` for the rules that use them.
    public init(_ lp: CompiledLP, tolerances: Tolerances = .default) {
        self.lp = lp
        self.tolerances = tolerances
        let integerMask = lp.integerMask()
        isInteger = integerMask
        var lower = lp.xl
        var upper = lp.xu
        let feasibility = tolerances.primalFeasibility
        for j in 0..<lp.n where integerMask[j] {
            lower[j] = Self.givenToAnIntegerColumn(lower[j], lowerSide: true, tolerance: tolerances.integrality)
            upper[j] = Self.givenToAnIntegerColumn(upper[j], lowerSide: false, tolerance: tolerances.integrality)
        }
        for j in 0..<lp.n where !integerMask[j] {
            // A crossing by rounding is a fixed column: the upper bound is set to the lower.
            // `settled` returns the bound it was given, bit for bit, in every other case.
            upper[j] = Self.settled(
                upper[j], replacing: .infinity, other: lower[j], lowerSide: false, rowCoefficient: nil,
                tolerance: feasibility)
        }
        self.lower = lower
        self.upper = upper
        activity = RowActivity(lp: lp, lower: lower, upper: upper)
        queue = RowQueue(allOf: lp.m)
        work = 0
        // Noted here, reported by `propagate(workLimit:)` before any bound moves.
        contradictingRow = (0..<lp.m).first {
            Self.sidesContradict(rl: lp.rl[$0], ru: lp.ru[$0], tolerance: feasibility)
        }
        var crossed = 0
        for j in 0..<lp.n where Self.crosses(lower: lower[j], upper: upper[j]) {
            crossed += 1
        }
        crossedColumns = crossed
        crossingRow = nil
    }

    // MARK: - Rule M1 for one entry

    /// The bounds that one row implies for one of its columns: rule M1 of §7.3 for one entry.
    ///
    /// Let `a` be the entry's coefficient, `x` its column, and `L′`, `U′` the minimum and the
    /// maximum activity of the row without that column, over the working bounds of the other
    /// columns. Every point that satisfies the row `rl ≤ a·x + rest ≤ ru` within those
    /// bounds has
    ///
    ///     rl − U′ ≤ a·x ≤ ru − L′.
    ///
    /// For `a > 0` the result is `((rl − U′)/a, (ru − L′)/a)`. For `a < 0` the division turns
    /// the inequalities round and the sides swap: `((ru − L′)/a, (rl − U′)/a)`.
    ///
    /// The result is what the row says and nothing more. It is not rounded for an integer
    /// column and not compared with the column's working bounds: it may be weaker than they
    /// are, and it may cross them. Nothing is changed: not the bounds, not the queue, not
    /// `work`.
    ///
    /// **No bound.** A side on which the row says nothing is `-.infinity` for `lower` and
    /// `.infinity` for `upper`. Each side of the result is a finite number or that infinity:
    /// never NaN, never `lower == .infinity`, never `upper == -.infinity`. A side has no
    /// bound when
    /// - the row side it comes from is infinite, whichever way, or NaN. A side that is
    ///   infinite the wrong way (`ru == -.infinity`, `rl == .infinity`) makes the row
    ///   infeasible, which is not for a bound to say: the propagation reports such a row by
    ///   a test of its own;
    /// - the residual activity it needs is infinite, which is `RowActivity`'s "unknown":
    ///   another column of the row has a counted contribution on that side (an infinite or
    ///   NaN bound, or a product above `RowActivity.largestSummedContribution`). The
    ///   column's own contribution never stands in the way: when it is the row's only
    ///   counted one, the residual is finite and the bound exists;
    /// - the coefficient is zero or NaN, or the quotient is too large for a double.
    ///
    /// **Accuracy.** Every step rounds outward, so that the result is never inside the bound
    /// it stands for. `L′` and `U′` are `RowActivity.minActivityBelow` and
    /// `maxActivityAbove`: the row's double-double sum less the entry's exact product,
    /// taken down for `L′` and up for `U′`, first to a double and then by the error
    /// allowance of the sum, which is what the double-double additions have themselves
    /// rounded away over the row's history. They are exact when that allowance is 0 and the
    /// residual is a double, however much the entry's own contribution dominates the row's
    /// sum. The two differences are rounded the same way, `ru − L′` toward +∞ and `rl − U′`
    /// toward −∞, and are exact when the exact difference is a double. The quotients are
    /// rounded to nearest, which costs no point with double coordinates: for a real number
    /// r, with RD(r) and RU(r) the doubles next below and next above it,
    /// {doubles ≤ r} = {doubles ≤ RD(r)} ⊆ {doubles ≤ RU(r)}, and the nearest double RN(r)
    /// is one of the two. A lower bound is the mirror image.
    ///
    /// So no point with double coordinates that satisfies the row within the other columns'
    /// bounds lies outside the result. The price is a bound that is weaker than the exact
    /// one by a few units in the last place of the residual over abs(a): next to nothing
    /// for a row of moderate activity, and visible for one whose activity is near 1e15.
    ///
    /// - Parameters:
    ///   - row: A row of the problem, `0 ≤ row < lp.m`.
    ///   - entry: The entry of the row as a position in the row-major form `lp.aT`: an index
    ///     into `lp.aT.rowIndex`, which holds the entry's column, and into `lp.aT.values`,
    ///     which holds its coefficient. Not a column index.
    /// - Precondition: `lp.aT.range(ofColumn: row).contains(entry)`.
    /// - Complexity: O(1).
    public func impliedBounds(row: Int, entry: Int) -> (lower: Double, upper: Double) {
        precondition(
            lp.aT.range(ofColumn: row).contains(entry),
            "LinearPropagator.impliedBounds: `entry` is not a position of the row in `lp.aT`")
        let column = Int(lp.aT.rowIndex[entry])
        let a = lp.aT.values[entry]
        // The residuals rounded outward: the nearest ones can lie inside by half an ulp, and
        // the bound would then cut off points that satisfy the row.
        let residualMinimum = activity.minActivityBelow(
            row, withoutEntry: a, lower: lower[column], upper: upper[column])
        let residualMaximum = activity.maxActivityAbove(
            row, withoutEntry: a, lower: lower[column], upper: upper[column])
        // rl − U′ ≤ a·x ≤ ru − L′, each difference rounded away from the other.
        let most = Self.difference(lp.ru[row], residualMinimum, roundedUp: true)
        let least = Self.difference(lp.rl[row], residualMaximum, roundedUp: false)
        // A NaN or zero coefficient takes the second branch, where every quotient is NaN or
        // infinite and so no bound.
        if a > 0 {
            return (Self.finite(least / a, or: -.infinity), Self.finite(most / a, or: .infinity))
        }
        return (Self.finite(most / a, or: -.infinity), Self.finite(least / a, or: .infinity))
    }

    // MARK: - Which bounds are taken

    /// The smallest improvement of an integer column's bound that is taken, as a fraction of
    /// `max(1, abs(old bound))`: relative to the bound it replaces, and absolute, in the
    /// column's units, for a bound of magnitude below 1 (§8.2).
    ///
    /// Why 1e-6: a rounded integer bound that improves on an integral old bound improves by
    /// a whole unit at least, so for old bounds below a million in magnitude every such
    /// improvement passes and only noise is refused. From a million on, a step of a
    /// millionth of the bound or less is refused (the test is strict and 1e-6·1e6 is exactly
    /// 1, so a one-unit step at a million already is), which keeps a propagation over a huge
    /// integer range from creeping along one unit at a time. An old bound that is not
    /// integral can be improved by less than a unit (2.5 to 2), and that passes too.
    public static let integerImprovement = 1e-6

    /// The smallest improvement of a continuous column's bound that is taken, as a fraction
    /// of `max(1, range)`, the range being `upper − lower` of the column's working bounds: a
    /// fraction of the range, and absolute, in the column's units, for a range below 1
    /// (rule M1 of §7.3, §8.2).
    ///
    /// Why 1e-3: it keeps the passes finite. Two rows that each take a fixed share of the
    /// other's slack would tighten a continuous bound for ever, by less each time; with this
    /// threshold a bound that is taken shrinks the range by a thousandth at least, so the
    /// sequence stops after a bounded number of steps and well before the improvements fall
    /// to the size of the feasibility tolerance.
    public static let continuousImprovement = 1e-3

    /// The smallest improvement of a continuous column's bound that is taken when the
    /// column's range is not finite, as a fraction of `max(1, abs(old bound))`: relative to
    /// the bound it replaces, and absolute, in the column's units, for a bound of magnitude
    /// below 1.
    ///
    /// A range that is infinite says that the other bound is missing, not that it is far:
    /// `continuousImprovement · ∞` would refuse every bound of a one-sided column. The
    /// bound's own magnitude is the only scale there is. Why 1e-3: the same share as
    /// `continuousImprovement`, for the same reason.
    public static let oneSidedImprovement = 1e-3

    /// The bound to put in place of `old`, or `nil` when `new` is not worth taking: the
    /// rule by which a row's implied bound replaces a working bound (§8.2; rule M1 of §7.3).
    ///
    /// `new` is a bound for one side of a column, as `impliedBounds(row:entry:)` gives it;
    /// `old` is the column's working bound on that side. Four things happen in this order.
    ///
    /// 1. **Rounding.** For an integer column `new` is rounded inward to an integer, with
    ///    the integrality tolerance of `tolerances`, in the column's units: a lower bound `l`
    ///    becomes `ceil(l − tolerance)` and an upper bound `u` becomes `floor(u + tolerance)`,
    ///    so that 2.9999999 as an upper bound is 3 and not 2. The sum `u + tolerance` is
    ///    rounded to nearest. From a magnitude of 2³³ on, where the doubles are further apart
    ///    than a tolerance of 1e-6, it can reach the next integer from a whole spacing away
    ///    instead of from within the tolerance (2³⁴ − 2⁻¹⁹ as an upper bound is taken as
    ///    2³⁴, 1.9e-6 past it): always outward, never inside, at the cost of one unit of
    ///    tightening at most. A value of magnitude 2⁵³ or more is an integer already and
    ///    comes back as it is. The rounded bound is what is compared with `old` and what is
    ///    returned. For a continuous column `new` is taken as it is.
    /// 2. **Becoming finite.** When `old` is the side's "no bound" (`-.infinity` for a lower
    ///    bound, `.infinity` for an upper one) the bound is taken, whatever its value.
    /// 3. **Reaching the other bound.** When the bound improves on `old` and the improvement
    ///    is at least `range`, the new bound reaches the column's other bound, which fixes
    ///    the column, or passes it, which empties the column. It is taken whatever the
    ///    thresholds of step 4 say: fixing a column and finding it empty are what
    ///    propagation is for, and neither can happen twice. The rule needs a `range` that is
    ///    finite and not negative. A range of 0 is a fixed column, and every bound that
    ///    improves on it at all passes the other bound and is taken. A negative range is a
    ///    column whose bounds have crossed already: there is no other bound left to reach,
    ///    the rule is off and step 4 decides, so that an empty column is not emptied again
    ///    and again by ever smaller steps.
    /// 4. **Improving.** Otherwise the bound is taken when it improves on `old` (is larger,
    ///    for a lower bound; smaller, for an upper one) by more than
    ///    - `integerImprovement · max(1, abs(old))` for an integer column;
    ///    - `continuousImprovement · max(1, range)` for a continuous column whose `range` is
    ///      finite. A range below 1 counts as 1, a negative one included;
    ///    - `oneSidedImprovement · max(1, abs(old))` for a continuous column whose `range`
    ///      is not finite: the other bound is missing or NaN, or the difference overflowed.
    ///
    ///    A bound that equals `old`, is worse, or is better by the threshold or less gives
    ///    `nil`.
    ///
    /// `nil` as well, and by intent, when
    /// - `new` is NaN or infinite, of either sign: "no bound" is nothing to take, and the
    ///   infinity of the wrong sign is no finding of this function;
    /// - `old` is NaN, or infinite the wrong way (`.infinity` for a lower bound,
    ///   `-.infinity` for an upper one): every comparison with it fails, and such a bound
    ///   is never replaced;
    /// - the integrality tolerance is negative, NaN or infinite, for an integer column: a
    ///   negative one would round past the bound and cut off the integer it stands on
    ///   (`floor(3 − 0.5)` is 2), and the others have no meaning.
    ///
    /// The column's other bound itself is not looked at, only `range`. A bound that is
    /// taken may cross it. `tighten(row:)` then decides which crossing it is: one by
    /// rounding, which fixes the column, or one for the propagation to report.
    ///
    /// - Parameters:
    ///   - new: The candidate bound, in the column's units.
    ///   - old: The working bound it would replace, on the same side.
    ///   - range: `upper − lower` of the column's working bounds; `.infinity` when either is
    ///     missing, negative when they have crossed. Read for step 3 on every column and
    ///     for the threshold of a continuous one.
    ///   - integer: Whether the column is an integer column.
    ///   - lowerSide: True for a lower bound, which improves upward; false for an upper
    ///     bound, which improves downward.
    /// - Returns: The bound to install, rounded for an integer column, or `nil`. Never a
    ///   value equal to `old`.
    public func accepted(new: Double, old: Double, range: Double, integer: Bool, lowerSide: Bool) -> Double? {
        guard new.isFinite else { return nil }
        var candidate = new
        if integer {
            guard
                let rounded = Self.roundedInward(new, lowerSide: lowerSide, tolerance: tolerances.integrality)
            else { return nil }
            candidate = rounded
        }
        // The side had no bound: it becomes finite.
        if old == (lowerSide ? -.infinity : .infinity) { return candidate }
        // NaN when `old` is NaN and −∞ when `old` is infinite the wrong way: every test below
        // is then false, and such a bound is never replaced.
        let improvement = lowerSide ? candidate - old : old - candidate
        // Reaches or passes the other bound. False for a range that is NaN, infinite or
        // negative.
        if improvement > 0 && range >= 0 && range.isFinite && improvement >= range { return candidate }
        let threshold: Double
        if integer {
            threshold = Self.integerImprovement * Swift.max(1, Swift.abs(old))
        } else if range.isFinite {
            threshold = Self.continuousImprovement * Swift.max(1, range)
        } else {
            threshold = Self.oneSidedImprovement * Swift.max(1, Swift.abs(old))
        }
        return improvement > threshold ? candidate : nil
    }

    // MARK: - Tightening by one row

    /// Tightens the working bounds of the columns of one row by what the row implies:
    /// `impliedBounds(row:entry:)`, then `accepted(new:old:range:integer:lowerSide:)` for
    /// each side, for every entry of the row in the order of the row-major form `lp.aT`,
    /// which is ascending column.
    ///
    /// **One entry.** The implied lower bound is offered first and the implied upper bound
    /// second, each against the column's working bound on that side and the range
    /// `upper − lower` of the column's bounds as they stand at that moment: the upper bound
    /// is offered against a lower bound that has just been raised. When the lower side was
    /// left as it was and the upper side then moved, the lower side is offered once more:
    /// the threshold of a continuous column and the rule for reaching the other bound both
    /// depend on the range, and the range has just become shorter. On `0.05 ≤ x ≤ 1` with x
    /// in [0, 100] the lower bound 0.05 is refused against a range of 100, the upper bound 1
    /// is taken, and 0.05 is then taken against a range of 1. (The upper side needs no
    /// second offer: it is offered after the lower one.)
    ///
    /// When either side moved, the column's bounds are set at once, both in one step,
    /// `activity` is updated from the bounds as they were, and every other row that the
    /// column enters is put on the queue; a row that is on it already keeps its place. A
    /// later entry of the row therefore sees the bounds and the activity that the earlier
    /// entries left. That is deterministic, and it cuts off nothing: each bound is implied
    /// by the row over working bounds that were valid when it was derived.
    ///
    /// **A crossing by rounding is a fixed column.** A row that holds with equality at
    /// fixed columns implies bounds that cross by rounding: `x + y = 0.3` with x fixed at 0.1
    /// and y at 0.2 implies x ≤ 0.09999999999999998. That is a fixed column, not an empty
    /// one. A bound of a continuous column that passes the column's other bound, as it
    /// stands at that moment, by no more than τ·max(1, abs(other)) in the column's units, or
    /// by no more than τ in the row's units (abs(a) × crossing ≤ τ, with `a` the entry's
    /// coefficient: the row then holds within τ at the fixed column), is set to the other
    /// bound instead, and never past the bound it replaces; when it was there already,
    /// nothing changes. τ is `tolerances.primalFeasibility`. A crossing beyond both is set
    /// as it is: the column is then empty, `lower > upper`, `activity` measures those bounds
    /// as they are, and saying that the problem is infeasible is the propagation's part,
    /// not this function's.
    ///
    /// An integer column's working bounds are integers, so its rounded bound crosses by a
    /// whole unit or not at all, and a whole unit is far inside τ·abs(other) from 1e7 on:
    /// the rounded bound cannot be judged by these measures. When it crosses, the bound is
    /// judged as it was before rounding, by the same two measures. Within them the column
    /// is fixed at its other bound, never past the bound it replaces: in
    /// `0.01·x ≤ 0.029999985` with x an integer in [3, 10] the bound 2.9999985 rounds to 2,
    /// and x = 3 misses the row by 1.5e-8, which the row's own test allows; x is fixed at 3,
    /// as a continuous x would be. Beyond them the rounded bound is set and the column is
    /// empty: `0.01·x ≤ 0.025` leaves [3, 2]. A rounded bound that does not cross is set
    /// as it is. The column's measure is the one a continuous column has, and from 1e7 on
    /// it covers a whole unit: x fixed at 2e7 with `x ≤ 2e7 − 1` stays fixed here, where
    /// x fixed at 100 with `x ≤ 99` is left [100, 99]. In that example the row itself is
    /// missed by a whole unit, and `propagate(workLimit:)`, which tests a row before it
    /// tightens it, reports the row.
    ///
    /// **When the row is queued for itself.** Over real numbers a row whose own sides do
    /// not contradict each other (`rl ≤ ru`) has nothing more to give once it was tightened:
    /// a bound that one side of the row has put on a column enters only the activity that
    /// the other side reads, and what that side then gives another column is never stronger
    /// than the bound the first one was derived from. (With `rl > ru` the two sides drive a
    /// column from both ends and each call can find more; `propagate(workLimit:)` reports
    /// such a row before it is ever tightened, when the sides differ by more than τ.) Two
    /// things break this, and for each the row is put on the queue again when its entries
    /// are done (a row that is on it keeps its place):
    /// - an integer bound that was taken strictly inside its unrounded implied value. The
    ///   rounding moved what the row's other columns are measured against: `3u + 2v = 10`
    ///   over integers in [0, 5] gives u ≤ 3 and v ≥ 1 in one call, u ≤ 2 and v ≥ 2 in a
    ///   second, and nothing in a third. A bound that is its implied value, or was rounded
    ///   outward to an integer within the tolerance, does not queue the row;
    /// - a changed column that the row holds twice, as two stored entries
    ///   (`SparseCSC.fromTriplets` sums such entries; a matrix built directly may hold
    ///   them). They are treated as two terms: for each entry the other one stays in the
    ///   residual over the column's bounds, so the bounds found are valid, weaker than those
    ///   of the summed coefficient, and the change moved what the other entry is measured
    ///   against.
    ///
    /// A row with `rl ≤ ru` that is not queued for itself changes nothing when it is
    /// tightened again before another row has changed one of its columns.
    ///
    /// Edge cases. A row with no entries changes nothing. A row with one entry gives its
    /// column `rl/a ≤ x ≤ ru/a` (turned round for `a < 0`). The row's own place on the queue
    /// is not taken: taking a row off the queue is the caller's.
    ///
    /// **Work.** `work` grows by the number of stored entries of the row, once per call and
    /// whatever was changed, and by the number of stored entries of the column for each
    /// entry whose column's bounds changed: the update of `activity` and the queueing walk
    /// that column once, whether one side moved or both. A bound that ends as no change
    /// counts nothing. A column that the row holds twice and changes through both entries
    /// is counted twice.
    ///
    /// - Parameter row: A row of the problem, `0 ≤ row < lp.m`.
    public mutating func tighten(row: Int) {
        let entries = lp.aT.range(ofColumn: row)
        work += entries.count
        var again = false
        for entry in entries {
            let column = Int(lp.aT.rowIndex[entry])
            let coefficient = lp.aT.values[entry]
            let implied = impliedBounds(row: row, entry: entry)
            let integer = isInteger[column]
            var newLower = lower[column]
            var newUpper = upper[column]
            var lowerMoved = false
            var upperMoved = false
            if let side = offered(
                implied.lower, old: newLower, other: newUpper, integer: integer, lowerSide: true,
                coefficient: coefficient)
            {
                newLower = side.bound
                lowerMoved = true
                if side.roundedInside { again = true }
            }
            if let side = offered(
                implied.upper, old: newUpper, other: newLower, integer: integer, lowerSide: false,
                coefficient: coefficient)
            {
                newUpper = side.bound
                upperMoved = true
                if side.roundedInside { again = true }
            }
            // The lower side was measured on a range that the upper bound has just shortened.
            if upperMoved && !lowerMoved,
                let side = offered(
                    implied.lower, old: newLower, other: newUpper, integer: integer, lowerSide: true,
                    coefficient: coefficient)
            {
                newLower = side.bound
                if side.roundedInside { again = true }
            }
            if !lowerMoved && !upperMoved { continue }
            install(column: column, lower: newLower, upper: newUpper)
            let columnEntries = lp.a.range(ofColumn: column)
            work += columnEntries.count
            var ownEntries = 0
            for p in columnEntries {
                let other = Int(lp.a.rowIndex[p])
                if other == row {
                    ownEntries += 1
                } else {
                    queue.enqueue(other)
                }
            }
            // The row holds the changed column twice: its other entry has more to find.
            if ownEntries > 1 { again = true }
        }
        if again { queue.enqueue(row) }
    }

    /// One side of one entry of a row, offered to the column: the bound to put on that side,
    /// or `nil` when the side stays as it is.
    ///
    /// `accepted` decides whether the implied bound is taken. A bound that is taken for a
    /// continuous column is then passed through `settled`, which sets a crossing by rounding
    /// to the other bound; when that lands on `old` the side stays as it is. An integer
    /// column's bound goes as `accepted` rounded it, unless the rounded bound passes the
    /// other bound: then the implied value, before rounding, is judged by `settled`
    /// instead. A crossing by rounding fixes the column at the other bound (or leaves the
    /// side as it is, when that is where it was); any other crossing sets the rounded bound.
    ///
    /// - Parameters:
    ///   - implied: What the row implies for this side (`impliedBounds`).
    ///   - old: The column's bound on this side.
    ///   - other: The column's bound on the other side, as it stands now.
    ///   - coefficient: The entry's coefficient, for the crossing in the row's units.
    /// - Returns: The bound, never equal to `old`, and whether it is an integer bound taken
    ///   strictly inside the implied value (above it on the lower side, below it on the
    ///   upper side), which is what queues the row for itself. A column fixed at its other
    ///   bound was not rounded inside.
    private func offered(
        _ implied: Double, old: Double, other: Double, integer: Bool, lowerSide: Bool, coefficient: Double
    ) -> (bound: Double, roundedInside: Bool)? {
        // `upper − lower`, written from this side.
        let range = lowerSide ? other - old : old - other
        guard let taken = accepted(new: implied, old: old, range: range, integer: integer, lowerSide: lowerSide)
        else { return nil }
        let tolerance = tolerances.primalFeasibility
        if integer {
            // False when `other` is NaN or missing: nothing is passed then.
            let passesOther = lowerSide ? taken > other : taken < other
            if passesOther
                && Self.crossesByRounding(
                    implied, other: other, lowerSide: lowerSide, rowCoefficient: coefficient, tolerance: tolerance)
            {
                let bound = Self.settled(
                    implied, replacing: old, other: other, lowerSide: lowerSide, rowCoefficient: coefficient,
                    tolerance: tolerance)
                return bound == old ? nil : (bound, false)
            }
            return (taken, lowerSide ? taken > implied : taken < implied)
        }
        let bound = Self.settled(
            taken, replacing: old, other: other, lowerSide: lowerSide, rowCoefficient: coefficient,
            tolerance: tolerance)
        return bound == old ? nil : (bound, false)
    }

    /// Whether a new bound for one side of a column passes the column's other bound by no
    /// more than rounding: a crossing that stands for a fixed column, not for an empty one.
    ///
    /// The crossing is `bound − other` for a lower bound and `other − bound` for an upper
    /// one, measured from the exact other bound (not from `old ± range`, which is rounded).
    /// It is a crossing by rounding when, with τ = `tolerance` (the feasibility tolerance),
    /// - it is at most τ·max(1, abs(other)), in the column's units, or
    /// - `rowCoefficient` is given and abs(rowCoefficient) × crossing is at most τ, in the
    ///   units of the row the bound was derived from: the row then holds within τ at the
    ///   other bound. A caller that has no row (a bound set from outside) gives `nil`, and
    ///   only the column's units are tested.
    ///
    /// False when `bound` does not pass `other`, when the crossing is larger than both
    /// measures, when `other` is NaN or infinite (a missing bound is not passed; one that
    /// is infinite the wrong way is passed by more than any tolerance), and when τ is NaN
    /// or negative.
    ///
    /// For an integer column `bound` is the value before rounding: the rounded one crosses
    /// by whole units, which τ·abs(other) reaches from 1e7 on whatever the row says.
    private static func crossesByRounding(
        _ bound: Double, other: Double, lowerSide: Bool, rowCoefficient: Double?, tolerance: Double
    ) -> Bool {
        let crossing = lowerSide ? bound - other : other - bound
        // False for a NaN crossing too: every comparison with NaN is.
        guard crossing > 0, crossing.isFinite else { return false }
        if crossing <= tolerance * Swift.max(1, Swift.abs(other)) { return true }
        // A NaN coefficient fails the test, as it should.
        if let a = rowCoefficient { return Swift.abs(a) * crossing <= tolerance }
        return false
    }

    /// A new bound for one side of a column with a crossing by rounding taken out: `bound`
    /// itself, unless it passes the column's other bound by no more than rounding
    /// (`crossesByRounding`); then the other bound, which fixes the column.
    ///
    /// In that case the result is `other`, but never past the bound it replaces: a column
    /// whose bounds have crossed already (`other` on the far side of `old`) keeps `old`, so
    /// that the clamp never loosens a bound. The caller treats a result equal to `old` as
    /// no change.
    ///
    /// The one place where a crossing is judged: `tighten(row:)` gives the entry's
    /// coefficient, and a caller that sets bounds from outside gives none.
    ///
    /// - Parameters:
    ///   - bound: The new bound, finite, an improvement on `old`. For an integer column,
    ///     the value before rounding.
    ///   - old: The bound it replaces, on the same side; may be that side's infinity.
    ///   - other: The column's bound on the other side, as it stands now.
    ///   - lowerSide: True when `bound` is a lower bound.
    ///   - rowCoefficient: The coefficient of the column in the row that implied `bound`,
    ///     or `nil` when there is no such row.
    ///   - tolerance: The feasibility tolerance τ, `tolerances.primalFeasibility`.
    private static func settled(
        _ bound: Double, replacing old: Double, other: Double, lowerSide: Bool, rowCoefficient: Double?,
        tolerance: Double
    ) -> Double {
        guard
            crossesByRounding(
                bound, other: other, lowerSide: lowerSide, rowCoefficient: rowCoefficient, tolerance: tolerance)
        else { return bound }
        return lowerSide ? Swift.max(other, old) : Swift.min(other, old)
    }

    /// Puts new working bounds on one column and keeps `activity` and the number of
    /// crossed columns current with them: the activity by an update from the bounds as they
    /// were (`RowActivity.update` trusts its `from`). The one place where a working bound
    /// changes. The queue is the caller's business.
    private mutating func install(column: Int, lower newLower: Double, upper newUpper: Double) {
        let old = (lower: lower[column], upper: upper[column])
        lower[column] = newLower
        upper[column] = newUpper
        activity.update(column: column, from: old, to: (newLower, newUpper))
        let wasCrossed = Self.crosses(lower: old.lower, upper: old.upper)
        let isCrossed = Self.crosses(lower: newLower, upper: newUpper)
        if isCrossed != wasCrossed { crossedColumns += isCrossed ? 1 : -1 }
    }

    /// Whether a column with these bounds has no value left: the bounds cross
    /// (`lower > upper`), or one of them is infinite the wrong way (`lower == .infinity`,
    /// `upper == -.infinity`), which `>` does not see when both are the same infinity.
    /// False when a bound is NaN, as every comparison with it is.
    private static func crosses(lower: Double, upper: Double) -> Bool {
        lower > upper || lower == .infinity || upper == -.infinity
    }

    /// Whether the two sides of a row `rl ≤ aᵀx ≤ ru` contradict each other, so that no
    /// activity satisfies the row within the feasibility tolerance `tolerance`, whatever
    /// the columns do: `rl − ru` is above the tolerance, or a side is infinite the wrong
    /// way (`ru == -.infinity`, `rl == .infinity`), which the difference does not show when
    /// both sides are the same infinity.
    ///
    /// False when a side is NaN (a NaN side is no side), and when the sides differ by the
    /// tolerance or less: such a row is left to the rule that fixes a column. False for
    /// every finite pair when the tolerance is NaN. A negative tolerance makes an equality
    /// row contradict itself, as it makes it fail the activity test.
    private static func sidesContradict(rl: Double, ru: Double, tolerance: Double) -> Bool {
        rl - ru > tolerance || ru == -.infinity || rl == .infinity
    }

    // MARK: - Propagation

    /// What `propagate(workLimit:)` found.
    public enum Result: Sendable, Equatable {
        /// The queue is empty and nothing was found wrong. No row has anything left to give
        /// under the rules of `tighten(row:)`: tightening any row once more changes no bound
        /// and queues nothing. That is shown for rows with `rl ≤ ru`; a row with `rl − ru`
        /// above the feasibility tolerance never gets here (it is `.infeasible`), and one
        /// whose sides differ the wrong way by the tolerance or less ends with a column
        /// fixed between them. It does not say that the problem has a solution: a row
        /// without an integer point can end here (`2x + 2y = −9` over integers).
        case consistent
        /// No point within the working bounds satisfies the problem (rows within the
        /// feasibility tolerance). `row` is the row that shows it:
        /// - a row whose own sides contradict each other, or whose activity range lies
        ///   outside its sides: that row;
        /// - a column whose bounds were crossed by the tightening of a row: that row, on
        ///   the call that crossed it and on every later call while a column is crossed;
        /// - a column whose bounds crossed before any tightening crossed one (the problem's
        ///   own bounds, the initializer's rounding of an integer column, a caller's
        ///   change): the first row stored for the lowest such column, and `nil` when that
        ///   column enters no row.
        case infeasible(row: Int?)
        /// The work limit was passed while rows were still queued. The bounds found so far
        /// are valid, the rows not yet examined are still on the queue, and another call
        /// goes on from there.
        case limit
    }

    /// Propagates the queued rows, first in first out, until the queue is empty, a row or a
    /// column shows that the working bounds hold no point, or the work limit is passed.
    ///
    /// Before the queue, and before any bound moves, two things that no row of the queue
    /// would show:
    /// 1. A row whose own sides contradict each other: `rl − ru > τ`, `ru == -.infinity` or
    ///    `rl == .infinity`. The activity tests below cannot see the first while the row's
    ///    columns have room (its activity range holds values above `rl` and values below
    ///    `ru`), nor the others when the activity is infinite as well. Tightened, such a
    ///    row drives a column from both ends until the crossing is small enough to pass for
    ///    rounding, and the column is fixed at a point that misses the row by the whole
    ///    contradiction. The lowest such row is reported; it was found by the initializer.
    ///    Sides that differ the wrong way by τ or less are left to that rule: the column is
    ///    fixed between them.
    /// 2. A column whose bounds cross already: `lower > upper`, `lower == .infinity` or
    ///    `upper == -.infinity`. The row named is the one whose tightening crossed a
    ///    column, when an earlier call reported one; else the first row of the lowest
    ///    crossed column (see `Result`).
    ///
    /// Then, for the row at the front of the queue, with τ = `tolerances.primalFeasibility`
    /// in the units of the row's activity:
    /// 1. **It is tested**, before it is tightened: it is infeasible when its minimum
    ///    activity over the working bounds is above `ru + τ`, or its maximum activity below
    ///    `rl − τ`. The row then stays at the front of the queue and nothing is changed, so
    ///    a later call reports it again. The activities are `RowActivity.minActivityBelow`
    ///    and `maxActivityAbove` of the whole row, rounded outward, so that the rounding of
    ///    the sums never fails a row that holds. An activity that is infinite ("unknown")
    ///    passes, a row side that is NaN is no side, and a side that is infinite the right
    ///    way is none either: every such comparison is false. So is every comparison when
    ///    τ is NaN, and no row is then found infeasible by its activity.
    /// 2. It is taken off the queue and **tightened** (`tighten(row:)`), which queues the
    ///    rows that have something new to look at.
    /// 3. When that left a column with crossing bounds, the row is reported, and kept, so
    ///    that later calls name it too. A crossing by rounding does not get here: `tighten`
    ///    sets it to a fixed column. Two tests keep that from hiding a row that fails by
    ///    more than τ: step 1, for a row that the bounds of its columns contradict, and the
    ///    test of the row's own sides before the queue, for a row that contradicts itself.
    ///
    /// **The limit.** `workLimit` is the work this call may do, in the units of `work`
    /// (matrix nonzeros visited), counted from the value `work` has when the call starts.
    /// Once the work of the call is above it and a row is still queued, the result is
    /// `.limit`; the row that passed it was finished first. A queue that empties on that
    /// very row gives `.consistent`: the answer is complete, whatever it cost. A call
    /// examines at least one row unless the limit is negative, so calling again after
    /// `.limit` always gets further, and ends at the same bounds, the same queue and the
    /// same `work` as one call without a limit (`Int.max`): the rows are examined in the
    /// same order.
    ///
    /// **Creeping.** Rows over integer columns with a missing bound can move a bound by one
    /// unit a pass without end: `2x + 2y = −9` with x ≤ 4 and y ≥ −2 has no integer point
    /// and no finite fixed point. The work limit ends that with `.limit`. Without one, the
    /// improvement threshold of an integer column does, a million units out (one unit is
    /// then no longer more than `integerImprovement · abs(bound)`), and the call ends
    /// `.consistent`. Neither is a conclusion about the row.
    ///
    /// After `.infeasible` the working bounds are as the propagation left them, valid but
    /// of no further use until the caller has taken back what led there.
    ///
    /// - Parameter workLimit: The work allowed for this call. 0 examines one row (more
    ///   while the rows have no entries); a negative limit examines none.
    /// - Returns: See `Result`. An empty queue gives `.consistent` at once, unless one of
    ///   the two tests before the queue fails.
    public mutating func propagate(workLimit: Int) -> Result {
        if let row = contradictingRow { return .infeasible(row: row) }
        if crossedColumns > 0 { return .infeasible(row: crossingRow ?? rowOfTheFirstCrossedColumn()) }
        let workAtStart = work
        let tolerance = tolerances.primalFeasibility
        while let row = queue.first {
            if work - workAtStart > workLimit { return .limit }
            // Tested first: what the row cannot satisfy must not be tightened away.
            if activity.minActivityBelow(row) > lp.ru[row] + tolerance
                || activity.maxActivityAbove(row) < lp.rl[row] - tolerance
            {
                return .infeasible(row: row)
            }
            _ = queue.dequeue()
            tighten(row: row)
            if crossedColumns > 0 {
                crossingRow = row
                return .infeasible(row: row)
            }
        }
        return .consistent
    }

    /// The row that stands for the lowest column whose bounds cross: the first row stored
    /// for that column in `lp.a`, or `nil` when the column has no entry (or no column
    /// crosses). O(n), and only asked when a column does cross.
    private func rowOfTheFirstCrossedColumn() -> Int? {
        for j in 0..<lp.n where Self.crosses(lower: lower[j], upper: upper[j]) {
            let entries = lp.a.range(ofColumn: j)
            return entries.isEmpty ? nil : Int(lp.a.rowIndex[entries.lowerBound])
        }
        return nil
    }

    // MARK: - Bounds given by the caller

    /// Intersects the working bounds of one column with bounds given by the caller: the
    /// lower bound becomes the larger of the working and the given lower bound, the upper
    /// bound the smaller of the two upper bounds. Nothing is loosened, and a given bound
    /// that is no tighter than the working one changes nothing on its side.
    ///
    /// **Integer columns.** A finite bound given to an integer column is rounded inward to
    /// an integer first, with the integrality tolerance of `tolerances` and by the rounding
    /// of the initializer: a lower bound `l` counts as `ceil(l − tolerance)`, an upper bound
    /// `u` as `floor(u + tolerance)`; 0.5 as a lower bound is 1, 2.9999999 is 3. As there, a
    /// tolerance that is negative, NaN or infinite rounds nothing. When no integer is left
    /// between the bounds they cross and are set as they are.
    ///
    /// **Continuous columns.** A given bound that passes the column's other bound by no
    /// more than τ·max(1, abs(other)), τ being the feasibility tolerance, is set to the other
    /// bound, never past the bound it replaces: a crossing by rounding is a fixed column
    /// (the rule and the helper of `tighten(row:)`; there is no row here, so only the
    /// column's units are tested). The lower bound is taken first, against the working upper
    /// bound, and the upper bound second, against the lower bound as it then stands:
    /// [0.30000000000000004, 0.3] given to a column in [0, 1] fixes it at
    /// 0.30000000000000004, where the initializer puts a column that has those bounds in
    /// the problem. A larger crossing is set as it is, [0.4, 0.3], and
    /// `propagate(workLimit:)` then reports the column: with its first row, or with `nil`
    /// when it enters no row.
    ///
    /// **When a bound changed**, one or both: `activity` is updated, every row the column
    /// enters is put on the queue, in the order the column stores them (a row that is on it
    /// already keeps its place), and the number of stored entries of the column is added to
    /// `work`, once. When neither changed, nothing else does: nothing is queued and no work
    /// is counted.
    ///
    /// **Infinite and NaN.** A given lower bound of `-.infinity` and a given upper bound of
    /// `.infinity` restrict nothing. A given bound that is NaN is no bound and is ignored: a
    /// comparison with it is false. A working bound that is NaN stays, for the same reason.
    /// A given lower bound of `.infinity`, or upper bound of `-.infinity`, is set: the
    /// column has no value left, and `propagate(workLimit:)` reports it.
    ///
    /// - Parameters:
    ///   - column: The column, `0 ≤ column < lp.n`.
    ///   - lower: A lower bound for the column, in the column's own units.
    ///   - upper: An upper bound for the column, in the column's own units. It may be below
    ///     `lower`: see above.
    /// - Precondition: `column` is a column of the problem.
    public mutating func setBounds(column: Int, lower givenLower: Double, upper givenUpper: Double) {
        let integer = isInteger[column]
        let oldLower = lower[column]
        let oldUpper = upper[column]
        let feasibility = tolerances.primalFeasibility
        var newLower = oldLower
        var newUpper = oldUpper
        var changed = false
        let offeredLower =
            integer
            ? Self.givenToAnIntegerColumn(givenLower, lowerSide: true, tolerance: tolerances.integrality)
            : givenLower
        // False when either is NaN: a NaN bound given is ignored, and one that is held stays.
        if offeredLower > oldLower {
            let bound =
                integer
                ? offeredLower
                : Self.settled(
                    offeredLower, replacing: oldLower, other: oldUpper, lowerSide: true, rowCoefficient: nil,
                    tolerance: feasibility)
            // `settled` gives the bound it replaces when the column was fixed there already.
            if bound != oldLower {
                newLower = bound
                changed = true
            }
        }
        let offeredUpper =
            integer
            ? Self.givenToAnIntegerColumn(givenUpper, lowerSide: false, tolerance: tolerances.integrality)
            : givenUpper
        if offeredUpper < oldUpper {
            let bound =
                integer
                ? offeredUpper
                : Self.settled(
                    offeredUpper, replacing: oldUpper, other: newLower, lowerSide: false, rowCoefficient: nil,
                    tolerance: feasibility)
            if bound != oldUpper {
                newUpper = bound
                changed = true
            }
        }
        if !changed { return }
        install(column: column, lower: newLower, upper: newUpper)
        let entries = lp.a.range(ofColumn: column)
        work += entries.count
        for p in entries {
            queue.enqueue(Int(lp.a.rowIndex[p]))
        }
    }

    /// Fixes one column at `value`, as far as its working bounds allow:
    /// `setBounds(column:lower:upper:)` with `value` on both sides, and like it an
    /// intersection with the working bounds, with the same queueing and the same count of
    /// work (the column's length, once, when a bound changed).
    ///
    /// A value inside the working bounds gives [value, value]. A continuous column given a
    /// value that is outside its bounds by no more than τ·max(1, abs(bound)) is fixed at the
    /// bound it passed. A value further outside leaves the column crossed, [5, 1] for 5 on a
    /// column in [0, 1], and so does a value of an integer column that is not within the
    /// integrality tolerance of an integer: 0.5 gives [1, 0]. `propagate(workLimit:)`
    /// reports a crossed column. A NaN value changes nothing; an infinite one leaves the
    /// column no value.
    ///
    /// - Parameters:
    ///   - column: The column, `0 ≤ column < lp.n`.
    ///   - value: The value, in the column's own units.
    /// - Precondition: `column` is a column of the problem.
    public mutating func fix(column: Int, value: Double) {
        setBounds(column: column, lower: value, upper: value)
    }

    /// Takes the row at the front off the queue, the row the propagation examines next, and
    /// returns it; `nil` when no row is queued.
    mutating func nextRow() -> Int? {
        queue.dequeue()
    }

    /// `x − y` rounded outward: to the nearest double that is not below the exact difference
    /// when `up`, not above it otherwise. The exact difference when that is a double.
    ///
    /// When `x`, `y` or their rounded difference is not finite the result is that
    /// difference as IEEE 754 gives it, `±∞` or NaN: the caller reads any of them as "no
    /// bound".
    private static func difference(_ x: Double, _ y: Double, roundedUp up: Bool) -> Double {
        let rounded = x - y
        if !rounded.isFinite { return rounded }
        // Knuth's two-sum of `x` and `−y`: `error` is the exact difference less `rounded`.
        let shifted = rounded - x
        let error = (x - (rounded - shifted)) + (-y - shifted)
        // Written so that an error that is NaN (an overflow inside the two-sum, at the very
        // top of the range) moves the result outward, which is the safe side.
        if up {
            return error <= 0 ? rounded : rounded.nextUp
        }
        return error >= 0 ? rounded : rounded.nextDown
    }

    /// `value` when it is finite, and `noBound` when it is infinite or NaN.
    private static func finite(_ value: Double, or noBound: Double) -> Double {
        value.isFinite ? value : noBound
    }

    /// A bound given for one side of an integer column, by the problem or by the caller, as
    /// the column takes it: a finite bound rounded inward to an integer (`roundedInward`
    /// with the integrality tolerance `tolerance`), and the bound as it was given when
    /// there is nothing to round (an infinite bound; a NaN one stays what it is) or the
    /// rounding gives nothing (a tolerance that is negative, NaN or infinite, or a result
    /// that would not be finite). The one way a given bound of an integer column is read:
    /// the initializer and `setBounds(column:lower:upper:)` both use it.
    private static func givenToAnIntegerColumn(_ bound: Double, lowerSide: Bool, tolerance: Double) -> Double {
        guard bound.isFinite, let rounded = roundedInward(bound, lowerSide: lowerSide, tolerance: tolerance)
        else { return bound }
        return rounded
    }

    /// A finite bound of an integer column rounded inward to an integer: `ceil(bound −
    /// tolerance)` for a lower bound and `floor(bound + tolerance)` for an upper one, so
    /// that a bound within `tolerance` of an integer is that integer (rule 6 of §5.3, in
    /// the column's units). The one rounding of the initializer and of `accepted`.
    ///
    /// A bound that rounds to zero is +0, never −0: `ceil(0 − tolerance)` is −0 in doubles,
    /// and a working bound of −0 would print and divide as a different number from the 0
    /// the caller gave.
    ///
    /// `nil` when the tolerance is negative, NaN or infinite (a negative one would round
    /// past the bound and cut off the integer it stands on, the others have no meaning), and
    /// when the result is not finite: the sum can overflow at the very top of the range.
    private static func roundedInward(_ bound: Double, lowerSide: Bool, tolerance: Double) -> Double? {
        // `>=` fails for a NaN tolerance as well as for a negative one.
        guard tolerance >= 0, tolerance.isFinite else { return nil }
        let rounded = lowerSide ? (bound - tolerance).rounded(.up) : (bound + tolerance).rounded(.down)
        if rounded == 0 { return 0 }
        return rounded.isFinite ? rounded : nil
    }
}
