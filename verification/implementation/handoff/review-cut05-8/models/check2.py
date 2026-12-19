import sys; sys.path.insert(0, '.')
from port import *
random.seed(508)
worst = 0; viol = 0; viol_w1b = 0; viol_A1 = 0; n_err = 0; n_cases = 0; maxratio = 0
for trial in range(3000):
    m = random.randint(2, 6); n = random.randint(3, 9)
    scale = random.choice([1, 1e-3, 1e3, 1e8, 1e-8])
    cols = []
    for k in range(n):
        col = [(i, random.uniform(-20, 20) * random.choice([1, scale])) for i in range(m) if random.random() < 0.6]
        cols.append(col)
    rows = [[(k, v) for k, col in enumerate(cols) for (i, v) in col if i == ii] for ii in range(m)]
    rho = [random.choice([0.0, random.uniform(-3, 3) * random.choice([1, 1e-9, 1e9, 2**-40])]) for _ in range(m)]
    row = wholeRow(rho, cols, m)
    for k, e, l, err in row[0]:
        exact = sum((F(rho[i]) * F(v) for i, v in cols[k]), F(0))
        if abs(exact - F(e) - F(l)) > F(err): viol_A1 += 1
        if err > 0: n_err += 1
    for _ in range(5):
        x = [random.uniform(-1e3, 1e3) for _ in range(n)]
        v, lo, bound, allowed = leftSide(row, rows, x)
        n_cases += 1
        # exact value of the evaluated quantity: 0 for exact entries; |v+lo| <= bound must hold
        if abs(F(v) + F(lo)) > F(bound) or abs(v) > bound: viol += 1
        # W1b
        el = exactLeft(row, rows, x)
        w = sum((F(err) * abs(F(x[k])) for k, e, l, err in row[0]), F(0))
        if abs(el) > w: viol_w1b += 1
        if bound > 0: maxratio = max(maxratio, float(abs(F(v)+F(lo)) / F(bound)))
print('cases', n_cases, 'A1 viol', viol_A1, 'W1b viol', viol_w1b, 'evaluator viol', viol, 'entries with error>0', n_err, 'max |v+lo|/bound', maxratio)
