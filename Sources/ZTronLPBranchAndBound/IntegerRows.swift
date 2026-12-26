// Rows with integer columns: what the rule for incumbents allows a point there, and what such a row
// says of a node whose point it refuses (specification v0.2 §13.17, item 91). A row that has continuous
// columns too is one of its integer columns, with sides that the others move (`MixedRows.swift`).

import Atomics
import ZTronLPCore

/// The integer columns of a row of a problem: of one that has no others (`init(_:of:isInteger:)`), or of
/// one with continuous columns too (`init(mixed:of:isInteger:feasibility:)`).
///
/// A point the search takes has whole values in these columns, and a whole value carries no error of
/// an LP solve: what they give the row is known up to the rounding of one sum, and a side up to the
/// arithmetic it was typed or computed with. A miss beyond those is a miss of the model. The value
/// of a continuous column is another matter: an engine computed it, on a scaled copy of the row,
/// and there the wider allowances stand, as far as that column can explain the miss at all: what the
/// continuous columns can add to the activity inside their bounds is known too (`rest`).
struct IntegerRow {
    let index: Int
    /// The row's entries in the transpose of the problem's matrix, in the order of their columns.
    let entries: Range<Int>
    /// The largest coefficient, in absolute value.
    let largest: Double
    /// Whether every coefficient of an integer column is a whole number.
    let isWhole: Bool
    /// What the row's continuous columns can add; `nil` where it has none.
    let rest: ContinuousPart?

    init(index: Int, entries: Range<Int>, largest: Double, isWhole: Bool, rest: ContinuousPart?) {
        (self.index, self.entries, self.largest, self.isWhole, self.rest) = (index, entries, largest, isWhole, rest)
    }

    /// Row `index` of `lp`; `nil` where it has no entry or one in a column that is not integer.
    /// `isInteger` is `lp.integerMask()`.
    init?(_ index: Int, of lp: CompiledLP, isInteger: [Bool]) {
        let rows = lp.aT
        let entries = rows.colStart[index]..<rows.colStart[index + 1]
        guard !entries.isEmpty else { return nil }
        var largest = 0.0
        var isWhole = true
        for p in entries {
            guard isInteger[Int(rows.rowIndex[p])] else { return nil }
            let a = rows.values[p]
            largest = Swift.max(largest, Swift.abs(a))
            if a != a.rounded() { isWhole = false }
        }
        self.init(index: index, entries: entries, largest: largest, isWhole: isWhole, rest: nil)
    }

    /// What the rule for incumbents lets a point with whole values miss `side` of the row by (1 the upper
    /// one, −1 the lower one), where the row's integer columns give it `activity` and the sizes of their
    /// terms, Σ|a·x|, add up to `size`: how a side is read (`sideReading`), and what the sum can round by
    /// (`rounding`). With continuous columns the side is read at the activity that the row has with them at
    /// their corner (`rest`).
    func allowance(on lp: CompiledLP, activity: Double, size: Double, feasibility: Double, side: Double = 1) -> Double {
        let corner = rest.map { side > 0 ? $0.least : $0.most } ?? 0
        return sideReading(on: lp, at: activity + corner, feasibility: feasibility) + rounding(size: size)
    }

