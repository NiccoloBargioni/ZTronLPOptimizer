"""count.py <dump> ...: rows accepted, cuts and refusals of a dump of ZZCutsFamily, by the kind of the point."""
import json, sys
from collections import Counter
for path in sys.argv[1:]:
    total = Counter(); same = {}
    for line in open(path):
        p = json.loads(line)
        for case in p['cases']:
            tag = f"{case['kind']}|{'exact' if case['off'] == 0 else 'off'}"
            for cut in case['cuts']:
                if cut['row'] != 'ok': total[tag, 'row refused'] += 1; continue
                total[tag, 'rows'] += 1
                total[tag, cut['refusal'].split('(')[0] if 'refusal' in cut else 'cut'] += 1
    print(path)
    kinds = sorted({k for k, _ in total}); names = sorted({k for _, k in total})
    for k in kinds + ['ALL']:
        print(f"  {k:16s}", ', '.join(f"{n} {sum(total[j, n] for j in kinds) if k == 'ALL' else total[k, n]}" for n in names))
