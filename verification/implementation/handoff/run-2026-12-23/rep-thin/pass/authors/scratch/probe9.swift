// probe9: the models of my test whose answer is still optimal beside a fall past the tolerance, and why
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport

@main struct Main {
    static func main() async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        for (name, strategy) in ThinFallModels.configurations {
            var left: [Int] = []
            for s in 0..<200 {
                let (lp, _, fall) = ThinFallModels.model(s, .none)
                guard fall > ThinFallModels.floor else { continue }
                let a = try await strategy.solve(lp)
                guard a.status == .optimal else { continue }
                left.append(s)
                let d = ThinFallModels.reducedCosts(a, on: lp)
                print("  \(name) \(s): fall \(fall), \(lp.m) x \(lp.n), may fall \(Simplex.mayFall(byMoreThan: 1e-7, on: lp, reducedCosts: d)), misses \(Simplex.missByTheCheck(a.primal!, on: lp)) of what the checker allows, \(a.iterations) iterations")
            }
            print("LEFT \(name): \(left)")
        }
    }
}
