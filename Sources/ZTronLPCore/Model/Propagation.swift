// The linear propagator (specification v0.2 §8.2): bound propagation over the rows of a
// compiled problem.
//
// The propagator owns working column bounds, the activities of every row over those bounds
// (`RowActivity`) and a first-in-first-out queue of the rows that are still to be examined.
// What puts a row on the queue: at the start every row is on it; later a row is queued when
// a bound of one of its columns is changed from outside the row, by the tightening of
// another row or by a caller that sets or fixes the column's bounds, and when its own
// tightening has left it more to find (`tighten(row:)` says when).
//
// It also keeps a trail (group PRP-02): every change of a column's bounds is noted with the
// bounds as they were, `mark()` gives the height of the trail, and `undo(to:)` takes the
// changes above a mark back: the bounds, the activities and the queue.
//
// It answers to the incumbent test of §4.1, `IncumbentRule.admits` (module
// ZTronLPBranchAndBound), as that test computes in doubles: no bound it sets excludes a point
// the test admits, and `.infeasible` says that the test admits none. Every implied bound and
// every verdict therefore carries the allowance of its row (`rowAllowance(row:atMinimum:without:)`),
// and every operation that derives a bound rounds outward.
//
// The lock counts of §8.2 (`CompiledLP.lockCounts()`) are in this file too.

