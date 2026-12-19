"""Exact check of the output of settle.swift: reads lines on stdin, verifies with Fraction.

For every case: each input term is kept in order or dropped; a kept coefficient is the input
or the computed floor and never below the input; a dropped term has a finite range; `dropped`
is at least the exact sum of gamma*range over the dropped terms; for a cut handed out, the
relaxation is at least the exact valueError / min(f0, 1 - f0) + that sum, and below 1 (so the
code's right-hand side 1 - relaxation is not above the exact one). Also measures the largest
spread largest/smallest of the terms that stay, exactly.
"""
import struct
import sys
from fractions import Fraction as F

TF = 2 / 1e6


def d(bits):
    return struct.unpack("<d", struct.pack("<Q", int(bits)))[0]


def fx(x):
    return F(x)


bad = []
counts = {"ok": 0, "notFinite": 0, "trivial": 0}
n_cases = 0
n_dropped = n_raised = n_kept = 0
worst_spread = F(0)
worst_slack = None  # smallest (relaxation - exact) / exact over cases with something to relax
for line in sys.stdin:
    n_cases += 1
    head, ins, outs = line.split("|")
    c, f0b, veb, st, drb, rlb = head.split()
    f0, ve, status, dropped, relax = d(f0b), d(veb), int(st), d(drb), d(rlb)
    terms = [tuple(d(v) for v in t.split(",")) for t in ins.split()]
    kept = [(int(t.split(",")[0]), d(t.split(",")[1])) for t in outs.split()]
    largest = max(g for g, _, _ in terms)
    floor = TF * largest
    ki = 0
    exact_drop = F(0)
    for j, (g, R, dist) in enumerate(terms):
        if ki < len(kept) and kept[ki][0] == j:
            go = kept[ki][1]
            ki += 1
            n_kept += 1
            if go < g:
                bad.append((c, "kept coefficient below its gamma", j, g.hex(), go.hex()))
            if go != g:
                n_raised += 1
                if not (go == floor and g < floor):
                    bad.append((c, "changed coefficient not the floor", j, g.hex(), go.hex()))
            elif g < floor:
                bad.append((c, "kept below the floor", j, g.hex()))
        else:
            n_dropped += 1
            if not (R == R and abs(R) != float("inf")):
                bad.append((c, "dropped with a range that is not finite", j, R))
                continue
            if g >= floor:
                bad.append((c, "dropped at or above the floor", j))
            exact_drop += fx(g) * fx(R)
    if ki != len(kept):
        bad.append((c, "terms out of order or invented"))
    if len(kept) == 0:
        bad.append((c, "no term left"))
    if dropped == dropped and abs(dropped) != float("inf"):
        if fx(dropped) < exact_drop:
            bad.append((c, "dropped below the exact sum", dropped.hex(), float(exact_drop)))
        if dropped < 0:
            bad.append((c, "dropped below 0"))
    elif status == 0:
        bad.append((c, "handed out with dropped not finite"))
    name = {0: "ok", 1: "notFinite", 2: "trivial"}[status]
    counts[name] += 1
    if status == 0:
        M_exact = min(fx(f0), 1 - fx(f0))
        exact_relax = fx(ve) / M_exact + exact_drop
        if not (relax < 1):
            bad.append((c, "handed out with relaxation >= 1 or NaN", relax))
        elif fx(relax) < exact_relax:
            bad.append((c, "relaxation below the exact one: rhs above the exact rhs", relax.hex(), float(exact_relax)))
        if exact_relax > 0:
            s = (fx(relax) - exact_relax) / exact_relax
            if worst_slack is None or s < worst_slack:
                worst_slack = s
        gs = [g for _, g in kept]
        sp = fx(max(gs)) / fx(min(gs))
        if sp > worst_spread:
            worst_spread = sp
    else:
        # A refusal must be justified: notFinite only for dropped not finite; trivial only for relaxation >= 1.
        if status == 1 and (dropped == dropped and abs(dropped) != float("inf")):
            bad.append((c, "notFinite with a finite dropped"))
        if status == 2 and relax < 1:
            bad.append((c, "trivial with relaxation below 1"))

print("cases", n_cases, counts, "kept", n_kept, "raised", n_raised, "dropped", n_dropped)
print("violations", len(bad))
for b in bad[:20]:
    print("  ", b)
print("largest spread of a cut handed out:", float(worst_spread), "above 5e5:", worst_spread > 500000,
      "by", float(worst_spread / 500000 - 1) if worst_spread > 500000 else 0)
print("smallest relative excess of the relaxation over the exact one:", None if worst_slack is None else float(worst_slack))
