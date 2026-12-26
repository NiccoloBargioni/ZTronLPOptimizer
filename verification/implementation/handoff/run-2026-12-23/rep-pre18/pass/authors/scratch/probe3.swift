// probe3 <family> <first> <count> <engines> [verbose]: every mode against today's answers
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport

func short(_ s: SolveStatus) -> String { String("\(s)".prefix { $0 != "(" }) }
struct Answer { var status: SolveStatus, objective: Double?, primal: [Double]?, ray: [Double]?, dualRay: [Double]?, warnings: [String], seconds: Double, claims: [Verdict] }
/// What an answer is, with what is proved of it.
func word(_ a: Answer, _ lp: CompiledLP) -> String {
    let open = a.warnings.contains { $0.contains("is not proved") } ? " (not proved)" : ""
    switch a.status {
    case .optimal: return "optimal" + (Simplex.missByTheCheck(a.primal ?? [], on: lp) <= 1 ? "" : " (beyond the check)")
    case .unbounded: return "unbounded" + open + (Simplex.missByTheCheck(a.primal ?? [], on: lp) <= 1 ? "" : " (point refused)")
    case .infeasible: return "infeasible" + open
    default: return short(a.status)
    }
}
@main struct Main {
    static func models(_ family: String, _ first: Int, _ count: Int) -> [(String, () -> CompiledLP)] {
        switch family {
        case "plants": return (first..<(first + count)).flatMap { k -> [(String, () -> CompiledLP)] in
            let seed = UInt64(k)
            return [("inf \(k)", { InstanceGenerator.plantedInfeasible(InstanceGenerator.certificateBase(seed), seed: seed).lp }),
                    ("unb \(k)", { InstanceGenerator.plantedUnbounded(InstanceGenerator.certificateBase(seed), seed: seed).lp }),
                    ("slack \(k)", { InstanceGenerator.plantedUnboundedBySlack(InstanceGenerator.certificateBase(seed), seed: seed).lp })] }
        case "random": return (first..<(first + count)).map { k in ("\(k)", { Random18.randomModel(UInt64(k)) }) }
        case "merged": return Merged.all.map { m in (m.name, { m.lp }) }
        case "parallel": return (first..<(first + count)).map { k in ("\(k)", { Parallel.lp(UInt64(k)) }) }
        case "handed": return [3.0, 4, 5, 6].flatMap { d in (first..<(first + count)).flatMap { k -> [(String, () -> CompiledLP)] in
            [("planted \(d) \(k)", { Handed.planted(UInt64(k), decades: d) }), ("moved \(d) \(k)", { Handed.moved(Handed.planted(UInt64(k), decades: d), UInt64(k)) })] } }
        case "decimals": return (first..<(first + count)).map { k in ("\(k)", { Decimals.typed(UInt64(k)) }) }
        case "thin": return (first..<(first + count)).map { k in ("\(k)", { thin(k).lp }) }
        case "gap": return (first..<(first + count)).map { k in ("\(k)", { gapModel(k).lp }) }
        default: return []
        }
    }
    static func main() async throws {
        let arguments = CommandLine.arguments
        let family = arguments[1], first = Int(arguments[2])!, count = Int(arguments[3])!, names = arguments[4].split(separator: ",").map(String.init), verbose = arguments.count > 5
        let modes = ["today", "A", "B", "none", "moved"]
        for name in names {
            func solve(_ lp: CompiledLP, _ mode: Int) async throws -> Answer {
                probeMode = mode; verdicts = []
                let from = Deadline.now
                if name == "interior" {
                    let a = try await InteriorPoint().solve(lp)
                    return Answer(status: a.status, objective: a.objectiveValue, primal: a.primal, ray: a.crossover?.primalRay ?? a.presolveRay, dualRay: a.crossover?.dualRay, warnings: a.warnings, seconds: Double(Deadline.now - from) / 1e9, claims: verdicts)
                }
                let a = try await Simplex(name == "dual" ? .dual : .primal).solve(lp)
                return Answer(status: a.status, objective: a.objectiveValue, primal: a.primal, ray: a.primalRay, dualRay: a.dualRay, warnings: a.warnings, seconds: Double(Deadline.now - from) / 1e9, claims: verdicts)
            }
            var claims = 0, all = 0, seconds = [Double](repeating: 0, count: 5), plain = 0.0
            var moved = [[String: [String]]](repeating: [:], count: 5), solved = [Int](repeating: 0, count: 5), today = [String: Int](), judged = [String: Int](), objectives = [Int](repeating: 0, count: 5)
            for (label, make) in models(family, first, count) {
                let lp = make()
                all += 1
                let before = try await solve(lp, 0)
                plain += before.seconds
                guard let v = before.claims.first else { continue }
                claims += 1
                let was = word(before, lp)
                today["\(v.kind) -> \(was)", default: 0] += 1
                judged["\(v.kind): A \(v.a) B \(v.b) none \(v.none) moved \(v.moved) | today \(was)", default: 0] += 1
                seconds[0] += before.seconds
                solved[0] += 1
                for mode in 1..<5 {
                    let after = try await solve(lp, mode)
                    seconds[mode] += after.seconds
                    if !after.claims.contains(where: \.skips) { solved[mode] += 1 }
                    let now = word(after, lp)
                    if now != was { moved[mode]["\(was) -> \(now)", default: []].append(label) }
                    else if before.status == .optimal, let x = before.objective, let y = after.objective, abs(x - y) > 1e-6 * max(1, abs(x)) { objectives[mode] += 1; moved[mode]["optimal at another value", default: []].append(label) }
                    if let ray = after.dualRay, after.status == .infeasible, !lp.farkasCheck(ray).certifies { print("  NO CERTIFICATE: \(label) \(modes[mode])") }
                }
                if verbose { print("  \(label): \(v.kind) [\(v.parts)] today \(was)") }
            }
            print("\(family) \(name) \(first)..<\(first + count): \(all) models (\(plain) s today), \(claims) with a claim after a rule beyond v0.1: \(today.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "; "))")
            for (key, value) in judged.sorted(by: { $0.key < $1.key }) { print("    \(key): \(value)") }
            for mode in 0..<5 {
                print("  \(modes[mode]): solved again \(solved[mode]) of \(claims), \(String(format: "%.3f", seconds[mode])) s" + (mode == 0 ? "" : ", answers moved \(moved[mode].values.reduce(0) { $0 + $1.count }): " + moved[mode].sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.count) \($0.value.prefix(12))" }.joined(separator: "; ")))
            }
        }
    }
}
