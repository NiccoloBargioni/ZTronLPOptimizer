// probe2 findings | thin <first> <count> [verbose] | planted <first> <count> <out.txt>
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

let configs: [(String, Simplex)] = [("dual", Simplex(.dual)), ("primal", Simplex(.primal)), ("dual.off", Simplex(.dual, presolve: false)), ("primal.off", Simplex(.primal, presolve: false))]
func short(_ s: SolveStatus) -> String { String("\(s)".prefix { $0 != "(" }) }
let floor = 1e-7
@main struct Main {
    static func main() async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        let arguments = CommandLine.arguments
        switch arguments[1] {
        case "findings":
            for (name, lp) in findings {
                for (config, s) in configs {
                    let a = try await s.solve(lp)
                    let most = mostFall(a, on: lp)
                    guard a.status == .optimal else { print("\(name) \(config): \(a.status)"); continue }
                    let r = try await runOn(s, a, on: lp, dual: 1e-10, cap: 50)
                    print("\(name) \(config): \(a.status), most a ray can fall by \(most) | run on: \(r.status) in \(r.iterations), whole \(r.whole.map { "\($0) falls \(fallShare(lp, $0))" } ?? "none"), exact \(r.exact)")
                }
            }
        case "thin":
            let first = Int(arguments[2])!, count = Int(arguments[3])!, verbose = arguments.count > 4
            for (config, s) in configs {
                var c = [String: Int]()
                func note(_ k: String) { c[k, default: 0] += 1 }
                for k in first..<(first + count) {
                    let t = thin(k)
                    let a = try await s.solve(t.lp)
                    let band = t.fall > floor ? "above" : "below"
                    note("\(band) \(short(a.status))")
                    guard a.status == .optimal else { continue }
                    let most = mostFall(a, on: t.lp)
                    if most.most > floor { note("\(band) optimal: scan lets through") }
                    let l = look(s, a, on: t.lp)
                    if let w = l.ray, fallShare(t.lp, w) > floor { note("\(band) optimal: look proves past the floor") }
                    var line = "\(k) \(config) fall \(t.fall) terms \(t.terms) most \(most) candidates \(l.candidates) open \(l.open) look \(l.ray != nil)"
                    for cap in [10, 50, 200] {
                        let r = try await runOn(s, a, on: t.lp, dual: 1e-10, cap: cap)
                        line += " | \(cap): \(r.status) in \(r.iterations) whole \(r.whole != nil) exact \(r.exact) \(String(format: "%.4f", r.seconds)) s of \(String(format: "%.4f", a.seconds))"
                        note("\(band) optimal: run of \(cap) \(r.status)")
                        if let w = r.whole { note("\(band) optimal: run of \(cap) whole"); if fallShare(t.lp, w) > floor { note("\(band) optimal: run of \(cap) whole past the floor") } } else if r.exact { note("\(band) optimal: run of \(cap) exact, not whole") }
                    }
                    if verbose { print(line) }
                }
                print("thin \(config): " + c.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
            }
        case "planted":
            let first = Int(arguments[2])!, count = Int(arguments[3])!
            var lines: [String] = []
            for (config, s) in configs {
                var c = [String: Int](), solve = 0.0, scan = 0.0, n = 0, iterations = 0, through = 0, runSeconds = 0.0, runIterations = 0, wrong = 0
                var ends = [String: Int]()
                for k in first..<(first + count) where (k / 5) % 5 >= 2 {
                    let planted = healthy(k), lp = planted.lp
                    n += 1
                    var from = nano()
                    let a = try await s.solve(lp)
                    solve += Double(nano() - from) / 1e9
                    iterations += a.iterations
                    from = nano()
                    let most = mostFall(a, on: lp)
                    scan += Double(nano() - from) / 1e9
                    if most.wrong > 0 { wrong += 1 }
                    c[short(a.status), default: 0] += 1
                    let off = abs((a.objectiveValue ?? .nan) - planted.objective) / max(1, abs(planted.objective))
                    var end = "-"
                    if a.status == .optimal, most.most > floor {
                        through += 1
                        let r = try await runOn(s, a, on: lp, dual: 1e-10, cap: 50)
                        runSeconds += r.seconds; runIterations += r.iterations
                        ends[r.status, default: 0] += 1
                        end = "\(r.status) in \(r.iterations) whole \(r.whole != nil) exact \(r.exact)"
                        if let w = r.whole { print("whole on a healthy one: \(k) \(config) falls \(fallShare(lp, w)) \(w)") }
                        if r.exact { print("exact on a healthy one: \(k) \(config)") }
                        if r.status == "unbounded" { print("run on ends unbounded on a healthy one: \(k) \(config) whole \(r.whole != nil) exact \(r.exact) rayCheck \(String(describing: lp.rayCheck(r.ray ?? [])))") }
                    }
                    lines.append("\(k)|\(config)|\(a.status)|\(a.objectiveValue.map { String(format: "%a", $0) } ?? "-")|\(off <= 1e-6 ? "right" : "off \(off)")|\(a.iterations)|\(a.warnings.count)|\(most.wrong)|\(most.most)|\(end)")
                }
                print("planted \(config): \(n) LPs, " + c.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ") + "; solves \(solve) s, \(iterations) iterations; scan \(scan) s (\(100 * scan / solve) %); with a wrong sign \(wrong), worth more than the floor \(through); run on \(runSeconds) s (\(100 * runSeconds / solve) %), \(runIterations) iterations, ended \(ends.sorted { $0.key < $1.key })")
            }
            try lines.joined(separator: "\n").appending("\n").write(toFile: arguments[4], atomically: true, encoding: .utf8)
        default: print("mode?")
        }
    }
}
