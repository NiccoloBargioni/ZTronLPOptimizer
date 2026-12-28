"""The rows that step 6 (the sign test) refuses with one try: their numbers."""
import json, sys, math
src = open('proto6.py').read().replace("\nmain()\n", "\n")
src = src.replace("needed = [4 * v for v in N]", "LOG.append((opt['id'], p, r, [R[a] for a in range(r)], s, lam, N, needed, Et, G, z, [[A[R[a]][k] for k in F] for a in range(r)], [c[k] for k in F], [E[k] for k in F], Z, [(lb[i], ub[i]) for i in R])); needed = [4 * v for v in N]")
LOG = []
exec(src)
sys.argv = ['x', 'before-2026.jsonl', 'signs-out.jsonl', 'rows=tight', 'room=1.5', 'tries=1']
main()
print(len(LOG))
LOG.sort(key=lambda t: (t[1], t[2]))
for t in LOG[:14]:
    pid, p, r, R, s, lam, N, needed, Et, G, z, A, c, E, Z, sides = t
    print('problem', pid, 'p', p, 'r', r, 'zeros', Z)
    for a in range(r): print('   row', R[a], 'sign', s[a], 'base %.3g N %.3g asked %.3g' % (lam[a], N[a], 1.5 * needed[a]), 'entries', A[a], 'sides', sides[a])
    print('   c', c, 'E', E, 'E1', Et, 'zeta', z, 'G', G)
