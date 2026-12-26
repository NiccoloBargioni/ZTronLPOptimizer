// Rows that have continuous columns beside their integer columns: what these can add to the row, which whole values
// that leaves without a point, and what a search does with a point whose continuous values an engine left short
// (specification v0.2 §13.17, item 91; `verification/lean/MixedRows.lean`).

import ZTronLPCore
import ZTronLPNumerics

/// What the continuous columns of a row can add to its activity inside their bounds.
///
/// An engine computes the values of these columns on a scaled copy of the row, whose largest coefficient is an
/// integer column's as often as not: 31 units beside 9·10¹⁰ are 3.4e-10 there, and it calls the row held. What the
/// columns can do for the row does not depend on the engine: 5 units, where the column has the coefficient −10⁷ and
/// the bounds 0 and 5e-7. A point whose whole values leave the row further beyond its side than that is no point of
/// the model, whatever the engine says.
struct ContinuousPart {
    /// `CompiledLP.integerMask()` of the problem: the row's other entries are these columns'.
    let isInteger: [Bool]
    /// The least and the most that they add, each at the corner of their box where all of them have the bound on that
    /// side (`least_is_least`, `most_is_most`), and moved out by what the sum can round by (`IntegerRow.rounding`).
    /// −∞ and +∞ where one has no bound there: the row refuses no whole values at that side.
    let least: Double
    let most: Double

    /// What the tolerance on their bounds gives the row: `moved`, the sum of |a| · t, with t as the rule for incumbents reads a
    /// bound; but where that is more than a side of the row forgives (`forgiven`), no more than a side can forgive at any
    /// size, which is less than half a step of what whole values give the row (`halfStep`, from `SideReading.reach`; `nil`
    /// where they have no step).
    ///
    /// The tolerance is an absolute one of the column, and the coefficient says what it is worth in the row: 1e-7 with 10⁷
    /// is a whole unit. Where the integer columns move the row by whole units, a column with the bounds 0 and 5e-8 would
    /// have one and a half to give instead of a half, and one with the bounds 0 and ½ would take one back
    /// (`verification/lean/MixedRows.lean`, `a_bound_read_by_an_absolute_tolerance_makes_a_unit`). In a row of
    /// 10⁶ times such numbers the same unit is no step, and in one whose coefficients have no common step it is
    /// what an engine's tolerance and HiGHS's are worth there: a bound is read as the rule reads it.
    static func given(by moved: Double, forgiven: Double, halfStep: () -> Double?) -> Double {
        guard moved > forgiven, let most = halfStep() else { return moved }
        return Swift.max(forgiven, Swift.min(moved, most))
    }
}

extension IntegerRow {
    /// The integer columns of row `index` of `lp`, a row with continuous columns too, and what those can add
    /// (`rest`); `nil` where it has not both kinds. `isInteger` is `lp.integerMask()`, `feasibility` the tolerance of
    /// the rule for incumbents.
    init?(mixed index: Int, of lp: CompiledLP, isInteger: [Bool], feasibility: Double) {
        let rows = lp.aT
        let entries = rows.colStart[index]..<rows.colStart[index + 1]
        var (integers, others, largest, isWhole) = (0, 0, 0.0, true)
        var (least, most) = ((sum: 0.0, size: 0.0, moved: 0.0), (sum: 0.0, size: 0.0, moved: 0.0))
        for p in entries where rows.values[p] != 0 {
            let (j, a) = (Int(rows.rowIndex[p]), rows.values[p])
            largest = Swift.max(largest, Swift.abs(a))
            if isInteger[j] {
                integers += 1
                if a != a.rounded() { isWhole = false }
                continue
            }
            others += 1
            func add(_ bound: Double, to corner: inout (sum: Double, size: Double, moved: Double)) {
                corner.sum += a * bound
                corner.size += Swift.abs(a * bound)
                corner.moved += Swift.abs(a) * (feasibility + IncumbentRule.roundoff * Swift.abs(bound))
            }
            add(a > 0 ? lp.xl[j] : lp.xu[j], to: &least)
            add(a > 0 ? lp.xu[j] : lp.xl[j], to: &most)
        }
        guard integers > 0, others > 0 else { return nil }
        func row(_ least: Double, _ most: Double) -> IntegerRow {
            IntegerRow(
                index: index, entries: entries, largest: largest, isWhole: isWhole,
                rest: ContinuousPart(isInteger: isInteger, least: least, most: most))
        }
        func read(at activity: Double, step: Double) -> Double {
            SideReading.reach(at: activity, step: step, scale: 1, largest: largest, feasibility: feasibility)
        }
        /// How far out a corner is read: what its sum rounds by, and what the tolerance on the bounds gives.
        func outward(_ corner: (sum: Double, size: Double, moved: Double)) -> Double {
            Self.rounding(size: corner.size, terms: others, isWhole: false)
                + ContinuousPart.given(by: corner.moved, forgiven: read(at: 0, step: .infinity)) {
                    row(-.infinity, .infinity).step(on: lp).map { read(at: .infinity, step: $0.whole / $0.scale) }
                }
        }
        self = row(
            least.sum.isFinite ? least.sum - outward(least) : -.infinity, most.sum.isFinite ? most.sum + outward(most) : .infinity)
    }

