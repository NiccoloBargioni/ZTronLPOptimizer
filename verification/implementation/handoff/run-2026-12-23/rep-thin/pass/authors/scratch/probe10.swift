// probe10 left | healthy <first> <count> : the look at other tolerances and other limits for rounding
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

struct RunOn { var status = "", iterations = 0, ray: [Double]?, whole: [Double]?, exact = false, seconds = 0.0 }
func nano() -> UInt64 { clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) }
func short(_ s: SolveStatus) -> String { String("\(s)".prefix { $0 != "(" }) }

@main struct Main {
    static func main() async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        let tolerances = [1e-10, 1e-12, 1e-13, 1e-14], noises = [0.0, 4, 8, 16, 32, 64]
        if CommandLine.arguments[1] == "left" {
            var found = [Double: Int](), through = [Double: Int](), n = 0, both = [String: Int]()
            for (name, strategy) in ThinFallModels.configurations {
                for s in 0..<200 {
                    let (lp, _, fall) = ThinFallModels.model(s, .none)
                    guard fall > ThinFallModels.floor else { continue }
                    let a = try await strategy.solve(lp)
                    guard a.status == .optimal else { continue }
                    n += 1
                    let d = ThinFallModels.reducedCosts(a, on: lp)
                    let bounds = noises.map { (noise: $0, bound: mostFall4(d, on: lp, noise: $0)) }
                    for b in bounds where b.bound > 1e-7 { through[b.noise, default: 0] += 1 }
                    var line = "\(name) \(s) fall \(fall) bounds " + bounds.map { String(format: "%.3g", $0.bound) }.joined(separator: " ")
                    for t in tolerances {
                        let r = try await runOnCone(strategy, a.basis, on: lp, dual: t, cap: 25)
                        if r.whole != nil { found[t, default: 0] += 1; for b in bounds where b.bound > 1e-7 { both["\(t) at \(b.noise)", default: 0] += 1 } }
                        line += " | \(t): \(r.status) in \(r.iterations) \(r.whole != nil ? "WHOLE" : "")"
                    }
                    print(line)
                }
            }
            print("SUM left \(n); through \(through.sorted { $0.key < $1.key }); found \(found.sorted { $0.key < $1.key }); both \(both.sorted { $0.key < $1.key })")
            return
        }
        let first = Int(CommandLine.arguments[2])!, count = Int(CommandLine.arguments[3])!
        for (name, strategy) in [("dual", Simplex(.dual)), ("primal", Simplex(.primal))] {
            var solves = 0.0, looks = [Double: Int](), seconds = [String: Double](), pivots = [String: Int](), found = 0
            for k in first..<(first + count) where (k / 5) % 5 >= 2 {
                let lp = healthy(k).lp
                let from = nano()
                let a = try await strategy.solve(lp)
                solves += Double(nano() - from) / 1e9
                guard a.status == .optimal else { continue }
                let d = ThinFallModels.reducedCosts(a, on: lp)
                let bounds = noises.map { (noise: $0, bound: mostFall4(d, on: lp, noise: $0)) }
                guard bounds[0].bound > 1e-7 else { continue }
                var took = [Double: (Double, Int)]()
                for t in tolerances {
                    let r = try await runOnCone(strategy, a.basis, on: lp, dual: t, cap: 25)
                    took[t] = (r.seconds, r.iterations)
                    if r.whole != nil { found += 1; print("FOUND on a healthy one \(k) \(name) \(t)") }
                }
                for b in bounds where b.bound > 1e-7 {
                    looks[b.noise, default: 0] += 1
                    for t in tolerances { seconds["\(b.noise) \(t)", default: 0] += took[t]!.0; pivots["\(b.noise) \(t)", default: 0] += took[t]!.1 }
                }
            }
            print("healthy \(name): solves \(solves) s; looks by noise \(looks.sorted { $0.key < $1.key }); found \(found)")
            for b in noises { print("  noise \(b): " + tolerances.map { t in "\(t): \(String(format: "%.2f", 100 * (seconds["\(b) \(t)"] ?? 0) / solves)) %, \(pivots["\(b) \(t)"] ?? 0) pivots" }.joined(separator: "; ")) }
        }
    }
}
