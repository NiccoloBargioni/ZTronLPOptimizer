import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Finding B4-02. The objective of an incumbent is the objective of the incumbent's point,
/// also when the point is a node LP's solution with its integer columns rounded. The LP's own
/// value differs from it by what the rounding moved, and with integral costs that difference
/// takes the incumbent off the lattice the objective-step cutoff counts on.
@Suite struct IncumbentObjectiveTests {
    /// The finder's minimized model: nine binaries, one knapsack row and three rows that tie
    /// two binaries together with a coefficient of 1e6 and a right-hand side just above 0.
    /// `shift` scales those right-hand sides.
    static func tiedKnapsack(shift: Double = 1) -> CompiledLP {
        denseMIP(
            c: [2, 21, 1, 24, 3, 22, 7, 11, 9],
            rows: [
                [2, 7, 5, 4, 9, 2, 4, 8, 0],
                [0, 1e6, -1e6, 0, 0, 0, 0, 0, 0],
                [0, 1e6, 0, 0, 0, 0, -1e6, 0, 0],
                [0, 0, 0, 0, -1e6, 0, 0, 0, 1e6],
            ],
            rl: [-inf, -inf, -inf, -inf],
            ru: [21, 0.7381787698023262 * shift, 0.8789166025652512 * shift, 0.6272604256811957 * shift],
            xu: [Double](repeating: 1, count: 9), integer: Array(0..<9), sense: .maximize)
    }

    @Test func theStepCutoffDoesNotLoseTheOptimum() async throws {
        let lp = Self.tiedKnapsack()
        // Enumeration of the 512 points: 67, at (1, 0, 0, 1, 1, 1, 1, 0, 1).
        let optimum = try #require(bruteForce(lp))
        #expect(optimum == 67)
        for outcome in try await searchOutcomes(lp) {
            #expect(outcome.status == .optimal, "\(outcome.name): \(outcome.status)")
            let x = try #require(outcome.primal, "\(outcome.name): no point")
            #expect(isIntegralAndFeasible(lp, x), "\(outcome.name): \(x)")
            #expect(outcome.objective == optimum, "\(outcome.name): \(outcome.objective ?? .nan)")
            #expect(outcome.bound == optimum, "\(outcome.name): bound \(outcome.bound ?? .nan)")
        }
    }

    /// Every incumbent, whatever produced it: the reported objective is the objective of the
    /// reported point, to the last bit.
    @Test func theObjectiveIsThatOfThePoint() async throws {
        var models: [(String, CompiledLP)] = [
            ("tied knapsack", Self.tiedKnapsack()),
            ("fixed charge", RoundedLPPointTests.fixedCharge(bigM: 1e6)),
            ("fixed charge, small M", RoundedLPPointTests.fixedCharge(bigM: 1e3)),
        ]
        for seed in 0..<6 {
            models.append((
                "mixed \(seed)",
                InstanceGenerator.randomMILP(
                    rows: 6, columns: 24, seed: UInt64(500 + seed), integerFraction: 0.5, upper: 2, integralData: false)
            ))
        }
        for (name, lp) in models {
            for outcome in try await searchOutcomes(lp) {
                let x = try #require(outcome.primal, "\(name), \(outcome.name): no point")
                #expect(outcome.objective == lp.objective(at: x), "\(name), \(outcome.name): \(outcome.objective ?? .nan) vs \(lp.objective(at: x))")
            }
        }
    }

    /// Control: with the tying right-hand sides a thousand times smaller the LP's gain is below
    /// what the cutoff can see, and the optimum was found before as well.
    @Test func aSmallerShiftIsUnchanged() async throws {
        let lp = Self.tiedKnapsack(shift: 1e-3)
        let optimum = try #require(bruteForce(lp))
        #expect(optimum == 67)
        for outcome in try await searchOutcomes(lp) {
            #expect(outcome.status == .optimal, "\(outcome.name): \(outcome.status)")
            #expect(abs(try #require(outcome.objective) - optimum) <= 1e-6, "\(outcome.name): \(outcome.objective ?? .nan)")
        }
    }
}