    /// How a side of the row is read at `activity`: as `reading` says where all its columns are integer columns. With
    /// continuous ones the activities of its points have no step, and what is asked is whether these columns can bring a
    /// point's whole values to the side at all: the side forgives what it forgives anywhere, 1e-6 · u, the tolerance within
    /// which HiGHS holds a row, or 2⁻⁵¹ of the activity where that is more.
    func sideReading(on lp: CompiledLP, at activity: Double, feasibility: Double) -> Double {
        guard rest != nil else { return reading(on: lp, at: activity, feasibility: feasibility) }
        return SideReading.reach(at: activity, step: .infinity, scale: 1, largest: largest, feasibility: feasibility)
    }

    /// The side that `point` is beyond with the values that its continuous columns have, by more than these can be
    /// wrong by: 1 for the upper one, −1 for the lower one, `nil` for none and for a row without such columns.
    ///
    /// The integer columns' part of the activity is known: nothing is allowed for it but what its own sum can round by.
    /// An engine's error is in the values of the continuous ones, and is measured on them: a value that is off by 1e-6, which
    /// a side forgives (`sideReading`), is off by that times the column's coefficient in the row, and by
    /// `IncumbentRule.roundoff` of the size of their terms where they are large. What an engine meets within 1e-7 of a row that
    /// these columns scale stays inside (2.6e-7 of the largest of their coefficients is the most that was seen, at points
    /// that the final check takes and HiGHS returns). The rule for incumbents allows as much of the integer columns'
    /// terms too: 57 units beside 2.6·10¹³, where s = 0 stood for the s = 2 that the row asks for and the objective was
    /// off by its cost (`a_miss_that_rounding_is_said_to_explain_is_worth_something`).
    ///
    /// With `asRead` a side forgives also the 2⁻⁵¹ of the activity that are for one which was computed. Whether the
    /// values can be better is asked without them: they are 0.04 at 10¹⁴.
    func side(
        on lp: CompiledLP, leftOpenBy point: [Double], asRead: Bool, errors: Double = 1, feasibility: Double
    ) -> Double? {
        guard rest != nil else { return nil }
        let own = sum(on: lp) { column, _ in point[column].rounded() }
        var (others, size, scale) = (0.0, 0.0, 1.0)
        for p in entries where !isOwn(p, in: lp.aT) {
            let term = lp.aT.values[p] * point[Int(lp.aT.rowIndex[p])]
            others += term
            size += Swift.abs(term)
            scale = Swift.max(scale, Swift.abs(lp.aT.values[p]))
        }
        let read = asRead ? sideReading(on: lp, at: own.activity + others, feasibility: feasibility) : 0
        let allowed = Swift.max(read, errors * scale * sideReading(on: lp, at: 0, feasibility: feasibility))
            + rounding(size: own.size) + IncumbentRule.roundoff * size
        return [1.0, -1].first { side in
            let bound = side > 0 ? lp.ru[index] : lp.rl[index]
            return bound.isFinite && !(side * ((own.activity - bound) + others) <= allowed)
        }
    }
}

extension IncumbentRule {
    /// Whether the search takes `point` on `lp` by this rule: `admits`, and no row with continuous columns refuses its
    /// whole values (`refusingIntegerRows`).
    ///
    /// `admits` alone lets a point miss such a row by its allowance for rounding, 2.2e-12 of the terms' size, which is
    /// for the values an LP solve computed, and by its tolerance on a column times the column's coefficient. Both are
    /// whole units of the model where the numbers are large enough, and a point that no values of its continuous
    /// columns complete is worth more than the optimum.
    static func takes(_ point: [Double], on lp: CompiledLP, feasibility: Double) -> Bool {
        admits(point, on: lp, feasibility: feasibility)
            && refusingIntegerRows(of: lp, at: point, feasibility: feasibility, onlyMixed: true).isEmpty
    }

