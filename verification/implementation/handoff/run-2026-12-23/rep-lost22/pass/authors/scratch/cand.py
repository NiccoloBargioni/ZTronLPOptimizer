import glob,sys,collections
d=sys.argv[1]
rows=[]
for f in glob.glob(d+'/candidates-*.txt'):
    for l in open(f):
        p=l.split()
        if len(p)<9: continue
        r={'s':int(p[0]),'m':p[1],'pre':p[2],'size':p[3],'kind':p[4],'vp':float(p[5]),'vd':float(p[6])}
        for q in p[7:]:
            k,v=q.split('=',1)
            st,fl,it,off=v.rsplit(':',3)
            r[k]=(st,fl,int(it),float(off))
        rows.append(r)
print(len(rows),'places;',sum(r['kind']=='far' for r in rows),'with a second run,',sum(r['kind']=='none' for r in rows),'whose first run ends without an optimum')
names=['A','T9','T9p','T11','X9','X11','O','O9','S9','E','OE']
def right(x): return x[0]=='optimal' and x[3]<=1e-6
def wrong(x): return x[0]=='optimal' and not x[3]<=1e-6
def table(sel,title):
    print('==',title,len(sel))
    print('cand     run optimal | right: all  clean  near  holds | wrong: all clean near holds | worst off among holds | it. median/max (optimal)')
    for n in names:
        xs=[r[n] for r in sel if n in r]
        if not xs: continue
        o=[x for x in xs if x[0]=='optimal']
        R=[x for x in o if right(x)]; W=[x for x in o if wrong(x)]
        h=[x[3] for x in o if x[1][3]=='h']
        its=sorted(x[2] for x in o) or [0]
        print('%-6s %5d %6d | %5d %5d %5d %5d | %4d %4d %4d %4d | %.2e | %d/%d'%(n,len(xs),len(o),len(R),sum(x[1][0]=='c' for x in R),sum(x[1][1]=='n' for x in R),sum(x[1][3]=='h' for x in R),len(W),sum(x[1][0]=='c' for x in W),sum(x[1][1]=='n' for x in W),sum(x[1][3]=='h' for x in W),max(h) if h else 0,its[len(its)//2],its[-1]))
far=[r for r in rows if r['kind']=='far']
lost=[r for r in far if r['today'][0]!='optimal']
table(far,'every place with a run without scaling')
table(lost,'of these: today that run ends without an answer (8,000 iterations at most)')
c=collections.Counter(r['today'][0][:40] for r in lost); print(c)
none=[r for r in rows if r['kind']=='none']
c=collections.Counter(r['A'][0][:40] for r in none); print('first run without an optimum:',c)
table([r for r in none if 'unbounded' in r['A'][0]],'first run ends with an unbounded ray that proves nothing')
table([r for r in none if 'unbounded' not in r['A'][0]],'first run ends otherwise without an optimum')
# policies on the lost places: first candidate in the list whose answer holds
def policy(sel,seq,flag):
    got=0;bad=0;its=0;left=[]
    for r in sel:
        for n in seq:
            if n not in r: continue
            x=r[n]; its+= x[2] if n!='A' else 0
            if x[0]=='optimal' and x[1][flag] in 'cnph' and x[1][flag]!='-':
                if right(x): got+=1
                else: bad+=1
                break
        else: left.append((r['s'],r['m'][0],r['pre']))
    return got,bad,its,left
for flag,fn in ((3,'holds'),(0,'clean')):
    for seq in (['A'],['O'],['A','O'],['A','T9'],['A','T9p'],['A','T9','O'],['A','T11','O'],['A','X9','O'],['A','O','T9'],['A','O','T9','X9'],['A','O','E'],['A','O','O9'],['A','O','S9'],['A','O','T9','OE'],['A','O','OE'],['A','O','X9'],['A','O','T9p','X9','OE','E','O9','S9']):
        g,b,i,l=policy(lost,seq,flag)
        print(fn,'+'.join(seq).ljust(34),'right',g,'wrong',b,'left',len(l),'iterations',i,l[:14] if len(l)<=14 else '')
