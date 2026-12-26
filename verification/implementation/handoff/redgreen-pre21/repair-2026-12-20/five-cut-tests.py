# Five tests of the cut loop whose premise M1 among the default rules changes (found by the
# whole-suite rehearsal of step PRE-21.6 on 2026-12-20): each keeps its model and assertions and
# asks for the root presolve without M1 through `presolveRules`.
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

W = "Presolve.Options.Rules.all.subtracting(.boundTightening)"
edit('Tests/ZTronLPBranchAndBoundTests/BranchAndBoundTests+Cuts.swift', [
 ('''    static func applied(_ summary: CutSummary) -> Int { summary.applied.values.reduce(0, +) }
''', '''    static func applied(_ summary: CutSummary) -> Int { summary.applied.values.reduce(0, +) }

    /// The root presolve without bound tightening by activity (rule M1, among the default
    /// rules since PRE-21.6, 2026-12-20), for the tests whose premise M1 changes: on their
    /// models M1 tightens bounds at the root, so the loop finds nothing to cut, the tree has
    /// one node, or the recorded counts of a search move. Their models and assertions are
    /// unchanged.
    static let withoutM1 = %s
''' % W, 1),
 # anInfeasibleLoopEndsTheSearchBeforeTheTree
 ('''                let on = try await BranchAndBound(engine: engine, cuts: .default).solve(lp)
                #expect(on.status == .infeasible && on.primal == nil && on.bound == nil, "\\(label): \\(on.status)")''',
  '''                let on = try await BranchAndBound(engine: engine, cuts: .default, presolveRules: Self.withoutM1).solve(lp)
                #expect(on.status == .infeasible && on.primal == nil && on.bound == nil, "\\(label): \\(on.status)")''', 1),
 ('''                let off = try await BranchAndBound(engine: engine, cuts: .none).solve(lp)
                #expect(off.status == .infeasible && off.nodesProcessed > 1, "\\(label): \\(off.nodesProcessed) nodes without cuts")''',
  '''                let off = try await BranchAndBound(engine: engine, cuts: .none, presolveRules: Self.withoutM1).solve(lp)
                #expect(off.status == .infeasible && off.nodesProcessed > 1, "\\(label): \\(off.nodesProcessed) nodes without cuts")''', 1),
 # theRootAnalysisIgnoresCuts
 ('''                let off = try await BranchAndBound(engine: engine, cuts: .none, deterministic: true).solve(lp)
                let on = try await BranchAndBound(engine: engine, cuts: .default, deterministic: true).solve(lp)
                #expect(on.root.status == off.root.status && on.root.objectiveValue == off.root.objectiveValue, "\\(label)")''',
  '''                let off = try await BranchAndBound(
                    engine: engine, cuts: .none, deterministic: true, presolveRules: Self.withoutM1
                ).solve(lp)
                let on = try await BranchAndBound(
                    engine: engine, cuts: .default, deterministic: true, presolveRules: Self.withoutM1
                ).solve(lp)
                #expect(on.root.status == off.root.status && on.root.objectiveValue == off.root.objectiveValue, "\\(label)")''', 1),
 # aSearchWithoutCutsIsWhatItWasBeforeTheLoop
 ('''    /// `cuts: .none` written out.
    @Test func aSearchWithoutCutsIsWhatItWasBeforeTheLoop() async throws {''',
  '''    /// `cuts: .none` written out. (Since PRE-21.6, 2026-12-20, the default root presolve
    /// tightens bounds by rule M1, a deliberate change to the search without cuts: the table
    /// is compared with the search whose root presolve leaves M1 out, which is the search the
    /// numbers were recorded on.)
    @Test func aSearchWithoutCutsIsWhatItWasBeforeTheLoop() async throws {''', 1),
 ('''                    ? BranchAndBound(engine: engine, cuts: .none, deterministic: true, seed: 7)
                    : BranchAndBound(engine: engine, deterministic: true, seed: 7)''',
  '''                    ? BranchAndBound(engine: engine, cuts: .none, deterministic: true, seed: 7, presolveRules: Self.withoutM1)
                    : BranchAndBound(engine: engine, deterministic: true, seed: 7, presolveRules: Self.withoutM1)''', 1),
])
edit('Tests/ZTronLPLivenessTests/L10CutLoopTests.swift', [
 ('''        let mip = LivenessProblems.mip()
        // The model's root needs at least 5 rounds: left alone it makes them.''',
  '''        let mip = LivenessProblems.mip()
        // Without bound tightening by activity (rule M1, among the default rules since PRE-21.6,
        // 2026-12-20): with M1's bounds the root of this model no longer needs 5 rounds.
        let withoutM1 = %s
        // The model's root needs at least 5 rounds: left alone it makes them.''' % W, 1),
 ('''        let whole = try await BranchAndBound(cuts: .default).solve(mip, context: limited)''',
  '''        let whole = try await BranchAndBound(cuts: .default, presolveRules: withoutM1).solve(mip, context: limited)''', 1),
 ('''            let task = Task { try await BranchAndBound(cuts: .default).solve(mip, context: recorder.context) }''',
  '''            let task = Task {
                try await BranchAndBound(cuts: .default, presolveRules: withoutM1).solve(mip, context: recorder.context)
            }''', 1),
])
edit('Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift', [
 ('''    /// is the empty one, as before the step.
    @Test func mirCutsRaiseTheRootBound() async throws {
        let lp = Self.fixedChargeModel()
        for engine in [Simplex(.primal), Simplex(.dual)] {
            let on = try await BranchAndBound(engine: engine, cuts: Self.onlyMIR).solve(lp)''',
  '''    /// is the empty one, as before the step. (Since PRE-21.6, 2026-12-20, the default root
    /// presolve tightens bounds by rule M1 and the relaxation the loop starts from is no longer
    /// the one with the optimum 2.5: the search is asked for the root presolve without M1.)
    @Test func mirCutsRaiseTheRootBound() async throws {
        let lp = Self.fixedChargeModel()
        let withoutM1 = %s
        for engine in [Simplex(.primal), Simplex(.dual)] {
            let on = try await BranchAndBound(engine: engine, cuts: Self.onlyMIR, presolveRules: withoutM1).solve(lp)''' % W, 1),
])
