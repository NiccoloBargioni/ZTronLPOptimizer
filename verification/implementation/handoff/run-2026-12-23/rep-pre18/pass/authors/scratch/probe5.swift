// probe5 <family> <first> <count> <engines>: how far the rays of "unbounded" fall, and what today's answer is beside them
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport
func short(_ s: SolveStatus) -> String { String("\(s)".prefix { $0 != "(" }) }
@main struct Main {
    static func make(_ family: String, _ k: Int) -> CompiledLP {
        switch family {
        case "plants": return InstanceGenerator.plantedUnbounded(InstanceGenerator.certificateBase(UInt64(k)), seed: UInt64(k)).lp
        case "random": return Random18.randomModel(UInt64(k))
        case "parallel": return Parallel.lp(UInt64(k))
        case "decimals": return Decimals.typed(UInt64(k))
        case "thin": return thin(k).lp
        default: return gapModel(k).lp
        }
    }
    static func main() async throws {
        let arguments = CommandLine.arguments
        let family = arguments[1], first = Int(arguments[2])!, count = Int(arguments[3])!
        for name in arguments[4].split(separator: ",") {
            var table = [String: Int](), optimal: [String] = [], claims = 0
            for k in first..<(first + count) {
                let lp = make(family, k)
                probeMode = 0; verdicts = []
                let status: SolveStatus, warnings: [String]
                if name == "interior" { let a = try await InteriorPoint().solve(lp); (status, warnings) = (a.status, a.warnings) }
                else { let a = try await Simplex(name == "dual" ? .dual : .primal).solve(lp); (status, warnings) = (a.status, a.warnings) }
                guard let v = verdicts.first, v.kind.hasPrefix("unbounded") else { continue }
                claims += 1
                let decade = v.fall > 0 ? "1e\(Int(log10(v.fall).rounded(.down)))" : "none"
                let open = warnings.contains { $0.contains("is not proved") } ? " (not proved)" : ""
                table["\(v.b ? "exact" : v.a ? "passes" : v.provable ? "whole only" : "fails") falls \(decade) today \(short(status))\(open)", default: 0] += 1
                if v.b, status != .unbounded { optimal.append("\(k): \(short(status)) falls \(v.fall)") }
            }
            print("\(family) \(name) \(first)..<\(first + count): \(claims) claims of unbounded")
            for (key, value) in table.sorted(by: { $0.key < $1.key }) { print("    \(key): \(value)") }
            print("    exact and today not unbounded: \(optimal)")
        }
    }
}
