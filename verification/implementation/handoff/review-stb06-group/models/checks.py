from fractions import Fraction as F
# share at the boundary, in doubles
print("3/10 == 0.3:", 3.0/10.0 == 0.30, " 3/10 > 0.3:", 3.0/10.0 > 0.30, " >=:", 3.0/10.0 >= 0.30)
# integer rule agreement for N up to 2000
bad = [(z,N) for N in range(1,2001) for z in range(N+1) if ((z/N) > 0.30) != (10*z > 3*N)]
print("disagreements up to 2000:", len(bad))
# assignment LP: iterations n(n+1)/2 reported for cost 1
for n,it in [(8,36),(20,210),(40,820),(60,1830),(80,3240)]:
    print("order", n, "n(n+1)/2 =", n*(n+1)//2, "reported", it, "rows", 2*n, "cols", n*n)
# warning thresholds and the surviving mutants of warnIfLong
def thr(rows): return max(500, rows//10)
m, n = 160, 6400
print("order 80: threshold(m)=", thr(m), " threshold(m+n)=", thr(m+n), " threshold(n)=", thr(n))
print("order 80: cleanup 590 > thr:", 590 > thr(m), "; whole-run count 169+590 =", 169+590)
print("order 20: whole-run count 33+72 =", 33+72, "> 500?", 33+72 > 500)
# start perturbation within tolerance (true form): worst case amount = eps*(1+|c|)/2 with c = 0
eps = 1e-6
for tol in [1e-7, 5e-7, 1e-6]:
    d = -tol
    after = d + eps*0.5
    print("tol", tol, "d=-tol -> d+eps/2 =", after, "exactly feasible:", after >= 0)
# fixed-column population examples
print("4 fixed zero-cost + 6 movable distinct: share", 4/10, ">0.3", 4/10 > 0.3)
print("7 fixed nonzero + 3 movable zero:     share", 3/10, ">0.3", 3/10 > 0.3, "; movable share", 3/3)
