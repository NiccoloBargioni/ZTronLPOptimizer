# Review probe helpers: drive the Swift harness (the real Tableau.row / shifted / gomoryRow code with an
# injected inverse row) and check its output in exact rational arithmetic.
import math
import os
import struct
import subprocess
from fractions import Fraction as F

HERE = os.path.dirname(os.path.abspath(__file__))
HARNESS = os.path.join(HERE, "swift", "harness")
INF = float("inf")
ULP = 2.0 ** -52
TINY = 5e-324
BASIC, AT_LOWER, AT_UPPER, FREE, FIXED = 0, 1, 2, 3, 4


def d2b(x):
    return struct.unpack("<Q", struct.pack("<d", float(x)))[0]


def b2d(b):
    return struct.unpack("<d", struct.pack("<Q", int(b)))[0]


def next_up(x):
    return math.nextafter(x, INF)


def next_down(x):
    return math.nextafter(x, -INF)


def fma(x, y, z):
    """x*y + z rounded once (exact rational, then to nearest even)."""
    return float(F(x) * F(y) + F(z))


def encode(case):
    m, n = case["m"], case["n"]
    out = [str(m), str(n)]
    for key in ("xl", "xu", "rl", "ru"):
        out += [str(d2b(v)) for v in case[key]]
    out += [str(int(v)) for v in case["integer"]]
    out += [str(int(v)) for v in case["status"]]
    out += [str(d2b(v)) for v in case["x"]]
    for row in case["A"]:
        out += [str(d2b(v)) for v in row]
    for row in case["rho"]:
        out += [str(d2b(v)) for v in row]
    out.append(str(case["j"]))
    return " ".join(out)


def run(cases):
    text = "\n".join(encode(c) for c in cases) + "\n"
    res = subprocess.run([HARNESS], input=text, capture_output=True, text=True, check=True)
    results, cur = [], None
    for line in res.stdout.splitlines():
        p = line.split()
        if p[0] == "CASE":
            cur = {"rowError": None, "row": None, "shift": None, "cut": None, "throw": None}
            results.append(cur)
        elif p[0] == "ROWERROR":
            cur["rowError"] = b2d(p[1])
        elif p[0] == "ROW":
            if p[1] == "nil":
                cur["row"] = None
            else:
                cur["row"] = {"structural": [], "logical": [], "value": b2d(p[3]), "rowError": b2d(p[4])}
        elif p[0] == "S":
            cur["row"]["structural"].append((int(p[1]), b2d(p[2]), b2d(p[3])))
        elif p[0] == "L":
            cur["row"]["logical"].append((int(p[1]), b2d(p[2])))
        elif p[0] == "SHIFT":
            if p[1] == "nil":
                cur["shift"] = None
            else:
                cur["shift"] = {"entries": [], "value": b2d(p[2]), "valueError": b2d(p[3])}
        elif p[0] == "E":
            cur["shift"]["entries"].append(
                {"column": int(p[1]), "coefficient": b2d(p[2]), "atUpper": p[3] == "1", "isInteger": p[4] == "1",
                 "error": b2d(p[5])})
        elif p[0] == "CUT":
            if p[1] == "nil":
                cur["cut"] = None
            else:
                cur["cut"] = {"terms": [], "fraction": b2d(p[2]), "valueError": b2d(p[3])}
        elif p[0] == "T":
            cur["cut"]["terms"].append((int(p[1]), b2d(p[2]), p[3] == "1"))
        elif p[0] == "THROW":
            cur["throw"] = line
    assert len(results) == len(cases), (len(results), len(cases), res.stdout[-500:], res.stderr[-500:])
    return results


def activity(case, x):
    """Exact row activities A*x for a point given as Fractions."""
    return [sum(F(case["A"][i][j]) * x[j] for j in range(case["n"])) for i in range(case["m"])]


def cut_left_side(case, cut, x):
    """Exact sum of gamma_j * t_j(x) for a point given as Fractions (structural part; s = A*x exactly)."""
    n = case["n"]
    s = activity(case, x)
    lower = [F(v) if math.isfinite(v) else None for v in case["xl"] + case["rl"]]
    upper = [F(v) if math.isfinite(v) else None for v in case["xu"] + case["ru"]]
    point = list(x) + s
    total = F(0)
    for column, gamma, at_upper in cut["terms"]:
        t = upper[column] - point[column] if at_upper else point[column] - lower[column]
        assert t >= 0, ("t < 0: the point is outside the bounds", column, t)
        total += F(gamma) * t
    return total


def cut_right_side(cut, formula_rounding=8 * ULP):
    """Exact 1 - valueError / min(f0, 1 - f0) - formulaRounding."""
    f0 = F(cut["fraction"])
    room = min(f0, 1 - f0)
    return 1 - F(cut["valueError"]) / room - F(formula_rounding)
