"""core1.py: writes the presolve's note (one stored fact) into the core sources of PKG."""
C='/private/tmp/claude-501/s/523035753280/scratchpad/run/lane/pkg/Sources/ZTronLPCore/Model/'
def once(path, old, new):
    t=open(path).read(); n=t.count(old)
    assert n==1, (path, n, old[:80])
    open(path,'w').write(t.replace(old,new))

W=C+'PresolveWorkspace.swift'
once(W, """    private(set) var plainEndRows: [Bool] = []

    /// Whether a column of row""", """    private(set) var plainEndRows: [Bool] = []
    /// Whether the run has worked with a bound of a continuous column that it computed and that is known
    /// less well than the limit at which the engine is given an end as computed (`isCoarse(_:column:)`),
    /// in mode `.reduceMILP`. Such a bound can be inside the model's
    /// (`an_end_as_computed_may_cut_off_the_only_point` in `verification/lean/KnownEnds.lean`), and the
    /// rules and the engine have read it: that the reduced problem has no point, or no better one, is then
    /// not known of the model. Set where such an end is noted (`notePlainEnd`), and where a column whose end is
    /// noted gets larger entries (`asksThePlainEndsAgain(ofColumn:)`); never taken back.
    private(set) var hasWorkedWithACoarseEnd = false

    /// Whether a column of row""")
once(W, """        if isLower { plainLowerEnds[column] = end } else { plainUpperEnds[column] = end }
        if plainEndRows.isEmpty""", """        if isLower { plainLowerEnds[column] = end } else { plainUpperEnds[column] = end }
        if removing, !end.isKept, isCoarse(end.known, column: column) { hasWorkedWithACoarseEnd = true }
        if plainEndRows.isEmpty""")
once(W, """    /// Where a rule puts column `column` that fixes it at its working lower or upper bound: at
""", """    /// Whether an end of column `j` that is known to `known` is known less well than the engine is
    /// given an end as computed: `known`, times the largest entry of the column, or times what the columns
    /// that stand on it grow by (`DoubletonLoad.growth`), is above `coarseEnd`. Up to there a point of the
    /// model misses no row by more than that limit for it (`a_point_misses_by_no_more_than_the_limit` in
    /// `verification/lean/KnownEnds.lean`). O(column length).
    func isCoarse(_ known: Double, column j: Int) -> Bool {
        guard known != 0 else { return false }
        return !(known <= coarseEnd / Swift.max(reach(ofColumn: j), doubletonLoads[j]?.growth ?? 1))
    }

    /// Asks the ends that stand noted behind column `j` once more whether they are known well enough
    /// (`hasWorkedWithACoarseEnd`), once a doubleton equation has given the column other entries and
    /// columns that stand on it: what an end is known to is worth more behind a larger entry
    /// (`the_limit_is_of_no_use_without_the_entry` in `verification/lean/KnownEnds.lean`). O(column length).
    mutating func asksThePlainEndsAgain(ofColumn j: Int) {
        for (end, bound) in [(plainLowerEnds[j], xl[j]), (plainUpperEnds[j], xu[j])] {
            guard let end, end.written == bound, !end.isKept else { continue }
            if removing, isCoarse(end.known, column: j) { hasWorkedWithACoarseEnd = true }
        }
    }

    /// Where a rule puts column `column` that fixes it at its working lower or upper bound: at
""")
once(W, """        guard end.known > 0 else { return plain }
        let reach = Swift.max(reach(ofColumn: j), doubletonLoads[j]?.growth ?? 1)
        if end.known <= coarseEnd / reach { return plain }
        return atUpper""", """        guard end.known > 0, isCoarse(end.known, column: j) else { return plain }
        return atUpper""")
once(W, """    ///   engine's answer rests on rounding there: "optimal" with the working ends, "infeasible"
    ///   with the two other ends that were computed, known to 1.3e-6 and 5.9e-6, as computed.
""", """    ///   engine's answer rests on rounding there: "optimal" with the working ends, "infeasible"
    ///   with the two other ends that were computed, known to 1.3e-6 and 5.9e-6, as computed.
    ///   The run says that it worked with such an end (`Presolve.restsOnCoarseEnds`), and a search that ends
    ///   without a proof behind it is run once more, as with `presolve: .boundsOnly`.
""")
once(W, """        return Presolve(
            outcome: reducedN == 0 && reducedM == 0 ? .solved : .reduced, original: lp, reduced: reduced,""", """        var result = Presolve(
            outcome: reducedN == 0 && reducedM == 0 ? .solved : .reduced, original: lp, reduced: reduced,""")
once(W, """                ? cliqueTable(of: reduced, columnOrigin: columnOrigin) : nil,
            dualFeasibility: dualFeasibility)
    }
}""", """                ? cliqueTable(of: reduced, columnOrigin: columnOrigin) : nil,
            dualFeasibility: dualFeasibility)
        result.restsOnCoarseEnds = hasWorkedWithACoarseEnd
        return result
    }
}""")

D=C+'PresolveRules+Doubleton.swift'
once(D, """        doubletonLoads[k] = plan.load
        doubletonLoads.removeValue(forKey: j)
""", """        doubletonLoads[k] = plan.load
        doubletonLoads.removeValue(forKey: j)
        asksThePlainEndsAgain(ofColumn: k)
""")

P=C+'Presolve.swift'
once(P, """    package var forcedFloor: Double? = nil
    /// The number of steps""", """    package var forcedFloor: Double? = nil
    /// Whether the run, one of mode `.reduceMILP`, worked with a bound of a continuous column that it
    /// computed and that its numbers do not know to a hundredth of the feasibility tolerance in the rows of
    /// the column (`PresolveWorkspace.hasWorkedWithACoarseEnd`, §13.17 item 100 (g)). Such a bound can be a little
    /// inside the model's: a point of the reduced problem is one of the model as before, and that the
    /// reduced problem has none, or no better one, says nothing of the model. `BranchAndBound` reads it
    /// where a search behind `presolve: .reduce` ends without a proved answer. False for an infeasible result, which is
    /// one only where the model's own rows show it or a run that computes no end finds it too (`verdict`), and
    /// in every other mode.
    package var restsOnCoarseEnds = false
    /// The number of steps""")
print('core written')