/// Bound propagation over the rows `rl ≤ Ax ≤ ru` of a compiled problem (§8.2).
///
/// It holds the problem, working bounds of every column, the minimum and the maximum activity
/// of every row over those bounds, the queue of the rows still to be examined, and the work
/// done so far.
///
/// **What it promises.** It never excludes a point that the incumbent rule of §4.1 admits, the
/// rule as `IncumbentRule.admits` computes it in doubles: every column within
/// τ + r·abs(bound) of its bounds, every integer column integral, every row within
/// τ·u_i + r·Σ_j abs(a_ij·x_j) of its sides, a row's sums added term by term in column order.
/// τ is `tolerances.primalFeasibility`, r is `roundoff`, and u_i = min(1, the largest
/// abs(a_ij) over the row's stored entries) when that is above 0, else 1. A bound it sets
/// holds at every such point inside the bounds the caller has set, and `.infeasible` says that
/// there is none. Outside the promise: a point that meets a row's two sides only through terms
/// larger than the sides (the test of the sides protects a point only while
/// Σ_j abs(a_ij·x_j) ≤ abs(rl) + abs(ru)); a point at which a row's Σ_j abs(a_ij·x_j)
/// overflows (a row with an infinite coefficient is such a row wherever its column is not 0);
/// a column whose lower bound is +∞ or upper bound −∞ (the rule computes ∞ − ∞ there); a τ
/// that is NaN (the rule then admits every value of a column and, through a row, no point at
/// all).
///
/// A new propagator has the problem's own column bounds, those of an integer column read as
/// the rule reads them (`init`), every row on the queue in ascending order, and no work done.
/// The initializer asks every row once whether its sides contradict each other; it refuses
/// nothing. Bounds that cross are kept, for `propagate(workLimit:)` to judge. A NaN bound is
/// kept too and is never what is reported: every comparison with it is false, and in the row
/// activities it acts as no bound at all. Its column still counts as crossed when the other
/// bound is infinite the wrong way (lower +∞, or upper −∞).
///
/// Bounds are tightened by the rows (`tighten(row:)`, `propagate(workLimit:)`) and by the
/// caller (`setBounds(column:lower:upper:)`, `fix(column:value:)`); nothing but `undo(to:)`
/// loosens one, and nothing is clamped: a bound that passes the column's other bound is set
/// as it is. Every change is noted on the trail (`trail`, `mark()`), and `undo(to:)` takes
/// the changes above a mark back.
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

        /// Takes every row off the queue and clears its flag. O(count).
        mutating func removeAll() {
            while dequeue() != nil {}
        }
    }

    /// The incumbent rule's allowance for rounding (§4.1), relative to the magnitudes a value
    /// is computed from: 1e4 units in the last place of 1, 2.220446049250313e-12. The number
    /// `IncumbentRule.roundoff` has, written again here: that one lives in the module
    /// ZTronLPBranchAndBound, which this module does not see.
    public static let roundoff = CoreConstants.roundoff

    /// The problem whose rows are propagated. Its matrix, row bounds and integer columns are
    /// read. Its column bounds `xl`, `xu` are where `lower` and `upper` start (those of an
    /// integer column read as the rule reads them: see `init`); the problem itself is never
    /// changed.
    public let lp: CompiledLP
    /// The tolerances the propagator was made with (`Tolerances.default` unless given).
    public let tolerances: Tolerances
    /// Per column: whether it is an integer column. `lp.integerMask()`, built once from the
    /// sorted list `lp.integerColumns`, so that a column is asked in O(1).
    private let isInteger: [Bool]
    /// Per row: u_i, the row's unit in the incumbent rule, min(1, the largest abs(a_ij) over
    /// the row's stored entries) when that is above 0, else 1. A NaN coefficient is passed
    /// over, as the rule's `Swift.max` passes it over.
    private let rowUnits: [Double]
    /// The working lower bound of every column, `lp.n` entries in the problem's own column
    /// space and units; `-.infinity` for a column with none. In a new propagator `lp.xl`,
    /// with the bound of an integer column read as the rule reads it (see `init`).
    public private(set) var lower: [Double]
    /// The working upper bound of every column, `lp.n` entries; `.infinity` for a column with
    /// none. In a new propagator `lp.xu`, with the bound of an integer column read as the
    /// rule reads it (see `init`).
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
    /// (`sidesContradict`). `nil` when there is none. The row sides never change, so it is
    /// looked for once, in `init`.
    private let contradictingRow: Int?
    /// The number of columns that are crossed (`crosses`), kept current by `install`. While
    /// it is 0, which is the usual case, no column has to be looked at to know that none is
    /// crossed.
    private var crossedColumns: Int
    /// The row whose tightening crossed a column, as `propagate(workLimit:)` reported it, so
    /// that a later call names the same row. `nil` while no tightening has crossed one.
    /// Between two calls of `undo(to:)` it is never taken back: nothing else loosens a
    /// bound, so a column that is crossed stays crossed, but for a continuous one at the very
    /// edge of its room, where a bound moved by one place can lose a place of
    /// `lower − ρ(lower)`; `crossedColumns` follows that. `undo(to:)` forgets the row when no
    /// column is crossed after it.
    private var crossingRow: Int?
    /// The trail (§8.2; PRP-02.1): one entry for every change of a column's working bounds,
    /// in the order of the changes, with the column and both of its bounds as they were
    /// before the change. A change is one call of `install`: a tightening that moves both
    /// sides of a column is one entry, and so is a `fix`, so the height counts the changes
    /// and not the sides moved. A call that changes nothing leaves no entry.
    public private(set) var trail: [(column: Int32, lower: Double, upper: Double)] = []
    /// The queues that `mark()` found with rows on them, each with the height of the trail
    /// it was taken at: ascending in height, at most one a height. `undo(to:)` puts the one
    /// of its mark back.
    private var savedQueues: [(height: Int, rows: [Int])] = []
    /// The heights of the marks that can still be undone to, ascending and each once:
    /// `mark()` notes its height, `undo(to:)` takes only one of them and forgets those above
    /// it. A mark whose height the trail has been undone below is spent (the review of the
    /// group, finding 1, repaired 2026-12-22).
    private var liveMarks: [Int] = []
    /// What `activity` held for the rows of a changed column before the change (PRP-02.3):
    /// beside each entry of the trail, one saved row for each stored entry of its column, in
    /// the column's order. `undo(to:)` writes them back, the last first.
    private var savedActivities: [RowActivity.SavedRow] = []

    /// A propagator over the rows of `lp` that starts from the problem's own column bounds.
    ///
    /// `lower` and `upper` are copies of `lp.xl` and `lp.xu`, except for the finite bounds of
    /// the integer columns; `activity` is measured over them as they then are, every row is
    /// on the queue (row 0 first) and `work` is 0. O(nonzeros + m + n).
    ///
    /// **Integer columns.** A finite bound of an integer column is read as the incumbent rule
    /// reads it, so that no integer the rule admits is lost: a lower bound l becomes
    /// ceil(min(l − (τ + r·abs(l)), l − t)) and an upper bound u becomes
    /// floor(max(u + (τ + r·abs(u)), u + t)), each evaluated in doubles as written, the first
    /// term in the order of the rule's own column test. τ is `tolerances.primalFeasibility`,
    /// r is `roundoff`, and t is `tolerances.integrality` when 0 ≤ t < 0.5; for any other t
    /// the second term is left out. A result of 0 is +0, never −0. A lower result of −∞ and an
    /// upper result of +∞ are taken: at τ = +∞ the rule admits every value, and [5, 3] starts
    /// as [−∞, +∞]; at a finite τ the reading can overflow near the top of the range, and the
    /// rule's own test overflows with it (a bound of `Double.greatestFiniteMagnitude` is read as
    /// +∞ at the default τ). Any other result that is not finite (NaN, from a NaN τ; infinite the
    /// other way, from τ = −∞ or a τ so negative that the reading overflows, with t left out)
    /// keeps the bound as given, and so does a given bound that is not finite, NaN too. So the
    /// working bounds of an integer column are integers or infinite, unless τ is NaN, the given
    /// bound is NaN, or such a reading kept a bound. [0.5, 3.0000000001] starts
    /// as [1, 3]. With t ≥ 1e-6 and abs(b) below 4·10⁵ this is rule 6 of v0.1 §5.3, the
    /// rounding `accepted` uses; from abs(b) = (t − τ)/r on (about 4.05·10⁵ at t = 1e-6) the
    /// rule's τ + r·abs(b) is the wider, and from 4.5·10¹¹ it passes a whole unit, even for an
    /// integral bound. When no integer lies between the bounds they cross, [3.2, 3.8] starts
    /// as [4, 3], and are left crossed for `propagate(workLimit:)` to report.
    ///
    /// **Continuous columns.** Their bounds are kept bit for bit, crossed ones included:
    /// `propagate(workLimit:)` judges a crossing by the rule (`crosses`).
    ///
    /// **Rows.** Every row is asked once whether its sides contradict each other
    /// (`sidesContradict`). Nothing is refused: the first such row is remembered, and
    /// `propagate(workLimit:)` reports it before any bound moves.
    ///
    /// Every infinite or NaN bound is kept bit for bit. There is no precondition on the
    /// bounds and nothing is validated. A NaN bound is not reported by anything:
    /// `RowActivity` counts its contribution like an infinite one, so it acts as no bound on
    /// the row sides it enters, and a comparison of the column's bounds never sees it (its
    /// column is crossed only when the other bound is infinite the wrong way, `crosses`).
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
        let integrality = Self.usableIntegrality(tolerances.integrality)
        for j in 0..<lp.n where integerMask[j] {
            lower[j] = Self.readByTheRule(lower[j], lowerSide: true, feasibility: feasibility, integrality: integrality)
            upper[j] = Self.readByTheRule(upper[j], lowerSide: false, feasibility: feasibility, integrality: integrality)
        }
        self.lower = lower
        self.upper = upper
        activity = RowActivity(lp: lp, lower: lower, upper: upper)
        queue = RowQueue(allOf: lp.m)
        work = 0
        var units = [Double](repeating: 1, count: lp.m)
        for row in 0..<lp.m {
            var largest = 0.0
            for entry in lp.aT.range(ofColumn: row) {
                largest = Swift.max(largest, Swift.abs(lp.aT.values[entry]))
            }
            units[row] = largest > 0 ? Swift.min(1, largest) : 1
        }
        rowUnits = units
        // Noted here, reported by `propagate(workLimit:)` before any bound moves.
        contradictingRow = (0..<lp.m).first {
            Self.sidesContradict(rl: lp.rl[$0], ru: lp.ru[$0], unit: units[$0], tolerance: feasibility)
        }
        var crossed = 0
        for j in 0..<lp.n
        where Self.crosses(lower: lower[j], upper: upper[j], integer: integerMask[j], tolerance: feasibility) {
            crossed += 1
        }
        crossedColumns = crossed
        crossingRow = nil
    }

    // MARK: - The allowance of a row

    /// E, the allowance of one row (§8.2): how far the activity the incumbent rule computes
    /// at an admitted point can lie beyond the row's side, measured from the activity over
    /// the working bounds.
    ///
    /// Over the row's stored entries, with b_j the bound the activity in question uses for
    /// the entry's column (the minimum: the lower bound for a_ij > 0, the upper for a_ij < 0;
    /// the maximum: the other), n_i the number of the row's stored entries,
    /// γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up, and
    /// S = u_i + Σ abs(a_ij) over the entries of continuous columns for τ ≥ 0, S = u_i for
    /// τ < 0,
    ///
    ///     E = (1 ± (3r + γ_i))·τ·S + (3r + γ_i)·Σ abs(a_ij·b_j) + (n_i + 3)·2⁻¹⁰⁷⁴,
    ///
    /// the sign + for τ ≥ 0 and − for τ < 0 (τ·S + (3r + γ_i)·abs(τ)·S in factor form, which is
    /// −∞ at τ = −∞ where the sum would be NaN): the row's own tolerance τ·u_i, what the
    /// continuous columns may lie outside their bounds (τ + r·abs(b_j) each, for τ ≥ 0), the
    /// rounding the rule allows on the row (r·Σ abs(a_ij·x_j)) and on τ, the rounding of the
    /// rule's own sums in doubles (γ_i, below r up to about 2·10⁴ entries), and the underflow
    /// of the rule's products and of its r·Σ, up to 2⁻¹⁰⁷⁵ each, which no relative term covers
    /// (the absolute term: the row's n_i products, the slack's two and the entry's own).
    ///
    /// At τ = ±0 the τ part is 0, whatever S: the exact τ·S is 0, S being a sum of finite
    /// coefficients, and only the double S, overflowing (coefficients near 1e308), would make
    /// it 0·∞ = NaN. For τ < 0 a continuous column has no part in it: its room is
    /// max(0, τ + r·abs(b)), as in the crossing test (`crosses`), never the rule's negative
    /// τ + r·abs(b), which narrows a bound as given, while a bound that `tighten` or
    /// `setBounds` set holds at every admitted point the promise covers, which may lie on it,
    /// and the two are not told apart. Where τ + r·abs(b) is above 0 (a bound as given, abs(τ)
    /// below r·abs(b)), computed in doubles it is at most r·abs(b) rounded to the nearest
    /// double, and the rule's own b − room rounds by up to half an ulp of b more: about
    /// (r + 2⁻⁵³)·abs(b) in all, inside two of the three r of the magnitude term (one r is the
    /// rule's r·Σ, a second the room's r·abs(b), and the third takes the 2⁻⁵³·abs(b) of the
    /// rounding with room to spare).
    ///
    /// Every operation rounds E up (the factor 1 − 3r − γ_i down), the sums are taken in the
    /// row's order, and the absolute term is added last: where E is finite and above about
    /// 2⁻¹⁰⁰⁰ in magnitude it is less than one ulp of E, and the upward rounding moves E to the
    /// next double above its value without the term, at every τ. An entry whose coefficient
    /// is 0 has no term. A column held twice is two entries. τ is
    /// `tolerances.primalFeasibility`, r is `roundoff`, u_i the row's unit (see the type's
    /// documentation); n_i and u_i count every stored entry, the one left out included.
    ///
    /// **When E is not finite.** E is `+∞`, which gives no bound and fails no row, when a term
    /// is counted infinite (an infinite or NaN b_j, a coefficient that is not finite, an upward
    /// product that overflows), at τ = +∞, or when a step over finite values overflows at a
    /// finite τ: the magnitude sum Σ abs(a_ij·b_j) at any such τ, and at τ > 0 also S, the
    /// factor 1 + 3r + γ_i times τ (τ within a relative 3r + γ_i of the largest double), that
    /// product times S (τ = 1e200 with a coefficient of 1e150), and the τ part plus the
    /// magnitude part. (The factor 3r + γ_i times a finite magnitude sum cannot overflow: it is
    /// far below 1.) At τ = −∞ the τ part is −∞, and so is E unless a term is counted (`+∞`) or
    /// the magnitude sum overflows too (NaN; at τ = −∞ the rule admits no point of a problem
    /// with a row). A NaN τ is outside the promise: E is NaN, or `+∞` when a term is counted. An
    /// E that is NaN gives no bound and fails no row.
    ///
    /// - Parameters:
    ///   - row: A row of the problem, `0 ≤ row < lp.m`.
    ///   - atMinimum: True for the allowance of the minimum activity (the upper side's
    ///     test), false for that of the maximum (the lower side's).
    ///   - entry: An entry of the row, as a position in `lp.aT`, to leave out, which gives the
    ///     E′ of an implied bound of that entry's column; `nil` sums every entry, which gives
    ///     the E of the row test.
    /// - Precondition: `entry` is `nil` or `lp.aT.range(ofColumn: row).contains(entry)`.
    /// - Complexity: O(row length), one pass over the row's stored entries.
    public func rowAllowance(row: Int, atMinimum: Bool, without entry: Int?) -> Double {
        if let entry {
            precondition(
                lp.aT.range(ofColumn: row).contains(entry),
                "LinearPropagator.rowAllowance: `without` is not a position of the row in `lp.aT`")
        }
        return allowanceSums(row: row, without: entry).allowance(atMinimum: atMinimum)
    }

    /// 1 + 3r, 1 − 3r, 3r and 2r: exact in doubles (r is 625·2⁻⁴⁸).
    private static let onePlusThreeRoundoff = 1 + 3 * roundoff
    private static let oneMinusThreeRoundoff = 1 - 3 * roundoff
    private static let threeRoundoff = 3 * roundoff
    private static let twoRoundoff = 2 * roundoff

    /// γ_i for a row of `count` stored entries: (count + 3)·2⁻⁵³ / (1 − (count + 3)·2⁻⁵³),
    /// rounded up. The two operands are exact; the quotient is the one rounding.
    private static func gamma(storedEntries count: Int) -> Double {
        let share = Double(count + 3) * 0x1p-53
        return Rounded.quotient(share, 1 - share, up: true)
    }

    /// The sums an allowance is made of, for one row over the working bounds as they stood
    /// when the sums were taken, and the row's factors.
    ///
    /// The sums are kept upward: each is at least the exact sum of the terms it holds. A term
    /// put in is rounded up and added rounded up; a term taken out is rounded down and
    /// subtracted rounded up. A term that is not finite is counted instead of summed. An
    /// entry whose coefficient is 0 has no term; one whose coefficient is NaN or infinite has
    /// counted terms only, taken out as they were put in. A sum of finite terms can still
    /// overflow to `+∞` (coefficients or products near 1e308), and then stays there.
    private struct AllowanceSums {
        /// S: u_i + Σ abs(a_ij) over the entries of continuous columns whose coefficient is
        /// finite, for τ ≥ 0; u_i alone for τ < 0 (`continuousRoom` false). It can overflow
        /// to `+∞`; at τ = ±0 it is not used (`vanishingTolerance`).
        var continuous: Double
        /// Σ abs(a_ij·b_j) over the entries, b_j the bound of the minimum activity.
        var atMinimum: Double
        /// The number of entries whose term in `atMinimum` is not finite.
        var countedAtMinimum: Int
        /// Σ abs(a_ij·b_j) over the entries, b_j the bound of the maximum activity.
        var atMaximum: Double
        /// The number of entries whose term in `atMaximum` is not finite.
        var countedAtMaximum: Int
        /// Whether the continuous columns have a part in S: false for τ < 0, where their room
        /// is max(0, τ + r·abs(b)), held by the magnitude term (true for τ = −0 and for a NaN
        /// τ).
        let continuousRoom: Bool
        /// (1 + 3r + γ_i)·τ for τ ≥ 0 and (1 − 3r − γ_i)·τ for τ < 0, the factor rounded up or
        /// down and the product up; +∞ at τ = +∞ and where the product overflows at a finite
        /// τ > 0, −∞ at τ = −∞, NaN for a NaN τ, ±0 at τ = ±0.
        let tauFactor: Double
        /// Whether τ is +0 or −0. The τ part is then 0, whatever S: the exact τ·S is 0, S being
        /// a sum of finite coefficients, and only the double S, overflowing, would make
        /// `tauFactor`·S a 0·∞ = NaN. Where S is finite, E is the same double either way.
        let vanishingTolerance: Bool
        /// 3r + γ_i, rounded up.
        let magnitudeFactor: Double
        /// 2r + γ_i, rounded up: the widening of an implied bound's numerator.
        let widening: Double
        /// (n_i + 3)·2⁻¹⁰⁷⁴, exact: the term for the underflow of the rule's products, added
        /// last.
        let absolute: Double

        /// abs(a·b) rounded up (`up`) or down, or `nil` for a term that is not finite: a
        /// coefficient or bound that is infinite or NaN, or a product whose upward rounding
        /// overflows. Whether a term is finite depends on `a` and `b` alone, so that what is
        /// taken out is what was put in.
        static func term(_ a: Double, _ b: Double, up: Bool) -> Double? {
            guard a.isFinite, b.isFinite else { return nil }
            let above = Rounded.product(Swift.abs(a), Swift.abs(b), up: true)
            guard above.isFinite else { return nil }
            return up ? above : Rounded.product(Swift.abs(a), Swift.abs(b), up: false)
        }

        /// Puts in the terms of one entry, its coefficient `a` (not 0) over its column's
        /// bounds.
        mutating func add(_ a: Double, integer: Bool, lower: Double, upper: Double) {
            if continuousRoom && a.isFinite && !integer {
                continuous = Rounded.sum(continuous, Swift.abs(a), up: true)
            }
            if let term = Self.term(a, a > 0 ? lower : upper, up: true) {
                atMinimum = Rounded.sum(atMinimum, term, up: true)
            } else {
                countedAtMinimum += 1
            }
            if let term = Self.term(a, a > 0 ? upper : lower, up: true) {
                atMaximum = Rounded.sum(atMaximum, term, up: true)
            } else {
                countedAtMaximum += 1
            }
        }

        /// Moves the terms of one entry, its coefficient `a`, from the column's bounds `old`
        /// to `new`; a side whose bound did not change is not touched.
        mutating func replace(
            _ a: Double, from old: (lower: Double, upper: Double), to new: (lower: Double, upper: Double)
        ) {
            if a == 0 { return }
            let oldAtMinimum = a > 0 ? old.lower : old.upper
            let newAtMinimum = a > 0 ? new.lower : new.upper
            if oldAtMinimum != newAtMinimum {
                Self.move(a, from: oldAtMinimum, to: newAtMinimum, sum: &atMinimum, counted: &countedAtMinimum)
            }
            let oldAtMaximum = a > 0 ? old.upper : old.lower
            let newAtMaximum = a > 0 ? new.upper : new.lower
            if oldAtMaximum != newAtMaximum {
                Self.move(a, from: oldAtMaximum, to: newAtMaximum, sum: &atMaximum, counted: &countedAtMaximum)
            }
        }

        private static func move(_ a: Double, from old: Double, to new: Double, sum: inout Double, counted: inout Int) {
            if let term = term(a, old, up: false) {
                sum = Rounded.difference(sum, term, up: true)
            } else {
                counted -= 1
            }
            if let term = term(a, new, up: true) {
                sum = Rounded.sum(sum, term, up: true)
            } else {
                counted += 1
            }
        }

        /// E of the side asked for, over every entry the sums hold.
        func allowance(atMinimum minimumSide: Bool) -> Double {
            assembled(
                continuous: continuous, magnitude: minimumSide ? atMinimum : atMaximum,
                counted: minimumSide ? countedAtMinimum : countedAtMaximum)
        }

        /// E′ of the side asked for: the sums less the terms of one entry, its coefficient `a`
        /// over its column's bounds as the sums hold them (its share of S only where S holds
        /// one: a continuous column, a finite coefficient, τ ≥ 0). Each term taken out is
        /// rounded down and each difference up, so that E′ is at least its exact sum. `+∞`
        /// while another entry has a term that is not finite.
        func allowance(atMinimum minimumSide: Bool, less a: Double, integer: Bool, lower: Double, upper: Double)
            -> Double
        {
            var magnitude = minimumSide ? atMinimum : atMaximum
            var counted = minimumSide ? countedAtMinimum : countedAtMaximum
            var continuous = continuous
            if a != 0 {
                if let term = Self.term(a, (a > 0) == minimumSide ? lower : upper, up: false) {
                    magnitude = Rounded.difference(magnitude, term, up: true)
                } else {
                    counted -= 1
                }
                if continuousRoom && a.isFinite && !integer {
                    continuous = Rounded.difference(continuous, Swift.abs(a), up: true)
                }
            }
            return assembled(continuous: continuous, magnitude: magnitude, counted: counted)
        }

        /// The τ part tauFactor·S (0 at τ = ±0, whatever S) + magnitudeFactor·Σ, then the
        /// absolute term, each step rounded up; `+∞` while a term is counted.
        private func assembled(continuous: Double, magnitude: Double, counted: Int) -> Double {
            if counted > 0 { return .infinity }
            let tauPart = vanishingTolerance ? 0 : Rounded.product(tauFactor, continuous, up: true)
            let relative = Rounded.sum(tauPart, Rounded.product(magnitudeFactor, magnitude, up: true), up: true)
            return Rounded.sum(relative, absolute, up: true)
        }
    }

    /// The sums of an allowance before any entry is put in: the row's unit u_i and the factors
    /// of a row of `count` entries at the feasibility tolerance `tau`.
    private static func emptySums(unit: Double, storedEntries count: Int, tau: Double) -> AllowanceSums {
        let gamma = Self.gamma(storedEntries: count)
        // For τ < 0 the factor 1 − 3r − γ_i, rounded down, so that the negative product
        // rounds up; 1 + 3r + γ_i would make the negative τ more negative still.
        let factor =
            tau < 0
            ? Rounded.difference(oneMinusThreeRoundoff, gamma, up: false)
            : Rounded.sum(onePlusThreeRoundoff, gamma, up: true)
        return AllowanceSums(
            continuous: unit, atMinimum: 0, countedAtMinimum: 0, atMaximum: 0, countedAtMaximum: 0,
            continuousRoom: !(tau < 0), tauFactor: Rounded.product(factor, tau, up: true), vanishingTolerance: tau == 0,
            magnitudeFactor: Rounded.sum(threeRoundoff, gamma, up: true),
            widening: Rounded.sum(twoRoundoff, gamma, up: true),
            absolute: Double(count + 3) * Double.leastNonzeroMagnitude)
    }

    /// The sums of `row`'s allowance over the working bounds, every stored entry but
    /// `excluded`, in one pass in the row's order, and the row's factors (n_i and γ_i count
    /// every stored entry).
    private func allowanceSums(row: Int, without excluded: Int?) -> AllowanceSums {
        let entries = lp.aT.range(ofColumn: row)
        var sums = Self.emptySums(
            unit: rowUnits[row], storedEntries: entries.count, tau: tolerances.primalFeasibility)
        for entry in entries where entry != excluded {
            let a = lp.aT.values[entry]
            if a == 0 { continue }
            let column = Int(lp.aT.rowIndex[entry])
            sums.add(a, integer: isInteger[column], lower: lower[column], upper: upper[column])
        }
        return sums
    }

    // MARK: - Rule M1 for one entry

    /// The bounds that one row implies for one of its columns: rule M1 of §7.3 for one entry,
    /// with the row's allowance, so that no point the incumbent rule admits lies outside them.
    ///
    /// Let `a` be the entry's coefficient, `x` its column, `L′` and `U′` the minimum and the
    /// maximum activity of the row without that entry, over the working bounds of the other
    /// entries (a second entry of the same column stays in), and `E′min`, `E′max` the
    /// allowances of those two activities without the entry (`rowAllowance(row:atMinimum:without:)`).
    /// For `a > 0`
    ///
    ///     lower = (rl − E′max − U′)/a,     upper = (ru + E′min − L′)/a;
    ///
    /// for `a < 0` the sides swap: `lower = (ru + E′min − L′)/a`, `upper = (rl − E′max − U′)/a`.
    /// Before the division each numerator N is widened by (2r + γ_i)·abs(N), for the rule's
    /// r·abs(a·x) of the column's own term and for its sums.
    ///
    /// **Accuracy.** Every step rounds outward, the side toward −∞ for `lower` and toward +∞
    /// for `upper`: `L′` and `U′` are `RowActivity.minActivityBelow` and `maxActivityAbove`,
    /// rounded outward by the error the double-double sums have taken; the allowances are
    /// rounded up; each sum, difference, product and quotient after them is rounded away from
    /// the bound it stands for.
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
    ///   infeasible, which is not for a bound to say: `propagate(workLimit:)` reports such a
    ///   row by a test of its own;
    /// - the residual activity it needs is infinite, which is `RowActivity`'s "unknown":
    ///   another entry of the row has a counted contribution on that side. The entry's own
    ///   contribution never stands in the way: when it is the row's only counted one, the
    ///   residual is finite and the bound exists;
    /// - the allowance is not finite (`rowAllowance(row:atMinimum:without:)` says when): `+∞`
    ///   when another entry's bound on that side, or its coefficient, is infinite or NaN, at
    ///   τ = +∞, or when a sum or a product of finite values overflows at a finite τ; −∞ at
    ///   τ = −∞; NaN at τ = −∞ with a magnitude sum that overflows, or for a NaN τ. At τ = ±0
    ///   its τ part is 0 whatever S, so an S that overflows takes no bound away there;
    /// - the coefficient is 0, NaN or infinite: such an entry offers no bound on either side
    ///   (from an infinite one the quotient would be ±5e-324, and [0, 0] for an integer
    ///   column, a value at which the rule computes ∞·0 = NaN and rejects every point; such a
    ///   row is outside the promise already, its Σ abs(a_ij·x_j) overflowing wherever x_j ≠ 0);
    /// - the quotient is too large for a double.
    ///
    /// - Parameters:
    ///   - row: A row of the problem, `0 ≤ row < lp.m`.
    ///   - entry: The entry of the row as a position in the row-major form `lp.aT`: an index
    ///     into `lp.aT.rowIndex`, which holds the entry's column, and into `lp.aT.values`,
    ///     which holds its coefficient. Not a column index.
    /// - Precondition: `lp.aT.range(ofColumn: row).contains(entry)`.
    /// - Complexity: O(row length): the allowances take one pass over the row.
    ///   `tighten(row:)` takes them in O(1) per entry instead.
    public func impliedBounds(row: Int, entry: Int) -> (lower: Double, upper: Double) {
        precondition(
            lp.aT.range(ofColumn: row).contains(entry),
            "LinearPropagator.impliedBounds: `entry` is not a position of the row in `lp.aT`")
        let sums = allowanceSums(row: row, without: entry)
        return impliedBounds(
            row: row, column: Int(lp.aT.rowIndex[entry]), coefficient: lp.aT.values[entry],
            allowanceAtMinimum: sums.allowance(atMinimum: true), allowanceAtMaximum: sums.allowance(atMinimum: false),
            widening: sums.widening)
    }

    /// `impliedBounds(row:entry:)` with the allowances E′min, E′max and the widening factor
    /// 2r + γ_i given. O(1).
    private func impliedBounds(
        row: Int, column: Int, coefficient a: Double, allowanceAtMinimum: Double, allowanceAtMaximum: Double,
        widening: Double
    ) -> (lower: Double, upper: Double) {
        // A coefficient that is 0, NaN or infinite offers no bound.
        guard a.isFinite && a != 0 else { return (-.infinity, .infinity) }
        let residualMinimum = activity.minActivityBelow(
            row, withoutEntry: a, lower: lower[column], upper: upper[column])
        let residualMaximum = activity.maxActivityAbove(
            row, withoutEntry: a, lower: lower[column], upper: upper[column])
        // rl − E′max − U′ ≤ a·x ≤ ru + E′min − L′, each side rounded away from the other.
        var most = Rounded.difference(
            Rounded.sum(lp.ru[row], allowanceAtMinimum, up: true), residualMinimum, up: true)
        var least = Rounded.difference(
            Rounded.difference(lp.rl[row], allowanceAtMaximum, up: false), residualMaximum, up: false)
        if most.isFinite { most = Rounded.sum(most, Rounded.product(widening, Swift.abs(most), up: true), up: true) }
        if least.isFinite {
            least = Rounded.difference(least, Rounded.product(widening, Swift.abs(least), up: true), up: false)
        }
        if a > 0 {
            return (
                Self.finite(Rounded.quotient(least, a, up: false), or: -.infinity),
                Self.finite(Rounded.quotient(most, a, up: true), or: .infinity)
            )
        }
        return (
            Self.finite(Rounded.quotient(most, a, up: false), or: -.infinity),
            Self.finite(Rounded.quotient(least, a, up: true), or: .infinity)
        )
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
    public static let integerImprovement = CoreConstants.integerImprovement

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
    public static let continuousImprovement = CoreConstants.continuousImprovement

    /// The smallest improvement of a continuous column's bound that is taken when the
    /// column's range is not finite, as a fraction of `max(1, abs(old bound))`: relative to
    /// the bound it replaces, and absolute, in the column's units, for a bound of magnitude
    /// below 1.
    ///
    /// A range that is infinite says that the other bound is missing, not that it is far:
    /// `continuousImprovement · ∞` would refuse every bound of a one-sided column. The
    /// bound's own magnitude is the only scale there is. Why 1e-3: the same share as
    /// `continuousImprovement`, for the same reason.
    public static let oneSidedImprovement = CoreConstants.oneSidedImprovement

    /// The bound to put in place of `old`, or `nil` when `new` is not worth taking: the
    /// rule by which a row's implied bound replaces a working bound (§8.2; rule M1 of §7.3).
    ///
    /// `new` is a bound for one side of a column, as `impliedBounds(row:entry:)` gives it;
    /// `old` is the column's working bound on that side. Four things happen in this order.
    ///
    /// 1. **Rounding.** For an integer column `new` is rounded inward to an integer, with
    ///    the integrality tolerance t of `tolerances`, in the column's units: a lower bound
    ///    `l` becomes `ceil(l − t)` and an upper bound `u` becomes `floor(u + t)`, so that
    ///    2.9999999 as an upper bound is 3 and not 2 (rule 6 of v0.1 §5.3). The sum `u + t`
    ///    is rounded to nearest. From a magnitude of 2³³ on, where the doubles are further
    ///    apart than a tolerance of 1e-6, it can reach the next integer from a whole spacing
    ///    away instead of from within the tolerance (2³⁴ − 2⁻¹⁹ as an upper bound is taken as
    ///    2³⁴, 1.9e-6 past it): always outward, never inside, at the cost of one unit of
    ///    tightening at most. A value of magnitude 2⁵³ or more is an integer already and
    ///    comes back as it is. The rounded bound is what is compared with `old` and what is
    ///    returned. For a continuous column `new` is taken as it is.
    /// 2. **Becoming finite.** When `old` is the side's "no bound" (`-.infinity` for a lower
    ///    bound, `.infinity` for an upper one) the bound is taken, whatever its value.
    /// 3. **Reaching the other bound.** When the bound improves on `old` and the improvement
    ///    is at least `range`, the new bound reaches the column's other bound, which fixes
    ///    the column, or passes it. It is taken whatever the thresholds of step 4 say: fixing
    ///    a column and finding it empty are what propagation is for, and neither can happen
    ///    twice. The rule needs a `range` that is finite and not negative. A range of 0 is a
    ///    fixed column, and every bound that improves on it at all passes the other bound and
    ///    is taken. A negative range is a column whose bounds have passed each other already:
    ///    there is no other bound left to reach, the rule is off and step 4 decides, so that
    ///    such a column is not tightened again and again by ever smaller steps.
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
    /// - the integrality tolerance is negative, not finite, or 0.5 or more, for an integer
    ///   column: a negative one would round past the bound and cut off the integer it stands
    ///   on (`floor(3 − 0.5)` is 2), one of 0.5 or more can round outward past the next
    ///   integer and loosen the bound, and the others have no meaning.
    ///
    /// The column's other bound itself is not looked at, only `range`. A bound that is
    /// taken may pass it; `propagate(workLimit:)` judges the column (`crosses`).
    ///
    /// - Parameters:
    ///   - new: The candidate bound, in the column's units.
    ///   - old: The working bound it would replace, on the same side.
    ///   - range: `upper − lower` of the column's working bounds; `.infinity` when either is
    ///     missing, negative when they have passed each other. Read for step 3 on every
    ///     column and for the threshold of a continuous one.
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
    /// the implied bounds of `impliedBounds(row:entry:)`, then
    /// `accepted(new:old:range:integer:lowerSide:)` for each side, for every entry of the row
    /// in the order of the row-major form `lp.aT`, which is ascending column.
    ///
    /// **The allowances in O(1) per entry.** E′ is not summed afresh for each entry, which
    /// would make a call O(row length²). The call sums E's terms once at its start, upward,
    /// its infinite terms counted (`rowAllowance(row:atMinimum:without:)` with nothing left
    /// out); as it sets a column's bounds it takes the column's old terms out, rounded down,
    /// and puts its new ones in, rounded up, so that the sums are those of the bounds the
    /// activities use; and E′ of an entry is the sums less the entry's own terms, each term
    /// rounded down and the difference up, `+∞` while another entry has an infinite term. The
    /// τ part is 0 at τ = ±0, whatever the running S, as in the one-pass value.
    /// An entry whose coefficient is 0, NaN or infinite offers no bound
    /// (`impliedBounds(row:entry:)`); its terms, counted ones included, stay in the sums.
    ///
    /// **What the running sums cost** (PRP-01.4, D-M). E′ so taken is at least its exact sum,
    /// as the one-pass value is, but it keeps the rounding of the sums it subtracts from, every
    /// upward step after a dominant term (an entry at a bound like −10²⁰) keeping up to an ulp
    /// of it. Per side, E′ of an entry exceeds the one-pass value by at most
    ///
    ///     (3r + γ_i)·(n_i + 3k + 1 + j)·ulp(H) + max(τ, 0)·(1 + 3r + γ_i)·(n_i + 1)·ulp(S) + 5·ulp(P),
    ///
    /// the factors as E rounds them; H the largest value the magnitude sum of that side held in
    /// the call so far; k the bounds the call changed before the entry (each entry of the
    /// column counting); j ≤ k + 1 the terms taken out (the entry's own and the k old ones)
    /// whose products are nonzero and below 2⁻⁹⁶⁸; S the running u_i + Σ abs(a_ij) over the
    /// continuous entries; P the largest of abs(E′), abs(its τ part) and its magnitude part; an
    /// ulp never below 2⁻¹⁰⁷⁴.
    /// - The magnitude part counts the n_i − 1 upward additions of the start, two for each
    ///   replaced term and one for taking the entry's own out, each less than an ulp of H, and
    ///   what the k + 1 terms taken out leave (put in rounded up, taken out rounded down): up to
    ///   an ulp of H each, two for a nonzero product below 2⁻⁹⁶⁸, which `Rounded.product` steps
    ///   one place outward even when it is exact.
    /// - The τ part is for τ > 0 only (S′ = u_i on both paths for τ < 0, and the τ part is 0 at
    ///   τ = ±0): the n_i additions of S and the subtraction of abs(a_ik), each less than an ulp
    ///   of S.
    /// - The absolute part is E′'s own four upward roundings, which the one-pass value need not
    ///   take, each less than an ulp of P and up to 1.5 for a product below 2⁻⁹⁶⁸: on
    ///   `5e-324·x ≤ 0` with x in [1, 100] the magnitude sum keeps 2·2⁻¹⁰⁷⁴ where the one-pass
    ///   sum is 0, E′ is 2⁻¹⁰⁷⁴ more, and the upper bound is 14.000000000000002 against the
    ///   one-pass 13.000000000000002, a whole unit of x.
    ///
    /// A bound moves by the excess over abs(a_ik), widened by 2r + γ_i, and by the last places
    /// of its own numerator. With ulp(H) ≤ 2⁻⁵²·H the magnitude part passes τ·abs(a_ik) only
    /// where H is above τ·abs(a_ik)·2⁵²/((3r + γ_i)·(n_i + 3k + 1 + j)), for k = j = 0 and
    /// abs(a_ik) = 1 about 6.8·10¹⁹/(n_i + 1) at τ = 1e-7; the τ part only where
    /// (n_i + 1)·ulp(S) is above about abs(a_ik); and the absolute part only where P is above
    /// about 2⁵²·τ·abs(a_ik)/5, or where τ·abs(a_ik) is below about 5·2⁻¹⁰⁷⁴, whatever P.
    /// Where a running sum overflows at a τ above −∞ (S at τ > 0, with coefficients near 1e308;
    /// a magnitude sum of finite terms at any such τ), or where at τ > 0 sums some last places
    /// above the one-pass ones make the τ part, or E′ itself, overflow, E′ is `+∞` where the
    /// one-pass value may be finite: on `1e308·x0 + 1e308·x1 ≤ 1` with x0 in [0, ∞) and x1 in
    /// [0, 1e-300], x0 gets no bound at τ = 1e-7, where `impliedBounds(row:entry:)` gives
    /// 1.000000000011104e-07. At τ = −∞ such a magnitude sum makes E′ NaN, no bound either,
    /// where the one-pass value may be −∞ (the rule admits no point there). At τ ≤ 0 the
    /// overflow of S costs nothing: the τ part is 0 at τ = ±0 (on the same row x0 then gets
    /// 1.000000000004442e-308, the one-pass value), and S′ = u_i on both paths for τ < 0. It is
    /// a weakening, never a refusal; a double-double running sum would remove it, at a second
    /// word per sum.
    ///
    /// **One entry.** The implied lower bound is offered first and the implied upper bound
    /// second, each against the column's working bound on that side and the range
    /// `upper − lower` of the column's bounds as they stand at that moment: the upper bound
    /// is offered against a lower bound that has just been raised. When the lower side was
    /// left as it was and the upper side then moved, the lower side is offered once more:
    /// the threshold of a continuous column and the rule for reaching the other bound both
    /// depend on the range, and the range has just become shorter. On `0.05 ≤ x ≤ 1` with x
    /// in [0, 100] the lower bound 0.05 − 1e-7 is refused against a range of 100, the upper
    /// bound 1 + 1e-7 is taken, and the lower one is then taken against a range of about 1.
    /// (The upper side needs no second offer: it is offered after the lower one.)
    ///
    /// When either side moved, the column's bounds are set at once, both in one step,
    /// `activity` is updated from the bounds as they were, and every other row that the
    /// column enters is put on the queue; a row that is on it already keeps its place. A
    /// later entry of the row therefore sees the bounds and the activity that the earlier
    /// entries left. Each bound holds at every point the incumbent rule admits within the
    /// bounds it was derived over (see the type's promise), so none excludes such a point.
    ///
    /// **Nothing is clamped.** A bound that passes the column's other bound is set as it is,
    /// for `propagate(workLimit:)` to judge (`crosses`); no column is fixed for a crossing. A
    /// row that holds with equality at fixed columns no longer implies a crossing:
    /// `x + y = 0.3` with x fixed at 0.1 and y at 0.2 implies x ≤ 0.1000002, and nothing
    /// changes. On a column whose bounds have passed each other already a bound that is
    /// tighter is set and none is loosened. An integer bound that rounds to zero is +0.
    ///
    /// **When the row is queued for itself.** Over real numbers a row whose own sides do
    /// not contradict each other has nothing more to give once it was tightened: a bound
    /// that one side of the row has put on a column enters only the activity that the other
    /// side reads, and what that side then gives another column is never stronger than the
    /// bound the first one was derived from. Two things break this, and for each the row is
    /// put on the queue again when its entries are done (a row that is on it keeps its
    /// place):
    /// - an integer bound that was taken strictly inside its unrounded implied value, the
    ///   value with the allowance and the widening. The rounding moved what the row's other
    ///   columns are measured against: `3u + 2v = 10` over integers in [0, 5] gives u ≤ 3
    ///   and v ≥ 1 in one call, u ≤ 2 and v ≥ 2 in a second, and nothing in a third. As the
    ///   implied value carries the allowance, most integer bounds taken lie strictly inside
    ///   it, often for a second call that finds nothing; a bound rounded outward, to the
    ///   integer it is within the tolerance of, does not queue the row (`x ≤ 2.9999995` on an
    ///   integer x gives 3, outside its implied value 2.9999996);
    /// - a changed column that the row holds twice, as two stored entries
    ///   (`SparseCSC.fromTriplets` sums such entries; a matrix built directly may hold
    ///   them). They are treated as two terms: for each entry the other one stays in the
    ///   residual and in the allowance, over the column's bounds, so the bounds found are
    ///   valid, weaker than those of the summed coefficient, and the change moved what the
    ///   other entry is measured against.
    ///
    /// A row that is not queued for itself changes nothing when it is tightened again
    /// before another row has changed one of its columns, unless this call replaced a bound so
    /// large that its last places, which stay in the running sums for this call only ("What
    /// the running sums cost"), were worth more than a threshold: the next call starts from
    /// clean sums and can give more. Measured: on `0 ≤ x + y ≤ 5` with x in [−1e28, 1e28] and y in
    /// [1, 2] this call leaves x in [−16.6, 18.6] and the next one in [−2, 4]. Of 101,910 random
    /// models with bounds up to 1e9, or up to 1e20 in short rows, none did so. The bounds are
    /// valid either way.
    ///
    /// Edge cases. A row with no entries changes nothing. A row with one entry gives its
    /// column `(rl − E′)/a ≤ x ≤ (ru + E′)/a`, widened (turned round for `a < 0`). The row's
    /// own place on the queue is not taken: taking a row off the queue is the caller's.
    ///
    /// **Work.** `work` grows by the number of stored entries of the row, once per call and
    /// whatever was changed, and by the number of stored entries of the column for each
    /// entry whose column's bounds changed: the update of `activity`, of the sums and the
    /// queueing walk that column once, whether one side moved or both. A bound that ends as
    /// no change counts nothing. A column that the row holds twice and changes through both
    /// entries is counted twice.
    ///
    /// - Parameter row: A row of the problem, `0 ≤ row < lp.m`.
    /// - Complexity: O(row length + the lengths of the columns it changes).
    public mutating func tighten(row: Int) {
        let entries = lp.aT.range(ofColumn: row)
        work += entries.count
        if entries.isEmpty { return }
        var sums = allowanceSums(row: row, without: nil)
        var again = false
        for entry in entries {
            let column = Int(lp.aT.rowIndex[entry])
            let coefficient = lp.aT.values[entry]
            let integer = isInteger[column]
            let oldLower = lower[column]
            let oldUpper = upper[column]
            let implied = impliedBounds(
                row: row, column: column, coefficient: coefficient,
                allowanceAtMinimum: sums.allowance(
                    atMinimum: true, less: coefficient, integer: integer, lower: oldLower, upper: oldUpper),
                allowanceAtMaximum: sums.allowance(
                    atMinimum: false, less: coefficient, integer: integer, lower: oldLower, upper: oldUpper),
                widening: sums.widening)
            var newLower = oldLower
            var newUpper = oldUpper
            var lowerMoved = false
            var upperMoved = false
            if let side = offered(implied.lower, old: newLower, other: newUpper, integer: integer, lowerSide: true) {
                newLower = side.bound
                lowerMoved = true
                if side.roundedInside { again = true }
            }
            if let side = offered(implied.upper, old: newUpper, other: newLower, integer: integer, lowerSide: false) {
                newUpper = side.bound
                upperMoved = true
                if side.roundedInside { again = true }
            }
            // The lower side was measured on a range that the upper bound has just shortened.
            if upperMoved && !lowerMoved,
                let side = offered(implied.lower, old: newLower, other: newUpper, integer: integer, lowerSide: true)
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
                    sums.replace(lp.a.values[p], from: (oldLower, oldUpper), to: (newLower, newUpper))
                } else {
                    queue.enqueue(other)
                }
            }
            // The row holds the changed column twice: its other entry has more to find.
            if ownEntries > 1 { again = true }
        }
        if again { queue.enqueue(row) }
    }

    /// One side of one entry of a row, offered to the column: the bound `accepted` takes, or
    /// `nil` when the side stays as it is.
    ///
    /// - Parameters:
    ///   - implied: What the row implies for this side, with the allowance and the widening.
    ///   - old: The column's bound on this side.
    ///   - other: The column's bound on the other side, as it stands now.
    /// - Returns: The bound, never equal to `old`, and whether it is an integer bound taken
    ///   strictly inside the implied value (above it on the lower side, below it on the
    ///   upper side), which is what queues the row for itself.
    private func offered(
        _ implied: Double, old: Double, other: Double, integer: Bool, lowerSide: Bool
    ) -> (bound: Double, roundedInside: Bool)? {
        // `upper − lower`, written from this side.
        let range = lowerSide ? other - old : old - other
        guard let taken = accepted(new: implied, old: old, range: range, integer: integer, lowerSide: lowerSide)
        else { return nil }
        return (taken, integer && (lowerSide ? taken > implied : taken < implied))
    }

    /// Puts new working bounds on one column and keeps `activity` and the number of
    /// crossed columns current with them: the activity by an update from the bounds as they
    /// were (`RowActivity.update` trusts its `from`). The one place where a working bound
    /// is tightened. The bounds as they were go on the trail first, and beside them what
    /// `activity` holds for each row of the column, for `undo(to:)` to write back. The queue
    /// is the caller's business.
    private mutating func install(column: Int, lower newLower: Double, upper newUpper: Double) {
        let old = (lower: lower[column], upper: upper[column])
        trail.append((Int32(column), old.lower, old.upper))
        for p in lp.a.range(ofColumn: column) {
            savedActivities.append(activity.saved(row: Int(lp.a.rowIndex[p])))
        }
        write(column: column, lower: newLower, upper: newUpper)
        activity.update(column: column, from: old, to: (newLower, newUpper))
    }

    /// Writes the working bounds of one column and keeps the number of crossed columns
    /// current: the one place that does (PRP-01.5), for a tightening and for an undo alike.
    /// The activity and the trail are the caller's business.
    private mutating func write(column: Int, lower newLower: Double, upper newUpper: Double) {
        let old = (lower: lower[column], upper: upper[column])
        lower[column] = newLower
        upper[column] = newUpper
        let integer = isInteger[column]
        let feasibility = tolerances.primalFeasibility
        let wasCrossed = Self.crosses(lower: old.lower, upper: old.upper, integer: integer, tolerance: feasibility)
        let isCrossed = Self.crosses(lower: newLower, upper: newUpper, integer: integer, tolerance: feasibility)
        if isCrossed != wasCrossed { crossedColumns += isCrossed ? 1 : -1 }
    }

    /// Whether a column with these bounds is crossed: no value of it is admitted by the
    /// incumbent rule within them. For a continuous column `lower − ρ(lower) > upper + ρ(upper)`,
    /// with the room ρ(b) = τ + r·abs(b) evaluated in doubles and taken as 0 when it is below
    /// 0 (a NaN kept), the whole evaluated in doubles in that order: the rule's two bound
    /// tests, their room never below 0. A negative τ narrows only the bounds as given, and a
    /// bound that `tighten` or `setBounds` set holds at every admitted point the promise
    /// covers, which may lie on it: with the rule's own room, `x ≤ 1` on [0, 10] at τ = −0.5
    /// would be reported crossed once `tighten` set x ≤ 0.5000000000055518, although x = 0.5
    /// is admitted. So at τ < 0 the test can pass bounds that admit no point (given [0, 0.8]
    /// at τ = −0.5), which `.consistent` does not claim. This room, like E's τ part at τ < 0,
    /// weakens each evaluation only: at the same working bounds no test is tighter for it; the
    /// end state of `propagate(workLimit:)` can still differ either way, through the
    /// thresholds of `tighten(row:)`, which no admitted point notices. For τ ≥ 0 the room is
    /// the rule's own. For an integer column `lower > upper`: sound whatever its bounds are,
    /// as it never reports a region that holds an integer (they are integers or infinite when
    /// the initializer, `accepted` or `setBounds` rounded them, but not after `setBounds` with
    /// an unusable integrality tolerance, nor after the initializer at a NaN τ, with a NaN
    /// bound given, or with a reading kept as given). For
    /// either a bound infinite the wrong way, `lower == .infinity` or `upper == -.infinity`,
    /// which neither comparison sees when both bounds are the same infinity. A continuous
    /// column whose bounds pass each other by less is not crossed and is used as it stands.
    /// The test for a bound infinite the wrong way comes first, so the column is crossed when
    /// its other bound is NaN too (lower NaN with upper −∞, upper NaN with lower +∞). Otherwise
    /// false when a bound is NaN, as every comparison with it is, and for every continuous
    /// column with finite bounds when τ is NaN.
    /// `tolerance` is τ, `tolerances.primalFeasibility`; r is `roundoff`.
    private static func crosses(lower: Double, upper: Double, integer: Bool, tolerance: Double) -> Bool {
        if lower == .infinity || upper == -.infinity { return true }
        if integer { return lower > upper }
        let below = tolerance + roundoff * Swift.abs(lower)
        let above = tolerance + roundoff * Swift.abs(upper)
        return lower - (below < 0 ? 0 : below) > upper + (above < 0 ? 0 : above)
    }

    /// Whether the two sides of a row `rl ≤ aᵀx ≤ ru` contradict each other, so that the
    /// incumbent rule admits no activity between them, whatever the columns do: a side is
    /// infinite the wrong way (`ru == -.infinity`, `rl == .infinity`), or
    ///
    ///     rl − ru > 2·τ·u_i + 2r·(abs(rl) + abs(ru)) + 2·ulp(max(abs(rl), abs(ru))),
    ///
    /// evaluated in doubles from left to right: the rule's slack τ·u_i + r·Σ abs(a_ij·x_j) on
    /// each side, with Σ abs(a_ij·x_j) ≤ abs(rl) + abs(ru), and the rounding of the rule's own
    /// `rl − slack` and `ru + slack`. A point whose Σ abs(a_ij·x_j) is larger than
    /// abs(rl) + abs(ru) has a larger slack and is not protected by this test (§8.2: outside
    /// the promise). `unit` is u_i, `tolerance` is τ.
    ///
    /// False when a side is NaN (a NaN side is no side), for sides that are infinite the
    /// right way, and for every finite pair when τ is NaN.
    private static func sidesContradict(rl: Double, ru: Double, unit: Double, tolerance: Double) -> Bool {
        if ru == -.infinity || rl == .infinity { return true }
        return rl - ru
            > 2 * tolerance * unit + 2 * roundoff * (Swift.abs(rl) + Swift.abs(ru))
            + 2 * Swift.max(Swift.abs(rl), Swift.abs(ru)).ulp
    }

    // MARK: - Propagation

    /// What `propagate(workLimit:)` found.
    public enum Result: Sendable, Equatable {
        /// The queue is empty and nothing was found wrong. No row has anything left to give
        /// under the rules of `tighten(row:)`: tightening any row once more changes no bound
        /// and queues nothing (but for what its last paragraph on queuing says of a bound so
        /// large that its rounding was worth more than a threshold). It does not say that the problem has a point the incumbent rule
        /// admits: a row without an integer point can end here (`2x + 2y = −9` over integers).
        case consistent
        /// The incumbent rule admits no point within the working bounds (§8.2; the exceptions
        /// the promise names aside). `row` is the row that shows it:
        /// - a row whose own sides contradict each other: the lowest such row, before
        ///   anything else;
        /// - a row whose activity range lies beyond its sides by more than its allowance:
        ///   that row;
        /// - a column crossed by the tightening of a row: that row, on the call that crossed
        ///   it and on every later call while a column is crossed;
        /// - a column crossed before any tightening crossed one (the problem's own bounds,
        ///   the initializer's reading of an integer column, a caller's change): the first
        ///   row stored for the lowest such column, and `nil` when that column enters no row.
        case infeasible(row: Int?)
        /// The work limit was passed while rows were still queued. The bounds found so far
        /// are valid, the rows not yet examined are still on the queue, and another call
        /// goes on from there.
        case limit
    }

    /// Propagates the queued rows, first in first out, until the queue is empty, a row or a
    /// column shows that the incumbent rule admits no point within the working bounds, or
    /// the work limit is passed.
    ///
    /// Before the queue, and before any bound moves, two things that no row of the queue
    /// would show:
    /// 1. A row whose own sides contradict each other (`sidesContradict`): the activity
    ///    tests below cannot see `rl > ru` while the row's columns have room (its activity
    ///    range holds values above `rl` and values below `ru`), nor a side infinite the wrong
    ///    way when the activity is infinite as well. The lowest such row is reported; it was
    ///    found by the initializer.
    /// 2. A column that is crossed (`crosses`). The row named is the one whose tightening
    ///    crossed a column, when an earlier call reported one; else the first row of the
    ///    lowest crossed column (see `Result`).
    ///
    /// Then, for the row at the front of the queue:
    /// 1. **It is tested**, before it is tightened: it is infeasible when its minimum
    ///    activity over the working bounds is above `ru + E` rounded up or its maximum activity
    ///    below `rl − E` rounded down, E the allowance of that activity over all the row's
    ///    stored entries (`rowAllowance(row:atMinimum:without:)`); that rounding keeps
    ///    `.infeasible` sound. The row then stays at the front of the queue and nothing is
    ///    changed, so a later call reports it again. The activities are
    ///    `RowActivity.minActivityBelow` and `maxActivityAbove` of the whole row, rounded
    ///    outward, so that the rounding of the sums never fails a row that holds. An activity
    ///    that is infinite ("unknown") passes, a row side that is NaN is no side, and a side
    ///    that is infinite the right way is none either. An allowance of `+∞` fails no row,
    ///    and neither does one that is NaN (a NaN τ, or τ = −∞ with a magnitude sum that
    ///    overflows; `rowAllowance(row:atMinimum:without:)` lists the corners). At τ = ±0 E's
    ///    τ part is 0 whatever S, so a row whose S overflows is still tested there.
    /// 2. It is taken off the queue and **tightened** (`tighten(row:)`), which queues the
    ///    rows that have something new to look at.
    /// 3. When that left a column crossed, the row is reported, and kept, so that later calls
    ///    name it too.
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
        while let row = queue.first {
            if work - workAtStart > workLimit { return .limit }
            // Tested first: what the row cannot satisfy must not be tightened away.
            if rowFails(row) { return .infeasible(row: row) }
            _ = queue.dequeue()
            tighten(row: row)
            if crossedColumns > 0 {
                crossingRow = row
                return .infeasible(row: row)
            }
        }
        // Every row has now been looked at with the bounds of this height of the trail, so a
        // queue that `mark()` saved at this height holds nothing an undo would have to bring
        // back.
        if savedQueues.last?.height == trail.count { savedQueues.removeLast() }
        return .consistent
    }

    /// The row test of `propagate(workLimit:)`: whether the minimum activity of `row`,
    /// rounded down, is above `ru + E` rounded up, or its maximum, rounded up, below `rl − E`
    /// rounded down (which keeps `.infeasible` sound), E the allowance of that activity over
    /// every stored entry; an E that is NaN decides nothing. O(row length), and nothing is
    /// summed when no side can fail (both activities infinite, or the sides that face them).
    private func rowFails(_ row: Int) -> Bool {
        let minimum = activity.minActivityBelow(row)
        let maximum = activity.maxActivityAbove(row)
        // False for a NaN side: a NaN side is no side.
        let testsMinimum = minimum > -.infinity && lp.ru[row] < .infinity
        let testsMaximum = maximum < .infinity && lp.rl[row] > -.infinity
        if !testsMinimum && !testsMaximum { return false }
        let sums = allowanceSums(row: row, without: nil)
        if testsMinimum && minimum > Rounded.sum(lp.ru[row], sums.allowance(atMinimum: true), up: true) {
            return true
        }
        return testsMaximum
            && maximum < Rounded.difference(lp.rl[row], sums.allowance(atMinimum: false), up: false)
    }

    /// The row that stands for the lowest crossed column (`crosses`): the first row stored
    /// for that column in `lp.a`, or `nil` when the column has no entry (or no column is
    /// crossed). O(n), and only asked when a column is crossed.
    private func rowOfTheFirstCrossedColumn() -> Int? {
        let feasibility = tolerances.primalFeasibility
        for j in 0..<lp.n
        where Self.crosses(lower: lower[j], upper: upper[j], integer: isInteger[j], tolerance: feasibility) {
            let entries = lp.a.range(ofColumn: j)
            return entries.isEmpty ? nil : Int(lp.a.rowIndex[entries.lowerBound])
        }
        return nil
    }

    // MARK: - The trail and undo (PRP-02)

    /// The height of the trail: the number of changes of bounds that have been made and not
    /// undone. Hand it to `undo(to:)` to take back what comes after.
    ///
    /// When rows are queued, the queue is saved with the mark: those rows have not been
    /// looked at with the bounds of this height (a new propagator, a column set or fixed
    /// since the last propagation, a propagation that ended `.limit` or `.infeasible`), and
    /// `undo(to:)` has to leave them queued. That is why the function is mutating. With an
    /// empty queue, the case after `.consistent`, no queue is saved. Either way the height is
    /// noted as a live mark, which is what `undo(to:)` asks for. Of
    /// two marks at one height the queue of the first is kept: at one height rows only leave
    /// the queue, so it holds the queue of the second. A propagation that ends `.consistent`
    /// at the height of a saved queue drops it: its rows have been looked at.
    ///
    /// A caller that takes one mark and undoes to it many times (a probing, a dive) should
    /// propagate to `.consistent` before it takes the mark. The rows saved with a mark are
    /// queued again by every undo to it, ahead of the rows of whatever the caller changes
    /// next, and a propagation with a work limit can spend its limit on them every time
    /// (the review of the group, 2026-12-19, finding 3).
    ///
    /// - Returns: `trail.count`.
    public mutating func mark() -> Int {
        let height = trail.count
        if liveMarks.last != height { liveMarks.append(height) }
        if !queue.isEmpty && savedQueues.last?.height != height {
            savedQueues.append((height, queue.rows))
        }
        return height
    }

    /// Takes back every change of bounds above `mark`, the last one first: after it the
    /// working bounds are those the propagator had when `mark()` returned `mark`, bit for
    /// bit, the trail has that height again, and the same mark can be undone to again.
    /// The activities of the rows of each column put back are written back as they were
    /// saved beside its entry of the trail, and not derived again (PRP-02.3): an update
    /// there and back leaves other low parts and larger error allowances than there were,
    /// and what the propagator finds next would then depend on what was undone before.
    ///
    /// The queue is emptied: what was queued since the mark was queued for changes that are
    /// gone. When `mark()` saved a queue at this height, its rows are queued again, in their
    /// order: the rows that nobody had looked at with these bounds when the first mark of
    /// this height was taken. A later mark of the same height may have had fewer rows
    /// queued; the others are then looked at once more, which finds nothing and costs their
    /// length (the review of the group, 2026-12-19, finding 5). A crossing row that
    /// `propagate(workLimit:)` reported is forgotten when no column is crossed any more.
    /// `work` grows by the stored entries of each column put back.
    ///
    /// - Parameter mark: A value that `mark()` returned and that is still live: a mark is
    ///   spent once the trail has been undone below its height. The propagator keeps the
    ///   heights of the live marks, and anything else stops the process, also a height of
    ///   the trail at which no mark was taken: it is a mistake of the caller's that no answer
    ///   would repair, and an undo to such a number would lose the rows that were queued
    ///   there. The mark itself stays live, and so do the marks below it.
    public mutating func undo(to mark: Int) {
        // The live marks ascend, and the one asked for is the last or close to it: the
        // search starts at the end.
        guard let index = liveMarks.lastIndex(of: mark) else {
            preconditionFailure(
                "LinearPropagator.undo: \(mark) is not a live mark of this trail (its height is \(trail.count))")
        }
        liveMarks.removeSubrange((index + 1)...)
        while trail.count > mark {
            let entry = trail.removeLast()
            let column = Int(entry.column)
            let entries = lp.a.range(ofColumn: column)
            work += entries.count
            write(column: column, lower: entry.lower, upper: entry.upper)
            for p in entries.reversed() {
                activity.restore(row: Int(lp.a.rowIndex[p]), to: savedActivities.removeLast())
            }
        }
        queue.removeAll()
        while let saved = savedQueues.last, saved.height > mark { savedQueues.removeLast() }
        if let saved = savedQueues.last, saved.height == mark {
            for row in saved.rows { queue.enqueue(row) }
        }
        if crossedColumns == 0 { crossingRow = nil }
    }

    // MARK: - Bounds given by the caller

    /// Intersects the working bounds of one column with bounds given by the caller: the
    /// lower bound becomes the larger of the working and the given lower bound, the upper
    /// bound the smaller of the two upper bounds. Nothing is loosened, and a given bound
    /// that is no tighter than the working one changes nothing on its side.
    ///
    /// The caller's bounds are a region, not data the incumbent rule measures: the promise
    /// covers the admitted points inside them (§8.2).
    ///
    /// **Integer columns.** A finite bound given to an integer column is rounded inward to
    /// an integer first, with the integrality tolerance t of `tolerances` (rule 6 of v0.1
    /// §5.3), not read with the rule's allowance as the initializer reads the problem's: a
    /// lower bound `l` counts as `ceil(l − t)`, an upper bound `u` as `floor(u + t)`; 0.5 as
    /// a lower bound is 1, 2.9999999 is 3, and a bound that rounds to zero is +0. A t that is
    /// negative, not finite, or 0.5 or more rounds nothing, and the bounds are taken as given.
    /// When no integer is left between the bounds they pass each other and are set as they
    /// are.
    ///
    /// **Continuous columns.** The given bounds are taken as they are. Nothing is clamped: a
    /// column whose bounds pass each other is left so, and `propagate(workLimit:)` judges it
    /// (`crosses`): [0.30000000000000004, 0.3] is no crossing, [0.4, 0.3] is.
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
        var newLower = oldLower
        var newUpper = oldUpper
        var changed = false
        let offeredLower =
            integer
            ? Self.givenToAnIntegerColumn(givenLower, lowerSide: true, tolerance: tolerances.integrality)
            : givenLower
        // False when either is NaN: a NaN bound given is ignored, and one that is held stays.
        if offeredLower > oldLower {
            newLower = offeredLower
            changed = true
        }
        let offeredUpper =
            integer
            ? Self.givenToAnIntegerColumn(givenUpper, lowerSide: false, tolerance: tolerances.integrality)
            : givenUpper
        if offeredUpper < oldUpper {
            newUpper = offeredUpper
            changed = true
        }
        if !changed { return }
        install(column: column, lower: newLower, upper: newUpper)
        let entries = lp.a.range(ofColumn: column)
        work += entries.count
        for p in entries {
            queue.enqueue(Int(lp.a.rowIndex[p]))
        }
    }

    /// Tightens the working bounds by one row the matrix has not,
    /// `Σ coefficients[t]·x[columns[t]] ≥ atLeast` (specification v0.2 §8.9; row TRE-02.5):
    /// one pass of the rule of `tighten(row:)` over the row's terms, once, with the allowance
    /// a row of the matrix gets.
    ///
    /// **The rule** (`verification/lean/DualProofs.lean`, `R5a_closes`, `R5b_lower`,
    /// `R5b_upper` and `R5b_integer`; with the tolerances `verification/lean/RowTolerance.lean`,
    /// `T3_propagators_allowance`, `T4_lower` and `T4_upper`). The largest activity U of the
    /// row over the working bounds takes each term at the bound of its sign: the upper bound
    /// for a positive coefficient, the lower bound for a negative one. E is the allowance of
    /// that activity, the sum of `rowAllowance(row:atMinimum:without:)` over the terms given:
    /// τ in the row's unit (the smaller of 1 and the largest coefficient in absolute value), τ
    /// for each continuous column times its coefficient, and 3r times the size of the terms,
    /// with what doubles add. τ is max(`tolerances.primalFeasibility`, 0).
    /// - **False** when every term has its bound and U < atLeast − E. False as well when a
    ///   column is crossed, before the call or by it.
    /// - Otherwise each term is bounded by what the others can reach at most:
    ///   `a_t·x_t ≥ atLeast − E′ − U′`, U′ the largest activity and E′ the allowance of the
    ///   other terms, the right side widened by 2r of its size for the term's own share. That
    ///   is a lower bound of the column for a positive coefficient and an upper bound for a
    ///   negative one. The bound goes through `accepted(new:old:range:integer:lowerSide:)`
    ///   and `setBounds(column:lower:upper:)`: an integer column's is rounded inward, a bound
    ///   that improves too little is not taken, the change is on the trail (`undo(to:)` takes
    ///   it back), and the rows of the column are queued for `propagate(workLimit:)`.
    /// - **A term without its bound** (`R5d_nothing_follows`): with one such term U′ is
    ///   infinite for every other term and they get nothing, but that term's own U′ is the
    ///   sum of the others and it gets its bound. With two or more the row gives nothing.
    ///
    /// **What is kept.** The promise of the type, with this row among the rows of the
    /// problem: a point the incumbent rule would admit then, inside the working bounds up to
    /// the rule's room for them, is within the bounds after the call, up to that room, and the
    /// answer is true when there is one. U, E and each U′ and E′ are summed upward and the
    /// bounds are rounded outward (`Rounded`), so the arithmetic of this function loses none.
    ///
    /// **A sum of rows of the problem** (a row of the dual-proof pool) has no tolerance of its
    /// own: an admitted point misses `Σ y_i·(row i)` by up to Σ abs(y_i) times what it may miss
    /// each row by (`T1_sum_of_rows`). E pays for the part of that which is a share of the
    /// size of this row's own terms (`T8_the_factors_of_the_code`). The rest, τ·Σ abs(y_i)·u_i
    /// first of all, no number given here shows, and the caller takes it from `atLeast`
    /// (`DualProofRow.cleaned`).
    ///
    /// **What is no row.** True, with nothing changed, when the two arrays differ in length,
    /// a column is not one of the problem, a coefficient is not finite or `atLeast` is not
    /// finite. A coefficient of zero is no term. A row without a term is false when
    /// 0 < atLeast − E, E then about τ. Where U or E is not finite, a sum of large terms having
    /// overflowed either way, the row says nothing.
    ///
    /// The number of terms is added to `work`, and what `setBounds` counts for each bound
    /// set. After an answer of false the working bounds are of no further use: undo.
    ///
    /// - Parameters:
    ///   - columns: The structural columns of the terms. A column given twice is two terms.
    ///   - coefficients: `coefficients[t]` multiplies `x[columns[t]]`.
    ///   - atLeast: The constant the activity is to reach.
    /// - Returns: False when no point within the working bounds reaches `atLeast − E`.
    /// - Complexity: O(terms), and the stored entries of the columns whose bounds were set. E
    ///   is summed only for a row that could do something without it: U < atLeast, or a term
    ///   whose range times its coefficient is more than U − atLeast.
    public mutating func tightenExtra(columns: [Int32], coefficients: [Double], atLeast: Double) -> Bool {
        guard columns.count == coefficients.count, atLeast.isFinite else { return true }
        let n = lower.count
        var largest = 0.0
        for t in columns.indices {
            guard columns[t] >= 0, Int(columns[t]) < n, coefficients[t].isFinite else { return true }
            largest = Swift.max(largest, Swift.abs(coefficients[t]))
        }
        work += columns.count
        if crossedColumns > 0 { return false }

        // U over the terms that have their bound, summed upward, and the most that one of them
        // can fall; the terms without their bound are counted.
        var total = 0.0
        var most = 0.0
        var missing = 0
        var missingTerm = 0
        for t in columns.indices {
            let a = coefficients[t]
            if a == 0 { continue }
            let column = Int(columns[t])
            let bound = a > 0 ? upper[column] : lower[column]
            if !bound.isFinite {
                missing += 1
                missingTerm = t
                continue
            }
            total = Rounded.sum(total, Rounded.product(a, bound, up: true), up: true)
            most = Swift.max(most, reach(ofTerm: a, column: column))
        }
        // An upward sum that overflowed says nothing.
        guard !total.isNaN, total < .infinity else { return true }
        if missing > 1 { return true }
        // Most rows of a pool end here. A row with U ≥ atLeast closes nothing, and the bound it
        // gives a column lies (U − atLeast)/abs(a) or more from the one U reads: no better
        // than the one the column has, unless its term falls by more than U − atLeast on the
        // way there (`T10_closes_nothing`, `T10_lower_is_no_better`, `T10_upper_is_no_better`).
        // E would only weaken both.
        let spare = Rounded.difference(total, atLeast, up: false)
        if missing == 0 && most <= spare { return true }

        // The sums of E over all the terms, summed upward.
        var sums = Self.emptySums(
            unit: largest > 0 ? Swift.min(1, largest) : 1, storedEntries: columns.count,
            tau: Swift.max(tolerances.primalFeasibility, 0))
        for t in columns.indices where coefficients[t] != 0 {
            let column = Int(columns[t])
            sums.add(coefficients[t], integer: isInteger[column], lower: lower[column], upper: upper[column])
        }
        // A U that overflowed downward comes with an infinite E, and nothing is below
        // atLeast − ∞.
        if missing == 0 && total < Rounded.difference(atLeast, sums.allowance(atMinimum: false), up: false) {
            return false
        }

        let terms = missing == 1 ? missingTerm..<(missingTerm + 1) : columns.indices
        for t in terms {
            let a = coefficients[t]
            if a == 0 { continue }
            let column = Int(columns[t])
            if missing == 0 && reach(ofTerm: a, column: column) <= spare { continue }
            // U′ and E′: with a missing term the sum of the others is `total`; else `total`
            // less the term's own part, which is taken out rounded down. The second term of a
            // column given twice is taken out at the bound the first one has set, of U and of
            // the sums alike, which leaves U′ + E′ no smaller
            // (`T4_term_taken_out_at_the_new_bound`).
            let residual =
                missing == 1
                ? total
                : Rounded.difference(
                    total, Rounded.product(a, a > 0 ? upper[column] : lower[column], up: false), up: true)
            let allowance = sums.allowance(
                atMinimum: false, less: a, integer: isInteger[column], lower: lower[column], upper: upper[column])
            var least = Rounded.difference(Rounded.difference(atLeast, allowance, up: false), residual, up: false)
            guard least.isFinite else { continue }
            least = Rounded.difference(least, Rounded.product(sums.widening, Swift.abs(least), up: true), up: false)
            let range = upper[column] - lower[column]
            if a > 0 {
                let implied = Rounded.quotient(least, a, up: false)
                if let bound = accepted(
                    new: implied, old: lower[column], range: range, integer: isInteger[column], lowerSide: true)
                {
                    setBounds(column: column, lower: bound, upper: .infinity)
                }
            } else {
                let implied = Rounded.quotient(least, a, up: true)
                if let bound = accepted(
                    new: implied, old: upper[column], range: range, integer: isInteger[column], lowerSide: false)
                {
                    setBounds(column: column, lower: -.infinity, upper: bound)
                }
            }
        }
        return crossedColumns == 0
    }

    /// How far a term of `tightenExtra` can fall from its largest value over the working bounds
    /// of `column`: abs(a)·(upper − lower) or a little more, `+∞` where a bound is missing. Four
    /// units in the last place pay for the roundings to nearest, the step up for an underflow.
    private func reach(ofTerm a: Double, column: Int) -> Double {
        (Swift.abs(a) * (upper[column] - lower[column]) * (1 + 4 * Double.ulpOfOne)).nextUp
    }

    /// Fixes one column at `value`, as far as its working bounds allow:
    /// `setBounds(column:lower:upper:)` with `value` on both sides, and like it an
    /// intersection with the working bounds, with the same queueing and the same count of
    /// work (the column's length, once, when a bound changed).
    ///
    /// A value inside the working bounds gives [value, value]. A value outside them leaves
    /// the column with bounds that pass each other, [5, 1] for 5 on a column in [0, 1], and
    /// so does a value of an integer column that is not within the integrality tolerance of
    /// an integer: 0.5 gives [1, 0]. `propagate(workLimit:)` judges such a column
    /// (`crosses`): 1.00000005 on a continuous column in [0, 1] is no crossing. A NaN value
    /// changes nothing; an infinite one leaves the column no value.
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

    /// `value` when it is finite, and `noBound` when it is infinite or NaN.
    private static func finite(_ value: Double, or noBound: Double) -> Double {
        value.isFinite ? value : noBound
    }

    /// The integrality tolerance as a rounding uses it: `tolerance` when 0 ≤ tolerance < 0.5,
    /// `nil` otherwise (negative, NaN, infinite, or so large that a rounding can pass the
    /// next integer outward).
    private static func usableIntegrality(_ tolerance: Double) -> Double? {
        tolerance >= 0 && tolerance < 0.5 ? tolerance : nil
    }

    /// A finite bound of an integer column of the problem, read as the incumbent rule reads
    /// it (`init`): `ceil(min(l − (τ + r·abs(l)), l − t))` for a lower bound,
    /// `floor(max(u + (τ + r·abs(u)), u + t))` for an upper one, the second term left out when
    /// `integrality` is `nil`. +0 for a result of 0; −∞ for a lower result of −∞ and +∞ for an
    /// upper result of +∞ (at τ = +∞, or where the reading overflows near the top of the range);
    /// the bound as given when it is not finite, or when the result is NaN or infinite the other
    /// way.
    private static func readByTheRule(
        _ bound: Double, lowerSide: Bool, feasibility: Double, integrality: Double?
    ) -> Double {
        guard bound.isFinite else { return bound }
        let rounded: Double
        if lowerSide {
            let byTheRule = bound - (feasibility + roundoff * Swift.abs(bound))
            let reach = integrality.map { Swift.min(byTheRule, bound - $0) } ?? byTheRule
            rounded = reach.rounded(.up)
        } else {
            let byTheRule = bound + (feasibility + roundoff * Swift.abs(bound))
            let reach = integrality.map { Swift.max(byTheRule, bound + $0) } ?? byTheRule
            rounded = reach.rounded(.down)
        }
        if rounded == (lowerSide ? -.infinity : .infinity) { return rounded }
        guard rounded.isFinite else { return bound }
        return rounded == 0 ? 0 : rounded
    }

    /// A bound given by the caller for one side of an integer column, as the column takes it:
    /// a finite bound rounded inward to an integer (`roundedInward` with the integrality
    /// tolerance `tolerance`), and the bound as it was given when there is nothing to round
    /// (an infinite bound; a NaN one stays what it is) or the rounding gives nothing (a
    /// tolerance that is negative, not finite or 0.5 or more, or a result that would not be
    /// finite).
    private static func givenToAnIntegerColumn(_ bound: Double, lowerSide: Bool, tolerance: Double) -> Double {
        guard bound.isFinite, let rounded = roundedInward(bound, lowerSide: lowerSide, tolerance: tolerance)
        else { return bound }
        return rounded
    }

    /// A finite bound of an integer column rounded inward to an integer: `ceil(bound −
    /// tolerance)` for a lower bound and `floor(bound + tolerance)` for an upper one, so
    /// that a bound within `tolerance` of an integer is that integer (rule 6 of v0.1 §5.3,
    /// in the column's units). The rounding of `accepted` and of `setBounds`.
    ///
    /// A bound that rounds to zero is +0, never −0: `ceil(0 − tolerance)` is −0 in doubles,
    /// and a working bound of −0 would print and divide as a different number from the 0
    /// the caller gave.
    ///
    /// `nil` when the tolerance is negative, not finite, or 0.5 or more (a negative one
    /// would round past the bound and cut off the integer it stands on, one of 0.5 or more
    /// can round outward past the next integer, the others have no meaning), and when the
    /// result is not finite: the sum can overflow at the very top of the range.
    private static func roundedInward(_ bound: Double, lowerSide: Bool, tolerance: Double) -> Double? {
        guard let tolerance = usableIntegrality(tolerance) else { return nil }
        let rounded = lowerSide ? (bound - tolerance).rounded(.up) : (bound + tolerance).rounded(.down)
        if rounded == 0 { return 0 }
        return rounded.isFinite ? rounded : nil
    }
}

