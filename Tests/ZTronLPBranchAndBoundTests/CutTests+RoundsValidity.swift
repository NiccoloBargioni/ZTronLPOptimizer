// The cut loop on models small enough to list (CUT-12.6): what its rounds do to the bound,
// the cuts and the LP, against the integer points found by enumeration.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

extension CutTests {
    /// Model `k` of the validity test, pure integer, with at most 16,384 points in its box. Five
    /// kinds in turn: binaries (covers), integers in [0, 3], binaries with integers in [0, 3…6]
    /// and `≤` rows (a range row on odd turns) as a maximization, the same as a minimization
    /// with `≥` rows (a range row on odd turns), and one equation with even coefficients and an
    /// odd right-hand side, which has no integer point.
    func validityModel(_ k: Int) -> CompiledLP {
        let (kind, v, seed) = (k % 5, k / 5, UInt64(0x12_06_00 + k))
        var rng = SeededGenerator(seed: seed)
        switch kind {
        case 0: return InstanceGenerator.randomMILP(rows: 3 + v % 3, columns: 8 + v % 5, seed: seed, upper: 1)
        case 1: return InstanceGenerator.randomMILP(rows: 3 + v % 4, columns: 5 + v % 3, seed: seed, upper: 3)
        default:
            let binaries = kind == 4 ? 0 : 3 + v % 2
            let n = kind == 4 ? 4 + v % 2 : binaries + 3
            let m = kind == 4 ? 1 : 3 + v % 2
            let xu = (0..<n).map { j in
                kind == 4 ? 3.0 : j < binaries ? 1.0 : Double(rng.integer(in: 3...6))
            }
            let rows: [[Double]] = (0..<m).map { _ in
                var row = (0..<n).map { _ in rng.chance(0.6) ? Double(rng.integer(in: 1...12)) : 0 }
                if row.allSatisfy({ $0 == 0 }) { row[rng.integer(in: 0...(n - 1))] = Double(rng.integer(in: 1...12)) }
                return kind == 4 ? row.map { $0 * 2 } : row
            }
            let top = rows.map { zip($0, xu).reduce(0) { $0 + $1.0 * $1.1 } }
            let cost = (0..<n).map { _ in Double(rng.integer(in: 1...20)) }
            let integer = Array(0..<n)
            switch kind {
            case 2:
                return denseMIP(
                    c: cost, rows: rows, rl: top.indices.map { $0 == 0 && v % 2 == 1 ? (0.1 * top[$0]).rounded(.down) : -inf },
                    ru: top.map { (0.4 * $0).rounded(.down) }, xu: xu, integer: integer, sense: .maximize)
            case 3:
                return denseMIP(
                    c: cost, rows: rows, rl: top.map { (0.35 * $0).rounded(.up) },
                    ru: top.indices.map { $0 == 0 && v % 2 == 1 ? (0.6 * top[$0]).rounded(.up) : inf }, xu: xu,
                    integer: integer, sense: .minimize)
            default:
                let right = 2 * (top[0] / 4).rounded(.down) + 1
                return denseMIP(
                    c: cost, rows: rows, rl: [right], ru: [right], xu: xu, integer: integer, sense: .maximize)
            }
        }
    }

