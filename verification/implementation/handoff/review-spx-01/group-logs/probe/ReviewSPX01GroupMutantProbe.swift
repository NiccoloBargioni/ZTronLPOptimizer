import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// Measurements of the review of group SPX-01 that need mutant M1 (`ReviewSwitch`): the code
// before the group behind run-time switches, in the same build. Not part of what is handed back.

private func hashReader(_ engine: inout SimplexEngine) -> UInt64 {
    let h = engine.pivotTraceHash
    engine.pivotTraceHash = 0
    return h
}

@Suite(.serialized) struct ReviewSPX01GroupMutantProbe {
    typealias F = ReviewSPX01GroupFamily

    static func setOld(primalCheck: Int = 0, arrays: Bool = false, dualCheck: Int = 0, order: Bool = false) {
        ReviewSwitch.oldPrimalCheck = primalCheck
        ReviewSwitch.oldPrimalArrays = arrays
        ReviewSwitch.oldDualCheck = dualCheck
        ReviewSwitch.oldTieOrder = order
    }

    /// 1 (a). The primal runs of the 540 LPs with the primal loop of kit 6 (its check every 50
    /// iterations, its arrays made anew) against step 7's, and each of the two alone.
    @Test func thePrimalLoopOfKitSixAgainstStepSeven() async throws {
        var runs = 0, iterations = 0, phase1 = 0, starts = 0
        var differing: [String: Int] = ["kit6": 0, "check": 0, "arrays": 0]
        var statuses: [String: Int] = [:]
        var firstNotes: [String] = []
        for name in F.names {
            for seed in 0..<F.seeds {
                let lp = F.lp(name, seed)
                Self.setOld()
                let new = try await F.runs(lp, .primal, seed: seed, hash: hashReader)
                Self.setOld(primalCheck: 1, arrays: true)
                let kit6 = try await F.runs(lp, .primal, seed: seed, hash: hashReader)
                Self.setOld(primalCheck: 1)
                let check = try await F.runs(lp, .primal, seed: seed, hash: hashReader)
                Self.setOld(arrays: true)
                let arrays = try await F.runs(lp, .primal, seed: seed, hash: hashReader)
                Self.setOld()
                runs += new.count
                starts += Swift.max(0, new.count - 3)
                for r in new {
                    iterations += r.iterations
                    phase1 += r.phase1
                    statuses[r.status, default: 0] += 1
                }
                for (label, other) in [("kit6", kit6), ("check", check), ("arrays", arrays)] where other != new {
                    differing[label, default: 0] += 1
                    if firstNotes.count < 12 {
                        let k = (0..<Swift.min(new.count, other.count)).first { new[$0] != other[$0] } ?? -1
                        firstNotes.append("\(label) \(name) \(seed) run \(k): step 7 \(k >= 0 ? "\(new[k])" : "?") | other \(k >= 0 ? "\(other[k])" : "?")")
                    }
                }
            }
        }
        print("REVIEW 1a: \(F.names.count * F.seeds) LPs, \(runs) primal runs (\(starts) from a parent's basis), \(iterations) iterations, \(phase1) in phase 1; statuses \(statuses.sorted { $0.key < $1.key })")
        print("REVIEW 1a: LPs with a run that differs from step 7: \(differing.sorted { $0.key < $1.key })")
        for note in firstNotes { print("REVIEW 1a: \(note)") }
    }

    /// 1 (a), pricing through a candidate kernel: the honest kernel of `KernelSeamTests`
    /// forced, the arrays of kit 6 against the engine's buffers.
    @Test func theKernelScanWithTheArraysOfKitSixAgainstTheBuffers() async throws {
        var differing = 0, runs = 0, scans = 0
        for name in F.names {
            for seed in 0..<20 {
                let lp = F.lp(name, seed)
                let log = ScanLog()
                var context = SolveContext()
                context.metal = .forced
                context.accelerator = StubProvider(honest: true, log: log)
                Self.setOld()
                let new = try await F.runs(lp, .primal, seed: seed, hash: hashReader, context: context)
                Self.setOld(arrays: true)
                let old = try await F.runs(lp, .primal, seed: seed, hash: hashReader, context: context)
                Self.setOld()
                runs += new.count
                scans += await log.scans
                if new != old { differing += 1 }
            }
        }
        print("REVIEW 1a kernel: \(F.names.count * 20) LPs, \(runs) runs, \(scans) scans in both passes, \(differing) LPs differ")
    }

