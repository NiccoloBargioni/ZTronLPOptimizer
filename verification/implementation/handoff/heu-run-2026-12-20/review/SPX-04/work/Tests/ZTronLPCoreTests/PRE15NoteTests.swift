// Notes of group PRE-15 (duplicate columns: detection and domination, rule P8) that the
// steps' tests do not judge, each with its test: green (2026-12-14). Written by the session
// after the build; the numbers are what the tests measured when they were written.

import Testing
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore

@Suite struct PRE15NoteTests {
    static func instance(_ seed: UInt64) -> PlantedInstance {
        InstanceGenerator.planted(
            PRE14MeasureTests.plantingBase(seed), columns: 6, seed: seed,
            kinds: [.duplicateProportional, .duplicateDominated])
    }

    /// The planted family is silent on how far a fixing moves a row: every planted
    /// dominated copy is at 0, the bound it is fixed at, at the instance's known point, so
    /// the fixing moves nothing there. What the residual test leaves open far out
    /// (specification §13.17 item 35) rests on the hand-built pair of `PRE15FindingTests`.
    @Test func everyPlantedDominatedCopyIsAtTheBoundItIsFixedAt() {
        var copies = 0
        var offTheBound = 0
        for seed in UInt64(0)..<100 {
            let instance = Self.instance(seed)
            for planted in instance.plantedColumns where planted.kind == .duplicateDominated {
                copies += 1
                if instance.primal[planted.index] != 0 || instance.lp.xl[planted.index] != 0 { offTheBound += 1 }
            }
        }
        print("PRE-15 note: \(copies) planted dominated copies, \(offTheBound) not at 0 at the known point")
        #expect(copies > 0 && offTheBound == 0, "\(copies) copies, \(offTheBound) off the bound")
    }

    /// The pairs the rule fixes on the 100 instances, the planted ones and those among the
    /// base's own columns (the author counted 247 pairs that were not planted and did not
    /// look at them), judged at the instance's known optimal point. The proof says the move
    /// that puts the fixed column on its bound lowers the cost exactly when the column is
    /// off that bound (`cost_moveJ_lt_iff`, `cost_moveK_lt_iff_b`, `cost_moveK_lt_iff_c` in
    /// `DuplicateColumns.lean`), so at an optimal point every column the rule may fix is
    /// already on the bound it is fixed at. That is asserted here for every fixing of the
    /// first pass: the reduced problem still holds the known optimum.
    ///
    /// It is a check of which column is fixed and at which bound (the planted family alone
    /// has no negative ratio and fixes only removed columns at 0), not of how far a fixing
    /// can move a row: nothing travels.
    /// Measured when written: 847 pairs (123 with a negative ratio; 369 proportional, 478
    /// dominated), 332 fixings: 55 of columns that are not planted copies, 27 of a kept
    /// column, 6 at an upper bound, 19 of a column that is in a pair with a negative ratio;
    /// every one at distance 0.0.
    @Test func everyFixingOfTheFirstPassIsWhereTheKnownOptimumAlreadyIs() {
        var pairsInAll = 0
        var negativeRatio = 0
        var proportional = 0
        var dominated = 0
        var fixings = 0
        var fixingsOfBaseColumns = 0
        var fixingsOfKeptColumns = 0
        var fixingsAtUpper = 0
        var fixingsWithNegativeRatio = 0
        var largestDistance = 0.0
        for seed in UInt64(0)..<100 {
            let instance = Self.instance(seed)
            let lp = instance.lp
            let options = Presolve.Options(rules: [.duplicateColumns], maxPasses: 1)
            let fresh = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
            let pairs = fresh.duplicateColumnPairs()
            pairsInAll += pairs.count
            var ratiosOf: [Int: [Double]] = [:]
            var keptColumns: Set<Int> = []
            for pair in pairs {
                if pair.ratio < 0 { negativeRatio += 1 }
                switch fresh.classify(pair: pair) {
                case .proportional?: proportional += 1
                case .dominated?: dominated += 1
                case nil: break
                }
                ratiosOf[pair.removed, default: []].append(pair.ratio)
                ratiosOf[pair.kept, default: []].append(pair.ratio)
                keptColumns.insert(pair.kept)
            }
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: options)
            guard workspace.runPasses(stop: { false }) == nil else {
                Issue.record("seed \(seed): the pass stopped")
                continue
            }
            let plantedCopies = Set(instance.plantedColumns.filter { $0.kind == .duplicateDominated }.map { $0.index })
            for step in workspace.steps {
                guard case .dominatedColumn(let fixed, let value, let atUpper) = step else { continue }
                fixings += 1
                if !plantedCopies.contains(fixed) { fixingsOfBaseColumns += 1 }
                if keptColumns.contains(fixed) { fixingsOfKeptColumns += 1 }
                if atUpper { fixingsAtUpper += 1 }
                if (ratiosOf[fixed] ?? []).contains(where: { $0 < 0 }) { fixingsWithNegativeRatio += 1 }
                let distance = Swift.abs(instance.primal[fixed] - value)
                largestDistance = Swift.max(largestDistance, distance)
                #expect(
                    distance <= 1e-9 * Swift.max(1, Swift.abs(value)),
                    "seed \(seed): column \(fixed) is fixed at \(value) and is \(instance.primal[fixed]) at the known optimum")
            }
        }
        print(
            "PRE-15 note: \(pairsInAll) pairs (\(negativeRatio) with a negative ratio; \(proportional) proportional, "
                + "\(dominated) dominated); \(fixings) fixings in the first pass: \(fixingsOfBaseColumns) of columns that "
                + "are not planted copies, \(fixingsOfKeptColumns) of a kept column, \(fixingsAtUpper) at an upper bound, "
                + "\(fixingsWithNegativeRatio) of a column in a pair with a negative ratio; largest distance of a fixed "
                + "column's bound from its value at the known optimum \(largestDistance)")
        #expect(fixings > 0 && fixingsOfBaseColumns > 0, "\(fixings) fixings, \(fixingsOfBaseColumns) of base columns")
    }
}
