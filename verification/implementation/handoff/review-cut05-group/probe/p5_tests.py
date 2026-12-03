# Reproduces the exact numbers the CUT-05 tests assert, with the real shifted / gomoryRow (probe/swift/rows),
# and the hand computations of the textbook example.
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import subprocess
from fractions import Fraction as F
from lib import *

ROWS = os.path.join(HERE, "swift", "rows")


def sum_upward(x, y):
    s = x + y
    return next_up(s) if F(x) + F(y) > F(s) else s


def product_upward(x, y):
    p = x * y
    if x == 0 or y == 0:
        return p
    return next_up(p) if (F(x) * F(y) > F(p) or p < 2.0 ** -968) else p


def value_error(terms, magnitude, entries, row_error=0.0):
    s = sum_upward(product_upward(terms * ULP, magnitude), terms * TINY)
    return sum_upward(sum_upward(s, entries), row_error)


def shift_model(xl=(0, 1, -2, 0, 2.5, 0), xu=(10, 6, 4, 3, 2.5, 10), rl=(2, -INF, -INF), ru=(INF, 7, INF),
                status=(BASIC, AT_LOWER, AT_UPPER, AT_UPPER, FIXED, BASIC, AT_LOWER, AT_UPPER, BASIC)):
    return dict(m=3, n=6, xl=list(xl), xu=list(xu), rl=list(rl), ru=list(ru), integer=[1, 1, 0, 1, 0, 0],
                status=list(status), A=[[1, 1, 1, 1, 1, 0], [1, 2, 0, 1, 0, 1], [0, 1, 1, 0, 1, 1]])


SHIFT_ROW = dict(structural=[(1, 0.5, 2.0 ** -50), (2, -0.25, 2.0 ** -51), (3, 1.5, 0.0), (4, 2.0, 2.0 ** -52)],
                 logical=[(0, -0.75), (1, 0.125)], value=99.0, rowError=0.0)


def encode(model, row, flags=None):
    m, n = model["m"], model["n"]
    out = [str(m), str(n)]
    for key in ("xl", "xu", "rl", "ru"):
        out += [str(d2b(v)) for v in model[key]]
    out += [str(v) for v in model["integer"]]
    out += [str(v) for v in model["status"]]
    for r in model["A"]:
        out += [str(d2b(v)) for v in r]
    out.append("1" if flags is not None else "0")
    out += [str(int(v)) for v in (flags if flags is not None else [0] * (n + m))]
    out.append(str(len(row["structural"])))
    for c, e, b in row["structural"]:
        out += [str(c), str(d2b(e)), str(d2b(b))]
    out.append(str(len(row["logical"])))
    for r, e in row["logical"]:
        out += [str(r), str(d2b(e))]
    out += [str(d2b(row["value"])), str(d2b(row["rowError"]))]
    return " ".join(out)


def run_rows(pairs):
    text = "\n".join(encode(*p) for p in pairs) + "\n"
    res = subprocess.run([ROWS], input=text, capture_output=True, text=True, check=True)
    results, cur = [], None
    for line in res.stdout.splitlines():
        p = line.split()
        if p[0] == "CASE":
            cur = {"shift": None, "cut": None, "flags": None}
            results.append(cur)
        elif p[0] == "FLAGS":
            cur["flags"] = p[1]
        elif p[0] == "SHIFT" and p[1] != "nil":
            cur["shift"] = {"entries": [], "value": b2d(p[2]), "valueError": b2d(p[3])}
        elif p[0] == "E":
            cur["shift"]["entries"].append((int(p[1]), b2d(p[2]), p[3] == "1", p[4] == "1", b2d(p[5])))
        elif p[0] == "CUT" and p[1] != "nil":
            cur["cut"] = {"terms": [], "fraction": b2d(p[2]), "valueError": b2d(p[3])}
        elif p[0] == "T":
            cur["cut"]["terms"].append((int(p[1]), b2d(p[2]), p[3] == "1"))
    assert len(results) == len(pairs)
    return results


def one(model, row, flags=None):
    return run_rows([(model, row, flags)])[0]


checks = []


def expect(name, condition):
    checks.append((name, bool(condition)))
    if not condition:
        print("MISMATCH:", name)


# --- theShiftFlipsColumnsAtUpper
r = one(shift_model(), SHIFT_ROW)["shift"]
expect("flip: entries", r["entries"] == [(1, 0.5, False, True, 2.0 ** -50), (2, 0.25, True, False, 2.0 ** -51),
                                         (3, -1.5, True, True, 0.0), (6, -0.75, False, False, 0.0), (7, -0.125, True, False, 0.0)])
