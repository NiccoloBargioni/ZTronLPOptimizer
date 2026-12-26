// probe6 <first> <count> <engine> <factor>: models that fall for ever (`thin`, its fall times `factor`), all of them unbounded: where an engine says optimal, by the relative fall
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport
func short(_ s: SolveStatus) -> String { String("\(s)".prefix { $0 != "(" }) }
@main struct Main {
    static func main() async throws {
        let arguments = CommandLine.arguments
        let first = Int(arguments[1])!, count = Int(arguments[2])!, name = arguments[3], factor = Double(arguments[4])!
        var table = [String: Int](), worst: [(Double, Int, String)] = []
        for k in first..<(first + count) {
            let t = thin(k)
            // The last column of the loop takes what the fall is made larger by.
            let last = t.lp.n - 1, largest = t.ray.max()!
            var c = t.lp.c
            c[last] -= (factor - 1) * t.fall * largest / t.ray[last]
            let lp = t.lp.withObjective(c)
            var objective = 0.0, magnitude = 0.0
            for j in 0..<lp.n { objective += c[j] * t.ray[j] / largest; magnitude += abs(c[j] * t.ray[j] / largest) }
            let fall = -objective / max(1, magnitude)
            guard let whole = lp.wholeRay(near: t.ray) else { table["no whole ray", default: 0] += 1; continue }
            _ = whole
            probeMode = 0; verdicts = []
            let status = name == "interior" ? try await InteriorPoint().solve(lp).status : try await Simplex(name == "dual" ? .dual : .primal).solve(lp).status
            let decade = "1e\(Int(log10(fall).rounded(.down)))"
            table["falls \(decade): \(short(status))", default: 0] += 1
            if status == .optimal { worst.append((fall, k, verdicts.first.map { "\($0.kind) \($0.b ? "exact" : "")" } ?? "no claim")) }
        }
        print("\(name) \(first)..<\(first + count) factor \(factor): " + table.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        print("  largest relative falls called optimal: \(worst.sorted { $0.0 > $1.0 }.prefix(8).map { "\($0.0) (\($0.1), \($0.2))" })")
    }
}