    /// 1 (c). The primal loop's check every 50 iterations put back, on the ill-conditioned
    /// LPs: a node's kind of run (limit 1,500), scaled and unscaled; with it, without it, and
    /// with a check that only looks (how often due, how often it would have failed, the
    /// largest residual over the limit of the check).
    @Test func whatThePrimalChecksEvery50IterationsWereWorth() async throws {
        var gate = WorkGate(deadline: .none)
        func run(_ lp: CompiledLP, _ scaling: ScalingMode, limit: Int?) async throws -> (SimplexOutcome, UInt64, Int) {
            var engine = F.strategy(.primal, scaling: scaling).makeEngine(for: lp, context: SolveContext())
            let o = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: limit, gate: &gate)
            return (o, engine.pivotTraceHash, engine.residualChecks)
        }
        var table: [String] = []
        var total = (runs: 0, status: 0, objective: 0, hash: 0, itNew: 0, itOld: 0, checksNew: 0, checksOld: 0, due: 0, fail: 0)
        var notes: [String] = []
        for kind in F.illKinds {
            var row = (runs: 0, status: 0, objective: 0, hash: 0, itNew: 0, itOld: 0, checksNew: 0, checksOld: 0, due: 0, fail: 0, worst: 0.0)
            var statuses: [String: Int] = [:]
            for seed in 0..<F.illSeeds {
                let lp = F.ill(kind, seed)
                for scaling in [ScalingMode.geometricEquilibration, .none] {
                    Self.setOld()
                    let new = try await run(lp, scaling, limit: 1_500)
                    Self.setOld(primalCheck: 1)
                    let old = try await run(lp, scaling, limit: 1_500)
                    Self.setOld(primalCheck: 2)
                    ReviewSwitch.due = 0; ReviewSwitch.wouldFail = 0; ReviewSwitch.worst = 0
                    let look = try await run(lp, scaling, limit: 1_500)
                    Self.setOld()
                    row.runs += 1
                    statuses[F.name(new.0.status), default: 0] += 1
                    if F.name(new.0.status) != F.name(old.0.status) {
                        row.status += 1
                        notes.append("\(kind) \(seed) \(scaling == .none ? "unscaled" : "scaled"): step 7 \(F.name(new.0.status)) \(new.0.objective) i\(new.0.iterations), with the check \(F.name(old.0.status)) \(old.0.objective) i\(old.0.iterations)")
                    } else if abs(new.0.objective - old.0.objective) > 1e-7 * Swift.max(1, abs(old.0.objective)), F.name(new.0.status) == "optimal" {
                        row.objective += 1
                        notes.append("\(kind) \(seed) \(scaling == .none ? "unscaled" : "scaled"): objective \(new.0.objective) against \(old.0.objective)")
                    }
                    if new.1 != old.1 { row.hash += 1 }
                    row.itNew += new.0.iterations; row.itOld += old.0.iterations
                    row.checksNew += new.2; row.checksOld += old.2
                    row.due += ReviewSwitch.due; row.fail += ReviewSwitch.wouldFail
                    row.worst = Swift.max(row.worst, ReviewSwitch.worst)
                    if look.1 != new.1 { notes.append("\(kind) \(seed): the looking check moved the run") }
                }
            }
            table.append(
                "\(kind): runs \(row.runs) \(statuses.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")); status differs \(row.status), objective \(row.objective), hash \(row.hash); iterations \(row.itNew) | \(row.itOld); checks \(row.checksNew) | \(row.checksOld); due \(row.due), would fail \(row.fail), worst residual over limit \(row.worst)")
            total.runs += row.runs; total.status += row.status; total.objective += row.objective; total.hash += row.hash
            total.itNew += row.itNew; total.itOld += row.itOld; total.checksNew += row.checksNew; total.checksOld += row.checksOld
            total.due += row.due; total.fail += row.fail
        }
        for line in table { print("REVIEW 1c: \(line)") }
        print("REVIEW 1c: ALL \(total)")
        for note in notes.prefix(30) { print("REVIEW 1c note: \(note)") }

        // The healthy families and netlib: how often due, how often failing.
        Self.setOld(primalCheck: 2)
        ReviewSwitch.due = 0; ReviewSwitch.wouldFail = 0; ReviewSwitch.worst = 0
        var healthyRuns = 0
        for name in F.names { for seed in 0..<F.seeds {
            _ = try await run(F.lp(name, seed), .geometricEquilibration, limit: nil)
            healthyRuns += 1
        } }
        print("REVIEW 1c: healthy families, \(healthyRuns) whole primal runs: due \(ReviewSwitch.due), would fail \(ReviewSwitch.wouldFail), worst \(ReviewSwitch.worst)")
        ReviewSwitch.due = 0; ReviewSwitch.wouldFail = 0; ReviewSwitch.worst = 0
        let netlib = ["adlittle", "afiro", "beaconfd", "blend", "degen2", "israel", "kb2", "sc105", "sc50a", "sc50b", "scagr7", "share2b", "stocfor1"]
        for name in netlib {
            let lp = try NetlibFixtures.load(name)
            _ = try await run(lp, .geometricEquilibration, limit: nil)
            _ = try await run(lp, .none, limit: 20_000)
        }
        print("REVIEW 1c: netlib, 13 instances scaled and unscaled, primal: due \(ReviewSwitch.due), would fail \(ReviewSwitch.wouldFail), worst \(ReviewSwitch.worst)")
        Self.setOld()
    }

    /// 5. The candidates of a second pin: cold unscaled dual runs of the families with small
    /// integer costs, their hash with the group's order and with the order before SPX-01.1.
    @Test func theCandidatesOfASecondPin() async throws {
        var gate = WorkGate(deadline: .none)
        var moved = 0, all = 0
        for name in ["packing", "cover", "transport", "unitBoxes", "maybeInfeasible"] {
            for seed in 0..<F.seeds {
                let lp = F.lp(name, seed)
                var line = "PIN \(name) \(seed)"
                var pair: [UInt64] = []
                for old in [false, true] {
                    Self.setOld(order: old)
                    var engine = F.strategy(.dual, scaling: .none).makeEngine(for: lp, context: SolveContext())
                    let o = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                    line += " \(old ? "before" : "group") 0x\(String(engine.pivotTraceHash, radix: 16)) \(F.name(o.status)) i\(o.iterations)"
                    pair.append(engine.pivotTraceHash)
                }
                Self.setOld()
                all += 1
                if pair[0] != pair[1] { moved += 1; line += " MOVED" }
                print(line)
            }
        }
        print("REVIEW 5: \(moved) of \(all) cold unscaled dual sequences move between the two orders")
    }

    /// 1 (c), the checks that would have failed: where, and what the run made of it.
    @Test func theChecksThatWouldHaveFailed() async throws {
        var gate = WorkGate(deadline: .none)
        func run(_ lp: CompiledLP, _ scaling: ScalingMode) async throws -> (SimplexOutcome, Int, UInt64) {
            var engine = F.strategy(.primal, scaling: scaling).makeEngine(for: lp, context: SolveContext())
            let o = try await engine.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: 1_500, gate: &gate)
            return (o, engine.residualChecks, engine.pivotTraceHash)
        }
        for kind in F.illKinds {
            for seed in 0..<F.illSeeds {
                let lp = F.ill(kind, seed)
                for scaling in [ScalingMode.geometricEquilibration, .none] {
                    Self.setOld(primalCheck: 2)
                    ReviewSwitch.due = 0; ReviewSwitch.wouldFail = 0; ReviewSwitch.worst = 0; ReviewSwitch.failedAt = []
                    let look = try await run(lp, scaling)
                    let (due, fail, worst, at) = (ReviewSwitch.due, ReviewSwitch.wouldFail, ReviewSwitch.worst, ReviewSwitch.failedAt)
                    guard fail > 0 || worst > 0.1 else { continue }
                    Self.setOld()
                    let new = try await run(lp, scaling)
                    Self.setOld(primalCheck: 1)
                    let old = try await run(lp, scaling)
                    func show(_ r: (SimplexOutcome, Int, UInt64)) -> String {
                        "\(F.name(r.0.status)) i\(r.0.iterations) f\(r.0.refactorizations) checks \(r.1) o\(r.0.objective) x\(String(F.fold(r.0.x), radix: 16)) h\(String(r.2, radix: 16))"
                    }
                    print("FAILLOOK \(kind) \(seed) \(scaling == .none ? "unscaled" : "scaled") m\(lp.m) n\(lp.n): due \(due), would fail \(fail) at iterations \(at), worst \(worst); look \(show(look)) | step 7 \(show(new)) | with the check \(show(old))")
                }
            }
        }
        Self.setOld()
    }
}
