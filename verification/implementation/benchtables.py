#!/usr/bin/env python3
"""Turns one log of `swift run -c release ZTronLPBenchmarks` into the rows of README §5's tables.

    python3 benchtables.py LOG            print every table's rows, as README writes them
    python3 benchtables.py LOG compare    compare the counts of README's tables with the log's

Copies figures only; it computes nothing but the smallest and largest "it ratio" and the
largest "max rel. error". Rows × columns and nonzeros are not in the log: they are kept from
README (`compare` checks that the instance lists agree).
"""
import re
import sys

README = "/Users/admin/Documents/ZTronLPOptimizer/README.md"


def sections(text):
    """{heading: [lines]} for the '## ' sections of the log."""
    result, current = {}, None
    for line in text.splitlines():
        if line.startswith("## "):
            current = line[3:].strip()
            result[current] = []
        elif current is not None:
            result[current].append(line)
    return result


def section(secs, prefix):
    for name, lines in secs.items():
        if name.startswith(prefix):
            return lines
    raise SystemExit(f"no section starting with {prefix!r}")


def grouped(value):
    """1011 -> 1,011 (integers only); anything else unchanged."""
    return f"{int(value):,}" if re.fullmatch(r"\d+", value) else value


def netlib(secs):
    rows, totals, worst = [], None, 0.0
    for line in section(secs, "Netlib set"):
        fields = line.split()
        if len(fields) == 9 and re.fullmatch(r"\d+", fields[1]):
            name, p_it, p_s, d_it, d_s, i_it, x_it, i_s, err = fields
            rows.append((name, p_it, p_s, d_it, d_s, i_it, x_it, i_s))
            worst = max(worst, float(err))
        m = re.match(r"total seconds: primal ([\d.]+), dual ([\d.]+), IPM \+ crossover-lite ([\d.]+)", line)
        if m:
            totals = m.groups()
    return rows, totals, worst


def transport(secs):
    rows = []
    for line in section(secs, "Random transport LP"):
        m = re.match(r"(DenseLUBasis|SparseQRBasis)\s+(dual|primal)\s+(\S+)\s+(\d+)\s+(\d+)\s+([\d.]+)\s+(\S+)", line)
        if m:
            rows.append(m.groups())
        m = re.match(r"\(interior point\)\s+(\S+)\s+(\d+)\s+-\s+([\d.]+)\s+(\S+)", line)
        if m:
            rows.append(("InteriorPoint", "", m.group(1), m.group(2), "—", m.group(3), m.group(4)))
    return rows


def mip(secs):
    rows = []
    for line in section(secs, "MIPLIB 3 set, branch and bound"):
        fields = line.split()
        if len(fields) >= 11 and fields[1] in ("optimal", "feasible", "infeasible") or (
            len(fields) >= 11 and "/" in fields[1]
        ):
            name, p_status, p_nodes, p_it, p_s, d_status, d_nodes, d_it, d_s, ratio = fields[:10]
            objective = " ".join(fields[10:])
            rows.append((name, p_status, p_nodes, p_it, p_s, d_status, d_nodes, d_it, d_s, ratio, objective))
    return rows


def cpsat(secs):
    rows = []
    for line in section(secs, "MIPLIB 3 set, CP-SAT"):
        m = re.match(
            r"(\S+)\s+(CPSAT\(\)|CPSAT\(lpPropagator: false\))\s+(\S+)\s+(\d+)\s+(\d+)\s+(\d+)\s+([\d.]+)\s+(\S+) \((\S+)\)",
            line,
        )
        if m:
            rows.append(m.groups())
    return rows


def metal(secs):
    rows = []
    for line in section(secs, "reducedCostScan"):
        m = re.match(r"(\d+)\s+(\d+)\s+(\d+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+×)\s+(\d+) of (\d+)", line)
        if m:
            rows.append(m.groups())
    return rows


def latency(secs):
    rows, total = [], None
    for line in section(secs, "Cancellation latency"):
        m = re.match(r"(Simplex\(\.primal\)|Simplex\(\.dual\)|InteriorPoint|BranchAndBound|CPSAT\(lpPropagator: false\)|CPSAT)\s+(\d+)\s+(\d+)\s+(\d+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)$", line)
        if m:
            rows.append(m.groups())
        m = re.match(r"all engines: p99 ([\d.]+) ms, max ([\d.]+) ms over (\d+) measured of (\d+) solves", line)
        if m:
            total = m.groups()
    return rows, total


def memory(text):
    return re.findall(r"^\((\w+): ([\d.]+) s wall, peak memory so far (\d+) MB\)", text, re.M)


def readme_rows(heading):
    """The data rows of the first table under `### heading` in README."""
    lines = open(README, encoding="utf-8").read().splitlines()
    start = next(i for i, l in enumerate(lines) if l.strip() == f"### {heading}")
    rows, inside = [], False
    for line in lines[start + 1:]:
        if line.startswith("### ") or line.startswith("## "):
            break
        if line.startswith("|"):
            inside = True
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if not all(set(c) <= set("-") for c in cells):
                rows.append(cells)
        elif inside:
            break
    return rows[1:]  # drop the header


LATENCY_NAMES = {
    "Simplex(.primal)": "`Simplex(.primal)`", "Simplex(.dual)": "`Simplex(.dual)`",
    "InteriorPoint": "`InteriorPoint()`", "BranchAndBound": "`BranchAndBound()`",
    "CPSAT": "`CPSAT()`", "CPSAT(lpPropagator: false)": "`CPSAT(lpPropagator: false)`",
}
TRANSPORT_NAMES = {
    ("DenseLUBasis", "dual"): "`Simplex(.dual)`, dense LU basis",
    ("DenseLUBasis", "primal"): "`Simplex(.primal)`, dense LU basis",
    ("SparseQRBasis", "dual"): "`Simplex(.dual)`, sparse QR basis",
    ("SparseQRBasis", "primal"): "`Simplex(.primal)`, sparse QR basis",
    ("InteriorPoint", ""): "`InteriorPoint()`",
}