    /// How far beyond a side `activity` may lie and still count as on it, in the units of the row:
    /// `SideReading.reach` at the row's `step`, the reading that CP-SAT (`CPModel.wholeSide`) and rule M3
    /// of the presolve have too: one model, one reading. With u = min(1, `largest`) that is 1e-6 · u, or
    /// 2⁻⁵¹ of the activity where that is more (with another 2⁻⁵¹ of it in a row with decimals), and in
    /// both cases less than half a step; but at least `feasibility` · u, which `IncumbentRule.admits` lets
    /// every point miss a row by before it asks this. (A run with a smaller `feasibility` than the default
    /// 1e-7 has ten times that for the 1e-6.)
    ///
    /// A row without a step has no multiples for a side to be meant for: `feasibility` · u there, as a node
    /// LP holds it. That is a row whose coefficients no power of ten up to `integerRowLargestScale` makes
    /// whole (CP-SAT takes no model with one, and M3 leaves it alone), and one whose entries are all 0.
    ///
    /// It says what a side forgives, and not what the sum of a point's terms rounds by (`rounding`). It
    /// does not fall where the activity grows, and grows by at most a millionth of what the activity does
    /// (`verification/lean/SideReading.lean`, `reading_grows`, `reading_grows_slowly`).
    func reading(on lp: CompiledLP, at activity: Double, feasibility: Double) -> Double {
        func reach(step: Double, scale: Double = 1) -> Double {
            SideReading.reach(at: activity, step: step, scale: scale, largest: largest, feasibility: feasibility)
        }
        // The step of a row of whole numbers is 1 or more, and finding it takes a look at every coefficient.
        let hasWholeStep = isWhole && largest > 0
        let atLeast = reach(step: 1)
        if hasWholeStep, atLeast == reach(step: .infinity) { return atLeast }
        if let (whole, scale) = step(on: lp) { return reach(step: whole / scale, scale: scale) }
        return hasWholeStep ? atLeast : feasibility * unit
    }

    /// What the feasibility tolerance is measured in: a unit of the model, or of the row where that is
    /// less (the row divided by its largest coefficient).
    private var unit: Double { largest > 0 ? Swift.min(1, largest) : 1 }

    /// The row's two sides as they are read (`reading`), where that is further out than a node LP and
    /// the presolve hold a row, `feasibility` in the model's units and in the row's own: such a side is the
    /// multiple of the row's `step` that it is read as. The sides as they stand otherwise.
    func sidesAsRead(on lp: CompiledLP, feasibility: Double) -> (lower: Double, upper: Double) {
        let (lower, upper) = (lp.rl[index], lp.ru[index])
        // No multiple of a whole step lies less than one unit beyond a whole side.
        func isPlain(_ side: Double) -> Bool {
            !side.isFinite || (isWhole && side == side.rounded()
                && SideReading.reach(at: side, step: .infinity, scale: 1, largest: largest, feasibility: feasibility) < 0.5)
        }
        if isPlain(lower), isPlain(upper) { return (lower, upper) }
        guard let (whole, scale) = step(on: lp) else { return (lower, upper) }
        /// The upper side `side`; a lower one is the upper side of the row with its signs turned.
        func read(_ side: Double) -> Double {
            let count = (side * scale / whole).rounded(.up)
            let beyond = count * whole / scale
            let miss = beyond - side
            guard miss > feasibility * unit, miss <= reading(on: lp, at: beyond, feasibility: feasibility) else { return side }
            // From 2⁵³ on a double can miss the multiple by as much as the side does, and the side stays.
            return (-(count * whole)).addingProduct(count, whole) == 0 ? beyond : side
        }
        return (lower.isFinite ? -read(-lower) : lower, upper.isFinite ? read(upper) : upper)
    }

    /// What the sum of terms whose sizes add up to `size` can round by.
    ///
    /// Whole terms that add up to less than 2⁵³ do not round
    /// (`verification/lean/WholeRows.lean`, `a_whole_sum_is_exact`): nothing is allowed for it. A
    /// row of t entries has t + 2 units in the last place of `size` otherwise, for the sum as
    /// computed, for the coefficients and the side as typed, and for a side that is itself such a sum
    /// (`the_units_cover`); in a row so long that this is more than `IncumbentRule.roundoff`, that.
    func rounding(size: Double) -> Double { Self.rounding(size: size, terms: entries.count, isWhole: isWhole) }

    /// The same for a sum of `terms` terms, `isWhole` where each of them is a whole number.
    static func rounding(size: Double, terms: Int, isWhole: Bool) -> Double {
        if isWhole, size < BranchAndBoundConstants.exactWholeNumbers { return 0 }
        let units = (Double(terms) + BranchAndBoundConstants.integerRowUnits) * Double.ulpOfOne
        return Swift.min(IncumbentRule.roundoff, units) * size
    }

