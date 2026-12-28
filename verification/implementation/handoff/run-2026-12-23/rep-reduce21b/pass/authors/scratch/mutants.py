"""mutants.py: writes the folder of every mutant from the files of PKG as they stand (the kit's, without switches)."""
import os
P='/private/tmp/claude-501/s/523035753280/scratchpad/run/lane/pkg/'
M='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/authors/mutants/'
B='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21b/base/'
W='Sources/ZTronLPCore/Model/PresolveWorkspace.swift'
R='Sources/ZTronLPBranchAndBound/SecondReducedRun.swift'
A='Sources/ZTronLPBranchAndBound/BranchAndBound.swift'
D='Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift'
def write(name,path,text):
    q=M+name+'/'+path; os.makedirs(os.path.dirname(q),exist_ok=True); open(q,'w').write(text)
def put(name,path,pairs):
    t=open(P+path).read(); assert 'ZZ' not in t,path
    for a,b in pairs:
        assert t.count(a)==1,(name,path,t.count(a),a[:80]); t=t.replace(a,b)
    write(name,path,t)
note='        result.restsOnCoarseEnds = hasWorkedWithACoarseEnd\n'
put('note-never',W,[(note,'        result.restsOnCoarseEnds = false\n')])
put('note-always',W,[(note,'        result.restsOnCoarseEnds = true\n')])
ask='        case .infeasible, .infeasibleOrUnbounded, .feasible(stoppedBy: .searchExhausted): return true\n'
put('after-a-limit',R,[(ask,'        case .infeasible, .infeasibleOrUnbounded, .feasible, .noSolution: return true\n')])
put('after-optimal',R,[(ask,'        case .infeasible, .infeasibleOrUnbounded, .feasible(stoppedBy: .searchExhausted), .optimal: return true\n')])
put('lost-point',R,[('        guard let value = second.value else { return .first }\n','        guard let value = second.value else { return .second }\n')])
put('worse-point',R,[('        if !isAdmitted || value <= held { return .second }\n','        if !isAdmitted || value <= held || value > held { return .second }\n')])
put('contradiction',R,[('        if second.status == .optimal, !FinalCheck.isBelow(held, second.bound ?? value) { return .firstPointBySecondBound }\n',
    '        if second.status == .optimal { return .firstPointBySecondBound }\n')])
put('as-reduced',R,[('        strategy.presolve = .boundsOnly\n','        strategy.presolve = .reduce\n')])
# the fix taken out: the search returns its first run, and no rule sets the note; what the kit's tests name stays declared
put('fix-out',A,[("""            let first = try await runSearch(problem, context: context, sink: sink, started: started)
            // (Behind `presolve: .reduce`, where the first run ended without a proved answer: `SecondReducedRun.swift`.)
            let analysis = await answer(
                after: first, on: problem, context: context, sink: sink, started: started, deadline: deadline
            ).named(name, on: given ?? problem)
""","""            let analysis = try await runSearch(problem, context: context, sink: sink, started: started)
                .named(name, on: given ?? problem)
"""),("""        let deadline = Deadline.after(seconds: context.timeLimit)
        do {
            let analysis""","""        do {
            let analysis""") if False else ("""        let (name, context) = context.takingTheName()
        let deadline = Deadline.after(seconds: context.timeLimit)
""","""        let (name, context) = context.takingTheName()
""")])
put('fix-out',W,[("""        if !end.isKept, isCoarse(end.known, column: column) { hasWorkedWithACoarseEnd = true }
""",""),("""            if isCoarse(end.known, column: j) { hasWorkedWithACoarseEnd = true }
""","""            _ = isCoarse(end.known, column: j)
"""),("""            } else if tightensWhereItRemoves, rl[i] != lp.rl[i] || ru[i] != lp.ru[i] {
                // (The ends are written as they were computed, and nothing is noted: no rule has computed an end before,
                // the column is whole, or it takes one value. Where a column has left the row they are differences all the
                // same, and what it left open is what they are known to.)
                var doubts: RowDoubts?
                for (end, isLower) in [(impliedLower, true), (impliedUpper, false)]
                where end.isFinite && (isLower ? tightenedLower : tightenedUpper) {
                    let doubt = endDoubt(
                        end, isLower: isLower, row: i, column: column, coefficient: coefficient, doubts: &doubts)
                    if isCoarse(doubt.inside, column: column) { hasWorkedWithACoarseEnd = true }
                }
            }
""","""            }
"""),("        var result = Presolve(\n","        let result = Presolve(\n"),(note,'')])
write('fix-out',D,open(B+D).read())
for r,_,f in sorted(os.walk(M)):
    for x in f: print(os.path.join(r,x)[len(M):])
