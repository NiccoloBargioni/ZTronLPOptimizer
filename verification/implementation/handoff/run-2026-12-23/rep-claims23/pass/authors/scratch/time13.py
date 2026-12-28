# time13.py: the four time runs of hold 13 (115 seeds, 460 solves each), the reached solves and the others apart
import glob
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/logs/'
def load(d):
    o={}
    for f in glob.glob(S+d+'/baseline-*.txt'):
        for l in open(f):
            p=l.split()
            if len(p)>=13: o[(int(p[0]),p[1],p[2])]=p
    return o
runs=[(n,load(n)) for n in ('time-1-before','time-2-after','time-3-after','time-4-before')]
runs=[(n,r) for n,r in runs if r]
after=dict(runs).get('time-2-after')
reached={k for k,p in after.items() if set(p[12])&set('CcQq')}
for n,r in runs:
    print(n,len(r),'solves; reached',len(reached),round(sum(float(r[k][11]) for k in reached if k in r),1),'s',sum(int(r[k][5]) for k in reached if k in r),'iterations; the others',round(sum(float(p[11]) for k,p in r.items() if k not in reached),1),'s',sum(int(p[5]) for k,p in r.items() if k not in reached),'iterations')
b=dict(runs)['time-1-before']
print('status or objective, point, duals another between 1 and 2:',[(k,b[k][3][:20],after[k][3][:20]) for k in b if b[k][3:5]!=after[k][3:5] or b[k][9:11]!=after[k][9:11]])