    /// Row CUT-12.6. 15 models in a debug build, 50 in a release build, each listed by
    /// `IntegerEnumeration`. On each:
    /// - the bound after round k, from the loop run with `Cuts(maxRounds: k)` (the loop is
    ///   deterministic: the run with k = the rounds of the full run is the full run), never
    ///   goes down between rounds and never starts below the objective it was handed (no
    ///   tolerance); the rounds are at most `maxRounds`;
    /// - every applied cut holds at every enumerated point of the original model, to 1e-7: the
    ///   search's feasibility tolerance and the one that the cuts are chosen to hold within;
    /// - the bound is no larger than the optimum by enumeration (minimization form) plus 1e-6
    ///   of it, relative, with a floor of 1;
    /// - the optimum by enumeration is a point of the final LP, cut rows included, to 1e-7
    ///   (absolute, on the column bounds and the row activities);
    /// - an infeasible loop is a model without an enumerated point.
    ///
    /// Measured on the 15 models of a debug build (the 50 of a release build pass too): 14 with a round,
    /// 6 with at least 3, 14 with a bound above the start, 14 with Gomory cuts applied, 3 with
    /// covers, 1 infeasible loop, 3,976 points and 24,259 cut-point pairs checked; the worst
    /// violation of a cut at a point is 0.0 (no cut is violated, so 1e-9 holds as well). The test
    /// asserts floors a little below these numbers.
    @Test func theLoopIsValidOnSmallModels() async throws {
        #if DEBUG
            let models = 15
        #else
            let models = 50
        #endif
        let cutTolerance = 1e-7
        var (withRound, withThreeRounds, withGomory, withCover, withInfeasible, withGain) = (0, 0, 0, 0, 0, 0)
        var (points, cutPointPairs) = (0, 0)
        for k in 0..<models {
            let lp = validityModel(k)
            let solved = try await roundsRoot(lp)
            let list = try #require(IntegerEnumeration.feasiblePoints(of: lp), "model \(k)")
            let start = loopObjective(solved)
            let full = try await roundsRun(solved)
            let rounds = full.summary.rounds
            #expect(rounds <= Cuts.default.maxRounds, "model \(k)")
            #expect(full.cuts.count == full.summary.applied.values.reduce(0, +), "model \(k)")
            #expect(full.lp.m == lp.m + full.cuts.count, "model \(k)")
            // The bound after each round.
            var bounds = [start]
            for round in 1..<(rounds + 1) {
                let upTo = try await roundsRun(solved, Cuts(maxRounds: round))
                #expect(upTo.summary.rounds <= round, "model \(k), \(round) rounds")
                bounds.append(upTo.bound)
            }
            for round in 1..<(rounds + 1) {
                #expect(bounds[round] >= bounds[round - 1], "model \(k), round \(round): \(bounds)")
            }
            if rounds > 0 { #expect(bounds[rounds] == full.bound, "model \(k): \(bounds), \(full.bound)") }
            // The cuts at the points.
            for cut in full.cuts {
                for point in list {
                    let violation = cut.violation(at: point)
                    #expect(violation <= cutTolerance, "model \(k), \(cut.family): \(violation) at \(point)")
                }
            }
            cutPointPairs += full.cuts.count * list.count
            points += list.count
            // The bound against the optimum, and the optimum against the final LP.
            if full.infeasible {
                withInfeasible += 1
                #expect(list.isEmpty, "model \(k): infeasible, with \(list.count) points")
            }
            if let best = IntegerEnumeration.optimum(of: lp) {
                let optimum = lp.internalObjective(at: best.point)
                #expect(full.bound <= optimum + 1e-6 * Swift.max(1, Swift.abs(optimum)), "model \(k)")
                for j in 0..<full.lp.n {
                    #expect(best.point[j] >= full.lp.xl[j] - 1e-7 && best.point[j] <= full.lp.xu[j] + 1e-7)
                }
                let activity = full.lp.rowActivity(best.point)
                for i in 0..<full.lp.m {
                    #expect(
                        activity[i] >= full.lp.rl[i] - 1e-7 && activity[i] <= full.lp.ru[i] + 1e-7,
                        "model \(k), row \(i): \(full.lp.rl[i]) ≤ \(activity[i]) ≤ \(full.lp.ru[i])")
                }
            } else {
                #expect(list.isEmpty, "model \(k): no optimum, \(list.count) points")
            }
            if full.bound > start { withGain += 1 }
            if rounds >= 1 { withRound += 1 }
            if rounds >= 3 { withThreeRounds += 1 }
            if full.summary.applied[.gomory, default: 0] > 0 { withGomory += 1 }
            if full.summary.applied[.knapsackCover, default: 0] > 0 { withCover += 1 }
        }
        // Models 0 to 14 are the same in both builds, so the floors hold for 50 as for 15.
        #expect(withRound >= 12 && withThreeRounds >= 5 && withGain >= 12, "rounds")
        #expect(withGomory >= 12 && withCover >= 3 && withInfeasible >= 1, "families, infeasible")
        #expect(points >= 3_500 && cutPointPairs >= 20_000, "\(points) points, \(cutPointPairs) cut-point pairs")
    }
}
