# The six older tests of branch and bound that lose their situation once M1 is among the default
# rules (specification §13.17 item 42 (4)): each keeps its model and its assertions and asks for
# the root presolve without M1 through the new parameter `presolveRules`.
import sys
root = sys.argv[1]
def edit(path, pairs):
    p = root + '/' + path
    s = open(p).read()
    for old, new, count in pairs:
        assert s.count(old) == count, (path, old[:70], s.count(old))
        s = s.replace(old, new)
    open(p, 'w').write(s)
    print("edited", path)

edit('Tests/ZTronLPBranchAndBoundTests/UnverifiedRootClaimTests.swift', [
 ('''    static let unverified = "an unbounded ray could not be verified"
''', '''    static let unverified = "an unbounded ray could not be verified"

    /// The root presolve without bound tightening by activity (rule M1, among the default
    /// rules since PRE-21.6, 2026-12-20). M1 bounds the columns of `bounded` from its row, the
    /// root LP then answers optimal, and the situation these tests are about (a root LP that
    /// claims "unbounded" on a bounded problem) no longer arises. The model and the assertions
    /// are unchanged.
    static let withoutM1 = Presolve.Options.Rules.all.subtracting(.boundTightening)
''', 1),
 ('''BranchAndBound(engine: Simplex(method, scaling: .equilibration)).solve(Self.bounded)''',
  '''BranchAndBound(
            engine: Simplex(method, scaling: .equilibration), presolveRules: Self.withoutM1
        ).solve(Self.bounded)''', 2),
])
edit('Tests/ZTronLPBranchAndBoundTests/UnverifiedNodeClaimTests.swift', [
 ('''    static let branching = denseMIP(c: [-1, -0.1], rows: [[2, 1]], rl: [-inf], ru: [1], xu: [1, 1], integer: [0])
''', '''    static let branching = denseMIP(c: [-1, -0.1], rows: [[2, 1]], rl: [-inf], ru: [1], xu: [1, 1], integer: [0])

    /// The root presolve without bound tightening by activity (rule M1, among the default
    /// rules since PRE-21.6, 2026-12-20). M1 reads x ≤ ½ from the row and rounds it to x ≤ 0:
    /// the root LP is then integral and the search never branches, which is what these tests
    /// need it to do. The model and the assertions are unchanged.
    static let withoutM1 = Presolve.Options.Rules.all.subtracting(.boundTightening)
''', 1),
 ('''BranchAndBound(engine: Simplex(method), deterministic: true).solve(Self.branching)''',
  '''BranchAndBound(
            engine: Simplex(method), deterministic: true, presolveRules: Self.withoutM1
        ).solve(Self.branching)''', 1),
 ('''BranchAndBound(engine: engine, deterministic: true).solve(Self.branching)''',
  '''BranchAndBound(engine: engine, deterministic: true, presolveRules: Self.withoutM1).solve(Self.branching)''', 2),
])
edit('Tests/ZTronLPBranchAndBoundTests/LPIterationCountTests.swift', [
 ('''        _ lp: CompiledLP, _ method: Simplex.Method, _ branching: BranchingRule, heuristics: Heuristics = .default,
        threads: Int = 1
    ) async throws -> Counts {''', '''        _ lp: CompiledLP, _ method: Simplex.Method, _ branching: BranchingRule, heuristics: Heuristics = .default,
        threads: Int = 1, presolveRules: Presolve.Options.Rules = .all
    ) async throws -> Counts {''', 1),
 ('''            engine: Simplex(method), branching: branching, heuristics: heuristics, deterministic: true
        ).solve(lp, context: context)''', '''            engine: Simplex(method), branching: branching, heuristics: heuristics, deterministic: true,
            presolveRules: presolveRules
        ).solve(lp, context: context)''', 1),
 ('''            engine: MeteredSimplex(inner: Simplex(method), meter: meter), branching: branching, heuristics: heuristics,
            deterministic: true
        ).solve(lp, context: context)''', '''            engine: MeteredSimplex(inner: Simplex(method), meter: meter), branching: branching, heuristics: heuristics,
            deterministic: true, presolveRules: presolveRules
        ).solve(lp, context: context)''', 1),
 ('''            // The finding's model: one candidate at the root, two probes.
            let small = try await Self.search(Self.tiny, method, .strong(candidates: 1), heuristics: .none)''',
  '''            // The finding's model: one candidate at the root, two probes. Without bound tightening
            // by activity (rule M1, among the default rules since PRE-21.6, 2026-12-20): M1 rounds
            // x ≤ ½ to x ≤ 0 on `tiny`, the root is integral and no probe runs.
            let small = try await Self.search(
                Self.tiny, method, .strong(candidates: 1), heuristics: .none,
                presolveRules: Presolve.Options.Rules.all.subtracting(.boundTightening))''', 1),
])
