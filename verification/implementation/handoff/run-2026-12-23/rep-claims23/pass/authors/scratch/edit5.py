S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/kit-sources/Sources/ZTronLPSimplex/'
p=S+'Simplex+ProvedAnswers.swift'; t=open(p).read()
def rep(old,new,count=1):
    global t
    assert t.count(old)==count,(t.count(old),old[:90]); t=t.replace(old,new)
rep('''            let text = Self.contradictedWarning(
                ended, by: further, worth: lp.reportedObjective(run.objective), instead: lp.reportedObjective(ended.objective))
''','''            let text = Self.contradictedWarning(ended, by: further, worth: run, on: lp)
''')
rep('''    /// either answer put a floor under every point no farther out than the two (`CompiledLP.dualBound(y:near:missing:)`),
    /// and a proved value below one of them by more than the tolerance says nothing about the other answer.
''','''    /// either answer put a floor under every point no farther out than the two
    /// (`CompiledLP.dualBound(y:near:missing:)`), and a value below one of them by more than the tolerance says
    /// nothing about the other answer.
''')
rep('''        return "the scaled problem was solved again by \\(way): the answer is that run's, because its point meets every "
            + "bound and every row to \\(SimplexConstants.checkTolerance) of the bound and its duals prove its objective "
            + "to as much"
''','''        return "the scaled problem was solved again by \\(way): the answer is that run's, because its point meets "
            + "every bound and every row to \\(SimplexConstants.checkTolerance) of the bound and its duals prove its "
            + "objective to as much"
''')
old=t[t.index("    /// The warning of a solve whose answer is the one of `run`, worth `value`, in place of `ended`"):t.index("    /// The warning of a solve whose answer is `ended`, which no further run contradicts;")]
rep(old,'''    /// The warning of a solve of `lp` whose answer is the optimum `proved` of `run`, in place of `ended`, an optimum
    /// or an "infeasible".
    static func contradictedWarning(
        _ ended: SimplexOutcome, by run: FurtherRun, worth proved: SimplexOutcome, on lp: CompiledLP
    ) -> String {
        guard ended.status == .optimal else {
            return doubted(ended) + ", and " + solvedAgain(by: run) + "; the certificate does not shut that point out"
        }
        let values = [proved, ended].map { lp.reportedObjective(lp.internalObjective(at: $0.x)) }
        return doubted(ended) + ", and " + solvedAgain(by: run)
            + "; its objective is \\(values[0]), and that of the optimum in whose place it stands \\(values[1])"
    }

''')
open(p,'w').write(t)
p=S+'Simplex.swift'; t=open(p).read()
rep('''        base.warnings = second.warnings + [warning] + claim.warnings.filter { !second.warnings.contains($0) }
        // The second solve starts with the events of the first; one that was stopped before its run has none.
        if !second.defenses.isEmpty { base.defenses = second.defenses }
''','''        base.warnings = second.warnings + [warning] + claim.warnings.filter { !second.warnings.contains($0) }
        // The second solve starts with the events of the first; one that was stopped before its run has none, and
        // further runs of the first (`unlessAProofContradicts`) can have more.
        base.defenses = second.defenses + claim.defenses.filter { !second.defenses.contains($0) }
''')
open(p,'w').write(t)
