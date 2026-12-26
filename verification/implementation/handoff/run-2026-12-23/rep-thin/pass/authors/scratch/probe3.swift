// probe3 thin <first> <count> | planted <first> <count> | netlib
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

let configs: [(String, Simplex)] = [("dual", Simplex(.dual)), ("primal", Simplex(.primal)), ("dual.off", Simplex(.dual, presolve: false)), ("primal.off", Simplex(.primal, presolve: false))]
func short(_ s: SolveStatus) -> String { String("\(s)".prefix { $0 != "(" }) }
let floor = 1e-7
let ways: [(String, Int, ScalingMode, Double)] = [("cone 10", 10, .none, 1e-10), ("cone 50", 50, .none, 1e-10), ("cone scaled 10", 10, .geometricEquilibration, 1e-10), ("cone scaled 50", 50, .geometricEquilibration, 1e-10), ("cone 10 at 1e-12", 10, .none, 1e-12)]
@main struct Main {
    static func main() async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        let arguments = CommandLine.arguments, mode = arguments[1]
        let wanted = ProcessInfo.processInfo.environment["CONFIGS"].map { Set($0.split(separator: ",").map(String.init)) }
        var members: [(String, CompiledLP, Double)] = []
        if mode == "netlib" { for name in NetlibFixtures.names { members.append((name, try NetlibFixtures.load(name), 0)) } } else {
            let first = Int(arguments[2])!, count = Int(arguments[3])!
            for k in first..<(first + count) {
                if mode == "thin" { let t = thin(k); members.append(("\(k)", t.lp, t.fall)) }
                else if (k / 5) % 5 >= 2 { members.append(("\(k)", healthy(k).lp, 0)) }
            }
        }
        for (config, s) in configs where wanted?.contains(config) ?? true {
            var c = [String: Int](), seconds = [String: Double](), solve = 0.0, scan = 0.0, optimal = 0
            func note(_ k: String) { c[k, default: 0] += 1 }
            for (name, lp, fall) in members {
                var from = nano()
                let a = try await s.solve(lp)
                let took = Double(nano() - from) / 1e9
                solve += took
                guard a.status == .optimal, let given = a.reducedCosts, given.count == lp.n + lp.m else { note(short(a.status)); continue }
                let band = mode == "thin" ? (fall > floor ? "above " : "below ") : ""
                note("\(band)optimal"); optimal += 1
                let flip: Double = lp.sense == .maximize ? -1 : 1
                from = nano()
                let d = given.map { flip * $0 }
                let most = mostFall3(d, on: lp)
                scan += Double(nano() - from) / 1e9
                if most.first > floor { note("\(band)through the first pass") }
                if most.columns > floor { note("\(band)columns alone past the floor") }
                guard most.most > floor else { continue }
                note("\(band)through")
                var line = "\(config) \(name) fall \(fall) most \(most) solve \(String(format: "%.4f", took)) s in \(a.iterations)"
                for (way, cap, scaling, tight) in ways {
                    let r = try await runOnCone(s, a.basis, on: lp, dual: tight, cap: cap, scaling: scaling)
                    seconds[way, default: 0] += r.seconds
                    note("\(band)\(way): \(r.status)")
                    line += " | \(way): \(r.status) in \(r.iterations), \(String(format: "%.4f", r.seconds)) s"
                    if let w = r.whole { note("\(band)\(way): whole"); if fallShare(lp, w) > floor { note("\(band)\(way): whole past the floor") } } else if r.exact { note("\(band)\(way): exact, not whole") }
                }
                print(line)
            }
            print("SUM \(mode) \(config): \(members.count) LPs; " + c.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ") + "; solves \(solve) s; scan \(scan) s (\(100 * scan / solve) %); " + seconds.sorted { $0.key < $1.key }.map { "\($0.key) \(String(format: "%.4f", $0.value)) s (\(String(format: "%.2f", 100 * $0.value / solve)) %)" }.joined(separator: ", "))
        }
    }
}