    /// The rows of `lp` that have continuous columns and that `point`, whole in its integer columns, is beyond a side of by
    /// more than an engine's error in the continuous ones (`IntegerRow.side(on:leftOpenBy:asRead:feasibility:)`), each with
    /// that side. Its whole values may be those of a point of the model; the others are not.
    ///
    /// `errors` is how many times that error is let pass: 1 where an LP says at once what completes the point, more where
    /// a point is lost by the answer.
    static func openRows(
        of lp: CompiledLP, at point: [Double], asRead: Bool, errors: Double = 1, feasibility: Double
    ) -> [(row: IntegerRow, side: Double)] {
        guard lp.hasIntegerColumns, lp.integerColumns.count < lp.n else { return [] }
        let isInteger = lp.integerMask()
        return (0..<lp.m).compactMap { i in
            guard lp.rl[i] > -.infinity || lp.ru[i] < .infinity,
                let row = IntegerRow(mixed: i, of: lp, isInteger: isInteger, feasibility: feasibility),
                let side = row.side(on: lp, leftOpenBy: point, asRead: asRead, errors: errors, feasibility: feasibility)
            else { return nil }
            return (row, side)
        }
    }
}

extension CompiledLP {
    /// This problem with the terms of its fixed integer columns taken into the sides of the rows that have continuous
    /// columns; this one as it is where there are none. The columns stay, with their costs and bounds, so points,
    /// reduced costs and row multipliers have the same places in both.
    ///
    /// The two have the same points (`verification/lean/MixedRows.lean`, `terms_taken_into_the_side`). What changes is
    /// what an engine sees: the row in the scale of the columns that it has values to find for, and not in that of
    /// terms that are decided. A sum that can round (`IntegerRow.rounding`) moves the sides outward by that. O(nonzeros).
    func withWholeTermsInTheSides() -> CompiledLP {
        let isInteger = integerMask()
        func isDecided(_ j: Int) -> Bool { isInteger[j] && xl[j] == xu[j] && xl[j] == xl[j].rounded() }
        var (lower, upper) = (rl, ru)
        var isMoved = [Bool](repeating: false, count: m)
        for i in 0..<m where rl[i] > -.infinity || ru[i] < .infinity {
            var (activity, size, terms, isWhole, isMixed) = (0.0, 0.0, 0, true, false)
            for p in aT.colStart[i]..<aT.colStart[i + 1] where aT.values[p] != 0 {
                let (j, a) = (Int(aT.rowIndex[p]), aT.values[p])
                if !isInteger[j] { isMixed = true }
                guard isDecided(j) else { continue }
                activity += a * xl[j]
                size += Swift.abs(a * xl[j])
                terms += 1
                if a != a.rounded() { isWhole = false }
            }
            guard isMixed, terms > 0, size.isFinite else { continue }
            let rounding = IntegerRow.rounding(size: size, terms: terms, isWhole: isWhole)
            (lower[i], upper[i], isMoved[i]) = ((rl[i] - activity) - rounding, (ru[i] - activity) + rounding, true)
        }
        guard isMoved.contains(true) else { return self }
        var (start, index, values) = ([0], [Int32](), [Double]())
        for j in 0..<n {
            let isOut = isDecided(j)
            for p in a.colStart[j]..<a.colStart[j + 1] where !(isOut && isMoved[Int(a.rowIndex[p])]) {
                index.append(a.rowIndex[p])
                values.append(a.values[p])
            }
            start.append(index.count)
        }
        return CompiledLP(
            a: SparseCSC(rows: a.rows, cols: a.cols, colStart: start, rowIndex: index, values: values), c: c, c0: c0,
            sense: sense, xl: xl, xu: xu, rl: lower, ru: upper, integerColumns: integerColumns, names: names,
            scaling: scaling)
    }
}

extension TreeSearch {
    /// The rows of the problem as given that `point` leaves open (`IncumbentRule.openRows`).
    func uncompletedRows(at point: [Double], asRead: Bool = false) -> [(row: IntegerRow, side: Double)] {
        IncumbentRule.openRows(
            of: reduction?.original ?? given ?? lp, at: reduction?.expandPrimal(point) ?? point, asRead: asRead,
            feasibility: feasibility)
    }

