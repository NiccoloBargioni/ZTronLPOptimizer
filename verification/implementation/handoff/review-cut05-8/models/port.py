"""Port of Tableau.addProduct / renormalized / measuredDot / wholeRow and of the test's
leftSide evaluator, checked against exact Fractions. Finite inputs only."""
from fractions import Fraction as F
import math, random, sys

SCP = 2.0 ** -968
TINY = 5e-324

def fma(a, b, c):
    return float(F(a) * F(b) + F(c))

def sumRemainder(x, y, s):
    yPart = s - x
    xPart = s - yPart
    return (x - xPart) + (y - yPart)

def sumUpward(x, y):
    s = x + y
    return math.nextafter(s, math.inf) if sumRemainder(x, y, s) > 0 else s

def productUpward(x, y):
    p = x * y
    if x == 0 or y == 0:
        return p
    return math.nextafter(p, math.inf) if (fma(-p, 1, 0) if False else fma(x, y, -p)) > 0 or p < SCP else p

def addProduct(x, y, st):
    high, low, error = st
    product = x * y
    if product == 0 and (x == 0 or y == 0):
        return st
    remainder = fma(x, y, -product)
    s = high + product
    rest = sumRemainder(high, product, s)
    gathered = rest + remainder
    tail = low + gathered
    error = sumUpward(error, abs(sumRemainder(rest, remainder, gathered)))
    error = sumUpward(error, abs(sumRemainder(low, gathered, tail)))
    if abs(product) < SCP:
        error = sumUpward(error, TINY)
    if not math.isfinite(error):
        error = math.inf
    return (s, tail, error)

def renormalized(high, low, error):
    value = high + low
    rest = sumRemainder(high, low, value)
    return (value, rest, error if (math.isfinite(rest) and math.isfinite(error)) else math.inf)

def measuredDot(rho, col):  # col: list of (i, a)
    st = (0.0, 0.0, 0.0)
    for i, a in col:
        st = addProduct(rho[i], a, st)
    return renormalized(*st)

def wholeRow(rho, cols, m):
    structural = []
    for k, col in enumerate(cols):
        e, l, err = measuredDot(rho, col)
        if e == 0 and l == 0 and err == 0:
            continue
        structural.append((k, e, l, err))
    logical = [(i, -rho[i], 0.0, 0.0) for i in range(m) if rho[i] != 0]
    return structural, logical

def leftSide(row, rows, x):  # rows: list of list of (k, a) for each row i
    structural, logical = row
    st = (0.0, 0.0, 0.0)
    allowed = 0.0
    for k, e, l, err in structural:
        st = addProduct(e, x[k], st)
        st = addProduct(l, x[k], st)
        allowed = sumUpward(allowed, productUpward(err, abs(x[k])))
    for i, e, l, err in logical:
        a = (0.0, 0.0, 0.0)
        for k, v in rows[i]:
            a = addProduct(v, x[k], a)
        s = renormalized(*a)
        for f in (e, l):
            st = addProduct(f, s[0], st)
            st = addProduct(f, s[1], st)
        coef = sumUpward(abs(e), abs(l))
        allowed = sumUpward(allowed, productUpward(coef, s[2]))
        size = sumUpward(sumUpward(abs(s[0]), abs(s[1])), s[2])
        allowed = sumUpward(allowed, productUpward(err, size))
    v = renormalized(*st)
    return v[0], v[1], sumUpward(allowed, v[2]), allowed

def exactLeft(row, rows, x):
    structural, logical = row
    tot = F(0)
    for k, e, l, err in structural:
        tot += (F(e) + F(l)) * F(x[k])
    for i, e, l, err in logical:
        s = sum((F(v) * F(x[k]) for k, v in rows[i]), F(0))
        tot += (F(e) + F(l)) * s
    return tot
