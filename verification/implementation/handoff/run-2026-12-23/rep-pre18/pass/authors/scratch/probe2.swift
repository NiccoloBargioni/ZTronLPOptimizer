// probe2 <family> <seed>…: one claim of a reduced run in full, and today's answer
import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPTestSupport
@main struct Main {
    static func main() async throws {
        let arguments = CommandLine.arguments
        for k in arguments.dropFirst(2).map({ Int($0)! }) {
            let lp = arguments[1] == "gap" ? gapModel(k).lp : arguments[1] == "random" ? Random18.randomModel(UInt64(k)) : Parallel.lp(UInt64(k))
            print("== \(arguments[1]) \(k): n \(lp.n) m \(lp.m) c \(lp.c) xl \(lp.xl) xu \(lp.xu)")
            for i in 0..<lp.m { print("   row \(i): \((lp.aT.colStart[i]..<lp.aT.colStart[i+1]).map { "\(lp.aT.values[$0])·x\(lp.aT.rowIndex[$0])" }.joined(separator: " + ")) in [\(lp.rl[i]), \(lp.ru[i])]") }
            let pre = Presolve.run(lp)
            print("   fired \(pre.statistics) reduced n \(pre.reduced.n) m \(pre.reduced.m)")
            let r = try await Simplex(.dual, presolve: false).solve(pre.reduced)
            print("   reduced run \(r.status) x \(r.primal ?? []) ray \(r.primalRay ?? r.dualRay ?? []) basis \(r.basis.status)")
            if let ray = r.primalRay {
                let mapped = pre.expandPrimalRay(ray), basis = pre.expandBasis(r.basis, primal: r.primal!)
                print("   mapped ray \(mapped) activity \(lp.compensatedRowActivity(at: mapped)) point \(pre.expandPrimal(r.primal!)) basis \(basis.status)")
                print("   whole \(lp.wholeRay(near: mapped).map { "\($0)" } ?? "none") exact \(Simplex(.dual).hasRayWithNoTolerance(beside: mapped, from: basis, on: lp))")
            }
            if let ray = r.dualRay { print("   mapped dual ray \(pre.expandDual(ray, objective: false))") }
            let a = try await Simplex(.dual).solve(lp)
            print("   today \(a.status) x \(a.primal ?? []) ray \(a.primalRay ?? a.dualRay ?? []) basis \(a.basis.status) exact \(a.primalRay.map { Simplex(.dual).hasRayWithNoTolerance(beside: $0, from: a.basis, on: lp) } ?? false) warnings \(a.warnings.map { String($0.prefix(140)) })")
        }
    }
}
