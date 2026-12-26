// probe5 list <first> <count> <before.txt…> : the planted list with the module under test, compared with the lines taken before
// probe5 thin <first> <count> | findings
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPBranchAndBound
@testable import ZTronLPTestSupport

let configs: [(String, Simplex)] = [("dual", Simplex(.dual)), ("primal", Simplex(.primal)), ("dual.off", Simplex(.dual, presolve: false)), ("primal.off", Simplex(.primal, presolve: false))]
func short(_ s: SolveStatus) -> String { String("\(s)".prefix { $0 != "(" }) }
func nano() -> UInt64 { clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) }
@main struct Main {
    static func main() async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        let arguments = CommandLine.arguments
        if arguments[1] == "findings" {
            for (name, lp) in findings {
                for (config, s) in configs {
                    let a = try await s.solve(lp)
                    print("\(name) \(config): \(a.status) \(a.objectiveValue.map { "\($0)" } ?? "-") ray \(a.primalRay ?? []) \(a.warnings.filter { $0.contains("falls for ever") })")
                }
            }
            for entry in [1.0, 8, 16] {
                let a = try await BranchAndBound().solve(loop(entry, integer: true))
                print("search, loop \(entry): \(a.status) \(a.objectiveValue.map { "\($0)" } ?? "-") bound \(a.bound.map { "\($0)" } ?? "-") point \(a.primal ?? []) \(a.warnings)")
            }
            for cost in [-1e-9, -5e-8] {
                let a = try await BranchAndBound().solve(denseLP(c: [1, 0, cost], rows: [[1, 1, 0]], rl: [1], ru: [inf], integer: [0, 1, 2]))
                print("search, a column of cost \(cost): \(a.status) \(a.objectiveValue.map { "\($0)" } ?? "-") bound \(a.bound.map { "\($0)" } ?? "-") point \(a.primal ?? []) \(a.warnings)")
            }
            return
        }
        let first = Int(arguments[2])!, count = Int(arguments[3])!
        if arguments[1] == "thin" {
            for (config, s) in configs {
                var c = [String: Int]()
                for k in first..<(first + count) {
                    let t = thin(k)
                    let a = try await s.solve(t.lp)
                    let band = t.fall > 1e-7 ? "past the floor" : "within it"
                    c["\(band) \(short(a.status))", default: 0] += 1
                    if a.warnings.contains(where: { $0.contains("falls for ever") }) { c["\(band) found by the look", default: 0] += 1; if t.lp.wholeRay(near: a.primalRay!) == nil { print("NOT WHOLE \(k)") } }
                }
                print("thin \(config): " + c.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
            }
            return
        }
        var before = [String: [String]]()
        for file in arguments.dropFirst(4) { for line in try String(contentsOfFile: file, encoding: .utf8).split(separator: "\n") { let p = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init); before[p[0] + "|" + p[1]] = p } }
        for (config, s) in configs {
            var c = [String: Int](), n = 0, moved = 0, looks = 0, scan = 0.0, solve = 0.0, more = 0, asked = 0, look = 0.0, worst = (0.0, 0.0), found = 0
            for k in first..<(first + count) where (k / 5) % 5 >= 2 {
                let lp = healthy(k).lp
                let from = nano()
                let a = try await s.solve(lp)
                solve += Double(nano() - from) / 1e9
                n += 1
                c[short(a.status), default: 0] += 1
                let old = before["\(k)|\(config)"]!
                let status = "\(a.status)", objective = a.objectiveValue.map { String(format: "%a", $0) } ?? "-"
                if status != old[2] || objective != old[3] { moved += 1; print("MOVED \(k) \(config): \(old[2]) \(old[3]) -> \(status) \(objective)") }
                if a.iterations != Int(old[5])! { looks += 1; more += a.iterations - Int(old[5])! }
                if a.status == .optimal, let d = a.reducedCosts {
                    let start = nano()
                    let open = Simplex.mayFall(byMoreThan: 1e-7, on: lp, reducedCosts: lp.sense == .maximize ? d.map { -$0 } : d)
                    scan += Double(nano() - start) / 1e9
                    if open {
                        // The look alone, once more on the answer: the same work as inside the solve.
                        let begin = nano()
                        let again = try await s.unlessItFallsForEver(a, on: lp, context: SolveContext(), started: Deadline.now, deadline: .none)
                        let t = Double(nano() - begin) / 1e9
                        asked += 1; look += t
                        if t > worst.0 { worst = (t, Double(begin - from) / 1e9) }
                        if again.status == .unbounded { found += 1 }
                    }
                }
            }
            print("list \(config): \(n) LPs, " + c.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ") + "; status or objective moved on \(moved); iterations moved on \(looks), \(more) more; solves \(solve) s, the bound on the fall \(scan) s (\(String(format: "%.3f", 100 * scan / solve)) %); a ray looked for \(asked) times, \(look) s (\(String(format: "%.3f", 100 * look / solve)) %), the longest \(worst.0) s beside a solve of \(worst.1) s, found \(found)")
        }
    }
}
