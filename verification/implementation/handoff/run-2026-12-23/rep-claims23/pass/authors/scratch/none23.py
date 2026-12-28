# none23.py: programs without an optimum, after (logs/after/none-*.txt) and the one part that has a before (logs/none-partial/none-9.txt)
import glob,collections
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/logs/'
def load(fs):
    o={}
    for f in fs:
        for l in open(f):
            if not l.strip(): continue
            p=l.split(' | ')[0].split(); o[(p[0],p[1],p[2],p[3])]=p[4:]
    return o
A=load(sorted(glob.glob(S+'after/none-*.txt'))); B=load([S+'none-partial/none-9.txt'])
print('after',len(A),'solves of',len({(k[0],k[3]) for k in A}),'programs')
fam=collections.Counter((k[3].split(':')[0],v[0].split('(')[0]) for k,v in A.items()); print(' by family and end',dict(sorted(fam.items())))
for x,t in (('C','an "infeasible" replaced by an optimum'),('c','an "infeasible" asked and kept'),('Q','an optimum replaced'),('q','an optimum asked and kept'),('F','item 119: a proved optimum where there was no answer'),('U','the run without scaling made')):
    hits=[(k,v[:4]) for k,v in A.items() if x in v[2]]
    print('  ',x,t,len(hits),hits[:12] if x in 'CQ' else [(h[0],h[1][0]) for h in hits[:3]])
both=[k for k in B if k in A]; print('before and after, part 9:',len(both),'solves; other status',[(k,B[k][0],A[k][0],A[k][2]) for k in both if A[k][0]!=B[k][0]],'other objective',[(k,B[k][3],A[k][3]) for k in both if A[k][3]!=B[k][3] and not(A[k][3]=='nan' and B[k][3]=='nan')])
print('  iterations',sum(int(B[k][1]) for k in both),sum(int(A[k][1]) for k in both))
print('  by family before',dict(sorted(collections.Counter((k[3].split(':')[0],B[k][0].split('(')[0]) for k in both).items())))
