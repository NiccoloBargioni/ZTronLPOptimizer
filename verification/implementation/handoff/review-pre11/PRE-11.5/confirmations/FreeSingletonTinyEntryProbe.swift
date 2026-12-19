import Testing
import ZTronLPCore
import ZTronLPNumerics

/// Probe (review of PRE-11.5): the comment says the expanded basis is nonsingular exactly when
/// the reduced one is, because the entry is not 0. In doubles the engines' factorization has a
/// singularity tolerance; a tiny entry that P6 takes (q finite) gives a 1×1 basis [a].
@Suite("PRE-11.5 review probe")
struct FreeSingletonTinyEntryProbe {
    @Test(arguments: [1e-6, 1e-12, 1e-20, 1e-300])
    func aTinyEntryStillFactors(_ a: Double) throws {
        let lp = denseLP(rows: [[a, 1]], rl: [1], ru: [1], c: [1e-12, 0], xl: [-.infinity, 0], xu: [.infinity, 2])
        let pre = Presolve.run(lp, options: .init(rules: [.freeColumnSingletons]))
        try #require(pre.statistics.fired(.freeColumnSingletons) == 1)
        let basis = pre.expandBasis(Basis(status: [.atLower], basic: []))
        #expect(basis.basic == [0])
        var lu = DenseLUBasis()
        var ok = true
        do { try lu.refactor(basic: basis.basic, lp: lp) } catch { ok = false }
        #expect(ok, "a = \(a): the expanded basis does not factor")
    }
}