    /// The most that `allowance` is over the points of a box: what it is at the largest size the
    /// terms have there. +∞ where a column of the row has no bound. `lp` is the problem of the row.
    func mostAllowed(on lp: CompiledLP, lower: [Double], upper: [Double], feasibility: Double) -> Double {
        let size = sum(on: lp) { column, _ in Swift.max(Swift.abs(lower[column]), Swift.abs(upper[column])) }.size
        return allowance(on: lp, activity: size, size: size, feasibility: feasibility)
    }

    /// Whether entry `p` of `rows`, the transpose of the problem's matrix, is in an integer column.
    func isOwn(_ p: Int, in rows: SparseCSC) -> Bool { rest.map { $0.isInteger[Int(rows.rowIndex[p])] } ?? true }

    /// What the integer columns give the row where a column has the value `value(column, coefficient)`, and
    /// the size of their terms. Summed as `IncumbentRule.admits` sums them, over the columns in their order: the
    /// two agree to the last place, and neither falls where a term grows.
    func sum(on lp: CompiledLP, at value: (Int, Double) -> Double) -> (activity: Double, size: Double) {
        let rows = lp.aT
        var (activity, size) = (0.0, 0.0)
        for p in entries where rows.values[p] != 0 && isOwn(p, in: rows) {
            let term = rows.values[p] * value(Int(rows.rowIndex[p]), rows.values[p])
            activity += term
            size += Swift.abs(term)
        }
        return (activity, size)
    }

    /// By how much the row is beyond `side` (1 the upper one, −1 the lower one) where its integer columns give
    /// it `activity` and its continuous ones, if it has any, take it as far back as they can; negative inside.
    /// −∞ for a side that is none, and where nothing limits what the continuous columns take back.
    /// The difference of two doubles that near to each other is exact.
    func excess(of activity: Double, beyond side: Double, on lp: CompiledLP) -> Double {
        let (bound, corner) = side > 0 ? (lp.ru[index], rest?.least ?? 0) : (lp.rl[index], rest?.most ?? 0)
        guard bound.isFinite, corner.isFinite else { return -.infinity }
        return side > 0 ? (activity - bound) + corner : (bound - activity) - corner
    }

    /// The side that a point is beyond by more than the rule allows, from its `sum`: 1 for the upper
    /// one, −1 for the lower one, `nil` for none. An activity that is not a number is beyond. With continuous
    /// columns that is a side which no values of theirs inside their bounds bring the point back to
    /// (`verification/lean/MixedRows.lean`, `no_completion_no_point`): the point has no completion.
    func side(on lp: CompiledLP, beyondAt sum: (activity: Double, size: Double), feasibility: Double) -> Double? {
        // Most points hold the row as it stands, and the allowance looks at every coefficient.
        if rest == nil, sum.activity <= lp.ru[index], sum.activity >= lp.rl[index] { return nil }
        return [1.0, -1].first { side in
            !(excess(of: sum.activity, beyond: side, on: lp)
                <= allowance(on: lp, activity: sum.activity, size: sum.size, feasibility: feasibility, side: side))
        }
    }

