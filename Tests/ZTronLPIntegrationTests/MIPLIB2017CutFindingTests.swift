#if !DEBUG
import Foundation
import Testing
import ZTronLPOptimizer
@testable import ZTronLPBranchAndBound

/// Findings of the panel run of row CUT-18.5 (2026-12-18, `.corpora/miplib2017/panel/cuts-off`
/// and `cuts-on`, 2 threads, 30 s): each test states what should hold and fails on the code as
/// it stands. They are red on purpose, in a suite of their own, so that every other filter stays
/// green. Records: `HANDBOOK.md`, "Cuts on the panel".
@Suite(.serialized, .enabled(if: MIPLIB2017Corpus.isAvailable, "the MIPLIB 2017 collection is not at .corpora/miplib2017/collection.zip"))
struct MIPLIB2017CutFindingTests {
    static func context() -> SolveContext {
        var context = SolveContext()
        context.timeLimit = 30
        context.threads = 2
        return context
    }

    /// A search ends in a status of the search (an optimum, or a stop with the reason), never
    /// in a failure of a node.
    static func isASearchStatus(_ status: SolveStatus) -> Bool {
        if case .numericalFailure = status { return false }
        return true
    }

    /// `app3` with `cuts: .default` and the dual node engine. Without cuts the same search is
    /// `.optimal` in 7.1 s; with them it ended `.numericalFailure("a node LP solution is integral
    /// within the integrality tolerance, but its integral point violates the problem as given and
    /// no integer column is left to branch on; path: x68 …")` after 43 nodes in 6.5 s, with the
    /// primal node engine (`auto`) too. The failure of §13.17 item 48 on a MIPLIB 2017 model.
    @Test(arguments: [true, false])
    func app3WithTheDefaultCuts(dual: Bool) async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("app3"))
        let engine = dual ? Simplex(.dual) : Simplex(.primal)
        let result = try await BranchAndBound(engine: engine, cuts: .default).solve(lp, context: Self.context())
        #expect(Self.isASearchStatus(result.status), "\(dual ? "dual" : "primal") nodes: \(result.status)")
    }

    /// `control20-5-10-5` with the dual node engine and `cuts: .default`: the root LP ended in
    /// `.numericalFailure("the root LP did not finish within its iteration limit")` after 10.8 s
    /// and 0 nodes, so before the cut loop ran: the cuts are not the cause. Without cuts the
    /// panel's run stopped at the 30 s limit (`noSolution`), and the LP engine alone
    /// (`Simplex(.dual)`) gave `noSolution` in one run and an optimum of −3.26605e16 in the
    /// other (a point that the comparison marks ✗). The search should end in a status of the
    /// search, with or without cuts.
    @Test(arguments: [true, false])
    func control20WithTheDualNodeEngine(cuts: Bool) async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance("control20-5-10-5"))
        let result = try await BranchAndBound(engine: Simplex(.dual), cuts: cuts ? .default : .none)
            .solve(lp, context: Self.context())
        #expect(Self.isASearchStatus(result.status), "cuts \(cuts): \(result.status)")
    }
}

/// Review of group CUT-16, finding 2, not reproduced (green, release only): the stretches of the
/// cut loop that no gate check interrupts took 5 to 7 ms on the roots of air04 and supportcase30
/// on 2026-12-18, inside the 50 ms of rule L1. Kept as a guard.
@Suite(.serialized, .enabled(if: MIPLIB2017Corpus.isAvailable, "the MIPLIB 2017 collection is not at .corpora/miplib2017/collection.zip"))
struct MIPLIB2017CutLoopLatencyTests {
    /// Review of group CUT-16, finding 2 (medium): between two checks of the gate the cut loop
    /// does work that no check interrupts: the propagation of the rows before the first round
    /// and the factorization of the basis (`Tableau`) before the first Gomory row. Rule L1 asks
    /// that a stop be seen within 50 ms (p99, optimized build), so neither stretch should take
    /// longer on the root of a MIPLIB 2017 model that the panel solves. Measured here on two.
    @Test(arguments: ["air04", "supportcase30"])
    func theCutLoopsUncheckedWorkFitsTheLatencyBound(name: String) async throws {
        let lp = try #require(try MIPLIB2017Corpus.instance(name))
        var context = SolveContext()
        context.timeLimit = 60
        let root = try await Simplex(.dual, presolve: false).solve(lp, context: context)
        try #require(root.status == .optimal, "\(name): root \(root.status)")
        let x = try #require(root.primal)
        func seconds(_ body: () throws -> Void) rethrows -> Double {
            let start = DispatchTime.now().uptimeNanoseconds
            try body()
            return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
        }
        let propagation = seconds { _ = CutLoop.propagatedBounds(of: lp, tolerances: .default) }
        let factorization = try seconds { _ = try Tableau(lp: lp, basis: root.basis, x: x) }
        print("cut loop unchecked work, \(name): propagation \(propagation) s, factorization \(factorization) s")
        #expect(propagation <= 0.05, "\(name): propagation \(propagation) s")
        #expect(factorization <= 0.05, "\(name): factorization \(factorization) s")
    }
}
#endif
