import subprocess, sys, re, shutil
SRC='/private/tmp/claude-501/s/496794050816/scratchpad/pkgreview7/Sources/ZTronLPBranchAndBound/Cuts/GomorySeparation.swift'
ORIG='/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-07/work/GomorySeparation.orig.swift'
PKG='/private/tmp/claude-501/s/496794050816/scratchpad/pkgreview7'
names=['candidatesAreMostFractionalFirst','onlyBasicIntegerColumnsWithAFractionInTheRangeAreCandidates','theEndsOfTheRangeAreCandidatesAsGomoryFractionHasThem','aBasicIntegerLogicalIsACandidateWithItsRowsActivity','aCandidatesFractionIsTheOneOfItsTableauRow','distancesThatChainAreOrderedByTheKeyThenTheColumn','aValueThatIsNotFiniteGivesNoCandidate','theSeparatorRespectsItsLimit','everyCutOfTheSeparatorIsTheCutOfItsRowAlone','refusalsAreCountedInTheOrderTried','aRowWithNoTermIsARefusalOfTheSeparatorLikeTheOthers','aBasisThatCannotBeFactoredGivesNoCutAndNoRefusal','theBoundsHandedInAreTheOnesTheRowsAreCutWith','theLeastEfficacyIsHandedOnToEveryRow','gomoryCutsAreValidByEnumeration','aFractionalOptimumIsCutOff','theGomorySeparatorIsDeterministic']
filt='ZTronLPBranchAndBoundTests.CutTests/(' + '|'.join(names) + ')'
M=[
 ('M01 drop integer flag in candidates','basis.status[j] == .basic && flags[j]','basis.status[j] == .basic'),
 ('M02 logical value index reversed','let value = j < n ? x[j] : activity[j - n]','let value = j < n ? x[j] : activity[lp.m - 1 - (j - n)]'),
 ('M03 signed distance','((fraction - 0.5).magnitude / fractionSlack).rounded()','((fraction - 0.5) / fractionSlack).rounded()'),
 ('M04 rounded down','((fraction - 0.5).magnitude / fractionSlack).rounded()','((fraction - 0.5).magnitude / fractionSlack).rounded(.down)'),
 ('M05 tie to higher column','$0.column < $1.column }','$0.column > $1.column }'),
 ('M06 farthest first','$0.distance != $1.distance ? $0.distance < $1.distance','$0.distance != $1.distance ? $0.distance > $1.distance'),
 ('M07 no tie-break (stable sort)','keyed.sort { $0.distance != $1.distance ? $0.distance < $1.distance : $0.column < $1.column }','keyed.sort { $0.distance < $1.distance }'),
 ('M08 key coarser x1000','/ fractionSlack).rounded()','/ (fractionSlack * 1000)).rounded()'),
 ('M09 key finer /1000','/ fractionSlack).rounded()','/ (fractionSlack / 1000)).rounded()'),
 ('M10 limit floor 1','.prefix(max(limit, 0))','.prefix(max(limit, 1))'),
 ('M11 limit counts cuts','        for column in tried {','        for column in GomoryCuts.gomoryCandidates(lp: lp, basis: basis, x: x, integer: flags) where cuts.count < max(limit, 0) {'),
 ('M12 ignore bounds given','let bounds = bounds ?? GomoryCuts.bounds(of: lp)','let bounds = GomoryCuts.bounds(of: lp); _ = bounds'),
 ('M13 flags not handed on (nil)','bounds: bounds, integer: flags, minEfficacy','bounds: bounds, integer: nil, minEfficacy'),
 ('M14 minEfficacy 0','integer: flags, minEfficacy: minEfficacy)','integer: flags, minEfficacy: 0)'),
 ('M15 refusals reversed','case .failure(let refusal): refused.append(refusal)','case .failure(let refusal): refused.insert(refusal, at: 0)'),
 ('M16 cuts reversed','case .success(let cut): cuts.append(cut)','case .success(let cut): cuts.insert(cut, at: 0)'),
 ('M17 refusals dropped when a cut exists','        return (cuts, refused)\n    }\n}','        return (cuts, cuts.isEmpty ? refused : [])\n    }\n}'),
 ('M18 no early return (factor always)','guard !tried.isEmpty, let tableau','guard let tableau'),
 ('M19 failed tableau counted as notFinite per row','let tableau = try? Tableau(lp: lp, basis: basis, x: x) else { return ([], []) }','let tableau = try? Tableau(lp: lp, basis: basis, x: x) else { return ([], tried.map { _ in .notFinite }) }'),
 ('M20 own range without slack','guard let fraction = gomoryFraction(value) else { continue }','guard value.isFinite, case let fraction = value - value.rounded(.down), fraction >= 0.01, fraction <= 0.99 else { continue }'),
 ('M21 flags count precondition removed','precondition(flags.count == n + lp.m, "GomoryCuts: \\(flags.count) integer flags for \\(n) + \\(lp.m) columns")',''),
 ('M22 status-count precondition removed (Tableau throws instead)','        precondition(\n            basis.status.count == lp.n + lp.m,\n            "GomoryCuts: the basis has \\(basis.status.count) statuses, the problem \\(lp.n) + \\(lp.m) columns")\n','        guard basis.status.count == lp.n + lp.m else { return [] }\n'),
 ('M23 last row dropped','        for column in tried {','        for column in tried.dropLast(tried.count > 2 ? 1 : 0) {'),
 ('M24 duplicates first candidate','let tried = gomoryCandidates(lp: lp, basis: basis, x: x, integer: flags).prefix(max(limit, 0))','let tried0 = gomoryCandidates(lp: lp, basis: basis, x: x, integer: flags); let tried = (tried0.count > 3 ? [tried0[0]] + tried0 : tried0).prefix(max(limit, 0))'),
]
sel=sys.argv[1:] 
for name,a,b in M:
    if sel and not any(name.startswith(s) for s in sel): continue
    s=open(ORIG).read()
    assert s.count(a)==1,(name,s.count(a))
    open(SRC,'w').write(s.replace(a,b))
    r=subprocess.run(['swift','test','--filter',filt],cwd=PKG,capture_output=True,text=True)
    out=r.stdout+r.stderr
    errs=[l for l in out.splitlines() if ': error: ' in l][:2]
    failed=sorted(set(re.findall(r'^✘ Test (\w+)\(\) .*failed',out,re.M)))
    summ=[l for l in out.splitlines() if re.match(r'^(✔|✘) Test run',l)]
    crash='CRASH' if ('Fatal error' in out or 'signal' in out.lower() and not summ) else ''
    print(name,'|',('BUILD ERROR '+str(errs)) if errs else (', '.join(failed) if failed else 'survives'),'|',summ,crash,flush=True)
shutil.copy(ORIG,SRC)
