import itertools, sys
from fractions import Fraction as F
sys.path.insert(0, '.')
from emu import greedy, sum_down
# Two- and three-item rows with weights k/10 (k=1..30) and k/100, capacity = decimal of the paper sum
# (the exact tie on paper) or paper sum minus 1/10, 1/100. Every item at x = 1 (column order) and all orders.
lost = []; paper_false = []; n_rows = 0; n_lost_orderdep = 0
for den in (10, 100):
    rng = range(1, 31) if den == 10 else range(1, 101, 3)
    for n in (2, 3):
        for ks in itertools.product(rng, repeat=n):
            if list(ks) != sorted(ks) and n == 3: pass
            ws = [k / den for k in ks]
            paper = F(sum(ks), den)
            for capP in (paper, paper - F(1, den)):
                if capP < 0: continue
                cap = float(capP)  # nearest double of the decimal, as the row would store a decimal right-hand side
                n_rows += 1
                items = [(i, w, False) for i, w in enumerate(ws)]
                g = greedy(items, cap, [1.0] * n)
                exact_cover = sum(F(w) for w in ws) > F(cap)
                if g is None and exact_cover:
                    # would another order have found it?
                    other = any(greedy([items[p] for p in perm], cap, [1.0]*n) is not None for perm in itertools.permutations(range(n)))
                    lost.append((ks, den, str(capP), other))
                if g is not None and sum(F(k, den) for k in [ks[p] for p in g]) <= capP:
                    paper_false.append((ks, den, str(capP), g))
print('rows', n_rows, 'lost (exact cover, nil)', len(lost), 'of which another order finds', sum(1 for l in lost if l[3]))
print('smallest lost', sorted(lost, key=lambda t: (len(t[0]), sum(t[0])))[:6])
print('covers whose paper weights do not exceed the paper capacity', len(paper_false), paper_false[:6])