    /// Whether the rule for incumbents refuses every point of a box at `side` (1 the upper one, −1 the
    /// lower one), from the `sum` at the corner of the box where the activity is nearest to that side
    /// from beyond it.
    ///
    /// Away from the corner the size of the terms grows, and the allowance with it, but by no more
    /// than the activity does, which leaves the side behind. So the allowance at the corner's activity
    /// and twice its size is enough (`verification/lean/WholeRows.lean`,
    /// `beyond_the_reading_stays_beyond`, `no_point_of_the_box_is_taken`); the
    /// second half pays for what the two sums round by (`the_second_half_covers_the_rounding`). No
    /// bound on the far side of a column is asked for. The corner of the continuous columns is the same at
    /// every point of the box, so with them the row is one of its integer columns with a moved side
    /// (`verification/lean/MixedRows.lean`, `a_mixed_row_is_a_row_of_its_integer_columns`,
    /// `no_point_of_the_box_has_a_completion`).
    func refusesEveryPoint(
        from corner: (activity: Double, size: Double), beyond side: Double, on lp: CompiledLP, feasibility: Double
    ) -> Bool {
        let allowed = allowance(on: lp, activity: corner.activity, size: 2 * corner.size, feasibility: feasibility, side: side)
        if rest != nil { return excess(of: corner.activity, beyond: side, on: lp) > allowed }
        return side > 0 ? corner.activity > lp.ru[index] + allowed : corner.activity < lp.rl[index] - allowed
    }

    /// The largest number that every coefficient of an integer column is a whole multiple of, as a whole number over a power
    /// of ten: 100 over 1 for 100x + 200y, 1 over 10 for 0.1x + 0.3y. The coefficients as typed are such
    /// multiples; as stored each is off by two units in its last place at most. `nil` where no
    /// power of ten up to `integerRowLargestScale` makes them whole.
    func step(on lp: CompiledLP) -> (whole: Double, scale: Double)? {
        var scale = 1.0
        while scale <= BranchAndBoundConstants.integerRowLargestScale {
            var divisor = 0.0
            let fits = entries.allSatisfy { p in
                guard isOwn(p, in: lp.aT) else { return true }
                let scaled = Swift.abs(lp.aT.values[p]) * scale
                let whole = scaled.rounded()
                guard whole < BranchAndBoundConstants.exactWholeNumbers,
                    Swift.abs(scaled - whole) <= Double.ulpOfOne * whole
                else { return false }
                // Euclid. The remainder of two whole numbers is exact.
                var rest = whole
                while rest != 0 { (divisor, rest) = (rest, divisor.truncatingRemainder(dividingBy: rest)) }
                return true
            }
            if fits { return divisor > 0 ? (divisor, scale) : nil }
            scale *= 10
        }
        return nil
    }

    /// Whether the rule for incumbents refuses every point of a box because no activity that whole
    /// values give the row lies near enough to its sides: 100x + 100y is a multiple of 100, and none is
    /// within 1e-6 of 10⁸ − 5e-6. `size` is the most that the sizes of the terms add up to in the box.
    ///
    /// Every activity is within what the coefficients are off by of a multiple of the row's `step`,
    /// and the sum as computed within its rounding of the activity: together less than 2·(t + 2) units
    /// in the last place of `size` for t entries, beside what the rule itself allows
    /// (`verification/lean/WholeRows.lean`, `no_multiple_no_point`). An activity that the rule takes
    /// beyond a side is no further from it than one, or half a step where that is more, and what the sum
    /// rounds by: the side is read there (`verification/lean/SideReading.lean`,
    /// `the_reading_is_known_at_the_side`).
    /// Without this a node LP has the points next to such a side one after another, 10⁶ of them here.
    ///
    /// Continuous columns move the sides: 2x − 2y + s = 1 with s in 0…½ asks for a multiple of 2 between ½ and 1
    /// (`verification/lean/MixedRows.lean`, `no_multiple_in_the_window_no_point`). Whole coefficients give whole
    /// multiples whatever the values of the columns are, so there `size` may be +∞: what a sum of larger terms
    /// rounds by makes no point of the model.
    func refusesEveryActivity(upTo size: Double, on lp: CompiledLP, feasibility: Double) -> Bool {
        let isExact = isWhole && rest != nil
        guard size.isFinite || isExact, let (whole, scale) = step(on: lp) else { return false }
        let rounding = isExact ? 0 : rounding(size: size)
        var margin = rounding
        if !isExact, !isWhole || size >= BranchAndBoundConstants.exactWholeNumbers {
            margin += 2 * (Double(entries.count) + BranchAndBoundConstants.integerRowUnits) * Double.ulpOfOne * size
        }
        /// What the rule allows an activity that it takes beyond `side`, and the margin.
        func allowed(_ side: Double) -> Double {
            sideReading(on: lp, at: Swift.abs(side) + Swift.max(1, whole / scale / 2) + rounding, feasibility: feasibility) + margin
        }
        /// A side in steps, moved outward by four units in the last place for its own three roundings.
        func steps(_ side: Double, outward: Double) -> Double {
            let quotient = side * scale / whole
            return quotient + outward * 4 * Double.ulpOfOne * Swift.abs(quotient)
        }
        let upper = lp.ru[index] + allowed(lp.ru[index]) - (rest?.least ?? 0)
        let lower = lp.rl[index] - allowed(lp.rl[index]) - (rest?.most ?? 0)
        return steps(upper, outward: 1).rounded(.down) < steps(lower, outward: -1).rounded(.up)
    }
}

