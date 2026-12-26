// probe1 <mode> …: findings | thin <first> <count> | planted <first> <count> <out.txt>
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport

let configs: [(String, Simplex)] = [("dual", Simplex(.dual)), ("primal", Simplex(.primal)), ("dual.off", Simplex(.dual, presolve: false)), ("primal.off", Simplex(.primal, presolve: false))]
func short(_ s: SolveStatus) -> String { String("\(s)".prefix { $0 != "(" }) }
@main struct Main {
    static func main() async throws {
        let arguments = CommandLine.arguments
        switch arguments[1] {
        case "findings":
            for (name, lp) in findings {
                for (config, s) in configs {
                    refineEnds = []
                    let a = try await s.solve(lp)
                    let l = look(s, a, on: lp)
                    let refined = refineEnds.map { "\($0.status) in \($0.iterations) (dual \($0.dual), target \($0.target), ray \($0.ray.map { "\($0)" } ?? "none"))" }
                    print("\(name) \(config): \(a.status) \(a.objectiveValue.map { "\($0)" } ?? "-") x \(a.primal ?? []) refine \(refined) | look: candidates \(l.candidates), tried \(l.tried), open \(l.open), ray \(l.ray.map { "\($0) falls \(fallShare(lp, $0))" } ?? "none"), largest thin \(l.largestThin)")
                }
                let ip = try await InteriorPoint().solve(lp)
                let bare = try await InteriorPoint(presolve: false).solve(lp)
                print("\(name) interior point: \(ip.status) \(ip.objectiveValue.map { "\($0)" } ?? "-"); without presolve \(bare.status) \(bare.objectiveValue.map { "\($0)" } ?? "-")")
            }
        case "thin":
            let first = Int(arguments[2])!, count = Int(arguments[3])!
            for (config, s) in configs {
                var c = [String: Int]()
                for k in first..<(first + count) {
                    let t = thin(k)
                    refineEnds = []
                    let a = try await s.solve(t.lp)
                    let l = look(s, a, on: t.lp)
                    let band = t.fall > 1e-7 ? "above" : "below"
                    c["\(band) \(short(a.status))", default: 0] += 1
                    guard a.status == .optimal else { continue }
                    let refinedRay = refineEnds.last(where: { $0.status == "unbounded" })
                    if l.ray != nil { c["\(band) optimal: look proves", default: 0] += 1; if fallShare(t.lp, l.ray!) > 1e-7 { c["\(band) optimal: look proves past the floor", default: 0] += 1 } }
                    if l.candidates > 0 { c["\(band) optimal: look has candidates", default: 0] += 1 }
                    if refinedRay != nil { c["\(band) optimal: refine ended unbounded", default: 0] += 1 }
                    if let r = refinedRay?.ray, config.hasSuffix("off") { if let w = t.lp.wholeRay(near: r) { c["\(band) optimal: refine's ray whole", default: 0] += 1; if fallShare(t.lp, w) > 1e-7 { c["\(band) optimal: refine's ray whole past the floor", default: 0] += 1 } } }
                    if l.ray != nil, refinedRay == nil { c["\(band) optimal: look only", default: 0] += 1 }
                    if l.ray == nil, refinedRay != nil { c["\(band) optimal: refine only", default: 0] += 1 }
                    if l.ray == nil, refinedRay == nil { c["\(band) optimal: neither", default: 0] += 1; if count <= 40 { print("neither: \(k) \(config) fall \(t.fall) terms \(t.terms) candidates \(l.candidates) open \(l.open) refine \(refineEnds.map { "\($0.status) \($0.dual)" })") } }
                }
                print("thin \(config): " + c.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
            }
        case "planted":
            let first = Int(arguments[2])!, count = Int(arguments[3])!
            var lines: [String] = []
            for (config, s) in configs {
                var c = [String: Int](), solve = 0.0, lookSeconds = 0.0, scan = 0.0, tried = 0, candidates = 0, most = 0, factored = 0, n = 0, absolute = 0, iterations = 0
                var refined = [String: Int]()
                for k in first..<(first + count) where (k / 5) % 5 >= 2 {
                    let planted = healthy(k), lp = planted.lp
                    n += 1
                    refineEnds = []
                    let from = nano()
                    let a = try await s.solve(lp)
                    solve += Double(nano() - from) / 1e9
                    iterations += a.iterations
                    for r in refineEnds { refined[r.status, default: 0] += 1 }
                    let l = look(s, a, on: lp)
                    lookSeconds += l.seconds; scan += l.scan; tried += l.tried; candidates += l.candidates; most = max(most, l.candidates); factored += l.factored ? 1 : 0
                    if l.beyond > 0 { absolute += 1 }
                    c[short(a.status), default: 0] += 1
                    if l.ray != nil { c["LOOK PROVES", default: 0] += 1; print("proved on a healthy one: \(k) \(config) falls \(fallShare(lp, l.ray!)) \(l.ray!)") }
                    let off = abs((a.objectiveValue ?? .nan) - planted.objective) / max(1, abs(planted.objective))
                    lines.append("\(k)|\(config)|\(a.status)|\(a.objectiveValue.map { String(format: "%a", $0) } ?? "-")|\(off <= 1e-6 ? "right" : "off \(off)")|\(a.iterations)|\(a.warnings.count)|\(l.candidates)|\(l.open)")
                }
                print("planted \(config): \(n) LPs, " + c.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ") + "; solves \(solve) s, \(iterations) iterations; look \(lookSeconds) s (\(100 * lookSeconds / solve) %), scan alone \(scan) s (\(100 * scan / solve) %), candidates \(candidates) (most \(most)), solved for \(tried), factored \(factored); a wrong sign past an absolute 1e-7 on \(absolute); refinement ended \(refined.sorted { $0.key < $1.key })")
            }
            try lines.joined(separator: "\n").appending("\n").write(toFile: arguments[4], atomically: true, encoding: .utf8)
        default: print("mode?")
        }
    }
}
