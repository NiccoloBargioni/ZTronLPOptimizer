# Lists every record of an LP engine that says "optimal" for a relaxation at a value WORSE than the
# best known integer point (impossible: the relaxation's optimum bounds every integer point), and every
# "unbounded"/"infeasible" claim of an LP engine beside an "optimal" of another on the same instance.
import json, sys, glob, os
solu = {}
for l in open(sys.argv[1]):
    p = l.split()
    if len(p) >= 3 and p[0] in ('=opt=', '=best='):
        try: solu[p[1]] = (p[0], float(p[2]))
        except ValueError: pass
    elif len(p) >= 2 and p[0] in ('=inf=',):
        solu[p[1]] = ('=inf=', None)
LP = {"Simplex(.primal)", "Simplex(.dual)", "InteriorPoint()"}
sense = {}
rows = []
for f in sys.argv[2:]:
    for l in open(f):
        try: r = json.loads(l)
        except Exception: continue
        if 'sense' in r and 'instance' in r: sense[r['instance']] = r['sense']
        if r.get('strategy') in LP and 'status' in r: rows.append((os.path.basename(f), r))
bad = []
for f, r in rows:
    i = r['instance']; st = r['status']; s = sense.get(i, r.get('sense', 'min'))
    k = solu.get(i)
    if st == 'optimal' and k and k[1] is not None and r.get('objective') is not None:
        z, b = r['objective'], k[1]
        tol = 1e-6 * max(1.0, abs(b))
        worse = (z > b + tol) if s == 'min' else (z < b - tol)
        if worse: bad.append((i, f, r['strategy'], s, z, k[0], b))
for x in sorted(set(bad)): print("BEYOND  %-28s %-22s %-18s %s  z=%.10g  %s %.10g" % x)
print(len(set(b[0] for b in bad)), "instances,", len(bad), "records; LP records read:", len(rows))
# disagreement on the kind of answer
by = {}
for f, r in rows:
    st = r['status'].split('(')[0]
    by.setdefault((f, r['instance']), {})[r['strategy']] = st
for (f, i), d in sorted(by.items()):
    kinds = set(d.values()) & {'optimal', 'unbounded', 'infeasible', 'infeasibleOrUnbounded'}
    if 'optimal' in kinds and len(kinds) > 1:
        print("DISAGREE %-28s %-22s %s" % (i, f, ' '.join('%s=%s' % (k.replace('Simplex','S').replace('InteriorPoint()','IPM'), v) for k, v in sorted(d.items()))))
