# the mutants of the repair: a folder each under authors/mutants (folder mutants), and one version of the two source files in which every
# change stands behind a switch at its place (authors/scratch/switched), read from the environment variable ZZ_MUTANT
import os,sys
R='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/'
K=R+'kit-sources/Sources/ZTronLPSimplex/'
PA,SI='Simplex+ProvedAnswers.swift','Simplex.swift'
src={f:open(K+f).read() for f in (PA,SI)}
# name -> [(file, old, new, switched form)]
M={}
def add(name,f,old,new,sw): M.setdefault(name,[]).append((f,old,new,sw))
X={}
def extra(name,f,old,sw): X.setdefault(name,[]).append((f,old,sw))
add('after-a-proof',PA,'        case .optimal: return !Self.isProved(ended, on: lp, tolerances: tolerances)\n',
    '        case .optimal: return true\n','        case .optimal: return ZZMutant.name == "after-a-proof" || !Self.isProved(ended, on: lp, tolerances: tolerances)\n')
chk='        return holdsByTheCheck(x: run.x, y: run.y, on: lp, tolerances: tolerances)\n'
noc='''        let missing = MissingColumnBounds(reach: 1, implied: lp.impliedColumnBounds)
        let value = lp.internalObjective(at: run.x)
        return lp.dualBound(y: run.y, near: run.x, missing: missing).map { value - $0 <= allowedByTheCheck(value) } ?? false
'''
nod='        return missBeyondTheCheck(run.x, on: lp) == 0\n'
add('without-the-checker',PA,chk,noc,None)
add('without-the-duals',PA,chk,nod,None)
SW_ISPROVED='''        if ZZMutant.name == "without-the-checker" {
    '''+noc.replace('\n        ','\n            ').rstrip()+'''
        }
        if ZZMutant.name == "without-the-duals" { return missBeyondTheCheck(run.x, on: lp) == 0 }
'''+chk
add('any-proof',PA,'            guard !(Swift.abs(lp.internalObjective(at: ended.x) - value) <= room) else { return false }\n','',
    '            guard ZZMutant.name == "any-proof" || !(Swift.abs(lp.internalObjective(at: ended.x) - value) <= room) else { return false }\n')
fl='            lp.dualBound(y: y, near: reach, missing: missing).map { value < $0 - room } ?? false\n'
add('floors-and-sides',PA,fl,'            lp.dualBound(y: y, near: reach, missing: missing) == .infinity\n','            ZZMutant.name != "no-floors" && (lp.dualBound(y: y, near: reach, missing: missing).map { value < $0 - room } ?? false)\n')
sd='        return CompiledLP.farkasCheck(ray, matrix: lp.a, lower: moved.lower, upper: moved.upper).certifies\n'
ms='            tolerance: tolerance)\n'+sd
add('floors-and-sides',PA,ms,'            tolerance: 0 * tolerance)\n'+sd,
    '            tolerance: tolerance)\n        if ZZMutant.name == "stored-sides" { return CompiledLP.farkasCheck(ray, matrix: lp.a, lower: lower + lp.rl, upper: upper + lp.ru).certifies }\n'+sd)
add('claim-unasked',PA,'            return !Self.shutsOut(run.x, by: ray, on: lp, tolerance: tolerances.primalFeasibility)\n','            return ray.count == lp.m\n',
    '            return ZZMutant.name == "claim-unasked" || !Self.shutsOut(run.x, by: ray, on: lp, tolerance: tolerances.primalFeasibility)\n')
add('scaled-claim',SI,'        var scaledRun: SimplexOutcome? = nil\n','        var scaledRun: SimplexOutcome? = outcome\n','        var scaledRun: SimplexOutcome? = ZZMutant.name == "scaled-claim" ? outcome : nil\n')
w1='''            let text = Self.contradictedWarning(ended, by: further, worth: run, on: lp)
            run.warnings.append(text)
            await sink?.warn(text)
            return run
'''
w2='''        let text = Self.notContradictedWarning(ended, wasProved: proved != nil)
        ended.warnings.append(text)
        await sink?.warn(text)
        return ended
'''
wi='        if var run = proved?.run, let further = proved?.further, contradicts(run, ended, on: lp) {\n'
add('no-warning',PA,wi+w1,'        if let run = proved?.run, contradicts(run, ended, on: lp) {\n            return run\n',wi+w1.replace('            let text','            if ZZMutant.name == "no-warning" { return run }\n            let text'))
add('no-warning',PA,w2,'        return ended\n',w2.replace('        let text','        if ZZMutant.name == "no-warning" { return ended }\n        let text'))
add('floors-and-sides',SI,'        if claim == nil, !pre.isIdentityMapping, let scaledRun, case .infeasible = outcome.status {\n',
    '        if claim == nil, pre.isIdentityMapping, let scaledRun, case .infeasible = outcome.status {\n',None)
add('scaled-claim',SI,'        if claim == nil, !pre.isIdentityMapping, let scaledRun, case .infeasible = outcome.status {\n',
    '        if !pre.isIdentityMapping, let scaledRun, case .infeasible = outcome.status {\n',None)
