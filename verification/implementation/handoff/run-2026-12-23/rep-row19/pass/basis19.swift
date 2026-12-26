// basis19 <out.txt> <models.jsonl> <family:first:count>...: the ray and the basis of every "unbounded" with no whole ray near, and what the check says of it
import Foundation
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

func h(_ v: Double) -> String { v == .infinity ? "inf" : v == -.infinity ? "-inf" : v.isNaN ? "nan" : String(format: "%a", v) }
func q(_ v: [Double]) -> String { "[" + v.map { "\"\(h($0))\"" }.joined(separator: ",") + "]" }
func jsonLine(_ family: String, _ k: Int, _ lp: CompiledLP) -> String {
    var a: [String] = []
    for j in 0..<lp.n { a.append("[" + (lp.a.colStart[j]..<lp.a.colStart[j + 1]).map { "[\(lp.a.rowIndex[$0]),\"\(h(lp.a.values[$0]))\"]" }.joined(separator: ",") + "]") }
    return "{\"family\":\"\(family)\",\"k\":\(k),\"c\":\(q(lp.c)),\"xl\":\(q(lp.xl)),\"xu\":\(q(lp.xu)),\"rl\":\(q(lp.rl)),\"ru\":\(q(lp.ru)),\"a\":[\(a.joined(separator: ","))]}"
}
let configs: [(String, Simplex)] = [("dual", Simplex(.dual)), ("primal", Simplex(.primal)), ("dual.off", Simplex(.dual, presolve: false)), ("primal.off", Simplex(.primal, presolve: false))]

@main struct Main {
    static func main() async throws {
        var text: [String] = [], json: [String] = []
        for argument in CommandLine.arguments.dropFirst(3) {
            let part = argument.split(separator: ":").map(String.init), first = Int(part[1])!, count = Int(part[2])!
            let generated = part[0] == "generated" ? InstanceGenerator.unboundedSuite(count: first + count, seed: 20261225, maxSize: (rows: 12, columns: 16)).map(\.lp) : []
            var seen = Set<Int>(), c = [String: Int]()
            for (name, s) in configs {
                for k in first..<(first + count) {
                    let lp = switch part[0] {
                    case "generated": generated[k]
                    case "decimals": DecimalUnbounded.model(UInt64(k))
                    case "larger": DecimalUnbounded.model(UInt64(k), columns: 30...80, rows: 20...60, filled: 0.15)
                    default: ReviewPRE14GroupFamilies.lp(UInt64(k))
                    }
                    let a = try await s.solve(lp, context: SolveContext())
                    guard a.status == .unbounded, let ray = a.primalRay, lp.wholeRay(near: ray) == nil else { continue }
                    let later = a.warnings.contains { $0.contains("which is that run's") }
                    if later { continue }
                    let isProved = s.hasRayWithNoTolerance(beside: ray, from: a.basis, on: lp)
                    c["\(name) \(isProved ? "proved" : "not proved")", default: 0] += 1
                    text.append("\(part[0])|\(k)|\(name)|\(isProved)|\(ray.map(h).joined(separator: " "))|\(a.basis.basic.map { "\($0)" }.joined(separator: " "))|\(a.basis.status.map { "\($0)" }.joined(separator: " "))")
                    if seen.insert(k).inserted { json.append(jsonLine(part[0], k, lp)) }
                }
            }
            print(argument, c.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        }
        try text.joined(separator: "\n").appending("\n").write(toFile: CommandLine.arguments[1], atomically: true, encoding: .utf8)
        try json.joined(separator: "\n").appending("\n").write(toFile: CommandLine.arguments[2], atomically: true, encoding: .utf8)
    }
}