// MARK: - Locks

extension CompiledLP {
    /// The locks of every column: how many entries of the column stand in the way of lowering
    /// it (`down`) and of raising it (`up`), each array of length `n` (§8.2).
    ///
    /// An entry a_ij gives an up-lock when raising x_j moves the activity of row i toward a
    /// side the row has: a_ij > 0 and `ru[i]` finite, or a_ij < 0 and `rl[i]` finite. It gives a
    /// down-lock in the mirrored cases: a_ij > 0 and `rl[i]` finite, or a_ij < 0 and `ru[i]`
    /// finite. So an entry of an equality or a ranged row gives one of each, and an entry of a
    /// free row none. A column without a lock in a direction can be moved that way without
    /// violating a row that holds (the corners below aside). The column's own bounds and its
    /// type are not looked at.
    ///
    /// **Corners.** A stored zero and a NaN coefficient give no lock; an infinite coefficient
    /// counts by its sign. A row side that is NaN, or infinite the wrong way
    /// (`ru[i] == -.infinity`, `rl[i] == .infinity`), is not finite and gives no lock, although
    /// the latter makes the row infeasible.
    ///
    /// **Entries, not rows.** §8.2 speaks of the number of rows. The two counts differ only for
    /// a column that a row holds twice, as two stored entries (`SparseCSC.fromTriplets` sums
    /// such entries; a matrix built directly may hold them): each entry counts by its own sign,
    /// so `x + 5x ≤ 6` gives x two up-locks, and `2x − x ≤ 6` one lock of each kind.
    ///
    /// - Complexity: O(n + nnz), one pass over `a`. Deterministic: integer counts only.
    public func lockCounts() -> (down: [Int32], up: [Int32]) {
        var down = [Int32](repeating: 0, count: n)
        var up = [Int32](repeating: 0, count: n)
        for j in 0..<n {
            for entry in a.range(ofColumn: j) {
                let coefficient = a.values[entry]
                let row = Int(a.rowIndex[entry])
                // Both tests are false for a coefficient that is 0 or NaN.
                if coefficient > 0 {
                    if ru[row].isFinite { up[j] += 1 }
                    if rl[row].isFinite { down[j] += 1 }
                } else if coefficient < 0 {
                    if rl[row].isFinite { up[j] += 1 }
                    if ru[row].isFinite { down[j] += 1 }
                }
            }
        }
        return (down, up)
    }
}

