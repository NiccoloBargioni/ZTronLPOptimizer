# (c) of specification §13.17 item 42: a parameter of BranchAndBound for the rules of its root presolve.
import sys
root = sys.argv[1]
p = root + '/Sources/ZTronLPBranchAndBound/BranchAndBound.swift'
s = open(p).read()
def rep(old, new):
    global s
    assert s.count(old) == 1, old[:70]
    s = s.replace(old, new)
rep('''    public let deterministic: Bool
    public let seed: UInt64

    public init(''', '''    public let deterministic: Bool
    public let seed: UInt64
    /// The rules of the root presolve, a run in mode `.boundsOnly` at the engine's tolerances:
    /// `.all` by default, which holds bound tightening by activity (rule M1, specification
    /// v0.2 §7.3) since PRE-21.6. A set without a rule gives the search the model as that
    /// rule would have left it alone: for a comparison, or for a model whose situation a
    /// rule would decide before the tree sees it. The cut loop and the tree read the bounds
    /// this presolve leaves.
    public let presolveRules: Presolve.Options.Rules

    public init(''')
rep('''        deterministic: Bool = false,
        seed: UInt64 = 0
    ) {
        self.engine = engine''', '''        deterministic: Bool = false,
        seed: UInt64 = 0,
        presolveRules: Presolve.Options.Rules = .all
    ) {
        self.engine = engine''')
rep('''        deterministic: Bool = false,
        seed: UInt64 = 0
    ) {
        self.init(
            engine: Simplex(.primal), branching: branching, nodeSelection: nodeSelection, heuristics: heuristics,
            cuts: cuts, gap: gap, nodeLimit: nodeLimit, deterministic: deterministic, seed: seed)''', '''        deterministic: Bool = false,
        seed: UInt64 = 0,
        presolveRules: Presolve.Options.Rules = .all
    ) {
        self.init(
            engine: Simplex(.primal), branching: branching, nodeSelection: nodeSelection, heuristics: heuristics,
            cuts: cuts, gap: gap, nodeLimit: nodeLimit, deterministic: deterministic, seed: seed,
            presolveRules: presolveRules)''')
rep('''        self.deterministic = deterministic
        self.seed = seed
    }''', '''        self.deterministic = deterministic
        self.seed = seed
        self.presolveRules = presolveRules
    }''')
rep('''        let tolerances = engine.searchTolerances
        let pre = Presolve.run(problem, tolerances: tolerances, mode: .boundsOnly)
        var presolveInfeasible: String? = nil''', '''        let tolerances = engine.searchTolerances
        let pre = Presolve.run(problem, tolerances: tolerances, mode: .boundsOnly, options: .init(rules: presolveRules))
        var presolveInfeasible: String? = nil''')
open(p, 'w').write(s)
print("parameter applied to", p)
