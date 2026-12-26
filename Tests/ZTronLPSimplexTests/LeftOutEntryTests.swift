import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex

// The phase-2 ratio test of the primal method leaves an entry of the entering column out when it is
// within the pivot tolerance, 1e-7 of the column's largest: it makes a poor pivot. A long step moves
// the variable of such an entry all the same. Repair of finding D of the fourth repair pass of the
// search (2026-12-23), `ReviewTRE01GroupFindingTests.theRootLPOfASmallBadlyScaledModelFinishes`.

@Suite struct LeftOutEntryTests {
    /// The relaxation of model 131 of the family `wide` of the group review of TRE-01: 6 columns, 5
    /// rows, entries from 0.0008 to 7.4 million.
    static var wide131: CompiledLP {
        denseLP(
            c: [-5, 1.48, 33.900000000000006, 6, -79.10000000000001, -1.48],
            rows: [
                [-9.055542009147317, 50.378110892179855, -5076.508315056264, -0.0024897770869156226, 60.273877696867295, 0.07193770699424126],
                [3.4436199266626613, -0.5167209724760214, 17.66584720675101, -0.0033278278137062103, 6125820.953023322, 0],
                [-0.0008798273297227268, 7.449709895504893, -5.830287461913818, 6.910035430368571, -6062476.379725529, -48.0237127038875],
                [0.07015743192790125, 0, 0.0047861428420723304, -0.0040962492968783844, 0.002841780602442015, 7350261.4214971205],
                [0.003334742891471356, 5.369913032820036, 2539.994391035035, -0.4910479305259681, -2807323.864464552, 0],
            ],
            rl: [-691.5593694410268, -810974.3720701514, 802393.3530738974, -inf, 371638.57067207963],
            ru: [8221.480044183627, inf, inf, 29401045.60726234, 371638.57067207963],
            xl: [-1, -2, -1, -1, -2, 1], xu: [0, -1, 0, 2, 0, 4])
    }

    /// The defect: with its presolve and scaling the engine ended `.numericalFailure("primal
    /// feasibility could not be maintained")` after 600 iterations, with both methods: a step of 673
    /// on an entry of -5.9e-8, left out beside 1.14, took a variable out of an interval of 5.7e-6;
    /// phase 1 brought it back, and phase 2 took the same step again, 100 times. HiGHS 1.16.1 gives
    /// -3.8948422605 at its default tolerances and at 1e-9.
    @Test(arguments: [Simplex.Method.primal, .dual]) func aStepThatALeftOutEntryStopsEndsThere(_ method: Simplex.Method) async throws {
        let answer = try await Simplex(method).solve(Self.wide131)
        #expect(answer.status == .optimal, "\(method): \(answer.status)")
        #expect(abs((answer.objectiveValue ?? inf) + 3.8948422604825774) < 1e-6, "\(method): \(answer.objectiveValue ?? .nan)")
        #expect(answer.iterations < 50, "\(method): \(answer.iterations) iterations")
        #expect(Self.wide131.maxViolation(at: answer.primal ?? []).bounds <= 1e-7)
    }

    /// Which entries count: one within the pivot tolerance (1e-7 of the largest, here 1) whose variable
    /// the step carries past a bound by more than the feasibility tolerance (1e-7), on the side it
    /// moves to. An entry the test reads itself does not, nor one with room, nor one without a bound.
    @Test func onlyALeftOutEntryThatCarriesItsVariableOutCounts() throws {
        let lp = Scaler.scale(
            denseLP(c: [-1], rows: [[1], [1]], rl: [-inf, -inf], ru: [inf, inf]), mode: .none)
        let strategy = Simplex(.primal, presolve: false, scaling: .none)
        var engine = SimplexEngine(lp: lp, strategy: strategy, factorization: strategy.makeFactorization(rows: lp.m))
        let second = Int(engine.head[1])
        engine.x[second] = 0
        for (entry, lower, upper, theta, sigma, counts) in [
            (-5e-8, -1e-6, inf, 10.0, -1.0, false), (-5e-8, -1e-6, inf, 100, -1, true), (-5e-8, -1e-6, inf, 100, 1, false),
            (-5e-8, -inf, 1e-6, 100, 1, true), (-5e-8, -inf, inf, 1e9, -1, false), (-2e-7, -1e-6, inf, 100, -1, false),
            (0, -1e-6, 1e-6, 1e9, -1, false), (5e-8, 0, 1e-6, 100, -1, true), (5e-8, 0, 0, 1, -1, false),
        ] {
            (engine.alpha[0], engine.alpha[1]) = (1, entry)
            (engine.lower[second], engine.upper[second]) = (lower, upper)
            let found = engine.carriesALeftOutVariableOut(sigma: sigma, theta: theta)
            #expect(found == counts, "entry \(entry) in \(lower)...\(upper), step \(sigma * theta)")
        }
    }
}