expect("flip: value -8.375", r["value"] == -8.375)
expect("flip: valueError helper", r["valueError"] == value_error(6, 13.375, 14.5 * ULP))
expect("flip: valueError literal", r["valueError"] == next_up(6 * ULP * 13.375 + 14.5 * ULP))
row = dict(SHIFT_ROW, rowError=2.0 ** -40)
r2 = one(shift_model(), row)["shift"]
expect("flip: with row error", r2["valueError"] == next_up(6 * ULP * 13.375 + 14.5 * ULP + 2.0 ** -40)
       and r2["valueError"] == value_error(6, 13.375, 14.5 * ULP, 2.0 ** -40))
r3 = one(shift_model(xl=(0, 0, -2, 0, 2.5, 0)), SHIFT_ROW)["shift"]
expect("flip: at zero", r3["value"] == -7.875 and r3["valueError"] == next_up(5 * ULP * 12.875 + 10.5 * ULP)
       and r3["valueError"] == value_error(5, 12.875, 10.5 * ULP))
r4 = one(shift_model(xu=(10, 6, 4, 3.5, 2.5, 10)), SHIFT_ROW)["shift"]
expect("flip: fractional bound", [e[3] for e in r4["entries"]] == [True, False, False, False, False])
expect("flip: flags of the problem", one(shift_model(), SHIFT_ROW)["flags"] == "110100000")
r5 = one(shift_model(ru=(INF, 7.5, INF)), SHIFT_ROW, flags=[1] * 9)["shift"]
expect("flip: all flags, row 1 at 7.5", [e[3] for e in r5["entries"]] == [True, True, True, True, False])

# --- anEntryWithinItsRoundingBoundIsKeptWithItsBound (the hand-built part)
within = dict(SHIFT_ROW, structural=[(1, 0.5, 2.0 ** -50), (2, -2.0 ** -51, 2.0 ** -51), (3, 1.5, 0.0), (4, 2.0, 2.0 ** -52)])
r = one(shift_model(), within)["shift"]
expect("within: value", r["value"] == -9.375 + 8 * ULP)
expect("within: valueError", r["valueError"] == value_error(6, 12.375 + 8 * ULP, 14.5 * ULP))
cancelled = dict(SHIFT_ROW, structural=[(1, 0.5, 2.0 ** -50), (2, 0.0, 2.0 ** -51), (3, 1.5, 0.0), (4, 2.0, 2.0 ** -52)])
r = one(shift_model(), cancelled)["shift"]
expect("cancelled: value, error, +0", r["value"] == -9.375 and r["valueError"] == value_error(5, 12.375, 14.5 * ULP)
       and r["entries"][1] == (2, 0.0, True, False, 2.0 ** -51) and math.copysign(1, r["entries"][1][1]) == 1)
fixed = dict(SHIFT_ROW, structural=[(1, 0.5, 2.0 ** -50), (2, -0.25, 2.0 ** -51), (3, 1.5, 0.0), (4, 2.0 ** -48, 2.0 ** -48)])
r = one(shift_model(), fixed)["shift"]
expect("fixed: value and error", r["value"] == -3.375 - 40 * ULP and r["valueError"] == value_error(6, 8.375 + 40 * ULP, 52 * ULP))

# --- theErrorOfTheRightHandSideCoversAnUnderflowAndIsSummedUpward
def shift2(on1, lower, on2=None, upper=4.0, row_error=0.0):
    model = shift_model(xl=(0, lower, -2, 0, 2.5, 0), xu=(10, max(lower, 6), upper, 3, 2.5, 10))
    s = [(1, on1[0], on1[1])] + ([(2, on2[0], on2[1])] if on2 else [])
    return one(model, dict(structural=s, logical=[], value=99.0, rowError=row_error))["shift"]

