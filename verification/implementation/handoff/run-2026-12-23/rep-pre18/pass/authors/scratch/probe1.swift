// probe1 <family> <first> <count> [verbose]
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport

func short(_ s: SolveStatus) -> String { String("\(s)".prefix { $0 != "(" }) }
func same(_ a: SolveStatus, _ ao: Double?, _ b: SolveStatus, _ bo: Double?) -> Bool {
    guard short(a) == short(b) else { return false }
    guard a == .optimal, let x = ao, let y = bo else { return true }
    return abs(x - y) <= 1e-6 * max(1, abs(y))
}
@main struct Main {
    static func main() async throws {
        let arguments = CommandLine.arguments
        let family = arguments[1], first = Int(arguments[2])!, count = Int(arguments[3])!, verbose = arguments.count > 4
        var models: [(String, CompiledLP)] = []
        switch family {
        case "finding":
            for (seed, base) in keptBases(count) {
                models.append(("inf \(seed)", InstanceGenerator.plantedInfeasible(base, seed: seed).lp))
                models.append(("unb \(seed)", InstanceGenerator.plantedUnbounded(base, seed: seed).lp))
            }
        case "plants":
            for k in first..<(first + count) {
                let seed = UInt64(k), base = InstanceGenerator.certificateBase(seed)
                models.append(("inf \(seed)", InstanceGenerator.plantedInfeasible(base, seed: seed).lp))
                models.append(("unb \(seed)", InstanceGenerator.plantedUnbounded(base, seed: seed).lp))
                models.append(("slack \(seed)", InstanceGenerator.plantedUnboundedBySlack(base, seed: seed).lp))
            }
        case "random": for k in first..<(first + count) { models.append(("\(k)", Random18.randomModel(UInt64(k)))) }
        case "merged": for m in Merged.all { models.append((m.name, m.lp)) }
        case "parallel": for k in first..<(first + count) { models.append(("\(k)", Parallel.lp(UInt64(k)))) }
        case "handed":
            for d in [3.0, 4, 5, 6] { for k in first..<(first + count) {
                let p = Handed.planted(UInt64(k), decades: d)
                models.append(("planted \(d) \(k)", p)); models.append(("moved \(d) \(k)", Handed.moved(p, UInt64(k))))
            } }
        case "decimals": for k in first..<(first + count) { models.append(("\(k)", Decimals.typed(UInt64(k)))) }
        case "thin": for k in first..<(first + count) { let t = thin(k); models.append(("\(k) fall \(t.fall) terms \(t.terms)", t.lp)) }
        case "gap": for k in first..<(first + count) { let t = gapModel(k); models.append(("\(k) gap \(t.gap) lambda \(t.lambda)", t.lp)) }
        default: print("family?")
        }
        var engines: [(String, (CompiledLP) async throws -> (SolveStatus, Double?, Int, [String]))] = [
            ("dual", { let a = try await Simplex(.dual).solve($0); return (a.status, a.objectiveValue, a.iterations, a.warnings) }),
            ("primal", { let a = try await Simplex(.primal).solve($0); return (a.status, a.objectiveValue, a.iterations, a.warnings) }),
        ]
        if family != "thin" { engines.append(("interior", { let a = try await InteriorPoint().solve($0); return (a.status, a.objectiveValue, a.iterations, a.warnings) })) }
        for (engine, solve) in engines {
            var statuses = [String: Int](), claims = 0, claimsOf = [String: Int](), table = [String: Int](), changedA: [String] = [], changedB: [String] = []
            var seconds = [0.0, 0, 0]
            for (name, lp) in models {
                var answers: [(SolveStatus, Double?, Int, [String])] = []
                var asked: [Verdict] = []
                for mode in 0..<3 {
                    probeMode = mode; verdicts = []
                    let from = Deadline.now
                    answers.append(try await solve(lp))
                    seconds[mode] += Double(Deadline.now - from) / 1e9
                    if mode == 0 { asked = verdicts }
                }
                statuses[short(answers[0].0), default: 0] += 1
                guard let v = asked.first else {
                    if !same(answers[0].0, answers[0].1, answers[1].0, answers[1].1) || !same(answers[0].0, answers[0].1, answers[2].0, answers[2].1) { print("MOVED without a claim: \(name)") }
                    continue
                }
                claims += 1; claimsOf[v.kind, default: 0] += 1
                table["\(v.kind) A \(v.a ? "yes" : "no") B \(v.b ? "yes" : "no") today \(short(answers[0].0))", default: 0] += 1
                if !same(answers[0].0, answers[0].1, answers[1].0, answers[1].1) { changedA.append("\(name): \(short(answers[0].0)) \(answers[0].1.map { "\($0)" } ?? "-") -> \(short(answers[1].0)) \(answers[1].1.map { "\($0)" } ?? "-") [\(v.parts)]") }
                if !same(answers[0].0, answers[0].1, answers[2].0, answers[2].1) { changedB.append("\(name): \(short(answers[0].0)) \(answers[0].1.map { "\($0)" } ?? "-") -> \(short(answers[2].0)) \(answers[2].1.map { "\($0)" } ?? "-") [\(v.parts)]") }
                if verbose { print("  \(name) \(engine): \(v.kind) A \(v.a) B \(v.b) [\(v.parts)] today \(short(answers[0].0)), A \(short(answers[1].0)), B \(short(answers[2].0))") }
                else if v.a && !v.b { print("  refused by B alone: \(name) \(engine): \(v.kind) [\(v.parts)] today \(short(answers[0].0))") }
            }
            print("\(family) \(engine): \(models.count) models, today \(statuses.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")); second solves asked \(claims) \(claimsOf); " + table.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "; "))
            print("  answers moved with A: \(changedA.count), with B: \(changedB.count); seconds today \(seconds[0]), A \(seconds[1]), B \(seconds[2])")
            for line in changedA.prefix(verbose ? 1000 : 12) { print("  A: \(line)") }
            for line in changedB.prefix(1000) { print("  B: \(line)") }
        }
    }
}