extension CompiledLP {
    /// This problem with the sides of its rows of integer columns as they are read
    /// (`IntegerRow.sidesAsRead`); this one as it is where every side stands.
    ///
    /// The search works on it in place of the problem as given. The rule for incumbents takes a point
    /// 5e-7 beyond a side of whole numbers, while the presolve's rules and the node LPs hold a row to
    /// 1e-7: they would cut that point off before the rule is asked. On the multiple that the side is read
    /// as they all agree, and so does every tolerance below a step
    /// (`verification/lean/SideReading.lean`, `a_moved_side_takes_the_same`, `a_moved_side_is_read_alike`).
    /// A side only moves outward, by no more than `IntegerRow.reading`, and no whole point is gained by it.
    /// The point of an answer is checked, and its violation measured, on the problem as given. O(nonzeros).
    func withSidesAsRead(feasibility: Double) -> CompiledLP {
        guard hasIntegerColumns else { return self }
        let isInteger = integerMask()
        var (lower, upper) = (rl, ru)
        var isMoved = false
        for i in 0..<m where rl[i] > -.infinity || ru[i] < .infinity {
            guard let row = IntegerRow(i, of: self, isInteger: isInteger) else { continue }
            let sides = row.sidesAsRead(on: self, feasibility: feasibility)
            if sides.lower != rl[i] || sides.upper != ru[i] { (lower[i], upper[i], isMoved) = (sides.lower, sides.upper, true) }
        }
        guard isMoved else { return self }
        return CompiledLP(
            a: a, c: c, c0: c0, sense: sense, xl: xl, xu: xu, rl: lower, ru: upper, integerColumns: integerColumns,
            names: names, scaling: scaling, transpose: aT)
    }
}

extension IncumbentRule {
    /// The rows of `lp` that refuse the whole values of `point`, each with the side it is beyond
    /// (`IntegerRow.side`): those of integer columns alone, by this rule, and those with continuous columns
    /// too where no values of these inside their bounds make up for the whole ones. With `onlyMixed` the second
    /// kind alone (`takes(_:on:feasibility:)`). Judged are the whole numbers that its values in integer columns
    /// stand for: the ones
    /// within what the checker of §13.4 lets an integer column miss them by, which is where a
    /// presolve's expansion or a whole solve can leave a value. A row with a value further from every
    /// whole number is not asked: no rule takes such a point. `point` has `lp.n` values.
    static func refusingIntegerRows(
        of lp: CompiledLP, at point: [Double], feasibility: Double, onlyMixed: Bool = false
    ) -> [(row: IntegerRow, side: Double)] {
        guard lp.hasIntegerColumns else { return [] }
        let isInteger = lp.integerMask()
        var refusing: [(row: IntegerRow, side: Double)] = []
        for i in 0..<lp.m where lp.rl[i] > -.infinity || lp.ru[i] < .infinity {
            guard let row = (onlyMixed ? nil : IntegerRow(i, of: lp, isInteger: isInteger))
                ?? IntegerRow(mixed: i, of: lp, isInteger: isInteger, feasibility: feasibility),
                row.entries.allSatisfy({ p in
                    let value = point[Int(lp.aT.rowIndex[p])]
                    return !row.isOwn(p, in: lp.aT)
                        || Swift.abs(value - value.rounded()) <= BranchAndBoundConstants.finalCheckAcceptance
                })
            else { continue }
            let sum = row.sum(on: lp) { column, _ in point[column].rounded() }
            if let side = row.side(on: lp, beyondAt: sum, feasibility: feasibility) { refusing.append((row, side)) }
        }
        return refusing
    }
}

