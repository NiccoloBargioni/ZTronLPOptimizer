"""judged_sum.py: totals of judged/part-*.txt (judge_dump.py over dump/*.mps, judge_all.sh and the rest)."""
import glob, re, sys
n = 0; t = dict.fromkeys(['lps', 'above', 'infeasible', 'high', 'low', 'checked', 'mismatch'], 0); ends = {}; w = -1e9; high = 0.0; low = 0.0; names = set(); other = []
for f in sorted(glob.glob((sys.argv[1] if len(sys.argv) > 1 else "judged") + "/part-*.txt")):
    for l in open(f):
        if '\tlps ' not in l:
            if l.strip().startswith(('File', 'Traceback', 's = ', 'if t', 'for r', 'KeyError')) : continue
            if 'below' not in l and 'objective' not in l: other.append(l.strip())
            continue
        name = l.split('\t')[0]
        if name in names: continue
        names.add(name); n += 1; g = lambda p: float(re.search(p, l)[1])
        for k, p in dict(lps=r'lps (\d+)', above=r'ABOVE (\d+)', infeasible=r'exactly infeasible (\d+)', high=r'objective above (\d+)', low=r'objective below (\d+)', checked=r'judge checked (\d+)', mismatch=r'mismatch (\d+)').items(): t[k] += int(g(p))
        for k, v in eval(re.search(r'ends (\{.*?\})', l)[1]).items(): ends[k] = ends.get(k, 0) + v
        w = max(w, g(r'scale (\S+)')); high = max(high, g(r'objective above \d+ \(worst (\S+)\)')); low = min(low, g(r'objective below \d+ \(worst (\S+)\)'))
print(n, 'searches;', t['lps'], 'LPs judged of', sum(ends.values()), 'bounds handed over', ends)
print('bounds above the exact optimum by more than 1e-11 relative:', t['above'], ' largest (bound - optimum)/max(1, |optimum|):', w)
print('LPs with no point exactly, called optimal or cut off by the engine:', t['infeasible'])
print('engine objectives above the exact optimum by more than 1e-6 relative:', t['high'], '(largest', high, '), below it by more than that:', t['low'], '(largest', low, ')')
print('the Swift judge computed again in fractions:', t['checked'], 'LPs, different:', t['mismatch'])
print('other lines:', other[:5])
