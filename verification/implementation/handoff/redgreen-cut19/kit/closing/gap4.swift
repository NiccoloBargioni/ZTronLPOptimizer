
extension MIRCutTests {
    // MARK: The closing review of CUT-19, finding 4

    /// Finding 4: the flags say what an integer column is, and nothing compares them with the
    /// problem. A continuous column flagged as an integer comes out as an integer term measured
    /// from its bound rounded outward. The row is still the base (the slack is kept); what
    /// does not hold is that x̄ is an integer, which the doc of `SubstitutedRow` now says is
    /// the caller's to keep.
    @Test func aContinuousColumnFlaggedAsAnIntegerIsTakenAsOne() {
        // 2x + 3z ≤ 9 with x continuous in [0.5, 3.5] at 0.75 and z integer in [0, 2] at 1.
        let lp = denseMIP(
            c: [0, 0], rows: [[2, 3]], rl: [-inf], ru: [9], xl: [0.5, 0], xu: [3.5, 2], integer: [1])
        let base = MIRCuts.mirBases(row: 0, lp: lp)[0]
        let point = [0.75, 1.0]
        // With the problem's own flags x is a continuous column on its lower bound, 0.5.
        let own = Self.substituted(base, at: point, lp: lp)
        #expect(own?.integerTerms == [.init(column: 1, coefficient: 3, complemented: false, upper: 2)])
        #expect(own?.continuousTerms == [.init(column: 0, coefficient: 2, kind: .lowerBound)])
        #expect(own?.rhs == 8)
        // Flagged as an integer it is measured from ⌊0.5⌋ = 0, with the range ⌈3.5⌉ − 0 = 4.
        let flagged = MIRCuts.substituteContinuous(base, x: point, lp: lp, vubs: [:], integer: [true, true])
            .flatMap { MIRCuts.substituteIntegers($0, x: point, lp: lp) }
        #expect(
            flagged
                == SubstitutedRow(
                    integerTerms: [
                        .init(column: 0, coefficient: 2, complemented: false, upper: 4),
                        .init(column: 1, coefficient: 3, complemented: false, upper: 2),
                    ], continuousTerms: [], rhs: 9))
        // The slack of the base at the point, 9 − 1.5 − 3, either way; x̄ = 0.75 is no integer.
        if let own, let flagged {
            #expect(Self.slack(of: own, at: point, lp: lp) == 4.5)
            #expect(Self.slack(of: flagged, at: point, lp: lp) == 4.5)
        }
    }
}
