# MPR-03.4, the stub the tests are seen red against: the type and the two functions exist and
# compile; the bounds of the column that stays are answered as they are, nothing moves.
D = 'Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift'

TYPE = '''
// MARK: - MPR-03.4: the bounds of the column that leaves

extension PresolveWorkspace {
    /// The box of x_k once it stands for x_j as well: its own bounds, each replaced by the
    /// end a bound of x_j gives it where that is strictly tighter.
    struct DoubletonBounds: Sendable, Equatable {
        let lower: Double
        let upper: Double
        /// Whether the lower end is the one a bound of the removed column gives (`false`:
        /// the kept column's own bound, also where the two are equal).
        let lowerFromRemoved: Bool
        /// The same for the upper end.
        let upperFromRemoved: Bool
    }
'''

STUB = TYPE + '''
    /// STUB of step MPR-03.4: the bounds of the kept column as they are.
    func doubletonBounds(_ doubleton: Doubleton) -> DoubletonBounds? {
        DoubletonBounds(
            lower: xl[doubleton.kept], upper: xu[doubleton.kept], lowerFromRemoved: false, upperFromRemoved: false)
    }

    /// STUB of step MPR-03.4: writes nothing.
    mutating func moveBounds(_ doubleton: Doubleton, to bounds: DoubletonBounds) -> String? {
        nil
    }
}
'''

EDITS = [
    ('append', D, STUB),
]
