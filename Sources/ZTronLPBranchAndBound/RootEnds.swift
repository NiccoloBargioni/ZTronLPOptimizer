// How far from the model as written a point may lie to be one that `.optimal` speaks of
// (specification v0.2 §13.17, item 75, finding F1 of the closing review of group TRE-01, and items 92
// and 100, whose models draw the line).

import ZTronLPCore
import ZTronLPNumerics

/// The ends that the rows of a problem leave each column where nothing is branched on: rule M1 (§7.3) on
/// the problem as given, run on until no end moves, an integer column between its bounds like any other
/// and no end rounded to a whole number. Each is rounded outward, so no point that the problem has as
/// written lies beyond one (`verification/lean/ClosedOnTheRule.lean`, `no_point_beyond_the_ends`).
///
/// **What they are for.** The rule for incumbents lets a point miss a row by 1e-7 of the row's unit
/// (`IncumbentRule.admits`), and what that is worth to a column depends on the entry that the column has
/// there. With an entry of 1e-4 it is worth 1e-3 of the column, and behind a second row it can be worth a
/// whole one: seed 1305 of item 92, whose optimum is 4.25 (HiGHS 1.16.1 answers that too), has an admitted
/// point worth 4.0733 that lies 0.0133 beyond the ends. So a search asks for the points of the rule that
/// lie at most `BranchAndBoundConstants.rootEndsReach` beyond these ends, in each column's own units, and
/// for no others (`RuleReading`, `AdmittedPoints`): `.optimal` is said of the optimum among those.
///
/// **Where two ends cross** the problem has no point as written, and the last places of one row can be all
/// that says so: `1000·y + 0.001·z = 1000.001` is missed by 2.4e-14 at y = z = 1. The run goes on, as M1
/// does within its tolerance, or the other columns would be left without their ends: seed 1305 behind
/// that row was answered 4.0733 by a run that stopped. An end that crosses the other by at most
/// `BranchAndBoundConstants.rootEndsStep` meets it. Beyond that the column keeps both, and a row reads it
/// where the line lets it lie, `rootEndsReach` beyond them, so the ends of the others leave out no point
/// of the line on its account. Where a column has no value left within the line the run is over.
///
/// It also stops at a limit on its work, and does not go on for a step below `rootEndsStep`. An end that
/// is left further out by either lets in more points, and none less.
struct RootEnds: Sendable {
    private(set) var lower: [Double]
    private(set) var upper: [Double]
    private let isInteger: [Bool]

    /// O(nonzeros) for each of at most `BranchAndBoundConstants.rootEndsSweeps` sweeps.
    init(of problem: CompiledLP) {
        (lower, upper, isInteger) = (problem.xl, problem.xu, problem.integerMask())
        let hasASide = (0..<problem.m).map { problem.rl[$0] > -.infinity || problem.ru[$0] < .infinity }
        var isWaiting = hasASide
        var sweep = (0..<problem.m).filter { hasASide[$0] }
        var work = BranchAndBoundConstants.rootEndsSweeps * problem.aT.values.count
        while !sweep.isEmpty {
            var next: [Int] = []
            for i in sweep {
                guard work > 0 else { return }
                work -= problem.aT.colStart[i + 1] - problem.aT.colStart[i]
                isWaiting[i] = false
                guard let moved = tighten(by: i, of: problem) else { return }
                for j in moved {
                    for p in problem.a.colStart[j]..<problem.a.colStart[j + 1] {
                        let row = Int(problem.a.rowIndex[p])
                        if hasASide[row], !isWaiting[row] {
                            isWaiting[row] = true
                            next.append(row)
                        }
                    }
                }
            }
            sweep = next
        }
    }