/// What follows for a leaf whose point an integer row refuses (`TreeSearch.integerRowRefusal`).
enum IntegerRowRefusal: Equatable {
    /// The rule for incumbents takes no point of the node.
    case noPoint
    /// Each point of the node that it takes lies inside these bounds, and the leaf's point does not.
    case inside([BoundChange])
    /// Neither is known. The node is split at a value of the leaf's point, `column` ≤ `down` or
    /// ≥ `down` + 1, inside the bounds `within`; `downFirst` says which part lies towards what the row
    /// asks for, `hasEnd` whether the column has a bound on both sides there.
    case split(column: Int, down: Double, within: [BoundChange], downFirst: Bool, hasEnd: Bool)
}

extension TreeSearch {
    /// How many rows of `lp`, from the first, are the model's own as it was given: the cuts of the
    /// root's loop come after them, and a reduced problem has none. The narrower allowance of an
    /// integer row is for these. A cut, and a row that a presolve has rewritten, was computed, with an
    /// error that its own terms do not show.
    var modelRows: Int { reduction == nil ? given?.m ?? lp.m : 0 }

    /// What the integer rows of the problem as given that refuse `point` say of the node with the
    /// bounds `changes`; `nil` where none refuses it, and where those that do say nothing. A row that has
    /// continuous columns too is one of them, with its sides moved by what these can add
    /// (`verification/lean/MixedRows.lean`, `a_mixed_row_is_a_row_of_its_integer_columns`).
    ///
    /// `point` is a node's, whole in its integer columns. An engine holds a row within a tolerance of
    /// the scaled row, 8 units where the coefficients are 8e7, so the LP of the node goes on having
    /// the point. The row itself decides, in whole numbers:
    ///
    /// - Where no activity of whole values lies near enough to its sides, there is nothing to find
    ///   (`IntegerRow.refusesEveryActivity`).
    /// - Its activity is nearest to the side at the corner of the node where each column has its bound
    ///   on the side that the row asks for. Where even that is beyond by more than the rule allows,
    ///   there is nothing to find here (`verification/lean/WholeRows.lean`,
    ///   `no_point_of_the_box_is_taken`). A node that fixes all the row's columns is the plain case
    ///   (`a_refused_fixed_row_empties_the_box`).
    /// - The same is asked of the part of the node where one column stands so many steps from its
    ///   corner. The values of such a part leave the column's range. Where that takes the point's own
    ///   value, the node goes on with what is left of the ranges.
    /// - Otherwise the column whose value moves the activity furthest from the corner is split there.
    ///
    /// Both parts of a split are smaller, by at least one value of one column of the row
    /// (`a_split_at_the_value_splits`), and so is what the ranges leave: over bounded columns this ends
    /// (`verification/lean/BranchSplit.lean`, `S4_search_ends`), after at most as many nodes as the
    /// row's columns have values in the node together. On the way that keeps the point a column is
    /// split at most twice, above its value and below it, and then the row is fixed. The splits of a
    /// column without a bound need not end, and are counted (`goesOn(with:)`).
    ///
    /// In a search on a reduced problem the row is judged as given and split as the reduced problem
    /// has it. Of the bounds only the plain case is asked there: a side that lost a column to the
    /// presolve has that column's rounding, and the row's own allowance does not know its size.
    ///
    /// `open` are rows that do not refuse the point, but leave it without its continuous values
    /// (`uncompletedRows(at:)`): they say nothing of the node, and it is split in one of their integer columns.
    func integerRowRefusal(
        of point: [Double], in changes: [BoundChange], open: [(row: IntegerRow, side: Double)] = []
    ) -> IntegerRowRefusal? {
        let problem = reduction?.original ?? given ?? lp
        let refusing = !open.isEmpty ? open : IncumbentRule.refusingIntegerRows(
            of: problem, at: reduction?.expandPrimal(point) ?? point, feasibility: feasibility)
        guard !refusing.isEmpty else { return nil }
        // What is left of the columns' ranges, where a row has said something of them.
        var within: [Int: (lower: Double, upper: Double)] = [:]
        func held(_ j: Int) -> (lower: Double, upper: Double) { within[j] ?? bounds(of: j, in: changes) }
        /// The least and the largest whole value between two bounds, as the rule reads them.
        func whole(_ bounds: (lower: Double, upper: Double)) -> (lower: Double, upper: Double) {
            let (lower, upper) = bounds
            return ((lower - tolerance(at: lower)).rounded(.up), (upper + tolerance(at: upper)).rounded(.down))
        }
        /// The same of what is left for a column.
        func range(_ j: Int) -> (lower: Double, upper: Double) { whole(held(j)) }
        func corner(_ j: Int, _ a: Double, _ side: Double) -> Double { side * a > 0 ? range(j).lower : range(j).upper }

        var entries: [[(column: Int, value: Double)]] = []
        for (row, side) in refusing {
            let largest = row.sum(on: problem) { j, _ in
                let (lower, upper) = reduction == nil ? range(j) : whole((problem.xl[j], problem.xu[j]))
                return Swift.max(Swift.abs(lower), Swift.abs(upper))
            }
            if open.isEmpty, row.refusesEveryActivity(upTo: largest.size, on: problem, feasibility: feasibility) {
                return .noPoint
            }
            var (rows, index) = (problem.aT, row.index)
            if let reduction {
                guard let reduced = reduction.rowOrigin.firstIndex(of: Int32(row.index)) else {
                    entries.append([])
                    continue
                }
                (rows, index) = (lp.aT, reduced)
            }
            let own = (rows.colStart[index]..<rows.colStart[index + 1]).filter { rows.values[$0] != 0 }
                .map { (column: Int(rows.rowIndex[$0]), value: rows.values[$0]) }
            let integral = own.filter { isInteger[$0.column] }
            entries.append(row.rest != nil || integral.count == own.count ? integral : [])
            guard open.isEmpty, let own = entries.last, !own.isEmpty else { continue }
            guard reduction == nil else {
                if own.allSatisfy({ range($0.column).lower == range($0.column).upper }) { return .noPoint }
                continue
            }
            let nearest = row.sum(on: problem) { corner($0, $1, side) }
            if row.refusesEveryPoint(from: nearest, beyond: side, on: problem, feasibility: feasibility) { return .noPoint }
            for (column, a) in own {
                let (lower, upper) = range(column)
                /// Whether nothing is taken where the column stands `steps` from its corner or further.
                func isEmpty(from steps: Double) -> Bool {
                    let moved = steps * Swift.abs(a)
                    return row.refusesEveryPoint(
                        from: (nearest.activity + side * moved, nearest.size + moved), beyond: side, on: problem,
                        feasibility: feasibility)
                }
                let room = -row.excess(of: nearest.activity, beyond: side, on: problem)
                // The first step that leaves the side behind, or the one after it, for the allowance.
                let last = Swift.max(0, (room / Swift.abs(a)).rounded(.down))
                guard last.isFinite, let steps = [last, last + 1].first(where: { isEmpty(from: $0 + 1) }),
                    steps < upper - lower
                else { continue }
                var kept = held(column)
                if side * a > 0 { kept.upper = lower + steps } else { kept.lower = upper - steps }
                within[column] = kept
            }
        }
        let kept = within.sorted { $0.key < $1.key }
            .map { BoundChange(column: Int32($0.key), lower: $0.value.lower, upper: $0.value.upper) }
        if kept.contains(where: { !($0.lower <= point[Int($0.column)] && point[Int($0.column)] <= $0.upper) }) {
            return .inside(kept)
        }

        var best: (gain: Double, size: Double, column: Int, down: Double, downFirst: Bool, hasEnd: Bool)?
        for (own, (_, side)) in zip(entries, refusing) {
            // The point of a node LP can stand outside the node's bounds, and gives no split then.
            guard own.allSatisfy({ range($0.column).lower <= point[$0.column] && point[$0.column] <= range($0.column).upper })
            else { continue }
            for (column, a) in own {
                let (lower, upper) = range(column)
                guard lower < upper else { continue }
                let (value, target) = (point[column], corner(column, a, side))
                let (gain, size) = (Swift.abs(a) * Swift.abs(value - target), Swift.abs(a))
                if let best, (gain, size) <= (best.gain, best.size) { continue }
                // Between the value and the next one towards the corner, or from it where it is there.
                let down = target < value || value == upper ? value - 1 : value
                best = (
                    gain, size, column, down, target < value || (target == value && value == upper),
                    lower.isFinite && upper.isFinite)
            }
        }
        return best.map {
            .split(column: $0.column, down: $0.down, within: kept, downFirst: $0.downFirst, hasEnd: $0.hasEnd)
        }
    }

