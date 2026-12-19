
// MARK: - CUT-20.3: the divisors

/// A point in the variables of a relaxed row: the value of each `x̄` and of each `t`.
struct MIRPoint: Sendable, Equatable {
    var integer: [Double]
    var slack: [Double]
}

extension MIRCuts {
    static let maxDivisors = BranchAndBoundConstants.mirMaxDivisors
    static let divisorTolerance = BranchAndBoundConstants.mirDivisorTolerance

    /// A stub for the red run: no divisor.
    static func divisors(_ r: RelaxedRow, at point: MIRPoint) -> [Double] { [] }
}
