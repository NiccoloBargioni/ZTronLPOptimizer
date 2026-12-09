# Mutation run for STB-03.1 (2026-12-06): each mutant of DualBound.swift must be killed by
# `swift test --filter DualBoundTests`. The source is restored whatever happens.
# Run from anywhere: python3 -I verification/implementation/handoff/redgreen-stb03/stb03.1-mutants.py
# Arguments, if any, name the mutants to run (the table is then not rewritten).
import io, os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(HERE))))
SRC = os.path.join(ROOT, "Sources/ZTronLPCore/Model/DualBound.swift")
OUT = os.path.join(HERE, "stb03.1-mutants.tsv")
ROW = "            let bound = multiplier > 0 ? rl[i] : ru[i]\n"
COLUMN = "            let bound = reducedCost > 0 ? xl[j] : xu[j]\n"
GUARD = "            guard bound.isFinite else { return nil }\n"
MUTANTS = [
    ("M1", "a row's multiplier leans on the other bound",
     "multiplier > 0 ? rl[i] : ru[i]", "multiplier > 0 ? ru[i] : rl[i]"),
    ("M2", "a reduced cost leans on the other bound",
     "reducedCost > 0 ? xl[j] : xu[j]", "reducedCost > 0 ? xu[j] : xl[j]"),
    ("M3", "the constant left out",
     "total.add(c0)", "total.add(0)"),
    ("M4", "d = c + Aᵀy",
     "d.add(-a.values[p], times: y[Int(a.rowIndex[p])])", "d.add(a.values[p], times: y[Int(a.rowIndex[p])])"),
    ("M5", "the additions not compensated",
     "lost += Swift.abs(sum) >= Swift.abs(x) ? (sum - total) + x : (x - total) + sum", "lost += 0"),
    ("M6", "Neumaier's branch taken the wrong way",
     "Swift.abs(sum) >= Swift.abs(x) ? (sum - total) + x", "Swift.abs(sum) < Swift.abs(x) ? (sum - total) + x"),
    ("M7", "the branch on the values, not on their magnitudes",
     "Swift.abs(sum) >= Swift.abs(x) ? (sum - total) + x", "sum >= x ? (sum - total) + x"),
    ("M8", "what a product rounds away is dropped (the row as first worded)",
     "lost += (-product).addingProduct(a, b)", "lost += 0"),
    ("M9", "the low part of a reduced cost does not meet its bound",
     "            total.add(d.lost, times: bound)\n", ""),
    ("M10", "the high part of a reduced cost does not meet its bound",
     "            total.add(d.sum, times: bound)\n", ""),
    ("M11", "a reduced cost's sign read from its high part alone",
     "let reducedCost = d.value", "let reducedCost = d.sum"),
    ("M12", "the value of a sum without what it lost",
     "var value: Double { sum + lost }", "var value: Double { sum }"),
    ("M13", "a row's product rounded",
     "total.add(multiplier, times: bound)", "total.add(multiplier * bound)"),
    ("M14", "a column's product rounded",
     "total.add(d.sum, times: bound)", "total.add(d.sum * bound)"),
    ("M15", "a y that is too long is accepted",
     "guard y.count == m else { return nil }", "guard y.count >= m else { return nil }"),
    ("M16", "a row's missing bound is passed over",
     ROW + GUARD, ROW + "            guard bound.isFinite else { continue }\n"),
    ("M17", "a column's missing bound is passed over",
     COLUMN + GUARD, COLUMN + "            guard bound.isFinite else { continue }\n"),
    ("M18", "a sum that is not finite is returned",
     "        let bound = total.value\n        guard bound.isFinite else { return nil }\n", "        let bound = total.value\n"),
    ("M19", "a row's zero multiplier reads its bound",
     "            if multiplier == 0 { continue }\n", ""),
    ("M20", "a zero reduced cost reads its bound",
     "            if reducedCost == 0 { continue }\n", ""),
    ("M21", "the cost left out of the reduced cost",
     "d.add(c[j])", "d.add(0)"),
    ("M22", "the rows' terms left out",
     "total.add(multiplier, times: bound)", "total.add(0, times: bound)"),
    ("M23", "something reported as dropped",
     "return (bound, 0)", "return (bound, 1)"),
]
original = io.open(SRC, encoding="utf-8").read()
chosen = [m for m in MUTANTS if not sys.argv[1:] or m[0] in sys.argv[1:]]
rows = []
try:
    for name, what, old, new in chosen:
        assert original.count(old) == 1, (name, original.count(old))
        io.open(SRC, "w", encoding="utf-8").write(original.replace(old, new))
        run = subprocess.run(["swift", "test", "--filter", "DualBoundTests"], cwd=ROOT, capture_output=True, text=True)
        text = run.stdout + run.stderr
        built = "error:" not in text
        failed = sorted(set(re.findall(r"✘ Test (\w+)\(\) failed", text)))
        verdict = "not built" if not built else ("killed" if run.returncode != 0 and failed else "SURVIVED")
        rows.append((name, verdict, what, old.strip().replace("\n", " ⏎ "), new.strip().replace("\n", " ⏎ ") or "(removed)", " ".join(failed)))
        print(name, verdict, " ".join(failed), flush=True)
finally:
    io.open(SRC, "w", encoding="utf-8").write(original)
if not sys.argv[1:]:
    with io.open(OUT, "w", encoding="utf-8") as f:
        f.write("mutant\tverdict\twhat\tcode\tmutated to\ttests that failed\n")
        for row in rows:
            f.write("\t".join(row) + "\n")
    print("restored; written", OUT)
else:
    print("restored")
