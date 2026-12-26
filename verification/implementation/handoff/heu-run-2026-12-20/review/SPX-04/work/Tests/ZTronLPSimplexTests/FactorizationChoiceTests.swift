import Testing
import ZTronLPNumerics
import ZTronLPSimplex

// The rule by which `Simplex` picks its basis factorization, as documented on
// `Simplex.Factorization.automatic`, on `SparseQRBasis` and in README §2.7: by row count only.

@Suite struct FactorizationChoiceTests {
    @Test func automaticPicksByRowCountOnly() {
        let simplex = Simplex()
        #expect(Simplex.denseBasisLimit == 1_500)
        for rows in [0, 1, 100, 1_499, 1_500] {
            #expect(simplex.makeFactorization(rows: rows) is DenseLUBasis, "rows \(rows)")
        }
        for rows in [1_501, 1_502, 10_000, 1_000_000] {
            #expect(simplex.makeFactorization(rows: rows) is SparseQRBasis, "rows \(rows)")
        }
    }

    @Test func anExplicitChoiceIgnoresTheRowCount() {
        for rows in [1, 1_500, 1_501, 1_000_000] {
            #expect(Simplex(factorization: .denseLU).makeFactorization(rows: rows) is DenseLUBasis, "rows \(rows)")
            #expect(Simplex(factorization: .sparseQR).makeFactorization(rows: rows) is SparseQRBasis, "rows \(rows)")
        }
    }
}
