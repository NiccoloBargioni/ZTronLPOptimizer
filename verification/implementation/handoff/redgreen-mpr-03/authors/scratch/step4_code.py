# MPR-03.4, the code: applied on top of step4_stub.py.
import runpy, pathlib
HERE = pathlib.Path(__file__).parent
_stub = runpy.run_path(str(HERE / 'step4_stub.py'))
STUB = _stub['STUB']
TYPE = _stub['TYPE']

D = 'Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift'

TYPE_OLD = '''
// MARK: - MPR-03.4: the bounds of the column that leaves

extension PresolveWorkspace {
'''

TYPE_NEW = '''
// MARK: - MPR-03.4: the bounds of the column that leaves

//
// x_j leaves with its bounds, and x_k has to keep it inside them: `l_j ≤ p − q·x_k ≤ u_j`.
// Which bound of x_j gives which end of x_k depends on the sign of q = a_k/a_j
// (`D4_upper_gives_lower_pos`, `D4_lower_gives_upper_pos`, `D4_lower_gives_lower_neg`,
// `D4_upper_gives_upper_neg`):
//
//     q > 0:   x_k ≥ (b − a_j·u_j) / a_k   from the UPPER bound of x_j,
//              x_k ≤ (b − a_j·l_j) / a_k   from its lower bound;
//     q < 0:   x_k ≥ (b − a_j·l_j) / a_k   from the lower bound of x_j,
//              x_k ≤ (b − a_j·u_j) / a_k   from its upper bound.
//
// An infinite bound of x_j gives no end (`D4_infinite_bound_no_end`). The ends are
// intersected with x_k's own bounds; where the two are equal the bound stays x_k's own
// (the step remembers which column supplied each end, for the basis of MPR-04).
//
// In doubles. A continuous end is the plain quotient, one fused product and one division:
// it can lie either side of the exact end by about two units in its last place, as the
// bound of a singleton row does. Inside, the reduced problem loses the points of that
// sliver; outside, x_j leaves its bound by |q| times the error when x_k sits on the end
// (D9 (e)): at a bound of 1 some 4e-16·|q|, far inside the feasibility tolerance for
// any ratio the rule's 1e8 limit lets through. Nothing is added or taken to cover it.
//
// An integer x_k has its end rounded inward to a whole number, after the snap the
// workspace uses for every integer bound (`integerSnap`): an end computed as
// 3.0000000000000004 is 3, not 4. Without the snap `0.1·x + 0.7·y = 2.5` with x ≤ 4 would
// lose y = 3, its only point (D9 (e): an end too tight loses points; tested). For two
// integer columns the ends are `(p̂ − bound) / q̂`, those of the substitution the rule
// makes.
//
// An end that is not a finite number (an overflow) is none the rule can write: the row is
// then not taken.

extension PresolveWorkspace {
'''
assert TYPE_OLD in TYPE

FUNCTIONS = '''
    /// The bounds x_k gets from `doubleton`, as described above this extension, or `nil`
    /// where an end overflows. Reads the working bounds of both columns and changes
    /// nothing. O(1).
    func doubletonBounds(_ doubleton: Doubleton) -> DoubletonBounds? {
        let j = doubleton.removed
        let k = doubleton.kept
        // The end of x_k that the bound `bound` of x_j gives; `nil`: an infinite bound, no end.
        func end(_ bound: Double) -> Double? {
            guard bound.isFinite else { return nil }
            return doubleton.integral
                ? (doubleton.constant - bound) / doubleton.ratio
                : doubleton.rhs.addingProduct(-doubleton.removedCoefficient, bound) / doubleton.keptCoefficient
        }
        let positive = doubleton.ratio > 0
        let lowerEnd = end(positive ? xu[j] : xl[j])
        let upperEnd = end(positive ? xl[j] : xu[j])
        // An end that overflowed is none to write.
        if let lowerEnd, !lowerEnd.isFinite { return nil }
        if let upperEnd, !upperEnd.isFinite { return nil }
        var lower = xl[k]
        var upper = xu[k]
        var lowerFromRemoved = false
        var upperFromRemoved = false
        if var value = lowerEnd {
            if isInteger[k] { value = (value - integerSnap(value)).rounded(.up) }
            if value > lower {
                lower = value
                lowerFromRemoved = true
            }
        }
        if var value = upperEnd {
            if isInteger[k] { value = (value + integerSnap(value)).rounded(.down) }
            if value < upper {
                upper = value
                upperFromRemoved = true
            }
        }
        return DoubletonBounds(
            lower: lower, upper: upper, lowerFromRemoved: lowerFromRemoved, upperFromRemoved: upperFromRemoved)
    }

    /// Writes `bounds` as the working bounds of the column that stays
    /// (`setBounds(column:lower:upper:)`, so the activity follows), and has the workspace
    /// judge them (`normalizeBounds`): bounds that cross by more than its rule allows end
    /// the run, and the reason comes back. Counts nothing and records nothing: the caller
    /// counts the ends that moved.
    mutating func moveBounds(_ doubleton: Doubleton, to bounds: DoubletonBounds) -> String? {
        let k = doubleton.kept
        if bounds.lowerFromRemoved || bounds.upperFromRemoved {
            setBounds(column: k, lower: bounds.lower, upper: bounds.upper)
        }
        return normalizeBounds(k)
    }
}
'''

EDITS = [
    ('replace', D, STUB, TYPE.replace(TYPE_OLD, TYPE_NEW) + FUNCTIONS),
]
