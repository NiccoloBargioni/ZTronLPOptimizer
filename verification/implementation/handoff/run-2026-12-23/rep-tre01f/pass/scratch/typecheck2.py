# typecheck.py: the frontend command of the failed build, with -typecheck for the named files of one test target.
import shlex,subprocess,sys,glob,re
S='/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre08d'; X='/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch'
P='/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg'
line=[l for l in open(S+'/logs/build4.log',errors='replace') if '/swift-frontend -frontend -c ' in l][-1]
target=sys.argv[1]; names=sys.argv[2:]
line=line.replace('ZTronLPSimplexTests',target)
if not target.endswith('Tests'): line=line.replace(target+'-p.build',target+'-t.build')
a=shlex.split(line)
out=[]; i=0
drop={'-primary-file','-emit-dependencies-path','-emit-const-values-path','-emit-reference-dependencies-path',
      '-serialize-diagnostics-path','-o','-index-store-path','-index-unit-output-path','-filelist','-supplementary-output-file-map',
      '-const-gather-protocols-file','-emit-loaded-module-trace-path'}
while i<len(a):
    if a[i]=='-c': out.append('-typecheck'); i+=1; continue
    if a[i] in drop: i+=2; continue
    if a[i] in ('-index-system-modules','-color-diagnostics'): i+=1; continue
    out.append(a[i]); i+=1
files=sorted(glob.glob(f'{P}/'+('Tests' if target.endswith('Tests') else 'Sources')+f'/{target}/**/*.swift',recursive=True))
derived=glob.glob(f'{P}/.build/out/Intermediates.noindex/ZTronLPOptimizer.build/Debug/{target}-p.build/DerivedSources/*.swift')
prim=[f for f in files if f.split('/')[-1] in names or names==['all']]; names=[f.split('/')[-1] for f in prim]
assert len(prim)==len(names),(prim,names)
fl=f'{X}/{target}.filelist'
open(fl,'w').write('\n'.join(files+derived)+'\n')
import os
os.makedirs(X+'/mod',exist_ok=True)
if target.endswith('Tests'): cmd=out[:2]+['-typecheck']+['-filelist',fl]+sum([['-primary-file',f] for f in prim],[])+[x for x in out[2:] if x!='-typecheck']
else: cmd=out[:2]+['-emit-module','-o',X+'/mod/'+target+'.swiftmodule','-filelist',fl]+[x for x in out[2:] if x!='-typecheck']
if target.endswith('Tests'):
    import json
    for k in range(len(cmd)):
        if 'module-map-file' in cmd[k] and cmd[k].startswith('-explicit'):
            m=json.load(open(cmd[k+1])); hit=0
            for e in m:
                if e.get('moduleName')=='ZTronLPBranchAndBound': e['modulePath']=X+'/mod/ZTronLPBranchAndBound.swiftmodule'; hit+=1
            json.dump(m,open(X+'/mod/map.json','w')); cmd[k+1]=X+'/mod/map.json'; print('map entries replaced',hit)
r=subprocess.run(cmd,cwd=P,capture_output=True,text=True)
t=r.stderr+r.stdout
print(target,'exit',r.returncode,'primary files',len(prim),'of',len(files),'errors',len(re.findall(r'error:',t)))
print('\n'.join(l for l in t.split('\n') if 'error:' in l or 'warning:' in l)[:6000])
if r.returncode and 'error:' not in t: print(t[:3000])
