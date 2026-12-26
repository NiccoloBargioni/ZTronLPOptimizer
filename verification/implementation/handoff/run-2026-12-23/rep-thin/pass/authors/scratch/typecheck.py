"""typecheck.py: my test files through the compiler's type check with the build's own flags and my modules (mod2); inside the lock only"""
import json,subprocess,glob,sys
F='/private/tmp/claude-501/s/149215044765/scratchpad/rep-row19/authors/scratch/'; A='/private/tmp/claude-501/s/149215044765/scratchpad/rep-thin/authors/scratch/'; P='/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/'
flags=[x.replace('arm64-apple-macos14.0','arm64-apple-macos15.0').replace('arm64-apple-macosx14.0','arm64-apple-macosx15.0') for x in json.load(open(F+'frontend-flags.json'))]; rc=0
for target,mine in (('ZTronLPSimplexTests',['ThinFallRepairTests.swift','ThinFallLeftFindingTests.swift']),('ZTronLPBranchAndBoundTests',['ThinFallSearchRepairTests.swift','ThinFallLeftSearchFindingTests.swift'])):
    f=[x.replace('ZTronLPSimplexTests',target) for x in flags if x!='-empty-abi-descriptor']
    src=sorted(glob.glob(P+'Tests/'+target+'/**/*.swift',recursive=True))
    k=f.index('-explicit-swift-module-map-file'); m=json.load(open(f[k+1]))
    for x in m:
        if x.get('moduleName') in ('ZTronLPSimplex','ZTronLPInteriorPoint','ZTronLPBranchAndBound'): x['modulePath']=A+'mod4/'+x['moduleName']+'.swiftmodule'
    json.dump(m,open(A+'map-'+target+'.json','w')); f=f[:k+1]+[A+'map-'+target+'.json']+f[k+2:]
    cmd=f+['-typecheck']
    for s in src: cmd+=(['-primary-file',s] if s.split('/')[-1] in mine else [s])
    r=subprocess.run(cmd,capture_output=True,text=True); rc|=r.returncode
    print(target,'exit',r.returncode); print('\n'.join(l for l in (r.stderr+r.stdout).split('\n') if 'error' in l or 'warning' in l)[:4000])
sys.exit(rc)
