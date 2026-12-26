"""The 200 siblings of model 94423 in `behindLargeSides` (even seeds 0 to 398): what S/base and the kit hand on, by the replica."""
import sys; sys.path.insert(0,'/private/tmp/claude-501/s/149215044765/scratchpad/rep-row16/authors/scratch')
import replica_m1 as M
MASK=(1<<64)-1
class Gen:                                               # SeededGenerator, and Swift's Int.random(in:using:) (Lemire)
    def __init__(s,seed): s.s=(seed+0x9E3779B97F4A7C15)&MASK
    def next(s):
        s.s=(s.s+0x9E3779B97F4A7C15)&MASK; z=s.s
        z=((z^(z>>30))*0xBF58476D1CE4E5B9)&MASK; z=((z^(z>>27))*0x94D049BB133111EB)&MASK
        return z^(z>>31)
    def integer(s,a,b):
        n=b-a+1; m=s.next()*n
        if (m&MASK)<n:
            t=((1<<64)-n)%n
            while (m&MASK)<t: m=s.next()*n
        return a+(m>>64)
same=0; other=[]; crossed=[]; shown={}
for seed in range(0,400,2):
    g=Gen((seed*2654435761+0x944)&MASK)
    y=float(g.integer(100,900))*1e7+float(g.integer(0,9)); x=[375.0,250.0,625.0,800.0][g.integer(0,3)]
    if seed in (256,322): shown[seed]=(x/1000,y)
    r=M.sibling(x,y); r.run()
    if r.crossed: crossed.append(seed)
    base=(r.xl[0],r.xu[0],r.xl[1],r.xu[1]); kit=(r.handed(0,False),r.handed(0,True),r.handed(1,False),r.handed(1,True))
    if base==kit: same+=1
    else: other.append((seed,base,kit))
print('the generator, against the log (0.375, 8670000008.0) and (0.375, 8970000000.0):',shown)
print('siblings with the same ends handed on by S/base and by the kit:',same,'of 200; others:',other[:5],'crossing met:',crossed)