    /// Moves the ends that row `i` of `problem` leaves its columns, and returns the columns with one that
    /// moved by more than `BranchAndBoundConstants.rootEndsStep`; `nil` where a column has no value left
    /// within the line.
    private mutating func tighten(by i: Int, of problem: CompiledLP) -> [Int]? {
        let aT = problem.aT, entries = aT.colStart[i]..<aT.colStart[i + 1]
        var moved: [Int] = []
        for (side, isUpperSide) in [(problem.ru[i], true), (problem.rl[i], false)] where side.isFinite {
            // Below an upper side every term counts with its least value, above a lower one with its
            // greatest. The sum is kept in two doubles, so that a term can be taken out of it again
            // beside others that are 1e12 times as large.
            func end(_ p: Int) -> Double {
                let j = Int(aT.rowIndex[p])
                let reach = lower[j] > upper[j] ? BranchAndBoundConstants.rootEndsReach : 0
                return (aT.values[p] > 0) == isUpperSide ? lower[j] - reach : upper[j] + reach
            }
            var (high, low, size, open) = (0.0, 0.0, 0.0, 0)
            for p in entries where aT.values[p] != 0 {
                guard end(p).isFinite else {
                    open += 1
                    continue
                }
                let (product, error) = twoProduct(aT.values[p], end(p))
                let (sum, lost) = twoSum(high, product)
                (high, low, size) = (sum, low + (error + lost), size + product.magnitude)
            }
            guard open <= 1, size.isFinite else { continue }
            // More than the sums below can be off by: with n terms n² · 2^-106 of their sizes.
            let terms = Double(entries.count + 2)
            let doubt = terms * terms * 0x1p-104 * (size + side.magnitude)
            for p in entries where aT.values[p] != 0 && open == (end(p).isFinite ? 0 : 1) {
                let (j, a) = (Int(aT.rowIndex[p]), aT.values[p])
                // What the side leaves the term of column j: the side less all the others.
                let (product, error) = open == 0 ? twoProduct(a, end(p)) : (0, 0)
                let (first, lost) = twoSum(side, -high)
                let (rest, lostToo) = twoSum(first, product)
                let quotient = (rest + ((lost + lostToo) + (error - low))) / a
                let margin = quotient.magnitude * 0x1p-51 + doubt / a.magnitude
                guard quotient.isFinite, margin.isFinite else { continue }
                let step: Double
                if (a > 0) == isUpperSide {
                    var found = (quotient + margin).nextUp
                    if found < lower[j], lower[j] - found <= BranchAndBoundConstants.rootEndsStep { found = lower[j] }
                    guard found < upper[j] else { continue }
                    (step, upper[j]) = (upper[j] - found, found)
                } else {
                    var found = (quotient - margin).nextDown
                    if found > upper[j], found - upper[j] <= BranchAndBoundConstants.rootEndsStep { found = upper[j] }
                    guard found > lower[j] else { continue }
                    (step, lower[j]) = (found - lower[j], found)
                }
                if lower[j] - upper[j] > 2 * BranchAndBoundConstants.rootEndsReach { return nil }
                if step > BranchAndBoundConstants.rootEndsStep { moved.append(j) }
            }
        }
        return moved
    }

    /// `problem`, the one that these are the ends of with its sides moved out
    /// (`CompiledLP.withSidesAsAdmitted`), over the values that lie at most `share` of
    /// `BranchAndBoundConstants.rootEndsReach` beyond the ends; an integer column has the whole numbers
    /// within all of it. `nil` where a column has no value left.
    func narrowing(_ problem: CompiledLP, share: Double = 1) -> CompiledLP? {
        var (xl, xu) = (problem.xl, problem.xu)
        for j in xl.indices {
            let reach = (isInteger[j] ? 1 : share) * BranchAndBoundConstants.rootEndsReach
            let (least, most) = (lower[j] - reach, upper[j] + reach)
            // The 0 added makes a 0 of a −0.
            xl[j] = Swift.max(xl[j], isInteger[j] ? least.rounded(.up) + 0 : least)
            xu[j] = Swift.min(xu[j], isInteger[j] ? most.rounded(.down) + 0 : most)
            if xl[j] > xu[j] { return nil }
        }
        return problem.withColumnBounds(xl: xl, xu: xu)
    }

    /// Whether `point`, whole in its integer columns, lies at most `BranchAndBoundConstants.rootEndsReach`
    /// beyond every end. A continuous column has what the rule for incumbents adds for the rounding of a
    /// computed value (`IncumbentRule.roundoff` of the end) beside it: that is no room for a better point,
    /// and `narrowing` leaves none of it to an LP.
    func hold(_ point: [Double]) -> Bool {
        point.indices.allSatisfy { j in
            func isWithinReach(_ distance: Double, of end: Double) -> Bool {
                guard end.isFinite else { return true }
                let rounding = isInteger[j] ? 0 : IncumbentRule.roundoff * end.magnitude
                return distance <= BranchAndBoundConstants.rootEndsReach + rounding
            }
            return isWithinReach(lower[j] - point[j], of: lower[j]) && isWithinReach(point[j] - upper[j], of: upper[j])
        }
    }
}