    /// Whether the search goes on with the nodes of `refusal` (`nodes(after:of:_:bound:state:)`); where it
    /// does not, the leaf is left unresolved. It does, but for the splits of a column without a bound on one
    /// side beyond the first `splitsWithoutEnd` of the search, which this counts: nothing says that those end.
    func goesOn(with refusal: IntegerRowRefusal) -> Bool {
        guard case .split(_, _, _, _, hasEnd: false) = refusal else { return true }
        return splitsOfOpenRanges.wrappingIncrementThenLoad(ordering: .relaxed) <= splitsWithoutEnd
    }

    /// The nodes that take the place of the leaf `node`, with the bounds `changes`, after `refusal`:
    /// none, one with what is left of the ranges, or the two parts of a split, first the one towards
    /// what the row asks for. They start from the leaf's own LP (`state`) and have its bound. They
    /// come from no fraction of an LP value: they carry no record for the pseudocosts to learn from,
    /// and nothing for reduced-cost fixing.
    func nodes(
        after refusal: IntegerRowRefusal, of node: Node<State>, _ changes: [BoundChange], bound: Double, state: State
    ) -> [NodeDraft<State>] {
        let parentState = NodeState(state: state, objective: bound, reducedCosts: [], values: [], checkedBound: nil)
        func part(_ moved: [BoundChange]) -> NodeDraft<State> {
            var own = changes
            for change in moved { merge(change, into: &own) }
            return NodeDraft(
                changes: own, bound: bound, depth: node.depth + 1, estimate: node.estimate, parentState: parentState,
                branch: nil, proofOrigin: node.proofOrigin, leavesProofsAlone: node.leavesProofsAlone)
        }
        switch refusal {
        case .noPoint:
            return []
        case .inside(let kept):
            return [part(kept)]
        case .split(let column, let down, let within, let downFirst, _):
            var own = changes
            for change in within { merge(change, into: &own) }
            let (lower, upper) = bounds(of: column, in: own)
            let below = part(within + [BoundChange(column: Int32(column), lower: lower, upper: down)])
            let above = part(within + [BoundChange(column: Int32(column), lower: down + 1, upper: upper)])
            return downFirst ? [below, above] : [above, below]
        }
    }
}
