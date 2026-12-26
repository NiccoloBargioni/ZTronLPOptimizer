// Notes of group PRE-14 (duplicate rows, merge and postsolve) that had no test: each
// statement the rows, the notes or the author's report make and that the step tests do
// not judge gets its test here (2026-12-13). These pass; they are not findings.

import Testing
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct PRE14NoteTests {
    /// The author's finding in step 3, against a sentence the session had written into row
    /// PRE-14.3 before the build ("on the planted family no duplicate supplies an end") and
    /// against the notes on the planted rows ("a kept end may be one ulp looser for 3 and
    /// −7, never tighter after division"): on a fresh workspace, some planted duplicates do
    /// have an end that is tighter than their source's after the division by the ratio the
    /// detection returns. Counted here by factor, with the largest distance in units of the
    /// last place of the source's end.
    @Test func somePlantedDuplicatesSupplyAnEnd() {
        var planted = 0
        var supplying = 0
        var worstUnits = 0.0
        var largestRelative = 0.0
        var byFactor: [Double: (pairs: Int, supplying: Int)] = [:]
        var ratioIsFactor = 0
        for seed in UInt64(0)..<100 {
            let instance = InstanceGenerator.planted(
                PRE14MeasureTests.plantingBase(seed), rows: 6, seed: seed, kinds: [.duplicate])
            let workspace = PresolveWorkspace(instance.lp, tolerances: .default, mode: .full)
            let factorOf = Dictionary(uniqueKeysWithValues: instance.plantedRows.map { ($0.index, $0.factor ?? .nan) })
            for pair in workspace.duplicateRowPairs() {
                guard let factor = factorOf[pair.removed] else { continue }
                planted += 1
                if pair.ratio == factor { ratioIsFactor += 1 }
                let range = workspace.mergedRange(kept: pair.kept, removed: pair.removed, ratio: pair.ratio)
                var tally = byFactor[factor] ?? (0, 0)
                tally.pairs += 1
                if range.lowerFromRemoved || range.upperFromRemoved {
                    supplying += 1
                    tally.supplying += 1
                    if range.lowerFromRemoved {
                        let own = workspace.rl[pair.kept]
                        worstUnits = max(worstUnits, (range.lower - own) / own.ulp)
                        largestRelative = max(largestRelative, (range.lower - own) / max(abs(own), 1))
                    }
                    if range.upperFromRemoved {
                        let own = workspace.ru[pair.kept]
                        worstUnits = max(worstUnits, (own - range.upper) / own.ulp)
                        largestRelative = max(largestRelative, (own - range.upper) / max(abs(own), 1))
                    }
                }
                byFactor[factor] = tally
            }
        }
        let factors = byFactor.keys.sorted().map { "λ = \($0): \(byFactor[$0]!.supplying) of \(byFactor[$0]!.pairs)" }
        print("PRE-14 note: \(planted) planted pairs, \(supplying) with an end from the removed row (\(factors.joined(separator: "; "))); the ratio returned is the planted factor in \(ratioIsFactor); farthest such end from the source's: \(worstUnits) units of its last place, \(largestRelative) relative")
        #expect(planted == 600)
        #expect(supplying > 0, "no planted duplicate supplies an end: the sentence of row PRE-14.3 would hold")
    }

    /// §13.17 item 33, the side that holds: where a pair is merged as a rounded multiple,
    /// the two rows differ at a point by at most four rounding units of the removed row's
    /// terms (`residual_deviation` in `DuplicateRowsMerge.lean`, with c = 4·2⁻⁵³). On the
    /// 600 planted pairs, at the known optimal point of each instance: the difference
    /// `Σ_j r_j·x_j` (r_j the fused residual) against that bound, and its largest value
    /// against the feasibility tolerance.
    @Test func atTheKnownPointsAPlantedPairDiffersByLessThanFourRoundingUnitsOfItsTerms() {
        let tau = Tolerances.default.primalFeasibility
        let unit = Double.ulpOfOne / 2
        var pairs = 0
        var notExact = 0
        var worst = 0.0
        var worstOverBound = 0.0
        for seed in UInt64(0)..<100 {
            let instance = InstanceGenerator.planted(
                PRE14MeasureTests.plantingBase(seed), rows: 6, seed: seed, kinds: [.duplicate])
            let workspace = PresolveWorkspace(instance.lp, tolerances: .default, mode: .full)
            let planted = Set(instance.plantedRows.map { $0.index })
            for pair in workspace.duplicateRowPairs() where planted.contains(pair.removed) {
                let kept = PRE14MeasureTests.entries(workspace, pair.kept)
                let removed = PRE14MeasureTests.entries(workspace, pair.removed)
                pairs += 1
                var difference = 0.0
                var terms = 0.0
                for (p, q) in zip(kept, removed) {
                    let residual = (-q.value).addingProduct(pair.ratio, p.value)
                    difference += residual * instance.primal[p.column]
                    terms += abs(q.value) * abs(instance.primal[p.column])
                }
                if difference != 0 { notExact += 1 }
                worst = max(worst, abs(difference))
                if terms > 0 { worstOverBound = max(worstOverBound, abs(difference) / (4 * unit * terms)) }
                #expect(abs(difference) <= 4 * unit * terms * (1 + 64 * unit), "seed \(seed), row \(pair.removed): \(difference) against \(4 * unit * terms)")
            }
        }
        print("PRE-14 note: \(pairs) planted pairs at their known points; \(notExact) with a difference between the rows; largest \(worst) (tolerance \(tau)); largest over four rounding units of the terms: \(worstOverBound)")
        #expect(pairs == 600)
        #expect(worst <= tau, "\(worst)")
    }
}
