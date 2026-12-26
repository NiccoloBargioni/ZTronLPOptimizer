# MPR-03.3, the stub the tests are seen red against: the types and the two functions exist
# and compile; `doubleton(row:)` finds nothing, and the integrality of a pair is refused.
C = 'Sources/ZTronLPCore/Constants.swift'
D = 'Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift'

CONSTANTS = '''    // MARK: - Doubleton equations (§7.8, group MPR-03)

    /// `PresolveWorkspace.doubletonMaxColumn`: how many entries in other active rows the
    /// column that a doubleton equation removes may have (§7.8: "at most 4 other entries").
    /// Protects: the matrix from fill: each such entry can add one entry to its row when the
    /// column is substituted.
    static let doubletonMaxColumn = 4

    /// `PresolveWorkspace.doubletonIntegralRatio`: how far `a_k/a_j` and `b/a_j` may lie
    /// from whole numbers, as absolute numbers, for two integer columns of a doubleton
    /// equation to be taken as an integral pair (§7.8: "integral to 1e-9").
    /// Protects: an integer column from being written as a whole combination of another
    /// where the row does not say so. Not by itself (`D8_rounded_row_miss_attained` in
    /// `verification/lean/DoubletonEquations.lean`): the test of the miss stands beside it.
    static let doubletonIntegralRatio = 1e-9

    // MARK: - Probing
'''

TYPES = '''// Rule "doubleton equations" of specification v0.2 §7.8 (group MPR-03).
//
// A doubleton equation is an equality row with two columns left in it:
//
//     a_j·x_j + a_k·x_k = b      which holds exactly when      x_j = p − q·x_k,
//                                                              p = b / a_j,  q = a_k / a_j
//
// (`D1_row_iff_substitution` in `verification/lean/DoubletonEquations.lean`; the file's
// sections D1 to D9 are cited below by number).

extension PresolveWorkspace {
    /// A doubleton equation of the working problem and the roles of its two columns.
    struct Doubleton: Sendable, Equatable {
        /// The row, i.
        let row: Int
        /// The column that leaves the problem, j.
        let removed: Int
        /// The column that stays and stands for both, k.
        let kept: Int
        /// a_j: the entry of the removed column in the row, as the working matrix has it.
        let removedCoefficient: Double
        /// a_k: the entry of the kept column in the row, as the working matrix has it.
        let keptCoefficient: Double
        /// b: the working bound of the row, which is both of its sides.
        let rhs: Double
        /// p of `x_j = p − q·x_k` as the rule uses it: `fl(b / a_j)`; for two integer
        /// columns the whole number that is.
        let constant: Double
        /// q of `x_j = p − q·x_k` as the rule uses it: `fl(a_k / a_j)`; for two integer
        /// columns the whole number that is. Never 0.
        let ratio: Double
        /// Whether both columns are integer. `constant` and `ratio` are then whole.
        let integral: Bool
    }

    /// What the two tests of an integral pair say of one role (x_j removed, x_k kept).
    struct DoubletonIntegrality: Sendable, Equatable {
        /// p̂ and q̂: `b / a_j` and `a_k / a_j` rounded to whole numbers.
        let constant: Double
        let ratio: Double
        /// `|b / a_j − p̂|` and `|a_k / a_j − q̂|`, from fused residuals.
        let constantMiss: Double
        let ratioMiss: Double
        /// The first test, the row's: both within `doubletonIntegralRatio`, and q̂ not 0.
        let ratiosAreWhole: Bool
        /// The second test (D8): what the rounded pair misses the row by over the box of
        /// x_k is below half a unit and within the feasibility tolerance.
        let missIsTolerated: Bool

        var accepted: Bool { ratiosAreWhole && missIsTolerated }
    }

    /// `CoreConstants.doubletonMaxColumn`, 4.
    static let doubletonMaxColumn = CoreConstants.doubletonMaxColumn

    /// `CoreConstants.doubletonIntegralRatio`, 1e-9.
    static let doubletonIntegralRatio = CoreConstants.doubletonIntegralRatio
'''

STUB = TYPES + '''
    /// STUB of step MPR-03.3.
    func doubletonIntegrality(
        removedCoefficient: Double, keptCoefficient: Double, rhs: Double, kept: Int
    ) -> DoubletonIntegrality {
        DoubletonIntegrality(
            constant: 0, ratio: 0, constantMiss: .infinity, ratioMiss: .infinity, ratiosAreWhole: false,
            missIsTolerated: false)
    }

    /// STUB of step MPR-03.3: no row is a doubleton equation.
    func doubleton(row: Int) -> Doubleton? {
        nil
    }
}
'''

EDITS = [
    ('replace', C, '    // MARK: - Probing\n', CONSTANTS),
    ('write', D, STUB),
]
