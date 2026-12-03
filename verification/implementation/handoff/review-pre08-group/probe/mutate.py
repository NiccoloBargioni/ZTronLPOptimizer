# Sanity of the checker: mutants of the port must be caught.
import sys, random
import port, fuzz
from fractions import Fraction as F

def run(count=6000, rules=("fixed","singleton","emptyRows","emptyCols","redundant","forcing")):
    bad = 0; checked = 0
    for seed in range(count):
        rng = random.Random(seed)
        lp = fuzz.gen(rng)
        try:
            pre = port.Workspace(lp, rules).run()
        except port.Infeasible:
            continue
        if pre.unbounded is not None: continue
        for (st_r, x_r, y_r) in fuzz.optimal_bases(pre.reduced):
            checked += 1
            x = pre.expandPrimal(x_r); y = pre.expandDual(y_r)
            problems = []
            fuzz.check(lp, x, y, pre.expandBasis(st_r, y_r), "duals", problems)
            fuzz.check(lp, x, y, pre.expandBasis(st_r, None), "statuses", problems, with_duals=False)
            if problems: bad += 1; break
    return bad, checked

orig_fd = port.Presolve.forcingDual
orig_sc = port.Presolve.singletonClaim
orig_rc = port.Presolve.redCostWithoutRow
print("baseline", run())

# M1: dual always 0 (PRE-07 placeholder)
port.Presolve.forcingDual = lambda self,row,atUpper,cols,y: (F(0), None)
print("M1 dual=0", run())
# M2: attaining = highest index on ties
def fd2(self,row,atUpper,cols,y):
    dual=F(0); att=None
    for (j,a,v,al) in cols:
        r=self.redCostWithoutRow(j,row,y)/a
        if (r<dual) if atUpper else (r>dual): dual=r; att=j
        elif r==dual and att is not None and j>att: att=j
    return dual,att
port.Presolve.forcingDual = fd2
print("M2 tie->highest", run())
# M3: wrong side (max at upper)
def fd3(self,row,atUpper,cols,y):
    return orig_fd(self,row,not atUpper,cols,y)
port.Presolve.forcingDual = fd3
print("M3 sides swapped", run())
# M4: d0 reads zeros for later rows (duals as they came in): simulate by ignoring y of removed rows
def rc4(self,col,row,y):
    kept=set(self.rowOrigin)
    d=self.original.c[col]
    for i,a in self.original.cols[col].items():
        if i!=row and i in kept: d-=a*y[i]
    return d
port.Presolve.forcingDual = orig_fd
port.Presolve.redCostWithoutRow = rc4
print("M4 d0 ignores restored duals", run())
port.Presolve.redCostWithoutRow = orig_rc
# M5: singleton claim without the rounding threshold (exact arithmetic: should be equivalent)
def sc5(self,col,tl,tu,y):
    d=self.original.c[col]
    for i,a in self.original.cols[col].items(): d-=a*y[i]
    return d, tl and d>0, tu and d<0
port.Presolve.singletonClaim = sc5
print("M5 claim without threshold (exact: same)", run())
port.Presolve.singletonClaim = orig_sc
