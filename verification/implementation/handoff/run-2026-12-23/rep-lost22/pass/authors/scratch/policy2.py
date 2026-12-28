import sys,io,contextlib
a=sys.argv[1]
sys.argv=['x',a]
with contextlib.redirect_stdout(io.StringIO()):
    exec(open('/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-lost22/authors/scratch/policy.py').read())
seqs=[['A','T9','T11'],['A','T11','T9'],['A','T9','T11','O'],['A','T9','T11','O9'],['A','T9','T11','OE'],['A','T9','T11','E'],['A','T9','T11','S9'],['A','T9','T11','O9','OE'],['A','T9','T11','O','OE'],['A','T9','T11','O9','E'],['A','T9','T11','O9','S9','OE'],['A','T11','O9'],['A','T11','OE'],['A','O9','OE'],['A','O9','T11']]
for t,sel in sets:
    print('==',t,len(sel))
    for mode in ('h','c|h'):
        for q in seqs:
            g,b,i,l,by=pol(sel,q,mode)
            print(mode.ljust(5),'+'.join(q).ljust(24),'right',g,'wrong',b,'left',len(l),'it.',i,by)
# two tiers: a proved answer of the ladder first, else the first clean one
def tiers(sel,seq):
    got=bad=its=0;left=[];pr=cl=0
    for r in sel:
        xs=[(n,r[n]) for n in seq if n in r]
        pick=None
        for n,x in xs:
            if n!='A': its+=x[2]
            if ok(x,'h'): pick=x; pr+=1; break
        if pick is None:
            for n,x in xs:
                if ok(x,'c|h'): pick=x; cl+=1; break
        if pick is None: left.append(str(r['s'])+r['m'][0]+r['pre'])
        elif right(pick): got+=1
        else: bad+=1
    return got,bad,its,left,pr,cl
print('== two tiers: a proved answer first, else the first clean one')
for t,sel in sets:
    for q in (['A','T9','T11','O'],['A','T9','T11','O9'],['A','T9','T11','OE'],['A','T9','T11','O9','OE'],['A','T9','T11','O','OE']):
        g,b,i,l,p,c=tiers(sel,q)
        print(t.ljust(18),'+'.join(q).ljust(22),'right',g,'wrong',b,'left',len(l),'it.',i,'proved',p,'clean',c,l if len(l)<=16 else '')
