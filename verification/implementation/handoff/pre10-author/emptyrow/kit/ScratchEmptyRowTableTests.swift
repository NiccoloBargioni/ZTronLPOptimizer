// SCRATCH, not part of the kit: the tables of the report.
import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCore

extension PresolveTests {
    @Test func scratchEmptyRowTables() {
        var report = ""
        // What is refused per fraction of the sum of magnitudes.
        for fraction in [1e-15, 1e-13, 1e-11, 1e-9, 1e-8, 1e-7] {
            var rows = 0, old = 0, new = 0, largeRows = 0, largeOld = 0, largeNew = 0
            for seed in UInt64(0)..<2000 {
                var row = Self.emptiedRow(seed)
                row.slack = nil
                guard let w = Self.emptied(row, rl: row.activity + fraction * row.magnitude, ru: inf) else { continue }
                let passesOld = w.rl[0] <= w.relativeEmptyRowTolerance(row: 0, side: .lower)
                let passesNew = w.emptyRowViolation(0) == nil
                rows += 1; old += passesOld ? 1 : 0; new += passesNew ? 1 : 0
                if row.magnitude >= 1000 { largeRows += 1; largeOld += passesOld ? 1 : 0; largeNew += passesNew ? 1 : 0 }
            }
            report += "TABLE fraction \(fraction): rows \(rows), let through old \(old), new \(new); rows with terms >= 1000: \(largeRows), old \(largeOld), new \(largeNew)\n"
        }
        // Why the rows that hold pass.
        var rows = 0, beyondFeasibility = 0, onlyRounding = 0, onlyFloor = 0, rounded = 0, withSlack = 0, exact = 0
        var smallest = Double.infinity, largest = 0.0
        for seed in UInt64(0)..<2000 {
            let row = Self.emptiedRow(seed)
            let (rl, ru) = row.holdingBounds
            guard let w = Self.emptied(row, rl: rl, ru: ru) else { continue }
            rows += 1
            if row.slack != nil { withSlack += 1 }
            if row.exact { exact += 1 }
            smallest = Swift.min(smallest, row.magnitude); largest = Swift.max(largest, row.magnitude)
            if w.rlRounding[0] > 0 || w.ruRounding[0] > 0 { rounded += 1 }
            var beyond = false, needsRounding = false, needsFloor = false
            for side in Self.emptyRowSides {
                let miss = side == .lower ? w.rl[0] : -w.ru[0]
                let e = side == .lower ? w.rlRounding[0] : w.ruRounding[0]
                let floor = CompiledLP.roundingFloorUnits * w.shift(row: 0, side: side).ulp
                if miss > 1e-7 { beyond = true }
                if miss > Swift.max(1e-7, floor) { needsRounding = true }
                if miss > 1e-7 + e { needsFloor = true }
            }
            beyondFeasibility += beyond ? 1 : 0; onlyRounding += needsRounding ? 1 : 0; onlyFloor += needsFloor ? 1 : 0
        }
        report += "HOLD rows \(rows) (exact data \(exact), with a slack \(withSlack), terms from \(smallest) to \(largest)); with an accounted rounding \(rounded); a side beyond the feasibility tolerance \(beyondFeasibility); pass only by the accounted rounding \(onlyRounding); pass only by the floor \(onlyFloor)\n"
        print(report)
    }
}
