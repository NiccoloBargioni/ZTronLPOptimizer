import Testing
import ZTronLPCore

// `CompiledLP.farkasCheck`: whether a combination of the rows proves infeasibility.

@Suite struct FarkasCheckTests {
    static let inf = Double.infinity

    static func lp(rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double]) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: xl.count, entries),
            c: [Double](repeating: 0, count: xl.count), xl: xl, xu: xu, rl: rl, ru: ru)
    }

    /// x + y ≤ 1 and x + y ≥ 3 with x, y ≥ 0.
    static func crossedRows() -> CompiledLP {
        lp(rows: [[1, 1], [1, 1]], rl: [-inf, 3], ru: [1, inf], xl: [0, 0], xu: [inf, inf])
    }

    @Test func aProofCertifiesAndItsNegativeDoesNot() {
        let lp = Self.crossedRows()
        let proof = lp.farkasCheck([-1, 1])
        #expect(proof.value == 2 && proof.certifies)
        #expect(lp.farkasCheck([-4, 4]).value == 8)
        let negative = lp.farkasCheck([1, -1])
        #expect(negative.value == -.infinity && !negative.certifies)
        #expect(CompiledLP.farkasCheck([-1, 1], matrix: lp.a, lower: lp.xl + lp.rl, upper: lp.xu + lp.ru) == proof)
    }

    @Test func aFeasibleProblemHasNoCertificate() {
        // x + y ≤ 3 and x + y ≥ 3: feasible.
        let lp = Self.lp(rows: [[1, 1], [1, 1]], rl: [-Self.inf, 3], ru: [3, Self.inf], xl: [0, 0], xu: [Self.inf, Self.inf])
        for ray in [[-1.0, 1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, -1.0], [0.0, 1.0], [-1.0, 0.0]] {
            #expect(!lp.farkasCheck(ray).certifies, "\(ray)")
        }
    }

    @Test func aMultiplierOnAMissingBoundProvesNothing() {
        // x0 + 1e-9·x1 ≥ 1 with x0 ≤ 0.5 is feasible at x1 = 5e8: the small entry counts.
        let open = Self.lp(rows: [[1, 1e-9]], rl: [1], ru: [Self.inf], xl: [0, 0], xu: [0.5, Self.inf])
        #expect(open.farkasCheck([1]).value == -.infinity)
        // With x1 ≤ 1e8 the same row is a proof: 1 − 0.5 − 0.1.
        let boxed = Self.lp(rows: [[1, 1e-9]], rl: [1], ru: [Self.inf], xl: [0, 0], xu: [0.5, 1e8])
        let check = boxed.farkasCheck([1])
        #expect(check.certifies && abs(check.value - 0.4) <= 1e-12)
    }

    @Test func aNegligibleMultiplierOnAMissingBoundIsDropped() {
        // The third row, x ≤ 7, has no lower bound.
        let lp = Self.lp(
            rows: [[1, 1], [1, 1], [1, 0]], rl: [-Self.inf, 3, -Self.inf], ru: [1, Self.inf, 7], xl: [0, 0],
            xu: [Self.inf, Self.inf])
        let dust = lp.farkasCheck([-1, 1, 1e-12])
        #expect(dust.value == 2 && dust.certifies)
        #expect(lp.farkasCheck([-1, 1, 1e-6]).value == -.infinity)
    }

    @Test func theValueIsExact() {
        // Stored, 0.1 is 3602879701896397·2⁻⁵⁵ and 0.3 is 10808639105689190·2⁻⁵⁵: with x = 3,
        // 0.1·x exceeds 0.3 by exactly 2⁻⁵⁵. So 0.1·x ≤ 0.3 is infeasible, and 0.1·x ≥ 0.3 is not.
        let atMost = Self.lp(rows: [[0.1]], rl: [-Self.inf], ru: [0.3], xl: [3], xu: [3])
        let proof = atMost.farkasCheck([-1])
        #expect(proof.value == 0x1p-55 && proof.certifies)
        let atLeast = Self.lp(rows: [[0.1]], rl: [0.3], ru: [Self.inf], xl: [3], xu: [3])
        #expect(atLeast.farkasCheck([1]).value == -0x1p-55)
        #expect(!atLeast.farkasCheck([1]).certifies && !atLeast.farkasCheck([-1]).certifies)
    }

    @Test func malformedRaysNeverCertify() {
        let lp = Self.crossedRows()
        #expect(!lp.farkasCheck([-1]).certifies)
        #expect(!lp.farkasCheck([-1, .nan]).certifies)
        #expect(!lp.farkasCheck([-1, .infinity]).certifies)
        let zero = lp.farkasCheck([0, 0])
        #expect(zero.value == 0 && !zero.certifies)
    }
}
