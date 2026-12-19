// Second probe of the closing review of group PRE-14 (2026-12-14). Measures and prints.

import Foundation
import Testing
import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct ReviewPRE14GroupProbe2Tests {
    typealias P = PRE14GroupProbe

    @Test(arguments: [UInt64(699), 738, 1358, 264, 669])
    func aFamilyInDetail(seed: UInt64) async throws {
        setlinebuf(stdout)
        let f = P.family(seed)
        let lp = P.lp(f.rows, rl: f.rl, ru: f.ru, c: f.c, xl: f.xl, xu: f.xu)
        var text = "PROBE2 seed \(seed): rows \(f.rows) rl \(f.rl) ru \(f.ru) c \(f.c) xl \(f.xl) xu \(f.xu)\n"
        for (name, options) in [("default", Presolve.Options()), ("without P7", P.withoutP7)] {
            let pre = Presolve.run(lp, options: options)
            text += "PROBE2 seed \(seed) \(name): \(pre.outcome) fired by rule bit \((0..<16).map { pre.statistics.fired(Presolve.Options.Rules(rawValue: 1 << UInt32($0))) })\n"
            text += "PROBE2 seed \(seed) \(name): reduced m \(pre.reduced.m) n \(pre.reduced.n) rl \(pre.reduced.rl) ru \(pre.reduced.ru) xl \(pre.reduced.xl) xu \(pre.reduced.xu) c \(pre.reduced.c) rows \((0..<pre.reduced.m).map { i in pre.reduced.aT.range(ofColumn: i).map { "\(pre.reduced.aT.rowIndex[$0]):\(pre.reduced.aT.values[$0])" } })\n"
            let route = try await P.route(lp, pre)
            text += "PROBE2 seed \(seed) \(name): route \(route.status) \(route.point as Any) objective \(route.objective as Any) violation \(route.point.map { lp.maxViolation(at: $0) } as Any)\n"
        }
        let off = try await Simplex(.dual, presolve: false).solve(lp)
        text += "PROBE2 seed \(seed) no presolve: \(off.status) \(off.primal as Any) objective \(off.objectiveValue as Any) violation \(off.primal.map { lp.maxViolation(at: $0) } as Any)\n"
        for (name, method) in [("dual", Simplex.Method.dual), ("primal", .primal)] {
            let on = try await Simplex(method).solve(lp)
            text += "PROBE2 seed \(seed) \(name) default: \(on.status) \(on.primal as Any) objective \(on.objectiveValue as Any) violation \(on.primal.map { lp.maxViolation(at: $0) } as Any) warnings \(on.warnings)\n"
        }
        let interior = try await InteriorPoint().solve(lp)
        text += "PROBE2 seed \(seed) interior default: \(interior.status) \(interior.primal as Any) violation \(interior.primal.map { lp.maxViolation(at: $0) } as Any) warnings \(interior.warnings)\n"
        let interiorOff = try await InteriorPoint(presolve: false).solve(lp)
        text += "PROBE2 seed \(seed) interior no presolve: \(interiorOff.status) \(interiorOff.primal as Any) violation \(interiorOff.primal.map { lp.maxViolation(at: $0) } as Any)\n"
        print(text)
    }

    /// The chain after a rounded multiple, with a fourth row that keeps the two columns from
    /// being multiples of one another (rule P8 took the model of the first probe).
    @Test func theRoundedChainWithoutDuplicateColumns() async throws {
        setlinebuf(stdout)
        let inf = P.inf
        for (name, bound) in [("free", inf), ("box 1e10", 1e10)] {
            let lp = P.lp(
                [[1, 1], [1, (1.0).nextUp], [2, 2], [1, -1]], rl: [-inf, -inf, 2 + 0x1p-19, -inf], ru: [100, 1, inf, 1e11], c: [0, 0],
                xl: [-bound, -bound], xu: [bound, bound])
            let point = [0x1p32 + 1 + 0x1p-20, -0x1p32]
            var text = "PROBE2 chain \(name): point violation \(lp.maxViolation(at: point))\n"
            for (rules, options) in [
                ("default", Presolve.Options()), ("without P7", P.withoutP7), ("P7 alone", Presolve.Options(rules: [.duplicateRows])),
            ] {
                let pre = Presolve.run(lp, options: options)
                text += "PROBE2 chain \(name) \(rules): \(pre.outcome) fired \(pre.statistics.fired(.duplicateRows)) fired by rule bit \((0..<16).map { pre.statistics.fired(Presolve.Options.Rules(rawValue: 1 << UInt32($0))) })\n"
            }
            for (solve, presolve) in [("dual", true), ("dual, no presolve", false)] {
                let answer = try await Simplex(.dual, presolve: presolve).solve(lp)
                text += "PROBE2 chain \(name): \(solve): \(answer.status) \(String(describing: answer.primal)) violation \(answer.primal.map { lp.maxViolation(at: $0) } as Any) warnings \(answer.warnings)\n"
            }
            let primal = try await Simplex(.primal, presolve: false).solve(lp)
            text += "PROBE2 chain \(name): primal, no presolve: \(primal.status) \(String(describing: primal.primal))\n"
            let interior = try await InteriorPoint().solve(lp)
            text += "PROBE2 chain \(name): interior point: \(interior.status) warnings \(interior.warnings)\n"
            let interiorOff = try await InteriorPoint(presolve: false).solve(lp)
            text += "PROBE2 chain \(name): interior point, no presolve: \(interiorOff.status) \(String(describing: interiorOff.primal))\n"
            print(text)
        }
    }

    /// Every verdict of rule P7 on the families: is the gap beyond what a point within 1e-7 of
    /// both rows could bridge (1e-7·(1 + 1/|λ|) in the kept row's units, for an exact multiple)?
    /// And what the interior point answers with and without presolve.
    @Test func theVerdictsOfTheFamilies() async throws {
        setlinebuf(stdout)
        var verdicts = 0
        var bridgeable = 0
        var interiorDiffers = 0
        var interiorDiffersNotP7 = 0
        var dualSecondSolves = 0
        var lines: [String] = []
        for seed in UInt64(0)..<1500 {
            let f = P.family(seed)
            let lp = P.lp(f.rows, rl: f.rl, ru: f.ru, c: f.c, xl: f.xl, xu: f.xu)
            var workspace = PresolveWorkspace(lp, tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateRows]))
            // The rule alone, on the model as given: each pair's gap.
            for pair in workspace.duplicateRowPairs() {
                guard let residuals = workspace.mergeResiduals(kept: pair.kept, removed: pair.removed, ratio: pair.ratio) else { continue }
                let range = workspace.mergedRange(kept: pair.kept, removed: pair.removed, ratio: pair.ratio)
                guard range.gap > 0, residuals.deviation == 0 else { continue }
                let bridge = 1e-7 * (1 + 1 / Swift.abs(pair.ratio))
                var alone = PresolveWorkspace(
                    P.lp([f.rows[pair.kept], f.rows[pair.removed]], rl: [f.rl[pair.kept], f.rl[pair.removed]], ru: [f.ru[pair.kept], f.ru[pair.removed]], c: f.c, xl: f.xl, xu: f.xu),
                    tolerances: .default, mode: .full, options: Presolve.Options(rules: [.duplicateRows]))
                let verdict = alone.duplicateRows()
                if verdict != nil && range.gap <= bridge {
                    bridgeable += 1
                    if lines.count < 8 { lines.append("seed \(seed): gap \(range.gap) ratio \(pair.ratio) bridge \(bridge): \(verdict!)") }
                }
            }
            _ = workspace.duplicateRows()
            let pre = Presolve.run(lp)
            let preNo = Presolve.run(lp, options: P.withoutP7)
            guard case .infeasible(let reason) = pre.outcome else { continue }
            let p7 = reason.contains("multiples of one another")
            if p7 { verdicts += 1 }
            var withoutInfeasible = false
            if case .infeasible = preNo.outcome { withoutInfeasible = true }
            if p7 && !withoutInfeasible { dualSecondSolves += 1 }
            let interior = try await InteriorPoint().solve(lp)
            let interiorOff = try await InteriorPoint(presolve: false).solve(lp)
            if "\(interior.status)" != "\(interiorOff.status)" {
                if p7 && !withoutInfeasible {
                    interiorDiffers += 1
                    if lines.count < 16 { lines.append("seed \(seed): interior point \(interior.status) with presolve, \(interiorOff.status) without (violation \(interiorOff.primal.map { lp.maxViolation(at: $0) } as Any)); \(reason)") }
                } else {
                    interiorDiffersNotP7 += 1
                }
            }
        }
        print("PROBE2 verdicts: P7 verdicts under the default rules \(verdicts); of them not infeasible in the presolve without P7 \(dualSecondSolves); pairs with a verdict and a gap a point within 1e-7 of both rows bridges \(bridgeable); interior point status differs with presolve after a P7 verdict \(interiorDiffers), after another rule's verdict \(interiorDiffersNotP7)")
        for line in lines { print("PROBE2 verdicts:     \(line)") }
    }
}
