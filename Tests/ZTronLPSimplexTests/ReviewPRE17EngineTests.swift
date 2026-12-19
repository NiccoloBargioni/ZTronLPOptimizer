// Review of group PRE-17 (2026-12-14): the search for a wrong answer, kept as a green
// test. Target: ZTronLPSimplexTests.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct ReviewPRE17EngineTests {
    /// Step 3's instance (`PresolveTests.everyPlantInstance`, copied).
    static func everyPlantInstance(_ seed: UInt64) -> PlantedInstance {
        var options = ConstructedOptions()
        options.degenerate = seed % 5 == 1
        options.freeColumns = seed % 5 == 2
        options.rangeRows = seed % 5 == 3
        options.maximize = seed % 5 == 4
        let base = InstanceGenerator.constructedOptimum(
            rows: 8 + Int(seed % 9), columns: 20 + Int(seed % 13), seed: 7_000 + seed, options: options)
        let rows = InstanceGenerator.planted(base, rows: 6, seed: seed, kinds: PlantedRowKind.allCases)
        return InstanceGenerator.planted(rows, columns: 14, seed: seed &+ 500, kinds: PlantedColumnKind.everyKind)
    }

    static let ruleSets: [(String, Presolve.Options.Rules)] = {
        let rules: [(String, Presolve.Options.Rules)] = [
            ("P2", .redundantRows), ("P3", .forcingRows), ("P4", .dominatedColumns), ("P5", .slackColumns),
            ("P6", .freeColumnSingletons), ("P7", .duplicateRows), ("P8", .duplicateColumns),
        ]
        var sets: [(String, Presolve.Options.Rules)] = [("default", .all), ("v01", .v01)]
        for (name, rule) in rules {
            sets.append(("default without \(name)", Presolve.Options.Rules.all.subtracting(rule)))
            sets.append(("v01 with \(name)", Presolve.Options.Rules.v01.union(rule)))
        }
        return sets
    }()

    /// Confirmation C1 (item 1 of the brief): on the 50 instances of step 3, under 16 rule
    /// sets and the pass limits 1, 2, 3 and 20, `Presolve.run` never answers "infeasible",
    /// the reduced problem solved by the dual simplex without presolve and expanded is
    /// feasible for the model as given to 1e-7 and has the generator's objective (known
    /// apart from the solver) to 1e-9 relative. Presolve off is the 17th reading.
    @Test func noRuleSetOrPassLimitGivesAWrongAnswerOnEveryPlantAtOnce() async throws {
        var worstViolation = 0.0
        var worstObjective = 0.0
        var runs = 0
        for seed in UInt64(0)..<50 {
            let planted = Self.everyPlantInstance(seed)
            let lp = planted.lp
            let scale = Swift.max(1, abs(planted.objective))
            var readings: [(String, Presolve)] = [("off", Presolve.run(lp, mode: .off))]
            for (name, rules) in Self.ruleSets {
                for passes in [1, 2, 3, 20] {
                    readings.append(("\(name), \(passes) passes", Presolve.run(lp, options: Presolve.Options(rules: rules, maxPasses: passes))))
                }
            }
            for (name, pre) in readings {
                var z: [Double] = []
                switch pre.outcome {
                case .reduced:
                    let analysis = try await Simplex(.dual, presolve: false).solve(pre.reduced)
                    #expect(analysis.status == .optimal, "seed \(seed), \(name): reduced problem \(analysis.status)")
                    guard analysis.status == .optimal, let x = analysis.primal else { continue }
                    z = x
                case .solved:
                    break
                default:
                    Issue.record("seed \(seed), \(name): presolve answered \(pre.outcome)")
                    continue
                }
                let x = pre.expandPrimal(z)
                let v = lp.maxViolation(at: x)
                worstViolation = Swift.max(worstViolation, v.bounds, v.rows)
                #expect(Swift.max(v.bounds, v.rows) <= 1e-7, "seed \(seed), \(name): violation \(v)")
                let d = abs(lp.objective(at: x) - planted.objective) / scale
                worstObjective = Swift.max(worstObjective, d)
                #expect(d <= 1e-9, "seed \(seed), \(name): objective \(lp.objective(at: x)), known \(planted.objective), relative \(d)")
                runs += 1
            }
        }
        print("PRE-17 review C1: \(runs) solves, largest violation \(worstViolation), largest relative objective difference \(worstObjective)")
    }
}

extension ReviewPRE17EngineTests {
    /// Gap G6 (PRE-17.3, the author's doubt "nothing but a comment keeps the two the
    /// same"), as far as it can be closed: both authors' copies (`PresolveTests` and
    /// `EveryPlantAtOnceEngineTests`) are private to their files and cannot be reached. The
    /// review's two copies (this file's, and `ReviewPRE17FindingTests`'s in the Core target)
    /// are pinned to one fingerprint (rows, columns, nonzeros, objective over the 50), so a
    /// change of the generator shows in both targets. The authors' copies are tied in only
    /// once their helpers are made internal and called here.
    static func fingerprint(_ make: (UInt64) -> PlantedInstance) -> (m: Int, n: Int, nonzeros: Int, objective: Double) {
        var m = 0, n = 0, nonzeros = 0
        var objective = 0.0
        for seed in UInt64(0)..<50 {
            let planted = make(seed)
            m += planted.lp.m
            n += planted.lp.n
            nonzeros += planted.lp.a.values.count
            objective += planted.objective
        }
        return (m, n, nonzeros, objective)
    }

    @Test func theEngineCopyOfTheInstancesHasItsFingerprint() {
        let f = Self.fingerprint(Self.everyPlantInstance)
        print("PRE-17 review G6 engine copy: \(f)")
        #expect(f.m == ReviewPRE17Fingerprint.m && f.n == ReviewPRE17Fingerprint.n && f.nonzeros == ReviewPRE17Fingerprint.nonzeros
                && abs(f.objective - ReviewPRE17Fingerprint.objective) <= 1e-9 * Swift.max(1, abs(f.objective)), "\(f)")
    }
}

/// Measured 2026-12-14 on the Core copy of `everyPlantInstance`.
enum ReviewPRE17Fingerprint {
    static let m = 1188
    static let n = 1989
    static let nonzeros = 6398
    static let objective = -1470.471751415757
}
