// Closing review of group PRE-11 (2026-12-13). Gaps in the tests of repair B in the interior
// point, closed: each test passes on the code as the group leaves it and fails on the mutant
// named beside it (mutants/*.diff). Compiles inside pkg/Tests/ZTronLPInteriorPointTests.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint

private let reviewInf = Double.infinity
private final class ReviewEventBox: @unchecked Sendable {
    private var stored: [SolverEvent] = []
    private let lock = NSLock()
    func add(_ event: SolverEvent) { lock.lock(); stored.append(event); lock.unlock() }
    var events: [SolverEvent] { lock.lock(); defer { lock.unlock() }; return stored }
}

@Suite struct ReviewPRE11GroupInteriorPointGapTests {
    /// Mutant D (`mutants/D-interior-point-warns-of-integer-columns-twice.diff`): the second
    /// solve of a refused record does not repeat the warning of the integer columns, in the
    /// record and to the listener; one `.started`, one `.presolved`, one `.finished`.
    ///
    ///     min x − 1e-9·z     x + y ≥ 1     x, y, z ≥ 0, x integer
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func theSecondSolveSaysEachWarningOnce(_ crossover: InteriorPoint.Crossover) async throws {
        let a = SparseCSC.fromTriplets(rows: 1, cols: 3, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)])
        let lp = CompiledLP(
            a: a, c: [1, 0, -1e-9], xl: [0, 0, 0], xu: [reviewInf, reviewInf, reviewInf], rl: [1], ru: [reviewInf],
            integerColumns: [0])
        let box = ReviewEventBox()
        var context = SolveContext()
        context.progress = { box.add($0) }
        let answer = try await InteriorPoint(crossover: crossover).solve(lp, context: context)
        #expect(answer.status == .optimal)
        #expect(answer.warnings.filter { $0 == Simplex.refusedPresolveRay }.count == 1)
        #expect(answer.warnings.filter { $0.contains("integer columns") }.count == 1, "\(answer.warnings)")
        var heard = 0, started = 0, presolved = 0, finished = 0
        for event in box.events {
            switch event {
            case .warning(let text) where text.contains("integer columns"): heard += 1
            case .started: started += 1
            case .presolved: presolved += 1
            case .finished: finished += 1
            default: break
            }
        }
        #expect(heard == 1, "the listener heard the warning \(heard) times")
        #expect(started == 1 && presolved == 1 && finished == 1, "\(started) \(presolved) \(finished)")
    }

    /// Mutant E (`mutants/E-interior-point-checks-at-the-default-tolerance.diff`): the
    /// interior point asks at its own dual feasibility tolerance.
    @Test(arguments: [InteriorPoint.Crossover.lite, .none])
    func presolvesRayIsCheckedAtTheCallersTolerance(_ crossover: InteriorPoint.Crossover) async throws {
        func alone(_ c: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 0, cols: 1, [(row: Int, col: Int, value: Double)]()), c: [-c], xl: [0],
                xu: [reviewInf], rl: [], ru: [])
        }
        var tight = Tolerances.default
        tight.dualFeasibility = 1e-10
        let passes = try await InteriorPoint(crossover: crossover, tolerances: tight).solve(alone(1e-9))
        #expect(passes.status == .unbounded, "\(passes.status)")
        #expect(!passes.warnings.contains(Simplex.refusedPresolveRay), "\(passes.warnings)")
        var loose = Tolerances.default
        loose.dualFeasibility = 1e-3
        let refused = try await InteriorPoint(crossover: crossover, tolerances: loose).solve(alone(1e-5))
        #expect(refused.warnings.contains(Simplex.refusedPresolveRay), "\(refused.status), \(refused.warnings)")
        #expect(refused.status != .unbounded, "\(refused.status)")
    }
}
