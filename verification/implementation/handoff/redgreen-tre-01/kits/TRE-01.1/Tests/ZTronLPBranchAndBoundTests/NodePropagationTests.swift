import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Group TRE-01 (specification v0.2 §8.8): propagation at the nodes of the search, behind
/// `SearchOptions.nodePropagation`, which is off by default. The proofs the steps stand on are
/// `verification/lean/NodePropagation.lean` (N1 to N8).
@Suite struct NodePropagationTests {
    static let inf = Double.infinity

    /// A problem in the minimization form from its rows, each entry (column, coefficient).
    static func problem(
        c: [Double], xl: [Double], xu: [Double], integers: [Int32],
        rows: [(entries: [(Int, Double)], lower: Double, upper: Double)]
    ) -> CompiledLP {
        let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, xl: xl, xu: xu,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integers)
    }

    // MARK: - TRE-01.1: the options of the search

    /// Row TRE-01.1. Every flag is off by default, in the type and in both initializers of the
    /// search; the parameter stands just before `gap:` and is stored as given.
    @Test func searchOptionsDefaultToOff() {
        #expect(BranchAndBound().search == .none)
        #expect(BranchAndBound(engine: Simplex(.dual)).search == .none)
        let none = SearchOptions.none
        #expect(!none.nodePropagation && !none.dualProofs && !none.restarts && !none.symmetry)
        #expect(SearchOptions() == .none)

        let on = SearchOptions(nodePropagation: true)
        #expect(on.nodePropagation && !on.dualProofs && !on.restarts && !on.symmetry)
        #expect(on != .none)
        #expect(BranchAndBound(presolve: .boundsOnly, search: on, gap: Gap()).search == on)
        #expect(BranchAndBound(engine: Simplex(.dual), presolve: .boundsOnly, search: on, gap: Gap()).search == on)
        // Four flags, each its own: `Hashable` tells them apart.
        let each: Set<SearchOptions> = [
            .none, on, SearchOptions(dualProofs: true), SearchOptions(restarts: true), SearchOptions(symmetry: true),
        ]
        #expect(each.count == 5)
    }

    /// `dualProofs`, `restarts` and `symmetry` have no code behind them (groups TRE-02, TRE-04,
    /// SYM): a search with one of them set is the search of `.none`, to the bit and to the event.
    @Test func theFlagsWithoutCodeBehindThemChangeNothing() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: 3, upper: 2)
        let base = try await DeterminismAcrossThreadsTests.fingerprint(
            BranchAndBound(deterministic: true), lp, threads: 1)
        #expect(base.first == "status optimal")
        for options in [SearchOptions(dualProofs: true), SearchOptions(restarts: true), SearchOptions(symmetry: true)] {
            let other = try await DeterminismAcrossThreadsTests.fingerprint(
                BranchAndBound(search: options, deterministic: true), lp, threads: 1)
            #expect(other == base, "\(options)")
        }
    }
}