r = shift2((2.0 ** -600, 0.0), 2.0 ** -600)
expect("underflow: 0 with tiny", r["value"] == 0 and r["valueError"] == TINY)
r = shift2((2.0 ** -540, 0.0), 2.0 ** -530)
expect("subnormal: 2 tiny", r["value"] == -2.0 ** -1070 and r["valueError"] == 2 * TINY)
r = shift2((2.0 ** -600, 0.0), 0.0)
expect("zero factor", r["value"] == 0 and r["valueError"] == 0)
r = shift2((0.0, TINY), 0.5)
expect("tiny*0.5 upward", r["valueError"] == TINY)
r = shift2((0.0, 0.1), 0.3)
expect("0.1*0.3 upward", 0.1 * 0.3 == 0.03 and r["valueError"] == next_up(0.03))
r = shift2((0.0, 0.7), 1.0, (0.0, 0.1), 1.0)
expect("0.7+0.1 upward", 0.7 + 0.1 == 0.7999999999999999 and r["valueError"] == 0.8)
r = shift2((0.0, 1.0), 1.0, row_error=2.0 ** -53)
expect("row error added upward", r["valueError"] == next_up(1.0))
r = shift2((0.7, 0.0), 1.0, (-0.1, 0.0), 1.0)
expect("two magnitudes", r["value"] == -(0.7 - 0.1) and r["valueError"] == next_up(2 * ULP * 0.8))
model = shift_model(xu=(10, 6, 1, 1, 2.5, 10))
r = one(model, dict(structural=[(1, 0.7, 0.0), (2, 0.1, 0.0), (3, 0.1, 0.0)], logical=[], value=99.0, rowError=0.0))["shift"]
mag = 0.9000000000000001
expect("three products", sum_upward(sum_upward(0.7, 0.1), 0.1) == mag and F(3 * ULP) * F(mag) > F(3 * ULP * mag)
       and r["valueError"] == next_up(next_up(3 * ULP * mag)))
r = shift2((1.0, 0.1), 1.0)
expect("both parts", 0.1 + next_up(ULP) == 0.1 + ULP and r["valueError"] == next_up(0.1 + ULP))

# --- theCutOfARowCarriesItsFractionAndItsError
cm = shift_model(xl=(0, 0, -2, 0, 2.5, 0), xu=(10, 6, 0, 3, 2.5, 10))
def cut(structural=(), on_logical=-1.125, row_error=0.0):
    logical = [(0, on_logical)] if on_logical is not None else []
    return one(cm, dict(structural=list(structural), logical=logical, value=99.0, rowError=row_error))["cut"]

on_log = (6, next_up(1.5), False)
plain = cut()
expect("plain", plain["fraction"] == 0.25 and plain["terms"] == [on_log] and plain["valueError"] == value_error(1, 2.25, 0.0))
rounded = cut(on_logical=0.125)
expect("rounded", rounded["fraction"] == 0.75 and value_error(1, 0.25, 0.0) == next_up(2.0 ** -54)
       and next_up(2.0 ** -54) + 2.0 ** -54 == 2.0 ** -53 and rounded["valueError"] == next_up(2.0 ** -53))
reached = cut(on_logical=next_down(0.25))
expect("reached", reached["fraction"] == 0.5 and reached["valueError"] == sum_upward(value_error(1, next_down(0.5), 0.0), 2.0 ** -54))
for entry, value, f0 in [(0.25, -0.5, 0.5), (0.375, -0.75, 0.25), (1.125, -2.25, 0.75), (-0.125, 0.25, 0.25)]:
    c = cut(on_logical=entry)
    expect("exact fraction at %g" % value, c["fraction"] == f0 and c["valueError"] == value_error(1, abs(value), 0.0))
wide = cut(on_logical=0.25, row_error=0.4)
expect("wide", wide is not None and wide["fraction"] == 0.5 and 0.4 <= wide["valueError"] < 0.4 + 1e-12)
expect("0.4 at f0=0.25 is nil", cut(row_error=0.4) is None)
own = plain["valueError"]
last = 0.25 - own
if sum_upward(own, last) > 0.25:
    last = next_down(last)
expect("limit: setup", sum_upward(own, last) == 0.25 and sum_upward(own, next_down(last)) < 0.25)
expect("limit: nil at 0.25", cut(row_error=last) is None)
below = cut(row_error=next_down(last))
expect("limit: kept below", below is not None and below["valueError"] == sum_upward(own, next_down(last)) < 0.25)
own_r = value_error(1, 0.25, 0.0)
last_r = 0.25 - own_r - 2.0 ** -54
while sum_upward(sum_upward(own_r, last_r), 2.0 ** -54) > 0.25:
    last_r = next_down(last_r)
