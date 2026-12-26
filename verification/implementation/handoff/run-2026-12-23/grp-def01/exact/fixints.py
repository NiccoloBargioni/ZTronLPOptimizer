#!/usr/bin/env python3
"""exact/fixints.py <model>: HiGHS's answer of models/<model>.mps at a gap of 0, its whole columns fixed at their values,
written as exact/<model>-fixed.mps for the exact simplex. Prints HiGHS's optimum and the largest distance from a whole number."""
import re, subprocess, sys
m = sys.argv[1]
open(f'exact/{m}.opt', 'w').write(f'mip_rel_gap = 0\nmip_abs_gap = 0\nwrite_solution_to_file = true\nsolution_file = exact/{m}.sol\n')
out = subprocess.run(['/opt/homebrew/bin/highs', '--options_file', f'exact/{m}.opt', f'models/{m}.mps'], capture_output=True, text=True).stdout
pb = re.search(r'Primal bound\s+(\S+)', out); st = re.search(r'\n\s+Status\s+(.*)', out)
mps = open(f'models/{m}.mps').read().splitlines(); sol = open(f'exact/{m}.sol').read().splitlines()
i = next(k for k, l in enumerate(sol) if l.startswith('# Columns')); n = int(sol[i].split()[2]); vals = {}
for l in sol[i + 1:i + 1 + n]:
    a, b = l.split(); vals[a] = float(b)
ints = []; inint = False; sec = None
for l in mps:
    if l and not l[0].isspace(): sec = l.split()[0]; continue
    if sec == 'COLUMNS':
        if 'MARKER' in l: inint = 'INTORG' in l; continue
        t = l.split()
        if inint and t[0] not in ints: ints.append(t[0])
fixed = {j: round(vals[j]) for j in ints}
out2 = []; sec = None; done = False
for l in mps:
    if l and not l[0].isspace():
        if l.split()[0] == 'ENDATA' and not done:
            if sec != 'BOUNDS': out2.append('BOUNDS')
            for j in ints: out2.append(f' FX BND {j} {fixed[j]}')
            done = True
        sec = l.split()[0]; out2.append(l); continue
    if sec == 'BOUNDS' and l.split()[2] in fixed: continue
    out2.append(l)
open(f'exact/{m}-fixed.mps', 'w').write('\n'.join(out2) + '\n')
print(m, 'HiGHS', st.group(1).strip() if st else '?', pb.group(1) if pb else '?', 'whole columns', len(ints), 'off whole by', max(abs(vals[j] - fixed[j]) for j in ints))