    /// The best point of the node with the bounds `changes` that has the whole values of `point`: the node's LP with
    /// every integer column fixed there and their terms in the sides (`CompiledLP.withWholeTermsInTheSides`), solved
    /// whole. `iterations` counts what that takes.
    func completion(
        of point: [Double], in changes: [BoundChange], state: State, gate: inout WorkGate, iterations: inout Int
    ) async throws -> Completion {
        var fixed = changes
        for column in lp.integerColumns {
            let value = point[Int(column)]
            merge(BoundChange(column: column, lower: value, upper: value), into: &fixed)
        }
        let whole = try await solveWhole(fixed, takingWholeTermsOut: true, state: state, gate: &gate)
        iterations += whole.iterations
        switch whole.outcome {
        case .infeasible:
            // The sides as they stand leave no values, and one that was computed is read further out.
            return uncompletedRows(at: point, asRead: true).isEmpty ? .open : .impossible
        case .optimal(_, let x, _):
            let completed = roundedToIntegers(x)
            return uncompletedRows(at: completed, asRead: true).isEmpty ? .point(completed) : .open
        case .cutoff, .unbounded, .limit:
            return .open
        }
    }

    /// What follows a node whose LP point, rounded (`solution`), the search would take although its continuous columns
    /// leave a row open (`uncompletedRows`); `nil` for every other point, and where an LP cannot tell what completes this
    /// one (`Completion.open`): the point is judged as any other then.
    ///
    /// Its objective is that of continuous values which the row does not allow, and it can be better than the optimum.
    /// So the point is completed first (`completion`), and what is offered is the completed one. The node's bound is
    /// that of the same LP: if it is not at the cutoff now, the LP is solved whole, with the terms of the columns that
    /// the node fixes in the sides, and that is the end of it where the engine only held a row loosely. Beside large
    /// terms it is not: the node may hold better points with other whole values, worth more than the completed one and
    /// less than the LP says. Then it is split at a whole value of the row, as where a row refuses the point
    /// (`integerRowRefusal`): the parts are smaller, and the splits end with the row's integer columns fixed, where the
    /// whole solve has the right point and the right bound. A leaf that is left without a split all the same keeps its
    /// bound, and the search does not end with a proof.
    func expandUncompleted(
        _ solution: [Double], node: Node<State>, changes: [BoundChange], bound: Double, state: State,
        worker: inout Engine.Worker, gate: inout WorkGate, scratch: inout WorkerScratch, solvedWhole: Bool,
        iterations: inout Int
    ) async throws -> Expansion<State>? {
        let open = uncompletedRows(at: solution)
        guard !open.isEmpty else { return nil }
        let (problem, whole) = (reduction?.original ?? given ?? lp, reduction?.expandPrimal(solution) ?? solution)
        guard isFeasible(solution) || FinalCheck.isTakenByTheSearch(whole, on: problem, feasibility: feasibility) else {
            return nil
        }
        var hasPoint = false
        switch try await completion(of: solution, in: changes, state: state, gate: &gate, iterations: &iterations) {
        case .open:
            return nil
        case .impossible:
            break
        case .point(let completed):
            if isFeasible(completed) {
                await offer(objective: lp.internalObjective(at: completed), x: completed, node: node.id, source: "lp")
            } else if await takenAsTheFinalCheckDoes(completed, node: node.id) == nil {
                return nil
            }
            hasPoint = true
        }
        if bound >= currentCutoff() { return closed(bound: bound, iterations: iterations) }
        if !solvedWhole {
            var expansion = try await expandSolvedWhole(
                node: node, changes: changes, bound: bound, point: hasPoint ? nil : solution, hasPoint: hasPoint,
                takingWholeTermsOut: true, state: state, worker: &worker, gate: &gate, scratch: &scratch)
            expansion.iterations += iterations
            return expansion
        }
        guard let split = integerRowRefusal(of: solution, in: changes, open: open), goesOn(with: split) else {
            // The point as it is belongs to no answer: its best completion is known, or that it has none.
            if !hasPoint { await tree.leaveUnresolved(bound: bound, path: describe(changes)) }
            return Expansion(children: [], iterations: iterations, pruned: bound)
        }
        return Expansion(children: nodes(after: split, of: node, changes, bound: bound, state: state), iterations: iterations)
    }
}

/// What the continuous columns of a row leave of a point's whole values (`TreeSearch.completion`).
enum Completion {
    /// The point with their best values beside the whole ones.
    case point([Double])
    /// There are none: the rows have no point with these whole values.
    case impossible
    /// The LP has no answer, or one that leaves a row as open as before.
    case open
}
