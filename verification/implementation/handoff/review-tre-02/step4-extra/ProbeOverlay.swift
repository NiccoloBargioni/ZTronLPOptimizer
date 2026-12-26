import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct ReviewTRE02Step4Probe {
    /// Copies in the pools of whole searches: rows with the same columns and the same scaled
    /// coefficients (1e-9) as an earlier row, by the distance of the scaled constants.
    @Test func copiesInThePoolsOfSearches() async throws {
        func top(_ r: DualProofRow) -> Double { r.coefficients.reduce(0) { max($0, abs($1)) } }
        for (family, seeds) in [("model", 1...150), ("cycles", 1...150), ("packing", 1...150), ("small", 1...60)] {
            var (rows, copies, stronger, least, models) = (0, 0, 0, Double.infinity, 0)
            var gaps: [Double] = []
            for seed in seeds {
                let lp: CompiledLP
                switch family {
                case "model": lp = DualProofTests.model(seed)
                case "cycles": lp = DualProofTests.cycles(seed)
                case "packing": lp = DualProofTests.packing(seed)
                default: lp = NodePropagationTests.smallMILP(seed).lp
                }
                guard let run = try? await DualProofTests.searched(lp, engine: Simplex(.dual), options: SearchOptions(dualProofs: true))
                else { continue }
                let pool = run.pool.rows
                rows += pool.count
                var here = 0
                for k in pool.indices {
                    least = min(least, top(pool[k]))
                    for i in 0..<k where pool[i].columns == pool[k].columns {
                        let (a, b) = (top(pool[i]), top(pool[k]))
                        guard zip(pool[i].coefficients, pool[k].coefficients).allSatisfy({ abs($0 / a - $1 / b) <= 1e-9 }) else { continue }
                        let gap = abs(pool[i].constant / a - pool[k].constant / b)
                        if gap < 1e-5 { copies += 1; here += 1; gaps.append(gap) } else { stronger += 1 }
                        break
                    }
                }
                if here > 0 { models += 1 }
            }
            print("PROBE|\(family): rows \(rows), copies \(copies) on \(models) models, same left side with another constant \(stronger), least largest coefficient \(least), gaps \(gaps.prefix(8))")
        }
    }

    @Test func aMarkOnARowThatLeftIsIgnoredAndIdsAreNeverReused() {
        var pool = DualProofPool(capacity: 3)
        var seen = Set<Int>()
        for k in 0..<50 {
            let gone = pool.ids
            _ = pool.add(DualProofTests.row([1, Double(k + 1)], atLeast: 1), node: k)
            #expect(pool.ids.count == pool.rows.count && Set(pool.ids).count == pool.ids.count)
            #expect(!seen.contains(k + 1) && pool.ids.contains(k + 1))
            seen.formUnion(pool.ids)
            let before = pool.rows
            let left = gone.filter { !pool.ids.contains($0) }
            #expect(left.count == (k >= 3 ? 1 : 0))
            pool.markActive(ids: left + [-1, 9999], node: 1_000_000)
            #expect(pool.rows == before)
        }
    }
}
