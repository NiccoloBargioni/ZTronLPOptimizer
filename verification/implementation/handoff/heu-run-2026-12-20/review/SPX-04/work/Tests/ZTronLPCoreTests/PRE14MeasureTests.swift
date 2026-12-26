// A measurement taken before group PRE-14 is built (2026-12-13): how far a pair of the
// detection is from an exact multiple, entry by entry, on the 100 instances with planted
// duplicate rows, and what a check of that distance against the column bounds would let
// through. It judges nothing about the merge, which does not exist yet; it holds the
// numbers the rows of PRE-14 are written from.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct PRE14MeasureTests {
    /// The base of the planted instances, as `PresolveTests` builds it.
    static func plantingBase(_ seed: UInt64) -> ConstructedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        return InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
    }

    /// The active entries of a row with a value that is not 0, by column.
    static func entries(_ workspace: PresolveWorkspace, _ row: Int) -> [(column: Int, value: Double)] {
        let aT = workspace.lp.aT
        var result: [(column: Int, value: Double)] = []
        for p in aT.range(ofColumn: row) {
            let column = Int(aT.rowIndex[p])
            let value = aT.values[p]
            if workspace.columnActive[column], value != 0 { result.append((column, value)) }
        }
        return result.sorted { $0.column < $1.column }
    }

    /// For every pair the detection returns on the 600 planted duplicates: the residual
    /// `fl(λ·a_ij − a_kj)` of every entry (one rounding, by a fused product), and
    /// E = Σ |residual_j|·max(|xl_j|, |xu_j|), a term with residual 0 counting 0 whatever
    /// the bound. Beside it the bound that does not measure:
    /// R = 1e-10·(1 + 1e-5)·Σ |a_kj|·max(|xl_j|, |xu_j|) (the reviewer's note for PRE-14).
    @Test func howFarThePlantedPairsAreFromExactMultiples() {
        let tau = Tolerances.default.primalFeasibility
        var pairs = 0
        var exact = 0
        var inexactBounded = 0
        var inexactBoundedOver = 0
        var inexactUnbounded = 0
        var worstE = 0.0
        var worstRelative = 0.0
        var reviewerPasses = 0
        var reviewerOver = 0
        var reviewerInfinite = 0
        var byFactor: [Double: (pairs: Int, exact: Int, unbounded: Int)] = [:]
        for seed in UInt64(0)..<100 {
            let instance = InstanceGenerator.planted(Self.plantingBase(seed), rows: 6, seed: seed, kinds: [.duplicate])
            let workspace = PresolveWorkspace(instance.lp, tolerances: .default, mode: .full)
            let factorOf = Dictionary(uniqueKeysWithValues: instance.plantedRows.map { ($0.index, $0.factor ?? .nan) })
            for pair in workspace.duplicateRowPairs() {
                guard let factor = factorOf[pair.removed] else { continue }
                let kept = Self.entries(workspace, pair.kept)
                let removed = Self.entries(workspace, pair.removed)
                #expect(kept.map { $0.column } == removed.map { $0.column })
                pairs += 1
                var allZero = true
                var e = 0.0
                var r = 0.0
                for (p, q) in zip(kept, removed) {
                    let residual = abs((-q.value).addingProduct(pair.ratio, p.value))
                    let bound = max(abs(workspace.xl[p.column]), abs(workspace.xu[p.column]))
                    if residual != 0 {
                        allZero = false
                        e += residual * bound
                        worstRelative = max(worstRelative, residual / abs(q.value))
                    }
                    r += abs(q.value) * bound
                }
                r *= PresolveWorkspace.duplicateRatioTolerance * (1 + 1e-5)
                var tally = byFactor[factor] ?? (0, 0, 0)
                tally.pairs += 1
                if allZero {
                    exact += 1
                    tally.exact += 1
                } else if e.isFinite {
                    if e <= tau { inexactBounded += 1 } else { inexactBoundedOver += 1 }
                    worstE = max(worstE, e)
                } else {
                    inexactUnbounded += 1
                    tally.unbounded += 1
                }
                byFactor[factor] = tally
                if !r.isFinite { reviewerInfinite += 1 } else if r <= tau { reviewerPasses += 1 } else { reviewerOver += 1 }
            }
        }
        let factors = byFactor.keys.sorted().map { "λ = \($0): \(byFactor[$0]!.pairs) pairs, \(byFactor[$0]!.exact) exact, \(byFactor[$0]!.unbounded) not exact with an infinite bound" }
        print("PRE-14 measure: \(pairs) planted pairs; \(exact) exact in every entry; not exact: \(inexactBounded) with E ≤ τ, \(inexactBoundedOver) with E > τ, \(inexactUnbounded) with an infinite bound on an entry that is not exact; worst finite E \(worstE); worst residual over |a_kj| \(worstRelative); the bound that does not measure: \(reviewerPasses) ≤ τ, \(reviewerOver) > τ, \(reviewerInfinite) infinite; \(factors.joined(separator: "; "))")
        #expect(pairs == 600)
        #expect(exact + inexactBounded + inexactBoundedOver + inexactUnbounded == pairs)
    }
}
