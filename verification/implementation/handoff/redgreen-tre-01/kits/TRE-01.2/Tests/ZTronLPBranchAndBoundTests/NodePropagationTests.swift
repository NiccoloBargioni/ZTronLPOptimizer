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

    // MARK: - TRE-01.2: the global bounds of the tree

    /// A tree of `lower.count` columns that starts from the given global bounds.
    static func tree(lower: [Double], upper: [Double], objectiveStep: Double = 0) -> SearchTree<Basis> {
        SearchTree<Basis>(
            columns: lower.count, selection: .bestBound, deterministic: true, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: objectiveStep, started: Deadline.now, lower: lower, upper: upper)
    }

    /// Row TRE-01.2. A looser bound changes nothing and keeps the version; a tighter one raises
    /// it by 1; a stale version gets the snapshot, the current one `nil`.
    @Test func globalBoundsOnlyTighten() async {
        let inf = Self.inf
        let tree = Self.tree(lower: [0, 0, -inf], upper: [10, 10, inf])
        #expect(await tree.globalLower == [0, 0, -inf])
        #expect(await tree.globalUpper == [10, 10, inf])
        #expect(await tree.globalVersion == 0)
        #expect(await tree.globalBounds(ifNewerThan: 0) == nil)
        #expect(
            await tree.globalBounds(ifNewerThan: -1)
                == GlobalBounds(lower: [0, 0, -inf], upper: [10, 10, inf], version: 0))

        // A looser bound, the bound in place, a NaN, no bound and no such column: nothing.
        #expect(await tree.tightenGlobal(column: 0, lower: -1, upper: 11) == false)
        #expect(await tree.tightenGlobal(column: 0, lower: 0, upper: 10) == false)
        #expect(await tree.tightenGlobal(column: 1, lower: .nan, upper: .nan) == false)
        #expect(await tree.tightenGlobal(column: 2, lower: -inf, upper: inf) == false)
        #expect(await tree.tightenGlobal(column: 3, lower: 1, upper: 1) == false)
        #expect(await tree.tightenGlobal(column: -1, lower: 1, upper: 1) == false)
        #expect(await tree.globalVersion == 0)
        #expect(await tree.globalBounds(ifNewerThan: 0) == nil)

        // A tighter one raises the version by 1: one call, whichever sides moved.
        #expect(await tree.tightenGlobal(column: 0, lower: -5, upper: 3))
        #expect(await tree.globalVersion == 1)
        #expect(await tree.tightenGlobal(column: 1, lower: 1, upper: 2))
        #expect(await tree.globalVersion == 2)
        // A NaN side is no bound; the other side counts.
        #expect(await tree.tightenGlobal(column: 2, lower: .nan, upper: 7))
        #expect(await tree.globalVersion == 3)
        #expect(await tree.globalLower == [0, 1, -inf])
        #expect(await tree.globalUpper == [3, 2, 7])
        // The same bounds again are not tighter.
        #expect(await tree.tightenGlobal(column: 1, lower: 1, upper: 2) == false)
        #expect(await tree.globalVersion == 3)

        // A stale version gets the snapshot, the current one `nil`.
        let stale = await tree.globalBounds(ifNewerThan: 1)
        #expect(stale == GlobalBounds(lower: [0, 1, -inf], upper: [3, 2, 7], version: 3))
        #expect(await tree.globalBounds(ifNewerThan: 3) == nil)

        // A snapshot is a value: what the tree tightens later is not in it.
        #expect(await tree.tightenGlobal(column: 0, lower: 2, upper: 3))
        #expect(stale?.lower == [0, 1, -inf])
        #expect(await tree.globalBounds(ifNewerThan: 3)?.lower == [2, 1, -inf])
        #expect(await tree.globalBounds(ifNewerThan: 3)?.version == 4)
    }

    /// Nothing is clamped and nothing is refused: bounds that pass each other are kept as they
    /// are, as the propagator keeps them, and the version rises. Who ends the search then is
    /// the propagation of the nodes (step 5).
    @Test func globalBoundsThatPassEachOtherAreKept() async {
        let tree = Self.tree(lower: [0], upper: [10])
        #expect(await tree.tightenGlobal(column: 0, lower: 7, upper: 10))
        #expect(await tree.tightenGlobal(column: 0, lower: 7, upper: 4))
        #expect(await tree.globalLower == [7])
        #expect(await tree.globalUpper == [4])
        #expect(await tree.globalVersion == 2)
    }

    /// A tree made without bounds, as every call site before the group makes it, has none.
    @Test func aTreeMadeWithoutBoundsHasNone() async {
        let tree = SearchTree<Basis>(
            columns: 2, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
        #expect(await tree.globalLower == [-Self.inf, -Self.inf])
        #expect(await tree.globalUpper == [Self.inf, Self.inf])
        #expect(await tree.globalVersion == 0)
        // Bounds of another length than the columns are not taken.
        let other = SearchTree<Basis>(
            columns: 2, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now, lower: [0], upper: [1, 1])
        #expect(await other.globalLower == [-Self.inf, -Self.inf])
        #expect(await other.globalUpper == [Self.inf, Self.inf])
    }
}