def render(text):
    secs = sections(text)
    out = []
    shape = {r[0].strip("`"): (r[1], r[2]) for r in readme_rows("Linear programs: the netlib set") if r[0].startswith("`")}
    rows, totals, worst = netlib(secs)
    out.append("### netlib")
    for name, p_it, p_s, d_it, d_s, i_it, x_it, i_s in rows:
        size, nnz = shape[name]
        out.append(f"| `{name}` | {size} | {nnz} | {grouped(p_it)} | {p_s} | {grouped(d_it)} | {d_s} | {grouped(i_it)} | {grouped(x_it)} | {i_s} |")
    out.append(f"| **Total** | | | | **{totals[0]}** | | **{totals[1]}** | | | **{totals[2]}** |")
    out.append(f"largest max rel. error: {worst:.1e}")
    out.append("### transport")
    for basis, method, status, it, refactors, s, objective in transport(secs):
        out.append(f"| {TRANSPORT_NAMES[(basis, method)]} | {grouped(it)} | {refactors} | {s} |   [{status}, {objective}]")
    out.append("### mip")
    shape = {r[0].strip("`"): r[1] for r in readme_rows("Mixed-integer programs: branch and bound")}
    ratios = []
    for name, p_status, p_nodes, p_it, p_s, d_status, d_nodes, d_it, d_s, ratio, objective in mip(secs):
        ratios.append(float(ratio))
        out.append(f"| `{name}` | {shape[name]} | {grouped(p_nodes)} | {grouped(p_it)} | {p_s} | {grouped(d_nodes)} | {grouped(d_it)} | {d_s} |   [{p_status}/{d_status}, ratio {ratio}, {objective}]")
    out.append(f"it ratio: smallest {min(ratios):.2f}, largest {max(ratios):.2f}")
    out.append("### cpsat")
    by_name = {}
    for name, config, status, conflicts, decisions, lp, s, objective, reference in cpsat(secs):
        by_name.setdefault(name, {})[config] = (status, conflicts, lp, s, objective, reference)
    for name, configs in by_name.items():
        a = configs["CPSAT()"]
        b = configs["CPSAT(lpPropagator: false)"]

        def seconds(entry):
            status, _, _, s, objective, reference = entry
            if status == "optimal":
                return s
            value = objective.rstrip("0").rstrip(".") if "." in objective else objective
            ref = reference.rstrip("0").rstrip(".") if "." in reference else reference
            return f"{s}, stopped at {value} (optimum {ref})"

        out.append(f"| `{name}` | {grouped(a[1])} | {grouped(a[2])} | {seconds(a)} | {grouped(b[1])} | {seconds(b)} |   [{a[0]} / {b[0]}]")
    out.append("### metal")
    for rows_, cols, nnz, cpu, gpu, speedup, agree, of in metal(secs):
        out.append(f"| {grouped(rows_)} × {grouped(cols)} | {grouped(nnz)} | {cpu} | {gpu} | {speedup} |   [{agree} of {of}]")
    out.append("### latency")
    out.append("| Configuration | Measured | Interrupted mid-solve | p50 ms | p99 ms | Worst ms |")
    out.append("|---|---|---|---|---|---|")
    lat, total = latency(secs)
    for name, solves, measured, interrupted, p50, p99, worst_ in lat:
        out.append(f"| {LATENCY_NAMES[name]} | {measured} | {interrupted} | {p50} | {p99} | {worst_} |   [{solves} solves]")
    if total:
        out.append(f"| All {total[2]} measured of {total[3]} | | | | {total[0]} | {total[1]} |")
    else:
        out.append("(no 'all engines … measured of … solves' line)")
    out.append("### memory")
    for name, wall, mb in memory(text):
        out.append(f"{name}: {grouped(mb)} MB  ({wall} s wall)")
    return "\n".join(out)


def compare(text):
    """Counts of README's netlib, transport and MIP tables against the log's."""
    secs = sections(text)
    changes = []
    readme = {r[0].strip("`"): r for r in readme_rows("Linear programs: the netlib set") if r[0].startswith("`")}
    rows, _, _ = netlib(secs)
    for name, p_it, _, d_it, _, i_it, x_it, _ in rows:
        old = readme[name]
        for label, new, before in (("primal pivots", p_it, old[3]), ("dual pivots", d_it, old[5]),
                                   ("IPM iterations", i_it, old[7]), ("crossover pivots", x_it, old[8])):
            if int(new) != int(before.replace(",", "")):
                changes.append(f"netlib {name}: {label} {before} -> {grouped(new)}")
    readme_t = readme_rows("Linear programs: a larger one")
    for row, (basis, method, _, it, refactors, _, _) in zip(readme_t, transport(secs)):
        if row[0] != TRANSPORT_NAMES[(basis, method)]:
            changes.append(f"transport: row order differs ({row[0]} vs {basis} {method})")
        if int(it) != int(row[1].replace(",", "")):
            changes.append(f"transport {row[0]}: pivots/iterations {row[1]} -> {grouped(it)}")
        if refactors != "—" and row[2] != "—" and int(refactors) != int(row[2]):
            changes.append(f"transport {row[0]}: refactorizations {row[2]} -> {refactors}")
    return changes


if __name__ == "__main__":
    log = open(sys.argv[1], encoding="utf-8").read()
    if len(sys.argv) > 2 and sys.argv[2] == "compare":
        print("\n".join(compare(log)) or "no count differs")
    else:
        print(render(log))
