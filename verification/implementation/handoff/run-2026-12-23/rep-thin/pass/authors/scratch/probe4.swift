// probe4 thin <first> <count> | planted <first> <count> | netlib: how many answers each filter lets through, and what the run among the rays gives beside it
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

let configs: [(String, Simplex)] = [("dual", Simplex(.dual)), ("primal", Simplex(.primal)), ("dual.off", Simplex(.dual, presolve: false)), ("primal.off", Simplex(.primal, presolve: false))]
func short(_ s: SolveStatus) -> String { String("\(s)".prefix { $0 != "(" }) }
let floor = 1e-7
let noises: [Double] = [0, 64, 1e3, 1e4]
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
                else if mode == "narrow" { members.append(("\(k)", healthy(k).lp, 0)) }
            }
        }
        for (config, s) in configs where wanted?.contains(config) ?? true {
            var c = [String: Int](), seconds = [String: Double](), solve = 0.0, scan = 0.0, second = 0.0
            func note(_ k: String) { c[k, default: 0] += 1 }
            for (name, lp, fall) in members {
                var from = nano()
                let a = try await s.solve(lp)
                let took = Double(nano() - from) / 1e9
                solve += took
                guard a.status == .optimal, let given = a.reducedCosts, given.count == lp.n + lp.m else { note(short(a.status)); continue }
                let band = mode == "thin" ? (fall > floor ? "above " : "below ") : ""
                note("\(band)optimal")
                let flip: Double = lp.sense == .maximize ? -1 : 1
                from = nano()
                let d = given.map { flip * $0 }
                let most = mostFall3(d, on: lp)
                let plain = Double(nano() - from) / 1e9
                scan += plain
                guard most.most > floor else { if mode == "netlib" { print("\(config) \(name): most \(most.most), solve \(String(format: "%.4f", took)) s, scan \(plain) s (\(String(format: "%.2f", 100 * plain / took)) %)") }; continue }
                var line = "\(config) \(name) fall \(fall) solve \(String(format: "%.4f", took)) s in \(a.iterations), scan \(String(format: "%.2f", 100 * plain / took)) %:"
                var last = 0.0
                for noise in noises {
                    from = nano()
                    last = mostFall4(d, on: lp, noise: noise)
                    if noise == 1e4 { second += Double(nano() - from) / 1e9 }
                    line += " \(noise): \(last)"
                    if last > floor { note("\(band)through at \(noise)") }
                }
                let r = try await runOnCone(s, a.basis, on: lp, dual: 1e-10, cap: 50)
                line += " | \(r.status) in \(r.iterations), whole \(r.whole != nil), \(String(format: "%.4f", r.seconds)) s (\(String(format: "%.1f", 100 * r.seconds / took)) %)"
                if last > floor { seconds["run past 1e4", default: 0] += r.seconds }
                if let w = r.whole, fallShare(lp, w) > floor {
                    note("\(band)proved")
                    if last > floor { note("\(band)proved and through at 1e4") }
                }
                print(line)
            }
            print("SUM \(mode) \(config): \(members.count) LPs; " + c.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ") + "; solves \(solve) s; scan \(scan) s (\(100 * scan / solve) %); second scan \(second) s (\(100 * second / solve) %); " + seconds.sorted { $0.key < $1.key }.map { "\($0.key) \(String(format: "%.4f", $0.value)) s (\(String(format: "%.2f", 100 * $0.value / solve)) %)" }.joined(separator: ", "))
        }
    }
}
