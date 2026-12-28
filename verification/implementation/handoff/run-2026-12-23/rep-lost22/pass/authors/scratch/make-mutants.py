# the kit's files apart from the diagnostics, and the mutants made from them by one change each
import os,shutil
P='/private/tmp/claude-501/s/523035753280/scratchpad/run/lane/pkg/'; S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-lost22/'
src='Sources/ZTronLPSimplex/Simplex+ProvedAnswers.swift'
K=S+'authors/kit-sources/'; M=S+'authors/mutants/'
for f in ('Sources/ZTronLPSimplex/Constants.swift',src,'Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift','Sources/ZTronLPSimplex/Simplex.swift','Tests/ZTronLPSimplexTests/LostAnswersFindingTests.swift','Tests/ZTronLPSimplexTests/ProvedAnswersTests.swift',
          'Tests/ZTronLPSimplexTests/GivenUpSlackTests.swift','Tests/ZTronLPSimplexTests/BeyondTheCheckSwitchSimplexTests.swift','Tests/ZTronLPSimplexTests/WithinTheCheckTests.swift',
          'Tests/ZTronLPSimplexTests/NearMultipleMeasureNoteTests.swift','Tests/ZTronLPSimplexTests/DefaultLeavesNearMultiplesTests.swift'):
    os.makedirs(os.path.dirname(K+f),exist_ok=True); shutil.copy(P+f,K+f)
t=open(K+src).read()
def mutant(name,old,new):
    assert t.count(old)==1,(name,t.count(old))
    p=M+name+'/'+src; os.makedirs(os.path.dirname(p),exist_ok=True); open(p,'w').write(t.replace(old,new))
mutant('unproved','        return holdsByTheCheck(x: run.x, y: run.y, on: lp, tolerances: tolerances)\n','        return true\n')
mutant('status','        guard case .optimal = run.status else { return false }\n','')
mutant('limit-of-run','        case .iterationLimit: return maxIterations == nil\n','        case .iterationLimit: return true\n')
mutant('limit-of-solve','        case .noSolution(stoppedBy: .iterationLimit), .feasible(stoppedBy: .iterationLimit): return maxIterations == nil\n','        case .noSolution(stoppedBy: .iterationLimit), .feasible(stoppedBy: .iterationLimit): return true\n')
mutant('scale-factors','        guard lp.scaling == nil, leavesNoAnswer(ended.status) else { return ended }\n','        guard leavesNoAnswer(ended.status) else { return ended }\n')
mutant('claim-without-presolve','        if case .optimal = plain.status {\n','        do {\n')
mutant('audit','        guard !pre.isIdentityMapping, !context.audit.contains(.presolve), leavesNoAnswer(answer.status) else {\n','        guard !pre.isIdentityMapping, leavesNoAnswer(answer.status) else {\n')
mutant('claim-of-run','        case .optimal, .infeasible, .unbounded, .cutoff, .stopped: return false\n','        case .optimal, .cutoff, .stopped: return false\n        case .infeasible, .unbounded: return true\n')
mutant('answer-of-run','        case .optimal, .infeasible, .unbounded, .cutoff, .stopped: return false\n','        case .infeasible, .unbounded, .cutoff, .stopped: return false\n        case .optimal: return true\n')
mutant('claim-of-solve','        default: return false\n','        default: return true\n')
mutant('own-step','        if isPresolved, ended.status == .numericalFailure(Self.unverifiedRay) { return ended }\n','')
for f in ('Sources/ZTronLPSimplex/Simplex.swift','Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift'):
    p=M+'fix-out/'+f; os.makedirs(os.path.dirname(p),exist_ok=True); shutil.copy(S+'base/'+f,p)
print(sorted(os.listdir(M)))