# switches without a folder
extra('proved-claim',PA,'        case .infeasible: return ended.dualRay.map { Self.proofThatNonePasses($0, on: lp) == nil } ?? false\n',
      '        case .infeasible: return ended.dualRay.map { ZZMutant.name == "proved-claim" || Self.proofThatNonePasses($0, on: lp) == nil } ?? false\n')
extra('no-reach',PA,'        let lower = x.indices.map { lp.xl[$0].isFinite ? lp.xl[$0] : -Swift.abs(x[$0]) }\n        let upper = x.indices.map { lp.xu[$0].isFinite ? lp.xu[$0] : Swift.abs(x[$0]) }\n',
      '        let bare = ZZMutant.name == "no-reach"\n        let lower = x.indices.map { bare || lp.xl[$0].isFinite ? lp.xl[$0] : -Swift.abs(x[$0]) }\n        let upper = x.indices.map { bare || lp.xu[$0].isFinite ? lp.xu[$0] : Swift.abs(x[$0]) }\n')
extra('own-step',PA,'        if isPresolved, ended.status == .infeasible || ended.status == .numericalFailure(Self.unverifiedRay) {\n',
      '        if isPresolved, (ZZMutant.name != "own-step" && ended.status == .infeasible) || ended.status == .numericalFailure(Self.unverifiedRay) {\n')
extra('v01-step',SI,'        if claim == nil, !pre.isIdentityMapping, let scaledRun, case .infeasible = outcome.status {\n',
      '        if ZZMutant.name != "v01-step", ZZMutant.name == "claim-twice" || claim == nil, ZZMutant.name == "identity-too" || !pre.isIdentityMapping,\n'
      '            let scaledRun, ZZMutant.name == "optimum-twice" || outcome.status == .infeasible {\n')
extra('standing-step',SI,'                if let scaledRun {\n','                if ZZMutant.name != "standing-step", let scaledRun {\n')
extra('old-standing',SI,'        base.defenses = second.defenses + claim.defenses.filter { !second.defenses.contains($0) }\n',
      '        if ZZMutant.name != "old-standing" { base.defenses = second.defenses + claim.defenses.filter { !second.defenses.contains($0) } }\n'
      '        else if !second.defenses.isEmpty { base.defenses = second.defenses }\n')
extra('half-record',SI,"""                    outcome.iterations += second.iterations
                    outcome.phase1Iterations += second.phase1Iterations
                    outcome.refactorizations += second.refactorizations
""","""                    if ZZMutant.name != "half-record" {
                    outcome.iterations += second.iterations
                    outcome.phase1Iterations += second.phase1Iterations
                    outcome.refactorizations += second.refactorizations
                    }
""")
extra('no-own-floor',PA,'            guard let ray = ended.dualRay, !liesBelowTheFloor(of: run.y, near: run.x) else { return false }\n',
      '            guard let ray = ended.dualRay, ZZMutant.name == "no-own-floor" || !liesBelowTheFloor(of: run.y, near: run.x) else { return false }\n')
extra('one-floor',PA,'            return ![run.y, ended.y].contains { liesBelowTheFloor(of: $0, near: farther) }\n',
      '            let floors = ZZMutant.name == "own-floor-only" ? [run.y] : ZZMutant.name == "other-floor-only" ? [ended.y] : [run.y, ended.y]\n'
      '            return !floors.contains { liesBelowTheFloor(of: $0, near: farther) }\n')
extra('stop-or-scale',PA,'        guard lp.scaling == nil, gate.pendingStop == nil, isOpenToDoubt(ended, on: lp) else { return ended }\n',
      '        guard ZZMutant.name == "no-scale-guard" || lp.scaling == nil, ZZMutant.name == "no-stop-guard" || gate.pendingStop == nil,\n            isOpenToDoubt(ended, on: lp)\n        else { return ended }\n')
extra('long-doubt',PA,'        let limit = ended.status == .optimal ? few : many\n','        let limit = ended.status == .optimal && ZZMutant.name != "long-doubt" ? few : many\n')
def swap(text,old,new,what):
    assert text.count(old)==1,(what,text.count(old)); return text.replace(old,new)
for name,changes in M.items():
    files={}
    for f,old,new,_ in changes: files[f]=swap(files.get(f,src[f]),old,new,name)
    d=R+'mutants/'+name+'/Sources/ZTronLPSimplex/'; os.makedirs(d,exist_ok=True)
    for f,t in files.items(): open(d+f,'w').write(t)
sw=dict(src)
for name,changes in M.items():
    for f,old,new,s in changes:
        if s: sw[f]=swap(sw[f],old,s,name)
sw[PA]=swap(sw[PA],chk,SW_ISPROVED,'isProved')
for name,changes in X.items():
    for f,old,s in changes: sw[f]=swap(sw[f],old,s,name)
sw[PA]=sw[PA].replace('import ZTronLPCore\n','import Foundation\nimport ZTronLPCore\n',1)+'''
/// The switch of the mutants, in the build that asks them all.
enum ZZMutant { static let name = ProcessInfo.processInfo.environment["ZZ_MUTANT"] ?? "" }
'''
os.makedirs(R+'scratch/switched',exist_ok=True)
for f,t in sw.items(): open(R+'scratch/switched/'+f,'w').write(t)
print(sorted(M),len(M),'folders;',sorted(X))
