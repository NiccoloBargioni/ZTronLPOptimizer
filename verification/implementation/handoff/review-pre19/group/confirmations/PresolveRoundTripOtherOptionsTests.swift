// Review of PRE-19: round trips the rows do not name. The 13 netlib instances under scaling
// other than the default, and the Hilbert family of orders 3 to 8 with planted structure on
// it (fourteen columns of every kind; a Hilbert base carries no planted row), so that the presolve has
// something to remove: presolve on and off agree (1e-9 netlib, 1e-6 Hilbert, relative to
// max(1, |objective without presolve|)) and the postsolved basis is optimal in 0 iterations.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPSimplex

@Suite struct PresolveRoundTripOtherOptionsTests {
    static func roundTrip(
        _ lp: CompiledLP, _ method: Simplex.Method, scaling: ScalingMode, tolerance: Double, label: String
    ) async throws -> (difference: Double, iterations: Int) {
        let on = try await Simplex(method, scaling: scaling).solve(lp)
        let off = try await Simplex(method, presolve: false, scaling: scaling).solve(lp)
        #expect(on.status == .optimal && off.status == .optimal, "\(label): \(on.status) \(off.status)")
        var difference = 0.0
        if let a = on.objectiveValue, let b = off.objectiveValue {
            difference = abs(a - b) / Swift.max(1, abs(b))
            #expect(difference <= tolerance, "\(label): \(a) on, \(b) off, \(difference)")
        }
        var context = SolveContext()
        context.warmStart = .basis(on.basis)
        let restart = try await Simplex(method, presolve: false, scaling: scaling).solve(lp, context: context)
        #expect(restart.status == .optimal && restart.iterations == 0, "\(label): \(restart.status), \(restart.iterations) iterations")
        return (difference, restart.iterations)
    }

    @Test(arguments: [ScalingMode.none, .equilibration])
    func netlibUnderOtherScaling(_ scaling: ScalingMode) async throws {
        var worst = 0.0, most = 0
        for name in NetlibFixtures.names {
            let lp = try NetlibFixtures.load(name)
            for method in [Simplex.Method.dual, .primal] {
                let r = try await Self.roundTrip(lp, method, scaling: scaling, tolerance: 1e-9, label: "\(name) \(method) \(scaling)")
                worst = Swift.max(worst, r.difference)
                most = Swift.max(most, r.iterations)
            }
        }
        print("PRE-19 review, netlib under \(scaling): largest relative difference \(worst), most iterations \(most)")
    }

    @Test func plantedHilbert() async throws {
        var worst = 0.0, most = 0, models = 0, removed = 0
        for order in 3...8 {
            for form in HilbertForm.allCases {
                let base = InstanceGenerator.hilbert(order: order, form: form)
                let planted = InstanceGenerator.planted(base, columns: 14, seed: UInt64(order) &+ 500, kinds: PlantedColumnKind.everyKind)
                let lp = planted.lp
                models += 1
                if PresolveRoundTripTests.presolveRemovesSomething(lp) { removed += 1 }
                for method in [Simplex.Method.dual, .primal] {
                    let r = try await Self.roundTrip(lp, method, scaling: .geometricEquilibration, tolerance: 1e-6, label: "order \(order) \(form) \(method)")
                    worst = Swift.max(worst, r.difference)
                    most = Swift.max(most, r.iterations)
                }
            }
        }
        print("PRE-19 review, planted Hilbert: \(models) models, presolve removed something on \(removed), largest relative difference \(worst), most iterations \(most)")
    }
}
