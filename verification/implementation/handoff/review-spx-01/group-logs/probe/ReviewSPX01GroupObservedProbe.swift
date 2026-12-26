import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// The control `NodeHotStartReviewTests.theObservedEngineIsTheSearchOfSimplexItself`, taken
/// apart: the same search several times in one process, through `Simplex` and through the
/// observing wrapper, in turn. One line a model and setting: a digest of each fingerprint.
@Suite(.serialized) struct ReviewSPX01GroupObservedProbe {
    static func digest(_ parts: [String]) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in parts.joined(separator: "\u{1}").utf8 { h = (h ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        return String(h % 0xFFFF, radix: 16)
    }

    @Test(arguments: [Simplex.Method.dual, .primal])
    func plainAndObservedInTurn(_ method: Simplex.Method) async throws {
        for model in NodeHotStartReviewTests.models(seeds: 1...2) {
            for (c, cuts) in [Cuts.none, .default].enumerated() {
                var prints: [String] = []
                for kind in ["plain", "plain", "observed", "observed", "bare", "bare", "plain"] {
                    let f: [String]
                    switch kind {
                    case "plain":
                        f = try await DeterminismAcrossThreadsTests.fingerprint(
                            BranchAndBound(engine: Simplex(method), cuts: cuts, deterministic: true, seed: 7), model.lp, threads: 1)
                    case "observed":
                        f = try await DeterminismAcrossThreadsTests.fingerprint(
                            BranchAndBound(
                                engine: ObservedSimplex(inner: Simplex(method), tally: StartTally()), cuts: cuts, deterministic: true,
                                seed: 7), model.lp, threads: 1)
                    default:
                        f = try await DeterminismAcrossThreadsTests.fingerprint(
                            BranchAndBound(
                                engine: ObservedSimplex(inner: Simplex(method), tally: nil), cuts: cuts, deterministic: true, seed: 7),
                            model.lp, threads: 1)
                    }
                    prints.append("\(kind) \(Self.digest(f))")
                }
                let distinct = Set(prints.map { $0.split(separator: " ")[1] }).count
                print("OBS \(model.name) \(method) cuts \(c == 0 ? "off" : "on"): \(distinct == 1 ? "one" : "DIFFER") \(prints)")
            }
        }
    }
}