/// One operation of doubles rounded toward +∞ (`up`) or toward −∞ instead of to nearest: the
/// nearest result, or its neighbour on the side asked for when an error-free transformation
/// shows that the exact result lies beyond it. An exact result comes back as it is, except a
/// product or a quotient near the bottom of the range (below 2⁻⁹⁶⁸), which is stepped outward
/// all the same. A result that is not finite (an operand that is not, an overflow) is the IEEE 754 one, which every
/// caller reads as "no bound" or as an infinite allowance.
private enum Rounded {
    static func sum(_ x: Double, _ y: Double, up: Bool) -> Double {
        let s = x + y
        if !s.isFinite { return s }
        // Knuth's two-sum: `error` is the exact sum less `s`. Written so that an error that
        // is NaN moves the result outward.
        let shifted = s - x
        let error = (x - (s - shifted)) + (y - shifted)
        if up { return error <= 0 ? s : s.nextUp }
        return error >= 0 ? s : s.nextDown
    }

    static func difference(_ x: Double, _ y: Double, up: Bool) -> Double {
        sum(x, -y, up: up)
    }

    static func product(_ x: Double, _ y: Double, up: Bool) -> Double {
        let p = x * y
        if !p.isFinite { return p }
        if x == 0 || y == 0 { return p }
        // Below 2⁻⁹⁶⁸ the remainder may not be a double; the exact product lies within half
        // a spacing of `p`, so one step outward holds it.
        if Swift.abs(p) < 0x1p-968 { return up ? p.nextUp : p.nextDown }
        // The remainder by FMA: the exact product less `p`.
        let error = (-p).addingProduct(x, y)
        if up { return error <= 0 ? p : p.nextUp }
        return error >= 0 ? p : p.nextDown
    }

    static func quotient(_ x: Double, _ y: Double, up: Bool) -> Double {
        let q = x / y
        if !q.isFinite { return q }
        if x == 0 { return q }
        // As for the product: near the bottom of the range the remainder may not be a double.
        if Swift.abs(x) < 0x1p-968 || Swift.abs(q) < 0x1p-968 { return up ? q.nextUp : q.nextDown }
        // x − q·y by FMA, exact; the exact quotient less `q` has the sign of remainder/y.
        let remainder = x.addingProduct(-q, y)
        if remainder == 0 { return q }
        let above = (remainder > 0) == (y > 0)
        if up { return above ? q.nextUp : q }
        return above ? q : q.nextDown
    }
}
