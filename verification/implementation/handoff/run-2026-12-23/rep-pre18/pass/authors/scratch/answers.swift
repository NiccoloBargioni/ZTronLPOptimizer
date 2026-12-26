// answers <family> <first> <count> <engine>: one line a model: what the solve answers, how often it was solved again for a certificate, what is proved
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport

func short(_ s: SolveStatus) -> String { let t = "\(s)"; return String(t.prefix { $0 != "(" }) }
@main struct Main {
    static func models(_ family: String, _ first: Int, _ count: Int) -> [(String, () -> CompiledLP)] {
        let range = first..<(first + count)
        if family.hasPrefix("thinx") {
            let factor = Double(family.dropFirst(5))!
            return range.map { k in ("\(k)", { thinner(k, factor) }) }
        }
        switch family {
        case "plants": return range.flatMap { k -> [(String, () -> CompiledLP)] in
            let seed = UInt64(k)
            return [("inf-\(k)", { InstanceGenerator.plantedInfeasible(InstanceGenerator.certificateBase(seed), seed: seed).lp }),
                    ("unb-\(k)", { InstanceGenerator.plantedUnbounded(InstanceGenerator.certificateBase(seed), seed: seed).lp }),
                    ("slack-\(k)", { InstanceGenerator.plantedUnboundedBySlack(InstanceGenerator.certificateBase(seed), seed: seed).lp })] }
        case "random": return range.map { k in ("\(k)", { Random18.randomModel(UInt64(k)) }) }
        case "merged": return Merged.all.map { m in (String(m.name.prefix(8)).replacingOccurrences(of: " ", with: "-"), { m.lp }) }
        case "parallel": return range.map { k in ("\(k)", { Parallel.lp(UInt64(k)) }) }
        case "handed": return [3.0, 4, 5, 6].flatMap { d in range.flatMap { k -> [(String, () -> CompiledLP)] in
            [("planted-\(d)-\(k)", { Handed.planted(UInt64(k), decades: d) }), ("moved-\(d)-\(k)", { Handed.moved(Handed.planted(UInt64(k), decades: d), UInt64(k)) })] } }
        case "decimals": return range.map { k in ("\(k)", { Decimals.typed(UInt64(k)) }) }
        case "thin": return range.map { k in ("\(k)", { thin(k).lp }) }
        case "gap": return range.map { k in ("\(k)", { gapModel(k).lp }) }
        case "big": return range.map { k in ("\(k)", { bigModel(k).lp }) }
        case "cancel": return range.map { k in ("\(k)", { cancelModel(k).lp }) }
        case "wholly": return range.map { k in ("\(k)", { cancelModel(k, wholly: true).lp }) }
        case "healthy": return range.map { k in ("\(k)", { healthy(k).lp }) }
        default: return []
        }
    }
    static func main() async throws {
        let arguments = CommandLine.arguments
        let family = arguments[1], first = Int(arguments[2])!, count = Int(arguments[3])!, name = arguments[4]
        let marker = "presolve used rules whose rays are not mapped back"
        var seconds = 0.0
        for (label, make) in models(family, first, count) {
            let lp = make()
            let from = Deadline.now
            let status: SolveStatus, objective: Double?, primal: [Double]?, ray: [Double]?, dualRay: [Double]?, warnings: [String], work: Int
            if name == "interior" {
                let a = try await InteriorPoint().solve(lp)
                (status, objective, primal, ray, dualRay, warnings, work) = (a.status, a.objectiveValue, a.primal, a.crossover?.primalRay ?? a.presolveRay, a.crossover?.dualRay, a.warnings, a.iterations)
            } else {
                let a = try await Simplex(name == "dual" ? .dual : .primal).solve(lp)
                (status, objective, primal, ray, dualRay, warnings, work) = (a.status, a.objectiveValue, a.primal, a.primalRay, a.dualRay, a.warnings, a.iterations)
            }
            let took = Double(Deadline.now - from) / 1e9
            seconds += took
            let again = warnings.filter { $0.contains(marker) }.count
            let open = warnings.contains { $0.contains("is not proved") } ? "open" : "-"
            let original = lp.relaxed().withoutScaleFactors
            var proof = "-"
            if case .infeasible = status { proof = dualRay.map { original.farkasCheck($0).certifies ? "certified" : "NOT-CERTIFIED" } ?? "no-ray" }
            if case .unbounded = status { proof = ray.map { original.provingRay(from: $0, tolerance: 1e-7) != nil ? "certified" : "NOT-CERTIFIED" } ?? "no-ray" }
            let point = primal.map { Simplex.missByTheCheck($0, on: original) <= 1 ? "in" : "out" } ?? "none"
            print("\(family) \(label) \(name) \(short(status)) \(objective.map { "\($0)" } ?? "nil") \(again) \(open) \(proof) \(point) \(work) \(took)")
        }
        FileHandle.standardError.write("\(family) \(name) \(first)..<\(first + count): \(seconds) s\n".data(using: .utf8)!)
    }
}
