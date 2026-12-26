import subprocess, shutil, sys, time
root='/private/tmp/claude-501/s/225754098142/scratchpad/heu/'
src=root+'spx/Sources/ZTronLPSimplex/SimplexEngine+Driver.swift'
good=root+'steps/SPX-04.4/files/Sources/ZTronLPSimplex/SimplexEngine+Driver.swift'
out=root+'steps/SPX-04.5/'
hot="""                hotStarts += 1
                keepFactorization(takingStatusesOf: parent)
"""
mutants=[
 ("1 the hot start drops the factorization", hot, hot+"                hasFactor = false\n"),
 ("2 a hot start is counted in coldStarts", hot, hot.replace("hotStarts += 1","coldStarts += 1")),
 ("3 a cold start is counted in hotStarts", "                coldStarts += 1\n                loadBasis(parent)\n", "                hotStarts += 1\n                loadBasis(parent)\n"),
 ("4 a hot start sets the dual weights to 1 or not by a coin", "        resetPricingWeights()\n        rebuildHash()\n    }\n\n    /// `.basis`: validates", "        if Bool.random() { for k in 0..<m { dse[k] = 1 } }\n        resetPricingWeights()\n        rebuildHash()\n    }\n\n    /// `.basis`: validates"),
]
base=open(good).read()
for name,a,b in mutants:
    n=name.split()[0]
    assert base.count(a)==1,(name,base.count(a))
    open(src,'w').write(base.replace(a,b))
    d=subprocess.run(['diff',good,src],capture_output=True,text=True).stdout
    open(out+f'mutant-{n}.diff','w').write('# mutant '+name+'\n'+d)
    t=time.time()
    with open(out+f'mutant-{n}.log','w') as f:
        r=subprocess.run(['swift','test','--filter','HotStartTests/'],cwd=root+'spx',stdout=f,stderr=subprocess.STDOUT)
    shutil.copyfile(good,src)
    c=subprocess.run(['cmp',good,src]).returncode
    print(f'mutant {name}: exit {r.returncode}, {time.time()-t:.0f} s, restored cmp {c}',flush=True)
