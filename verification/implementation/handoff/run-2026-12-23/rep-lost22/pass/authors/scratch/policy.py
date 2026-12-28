import sys,itertools
sys.argv=['x',sys.argv[1]]
import io,contextlib
with contextlib.redirect_stdout(io.StringIO()):
    exec(open('/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-lost22/authors/scratch/cand.py').read())
def ok(x,mode):
    f=x[1]
    if x[0]!='optimal': return False
    if mode=='c|h': return f[0]=='c' or f[3]=='h'
    if mode=='n|h': return f[1]=='n' or f[3]=='h'
    if mode=='cp|h': return (f[0]=='c' and f[2]=='p') or f[3]=='h'
    if mode=='h': return f[3]=='h'
def pol(sel,seq,mode):
    got=bad=its=0; left=[]; by={n:0 for n in seq}
    for r in sel:
        for n in seq:
            if n not in r: continue
            x=r[n]
            if n!='A': its+=x[2]
            if ok(x,mode):
                if right(x): got+=1; by[n]+=1
                else: bad+=1
                break
        else: left.append(str(r['s'])+r['m'][0]+r['pre'])
    return got,bad,its,left,by
sets=[('all lost places',lost),('lost, presolved',[r for r in lost if r['pre']=='P']),('lost, plain',[r for r in lost if r['pre']=='N'])]
seqs=[['A'],['T9'],['O'],['A','T9'],['A','O'],['A','T9','O'],['A','T11','O'],['A','T9','O9'],['A','X9','O'],['A','T9','X9','O'],['A','T9','T11','O'],['A','T9','O','O9'],['A','O','T9'],['A','T9','O','OE'],['A','T9','O','E'],['A','T9','O','S9'],['A','T9','O','X9','O9','S9','OE','E','T11','X11']]
for t,sel in sets:
    print('==',t,len(sel))
    for mode in ('h','c|h','n|h'):
        for q in seqs:
            g,b,i,l,by=pol(sel,q,mode)
            print(mode.ljust(5),'+'.join(q).ljust(40),'right',g,'wrong',b,'left',len(l),'it.',i,by if len(q)<=4 else '')
print('wrong answers accepted anywhere (all far places):')
for r in far:
    for n in names:
        x=r.get(n)
        if x and wrong(x) and (ok(x,'n|h')): print(r['s'],r['m'],r['pre'],n,x,'today',r['today'],'A',r['A'])
