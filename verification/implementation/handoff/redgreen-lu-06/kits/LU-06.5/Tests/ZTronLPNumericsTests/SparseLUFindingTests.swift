// Findings of the author of group LU-04 (steps 1 to 5), written after the kit of step 5: one
// bare test per finding, red while the finding stands. Nothing here is repaired.
// The last two tests are the author's of group LU-05 (steps 1 to 5), written after the kit of
// its step 5: what the initializer of LU-05.1 throws for two bases that are not singular.

import Testing
import ZTronLPCore
@testable import ZTronLPNumerics

private typealias FindingWorkspace = SparseLU.Workspace

/// A workspace written from rows of (position, value), in the order given.
private func findingBuilt(_ rows: [[(Int32, Double)]]) -> FindingWorkspace {
    var built = FindingWorkspace(m: rows.count)
    for (i, row) in rows.enumerated() {
        for (position, value) in row {
            built.rows[i].append(FindingWorkspace.Entry(position: position, value: value))
            built.positionRows[Int(position)].append(Int32(i))
            built.rowCount[i] += 1
            built.colCount[Int(position)] += 1
            built.largest = max(built.largest, value.magnitude)
        }
    }
    return built
}

@Suite struct SparseLUFindingTests {
    /// Rows LU-04.6 and LU-07.3 expect a fill ratio of at least 1. An entry that cancels is
    /// in B and not in the factors: on the second example of E7 the ratio is 6/7.
    @Test func theFillRatioIsAtLeastOneAsRowsLU046AndLU073Say() {
        var workspace = findingBuilt([[(0, 2), (1, 1)], [(0, 4), (1, 2), (2, 1)], [(1, 1), (2, 1)]])
        let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(count == 3)
        #expect(workspace.fillRatio >= 1, "fill ratio \(workspace.fillRatio)")
    }

    /// The drop tolerance is absolute where the singularity tolerance is relative to the
    /// largest entry: a well conditioned matrix with entries of 1e-15 loses its update
    /// (1.5e-15 is below 1e-14) and is not factored.
    @Test func aWellConditionedMatrixOfSmallEntriesIsFactored() {
        var workspace = findingBuilt([[(0, 2e-15), (1, 1e-15)], [(0, 1e-15), (1, 2e-15)]])
        let count = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(count == 2, "\(count) pivots of 2")
    }

    /// The doc of `factorize` says the factors do not depend on the order of the entries
    /// inside a row. On a singular matrix they do: after the pivot on (0, 0), positions 1
    /// and 2 are both singletons of row 1, and the one that row 0 names first is taken.
    @Test func thePivotsOfASingularMatrixDoNotDependOnTheOrderInsideARow() {
        var ascending = findingBuilt([[(0, 1), (1, 2), (2, 3)], [(1, 4), (2, 5)], []])
        var descending = findingBuilt([[(0, 1), (2, 3), (1, 2)], [(1, 4), (2, 5)], []])
        let first = ascending.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        let second = descending.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        #expect(first == 2 && second == 2)
        #expect(ascending.pivots.map(\.position) == descending.pivots.map(\.position), "\(ascending.pivots.map(\.position)) and \(descending.pivots.map(\.position))")
    }

    /// The second finding above, through the initializer of LU-05.1: the basis
    /// 1e-15 · [[2, 1], [1, 2]] (condition number 3) is thrown as `.singular`.
    @Test func theInitializerFactorsAWellConditionedBasisOfSmallEntries() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 2e-15), (1, 0, 1e-15), (0, 1, 1e-15), (1, 1, 2e-15)]),
            c: [0, 0], xl: [0, 0], xu: [1, 1], rl: [0, 0], ru: [1, 1])
        #expect(throws: Never.self) { _ = try SparseLU(basic: [0, 1], lp: lp) }
    }

    /// S8 (b) of `verification/lean/SparseLUSolves.lean`, through the initializer: the basis
    /// diag(1e12, −1), a structural column beside the logical of row 1, is invertible, and
    /// the −1 is below 1e-11 times the largest entry: thrown as `.singular`.
    @Test func theInitializerFactorsALogicalBesideAnEntryOf1e12() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 1, [(0, 0, 1e12)]),
            c: [0], xl: [0], xu: [1], rl: [0, 0], ru: [1, 1])
        #expect(throws: Never.self) { _ = try SparseLU(basic: [0, 2], lp: lp) }
    }
}

// The author's of steps LU-06.1 and LU-06.2, written after the kit of step 2: one finding, in
// the dense factorization, seen beside the sparse report on the same basis.
extension SparseLUFindingTests {
    /// The case data of `aRepeatedColumnIsReportedAndRepaired`, seed 1: column 2 in
    /// positions 3 and 9 and nowhere else, so the basis is one short of full rank, and with
    /// position 9 alone replaced by a logical it is invertible (the sparse report names
    /// position 9 alone). `DenseLUBasis` reports two positions, 9 and 11: position 11 holds
    /// a column that depends on no other, and the repair puts it out of the basis.
    @Test func theDenseReportOfOneRepeatedColumnNamesOnePosition() {
        let lp = matrixLP(rows: 14, density: 0.3, seed: 1)
        var basic = mixedBasis(lp, structural: 0.8, seed: 51)
        basic[3] = 2
        basic[9] = 2
        var reported: [Int32] = []
        var dense = DenseLUBasis()
        do { try dense.refactor(basic: basic, lp: lp) } catch {
            if case .singular(let positions, _) = error { reported = positions }
        }
        #expect(reported == [9], "\(reported)")
    }
}

// The author's of step LU-06.4, written after the kit of step 4: one finding, in the dense
// factorization, which the simplex uses today.
extension SparseLUFindingTests {
    /// The basis diag(1e12, −1) of the finding above (a structural column beside the logical
    /// of row 1), through `DenseLUBasis`: invertible, solved by one division a row, and
    /// thrown as `.singular(positions: [1], rows: [1])`: the −1 is below 1e-11 times the
    /// largest pivot. The same rule refuses each of the 40 bases of LU-04 with one column
    /// times 1e12, 1e15, 1e-12 or 1e-15
    /// (`SparseLUTests.howOftenABasisWithOneScaledColumnIsCalledSingular`).
    @Test func theDenseFactorizationFactorsALogicalBesideAnEntryOf1e12() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 1, [(0, 0, 1e12)]),
            c: [0], xl: [0], xu: [1], rl: [0, 0], ru: [1, 1])
        var dense = DenseLUBasis()
        #expect(throws: Never.self) { try dense.refactor(basic: [0, 2], lp: lp) }
    }
}
