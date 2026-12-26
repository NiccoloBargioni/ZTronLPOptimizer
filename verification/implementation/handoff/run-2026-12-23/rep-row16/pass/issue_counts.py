"""Per test name and list: how many issues S/base's list records (H/rep-tre01f/prove) and how many build 5's (logs/whole), known issues apart."""
import re,io,os,glob,collections
B='/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-tre01f/prove/'
W='/private/tmp/claude-501/s/149215044765/scratchpad/rep-row16/logs/whole/'
def count(path):
    c=collections.Counter()
    for l in io.open(path,encoding='utf-8',errors='replace'):
        l=re.sub(r'\x1b\[[0-9;]*m','',l)
        m=re.search(r'Test (?:"([^"]*)"|(\S+?\(.*?\))) recorded an issue',l)
        if m and 'known issue' not in l: c[m.group(1) or m.group(2)]+=1
    return c
tot=0
for w in sorted(glob.glob(W+'whole-*.log')):
    n=os.path.basename(w); b=B+n
    if not os.path.exists(b): print(n,'no list of S/base'); continue
    x,y=count(b),count(w); d=[(k,x[k],y[k]) for k in sorted(set(x)|set(y)) if x[k]!=y[k]]; tot+=len(d)
    print(n,'issues',sum(x.values()),'->',sum(y.values()),'; names whose count differs:',len(d))
    for k,p,q in d: print('     %-95s %4d -> %d'%(k[:95],p,q))