expect("limit rounded: setup", sum_upward(sum_upward(own_r, last_r), 2.0 ** -54) == 0.25 and sum_upward(own_r, last_r) < 0.25)
expect("limit rounded: nil / kept", cut(on_logical=0.125, row_error=last_r) is None and cut(on_logical=0.125, row_error=next_down(last_r)) is not None)
expect("integer on integer: no term", cut([(1, 2.0, 0.0)])["terms"] == [on_log])
c = cut([(3, 2.0, 0.0)])
expect("x3 at upper", c["fraction"] == 0.25 and c["terms"] == [on_log])
expect("with error", cut([(1, 2.0, 2.0 ** -30)])["terms"] == [(1, next_up(2.0 ** -28), False), on_log])
expect("continuous integer coefficient", cut([(2, 2.0, 0.0)])["terms"] == [(2, next_up(2 / 0.75), True), on_log])
expect("no term", cut([(4, -0.5, 0.0)], on_logical=None) is None and cut([(1, 2.0, 0.0), (3, -1.0, 0.0), (4, -0.5, 0.0)], on_logical=None) is None)
c = cut([(1, 2.0, 2.0 ** -30), (4, -0.5, 0.0)], on_logical=None)
expect("one term", c["fraction"] == 0.25 and c["terms"] == [(1, next_up(2.0 ** -28), False)])
G = 1.7976931348623157e308
expect("1e307 ok", len(cut([(2, 1e307, 0.0)], on_logical=-1.375)["terms"]) == 2)
expect("overflows", cut([(2, 1e308, 0.0)], on_logical=-1.375) is None and cut([(2, G / 4, 0.0)], on_logical=-1.375) is None
       and cut([(2, 1.0, 1e308)], on_logical=-1.375) is None)

# --- theRaisedCoefficientCoversTheEntrysRounding: the sweep, checked exactly as well
def gamma_exact(a, f0, is_integer):
    if is_integer:
        f = a - (a.numerator // a.denominator)
        return f / f0 if f <= f0 else (1 - f) / (1 - f0)
    return a / f0 if a >= 0 else -a / (1 - f0)

pairs, meta = [], []
for on_logical, f0 in [(-1.125, 0.25), (-1.25, 0.5), (-1.375, 0.75)]:
    for step in range(-192, 193):
        a = step / 64
        for error in [2.0 ** -30, 2.0 ** -10, 2.0 ** -6, 0.5]:
            pairs.append((cm, dict(structural=[(1, a, error), (2, a, error)], logical=[(0, on_logical)], value=99.0, rowError=0.0), None))
            meta.append((a, error, f0))
short = 0
for (a, error, f0), res in zip(meta, run_rows(pairs)):
    c = res["cut"]
    assert c is not None and c["fraction"] == f0 and len(c["terms"]) == 3
    gi, gc = c["terms"][0][1], c["terms"][1][1]
    for moved in (F(a) - F(error), F(a) + F(error)):
        if gamma_exact(moved, F(f0), True) > F(gi) or gamma_exact(-moved, F(f0), False) > F(gc):
            short += 1
expect("raise sweep: %d rows, exact gamma of the moved entry never above the raised one" % len(meta), short == 0)
def terms(structural):
    return one(cm, dict(structural=structural, logical=[(0, -1.125)], value=99.0, rowError=0.0))["cut"]["terms"]
expect("raise: no error", terms([(2, -0.5, 0.0)]) == [(2, next_up(2.0), True), on_log] and terms([(1, 0.125, 0.0)]) == [(1, next_up(0.5), False), on_log])
expect("raise: 2^-20", terms([(2, -0.5, 2.0 ** -20)]) == [(2, next_up(2 + 2.0 ** -18), True), on_log]
       and terms([(1, 0.125, 2.0 ** -20)]) == [(1, next_up(0.5 + 2.0 ** -18), False), on_log])
expect("raise: rounds away", terms([(1, 0.25, 2.0 ** -60)]) == [(1, next_up(1.0), False), on_log])
expect("raise: zero with error", terms([(2, 0.0, 2.0 ** -20)]) == [(2, next_up(2.0 ** -18), True), on_log])
high = one(cm, dict(structural=[(2, 0.5, 2.0 ** -20)], logical=[(0, -1.375)], value=99.0, rowError=0.0))["cut"]
expect("raise: f0 = 0.75", high["fraction"] == 0.75 and high["terms"][0][1] == next_up(2 + 2.0 ** -18))

print("%d of %d reproduced" % (sum(1 for _, ok in checks if ok), len(checks)))
