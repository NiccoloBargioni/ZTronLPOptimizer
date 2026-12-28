"""search1.py: writes the second run into the search's sources of PKG (with the switches of build 2)."""
B='/private/tmp/claude-501/s/523035753280/scratchpad/run/lane/pkg/Sources/ZTronLPBranchAndBound/'
def once(path, old, new):
    t=open(path).read(); n=t.count(old)
    assert n==1, (path, n, old[:90])
    open(path,'w').write(t.replace(old,new))
F=B+'BranchAndBound.swift'
once(F, """    /// left no integer column in it and the problem as given does not admit that optimum, and
    /// where the root LP of the reduced problem is infeasible by a ray that proves nothing on the
    /// problem as given beyond the last places its rows are known to.
    case reduce
""", """    /// left no integer column in it and the problem as given does not admit that optimum, and
    /// where the root LP of the reduced problem is infeasible by a ray that proves nothing on the
    /// problem as given beyond the last places its rows are known to.
    ///
    /// The presolve works with ends of columns that it computes from rows, and beside large numbers such an
    /// end can be known too coarsely to say where the model's own lies (`Presolve.restsOnCoarseEnds`). A search
    /// that ends behind one without a proved answer and without a limit of the caller (`.infeasible`,
    /// `.infeasibleOrUnbounded`, `.feasible(stoppedBy: .searchExhausted)`) runs once more, as with `.boundsOnly`, in
    /// what is left of the time and the nodes: the answer is that of the second run where it has one, a better
    /// point of the first run is kept, and a warning says which it is (`SecondReducedRun.swift`).
    case reduce
""")
once(F, """    public let presolve: MILPPresolve
    /// The techniques of the tree""", """    public internal(set) var presolve: MILPPresolve
    /// The techniques of the tree""")
once(F, """    /// `.finalCheckFailed` event in `defenses`, and the count is still 1.
    public internal(set) var finalChecks: Int = 0
""", """    /// `.finalCheckFailed` event in `defenses`, and the count is still 1.
    public internal(set) var finalChecks: Int = 0
    /// Whether the search ran on a reduced problem whose presolve worked with an end of a column that is known less well
    /// than the limit (`Presolve.restsOnCoarseEnds`), and no limit of the caller ended a search inside it: what is
    /// asked before a second run (`BranchAndBound.isAskedOnceMore(_:)`).
    var restsOnCoarseEnds = false
""")
once(F, """        let (name, context) = context.takingTheName()
        do {
            let analysis = try await runSearch(problem, context: context, sink: sink, started: started)
                .named(name, on: given ?? problem)
""", """        let (name, context) = context.takingTheName()
        let deadline = Deadline.after(seconds: context.timeLimit)
        do {
            let first = try await runSearch(problem, context: context, sink: sink, started: started)
            // (Behind `presolve: .reduce`, where the first run ended without a proved answer: `SecondReducedRun.swift`.)
            let analysis = await answer(
                after: first, on: problem, context: context, sink: sink, started: started, deadline: deadline
            ).named(name, on: given ?? problem)
""")
once(F, """    private func runSearch(
        _ problem: CompiledLP, context: SolveContext, sink: EventSink, started: UInt64,""", """    func runSearch(
        _ problem: CompiledLP, context: SolveContext, sink: EventSink, started: UInt64,""")
once(F, """        let reduction: Presolve? = reducing && presolveInfeasible == nil ? pre : nil
""", """        let reduction: Presolve? = reducing && presolveInfeasible == nil ? pre : nil
        // Whether a limit of the caller, its cancellation or a failure ended the search for a point behind an
        // unbounded root, so that the answer is left open: such a run is not made again (`isAskedOnceMore(_:)`).
        var isLeftOpen = false
""")
once(F, """            analysis.finalChecks = finalChecks
            return analysis
        }
""", """            analysis.finalChecks = finalChecks
            analysis.restsOnCoarseEnds = !isLeftOpen && reduction?.restsOnCoarseEnds == true
            return analysis
        }
""")
once(F, """            let hasNone = pointSearch.outcome == .infeasible
            warnings.append(hasNone ? Self.noFeasiblePointWarning : Self.noPointOfTheRayWarning)
""", """            let hasNone = pointSearch.outcome == .infeasible
            isLeftOpen = pointSearch.isLeftOpen
            warnings.append(hasNone ? Self.noFeasiblePointWarning : Self.noPointOfTheRayWarning)
""")
once(F, """                    // search gave up by itself, a second one says so.
                    warnings.append(Self.unboundedRelaxationWarning)
""", """                    // search gave up by itself, a second one says so.
                    isLeftOpen = pointSearch.isLeftOpen
                    warnings.append(Self.unboundedRelaxationWarning)
""")
once(F, """    /// The search itself. It was `search(_:context:sink:started:)` until the strategy gained the
    /// property `search` (row TRE-01.1); inside it `search` is the `TreeSearch` of the workers,
    /// and the options are `self.search`.
""", """    /// The search itself, one run of it. It was `search(_:context:sink:started:)` until the strategy gained the
    /// property `search` (row TRE-01.1); inside it `search` is the `TreeSearch` of the workers,
    /// and the options are `self.search`. A search behind `presolve: .reduce` can have a second one
    /// (`answer(after:on:context:sink:started:deadline:)`).
""")
once(F, """    public let nodesProcessed: Int
    public let nodesOpen: Int
    /// The LP iterations of the search: the root,""", """    public let nodesProcessed: Int
    public let nodesOpen: Int
    /// (With `BranchAndBound(presolve: .reduce)` a search can run twice, as a warning then says: the
    /// nodes and the iterations are those of both runs.)
    ///
    /// The LP iterations of the search: the root,""")
P=B+'PointSearch.swift'
once(P, """    var reason: String? = nil
}

extension BranchAndBound {""", """    var reason: String? = nil

    /// Whether a limit of the caller, its cancellation or a failure ended the search before it decided anything.
    var isLeftOpen: Bool { outcome == .undecided && reason == nil }
}

extension BranchAndBound {""")
print('search written')
