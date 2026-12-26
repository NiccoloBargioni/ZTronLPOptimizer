// probe8: the two models of the findings as pure LPs, by the interior point and by the search, with the final build
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPBranchAndBound
@testable import ZTronLPTestSupport

@main struct Main {
    static func main() async throws {
        for (name, lp) in [("pair", pair), ("loop1", loop(1, integer: false)), ("loop8", loop(8, integer: false)), ("beside", beside)] {
            let a = try await InteriorPoint().solve(lp), b = try await InteriorPoint(presolve: false).solve(lp), c = try await BranchAndBound().solve(lp)
            print("\(name): interior point \(a.status) \(a.objectiveValue.map { "\($0)" } ?? "-"), without presolve \(b.status) \(b.objectiveValue.map { "\($0)" } ?? "-"); as a pure LP through the search \(c.status) \(c.objectiveValue.map { "\($0)" } ?? "-") bound \(c.bound.map { "\($0)" } ?? "-")")
        }
        let whole = denseLP(c: pair.c, rows: [[1, -1, 0], [0, 1e8, 1]], rl: [0, 0], ru: [0, inf], integer: [0, 1, 2])
        for (name, lp) in [("pair, integer", whole), ("loop1, integer", loop(1, integer: true))] {
            let a = try await BranchAndBound(engine: InteriorPoint()).solve(lp), b = try await BranchAndBound().solve(lp), c = try await BranchAndBound(engine: Simplex(.dual, presolve: false)).solve(lp)
            for (engine, status, objective, bound) in [("interior point nodes", a.status, a.objectiveValue, a.bound), ("default", b.status, b.objectiveValue, b.bound), ("dual without presolve", c.status, c.objectiveValue, c.bound)] {
                print("\(name), search with \(engine): \(status) \(objective.map { "\($0)" } ?? "-") bound \(bound.map { "\($0)" } ?? "-")")
            }
        }
    }
}
