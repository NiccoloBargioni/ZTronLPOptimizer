"""judge_dump.py <file.mps ...>: for each search dumped by the package (NAME.mps: the LP of its workers;
NAME.tsv: one line per bound handed over, with the node's column bounds, the bound, the engine's
objective, the package's own exact excess and the multipliers), the exact optimum of every node LP
by a dual simplex in fractions, warm from the node before. Each optimum is verified from the
numbers alone: a point that misses nothing and multipliers whose weak-duality bound is its cost."""
import sys, os, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exactlp import *

def judge(path):
    base = read_mps(path); rows, cols, A, c, _, _, rl, ru, c0 = base
    name = os.path.basename(path)[:-4]
    r = dict(name=name, lps=0, ends={}, above=0, worst=-1e9, infeasible=0, objAbove=0, objBelow=0, worstObjAbove=0.0, worstObjBelow=0.0, checked=0, mismatch=0, notes=[])
    t = None
    for line in open(path[:-4] + '.tsv'):
        end, bound, objective, excess, xl, xu, y, same = line.rstrip('\n').split('\t')
        assert same == 'true'
        r['ends'][end] = r['ends'].get(end, 0) + 1
        fr = lambda s: None if s in ('inf', '-inf') else F(float(s))
        xl = dict(zip(cols, map(fr, xl.split()))); xu = dict(zip(cols, map(fr, xu.split())))
        lp = (rows, cols, A, c, xl, xu, rl, ru, c0)
        if t is None: t = Tableau(lp, ['#' + q for q in rows])
        t.lp = lp; t.lo = [xl[j] for j in cols] + [rl[q] for q in rows]; t.up = [xu[j] for j in cols] + [ru[q] for q in rows]
        if not t.flip_to_dual():
            t = Tableau(lp, ['#' + q for q in rows])
            if not t.flip_to_dual(): r['notes'].append(f'{end} {bound}: no dual feasible start'); t = None; continue
        status = t.dual(); r['lps'] += 1
        B = F(float(bound))
        if status == 'infeasible': r['infeasible'] += 1; continue
        x = t.point(); v = value(lp, x)
        assert point_miss(lp, x)[0] == 0 and weak_bound(lp, t.duals()) == v
        scale = max(1.0, abs(float(v)))
        rel = float(B - v) / scale; r['worst'] = max(r['worst'], rel)
        if B > v:
            # the double nearest to the optimum may itself be above it by half a last place
            if rel > 1e-11: r['above'] += 1; r['notes'].append(f'{end}: bound {bound} ABOVE the exact optimum {float(v)!r}')
        if objective != '-' and end != 'probe':
            o = float(F(float(objective)) - v) / scale
            if o > 1e-6: r['objAbove'] += 1; r['notes'].append(f'{end}: objective {objective} above the exact optimum {float(v)!r} (bound {bound})')
            if o < -1e-6: r['objBelow'] += 1
            r['worstObjAbove'] = max(r['worstObjAbove'], o); r['worstObjBelow'] = min(r['worstObjBelow'], o)
        if r['lps'] % 10 == 0:
            r['checked'] += 1
            yy = {q: F(float(s)) for q, s in zip(rows, y.split())}
            yy = {q: F(0) if (w > 0 and rl[q] is None) or (w < 0 and ru[q] is None) else w for q, w in yy.items()}
            least = {j: c.get(j, F(0)) * (xl[j] if c.get(j, F(0)) > 0 else xu[j]) if c.get(j, F(0)) else F(0) for j in cols}
            room = max(F(0), B - c0 - sum(least.values())); z = c0
            for q in rows:
                if yy[q]: z += yy[q] * (rl[q] if yy[q] > 0 else ru[q])
            for j in cols:
                d = c.get(j, F(0)) - sum(a * yy[q] for q, a in A[j].items())
                if d > 0: z += d * (xl[j] if xl[j] is not None else xu[j] + room / c[j])
                elif d < 0: z += d * (xu[j] if xu[j] is not None else xl[j] + room / c[j])
            mine, theirs = float(B - z), float(excess)
            if abs(mine - theirs) > 1e-6 * abs(mine) + 1e-17 or z > v: r['mismatch'] += 1; r['notes'].append(f'judge: {mine} here, {theirs} in the package')
    return r

if __name__ == '__main__':
    for path in sys.argv[1:]:
        s = time.time(); r = judge(path)
        print(f"{r['name']}\tlps {r['lps']}\tends {r['ends']}\tABOVE {r['above']}\tlargest (bound-optimum)/scale {r['worst']:.3e}\texactly infeasible {r['infeasible']}\tobjective above {r['objAbove']} (worst {r['worstObjAbove']:.2e})\tobjective below {r['objBelow']} (worst {r['worstObjBelow']:.2e})\tjudge checked {r['checked']} mismatch {r['mismatch']}\t{time.time()-s:.1f} s", flush=True)
        for n in r['notes'][:8]: print('   ', n, flush=True)
