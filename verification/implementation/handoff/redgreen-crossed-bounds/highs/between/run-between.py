#!/usr/bin/env python3 -I
"""The cases between: a row with one column that asks for a value outside its column's bounds.

2026-12-14, on the owner's word ("Yes, make the same pick as HiGHS there too"). Each model
is written here, run through HiGHS (`--presolve on` and `off`) with a solution file, and
listed with the gap in exact arithmetic on the doubles of the model: in the column's units
(the row's value minus the bound) and in the row's units (the row's bound minus the
coefficient times the column's bound).

Usage: python3 -I run-between.py <folder for the models> [path of highs]
Writes <folder>/*.lp, <folder>/table.tsv and prints a summary.
"""
import os
import subprocess
import sys
from fractions import Fraction as F

HIGHS = sys.argv[2] if len(sys.argv) > 2 else "/opt/homebrew/bin/highs"
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

COEFFICIENTS = [1e-3, 0.5, 1.0, 2.0, 1e3, 1e6]
GAPS = [1e-9, 5e-8, 9e-8, 1.2e-7, 2e-7, 1e-6]  # asked for, in the column's units
BOUNDS = [1.0, 1e4]


def r(x):
    return repr(float(x))


def model(family, a, u, g):
    """The text of the model, and (coefficient, row bound, column bound, side) for the exact gap."""
    d = a * g
    if family == "ge_upper":  # a z >= a u + d against z <= u
        rhs = a * u + d
        rows = f" r1: {r(a)} z >= {r(rhs)}\n r2: z + w >= 0\n"
        bounds = f" 0 <= z <= {r(u)}\n w >= 0\n"
        return rows, bounds, (a, rhs, u, "above")
    if family == "le_lower":  # a z <= a u - d against z >= u
        rhs = a * u - d
        rows = f" r1: {r(a)} z <= {r(rhs)}\n r2: z + w >= 0\n"
        bounds = f" {r(u)} <= z <= {r(u + 1)}\n w >= 0\n"
        return rows, bounds, (a, rhs, u, "below")
    if family == "eq_upper":  # a z = a u + d against z <= u
        rhs = a * u + d
        rows = f" r1: {r(a)} z = {r(rhs)}\n r2: z + w >= 0\n"
        bounds = f" 0 <= z <= {r(u)}\n w >= 0\n"
        return rows, bounds, (a, rhs, u, "above")
    if family == "neg_upper":  # -a z <= -(a u + d) against z <= u
        rhs = -(a * u + d)
        rows = f" r1: {r(-a)} z <= {r(rhs)}\n r2: z + w >= 0\n"
        bounds = f" 0 <= z <= {r(u)}\n w >= 0\n"
        return rows, bounds, (-a, rhs, u, "above")
    if family == "fixed_in_model":  # a z >= a u + d against z = u given as bounds
        rhs = a * u + d
        rows = f" r1: {r(a)} z >= {r(rhs)}\n r2: z + w >= 0\n"
        bounds = f" z = {r(u)}\n w >= 0\n"
        return rows, bounds, (a, rhs, u, "above")
    if family == "after_equation":  # z = u by a row, then a z >= a u + d
        rhs = a * u + d
        rows = f" r0: z = {r(u)}\n r1: {r(a)} z >= {r(rhs)}\n r2: z + w >= 0\n"
        bounds = " z >= 0\n w >= 0\n"
        return rows, bounds, (a, rhs, u, "above")
    if family == "after_inequality":  # z <= u by a row, then a z >= a u + d
        rhs = a * u + d
        rows = f" r0: z <= {r(u)}\n r1: {r(a)} z >= {r(rhs)}\n r2: z + w >= 0\n"
        bounds = " z >= 0\n w >= 0\n"
        return rows, bounds, (a, rhs, u, "above")
    raise ValueError(family)


FAMILIES = ["ge_upper", "le_lower", "eq_upper", "neg_upper", "fixed_in_model", "after_equation", "after_inequality"]


def run(path, presolve):
    solution = path + f".{presolve}.sol"
    if os.path.exists(solution):
        os.remove(solution)
    out = subprocess.run(
        [HIGHS, "--presolve", presolve, "--solution_file", solution, path],
        capture_output=True, text=True, cwd=OUT).stdout
    status = "?"
    where = "engine"
    for line in out.splitlines():
        if line.startswith("Model status"):
            status = line.split(":", 1)[1].strip()
        if "detected on presolve" in line:
            where = "presolve"
    z = ""
    if os.path.exists(solution):
        with open(solution) as f:
            for line in f:
                if line.startswith("z "):
                    z = line.split()[1]
                    break
        os.remove(solution)
    return status, z, where


rows_out = []
for family in FAMILIES:
    for u in BOUNDS:
        for a in COEFFICIENTS:
            for g in GAPS:
                rows, bounds, (coefficient, rhs, bound, side) = model(family, a, u, g)
                name = f"{family}_u{u:g}_a{a:g}_g{g:g}"
                path = os.path.join(OUT, name + ".lp")
                with open(path, "w") as f:
                    f.write("Minimize\n obj: z\nSubject To\n" + rows + "Bounds\n" + bounds + "End\n")
                # Exact, on the doubles of the model.
                value = F(rhs) / F(coefficient)
                column_gap = value - F(bound) if side == "above" else F(bound) - value
                row_gap = abs(F(rhs) - F(coefficient) * F(bound))
                # What a division in doubles gives.
                quotient = rhs / coefficient
                double_gap = quotient - bound if side == "above" else bound - quotient
                on, z_on, where = run(path, "on")
                off, z_off, _ = run(path, "off")
                rows_out.append((family, u, a, g, float(column_gap), double_gap, float(row_gap), on, z_on, off, z_off,
                                 where, r(coefficient), r(rhs), r(bound), side))

with open(os.path.join(OUT, "table.tsv"), "w") as f:
    f.write("family\tbound\tcoefficient\tgap asked\tgap, column units (exact)\tgap, column units (doubles)\t"
            "gap, row units (exact)\tpresolve on\tz\tpresolve off\tz\tverdict with presolve comes from\t"
            "coefficient\trow bound\tcolumn bound\tside\n")
    for row in rows_out:
        f.write("\t".join(str(x) for x in row) + "\n")

TOL = 1e-7
print(f"{len(rows_out)} models, each with and without HiGHS's presolve")
for family in FAMILIES:
    mine = [x for x in rows_out if x[0] == family]
    for label, index in (("presolve on", 7), ("presolve off", 9)):
        by_column = sum(1 for x in mine if (x[index] == "Infeasible") == (x[5] > TOL))
        by_row = sum(1 for x in mine if (x[index] == "Infeasible") == (x[6] > TOL))
        infeasible = sum(1 for x in mine if x[index] == "Infeasible")
        if index == 7:
            by_presolve = sum(1 for x in mine if x[7] == "Infeasible" and x[11] == "presolve")
            agree = sum(1 for x in mine if (x[7] == "Infeasible" and x[11] == "presolve") == (x[5] > TOL))
            print(f"  {family:17s} presolve itself: infeasible {by_presolve:3d} of {len(mine)};"
                  f" as 'gap in column units > 1e-7' {agree:3d}")
        other = sorted({x[index] for x in mine} - {"Infeasible", "Optimal"})
        print(f"  {family:17s} {label:12s}: infeasible {infeasible:3d} of {len(mine)};"
              f" as 'gap in column units > 1e-7' {by_column:3d}; as 'gap in row units > 1e-7' {by_row:3d}"
              + (f"; other statuses {other}" if other else ""))
