"""Every model of searches() (seed 9000, 1,500) by HiGHS 1.16.1, beside what the package says with and without cuts."""
import subprocess, os, re, sys, math
from concurrent.futures import ThreadPoolExecutor
from port import models
os.makedirs('mps',exist_ok=True)
def write(p,path):
    o=['NAME m%d'%p['id'],'ROWS',' N obj']; ents=[[] for _ in range(p['n'])]; rhs=[]
    for i in range(p['m']):
        lo,up=p['rl'][i],p['ru'][i]; parts=[]
        if lo==up: parts=[('E',lo)]
        else:
            if lo>-math.inf: parts.append(('G',lo))
            if up<math.inf: parts.append(('L',up))
        for k,(t,b) in enumerate(parts):
            name=f'r{i}{t}'; o.append(f' {t} {name}'); rhs.append((name,b))
            for j in range(p['n']):
                if p['A'][i][j]!=0: ents[j].append((name,p['A'][i][j]))
    o.append('COLUMNS')
    for j in range(p['n']):
        if p['int'][j]: o.append(f" MK{j}A 'MARKER' 'INTORG'")
        o.append(f" x{j} obj {p['c'][j]!r}")
        for name,v in ents[j]: o.append(f' x{j} {name} {v!r}')
        if p['int'][j]: o.append(f" MK{j}B 'MARKER' 'INTEND'")
    o.append('RHS'); o+= [f' RHS {a} {b!r}' for a,b in rhs]; o.append('BOUNDS')
    for j in range(p['n']):
        lo,up=p['xl'][j],p['xu'][j]
        if lo==-math.inf and up==math.inf: o.append(f' FR BND x{j}')
        else:
            o.append(f' MI BND x{j}' if lo==-math.inf else f' LO BND x{j} {lo!r}')
            o.append(f' PL BND x{j}' if up==math.inf else f' UP BND x{j} {up!r}')
    o.append('ENDATA'); open(path,'w').write('\n'.join(o)+'\n')
def run(p):
    path=f"mps/m{p['id']}.mps"; write(p,path)
    t=subprocess.run(['/opt/homebrew/bin/highs',path,'--time_limit','5'],capture_output=True,text=True).stdout
    s=re.search(r'^\s*Status\s+(.+)$',t,re.M) or re.search(r'Model status\s*:\s*(.+)$',t,re.M); b=re.search(r'Primal bound\s+(\S+)',t) or re.search(r'Objective value\s*:\s*(\S+)',t)
    return p['id'],(s.group(1).strip() if s else '?'),(b.group(1) if b else 'nil')
if __name__=='__main__':
    with ThreadPoolExecutor(4) as ex: out=list(ex.map(run,models(9000,1500)))
    open('highs-9000.txt','w').write('\n'.join(' | '.join(map(str,r)) for r in out)+'\n')
