# Mutation run after the review of STB-03.1 (2026-12-06): each mutant of DualBound.swift, as it
# is after the review's fixes, against `swift test --filter DualBoundTests`. The mutants of
# stb03.1-mutants.py, restated on the code as it is now, and the ones the review and its fixes
# add (R1 to R11), the ones of the second review (R12 to R17), and four changes that the
# reviews hold to make no difference (E1 to E4: SURVIVED confirms the claim). The source is
# restored whatever happens.
# Run from anywhere: python3 -I verification/implementation/handoff/redgreen-stb03/stb03.1-review-mutants.py
# Arguments, if any, name the mutants to run (the table is then not rewritten).
import io, os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(HERE))))
SRC = os.path.join(ROOT, "Sources/ZTronLPCore/Model/DualBound.swift")
OUT = os.path.join(HERE, "stb03.1-review-mutants.tsv")
ROW = "            let bound = multiplier > 0 ? rl[i] : ru[i]\n"
COLUMN = "            let bound = reducedCost > 0 ? xl[j] : xu[j]\n"
GUARD = "            guard bound.isFinite else { return nil }\n"
DOUBT = "            if d.slack > 0 && !(Swift.abs(reducedCost) > d.slack) {\n"
BOTH = "                guard xl[j].isFinite && xu[j].isFinite else { return nil }\n"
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
     "carry(Swift.abs(sum) >= Swift.abs(x) ? (sum - total) + x : (x - total) + sum)", "carry(0)"),
    ("M6", "Neumaier's branch taken the wrong way",
     "Swift.abs(sum) >= Swift.abs(x) ? (sum - total) + x", "Swift.abs(sum) < Swift.abs(x) ? (sum - total) + x"),
    ("M7", "the branch on the values, not on their magnitudes",
     "Swift.abs(sum) >= Swift.abs(x) ? (sum - total) + x", "sum >= x ? (sum - total) + x"),
    ("M8", "what a product rounds away is dropped (the row as first worded)",
     "carry((-product).addingProduct(a, b))", "carry(0)"),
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
    ("R1", "review 1: a reduced cost within what it may be off by is taken as it reads (the code before the fix)",
     DOUBT + "                // It may lean either way, or not at all.\n" + BOTH + "            }\n", ""),
    ("R2", "review 1: what the low part rounds away is not kept",
     "        if rounded > 0 { widen(by: rounded) }\n", ""),
    ("R3", "review 1: one bound is enough for a reduced cost that may lean either way",
     "guard xl[j].isFinite && xu[j].isFinite else { return nil }", "guard xl[j].isFinite || xu[j].isFinite else { return nil }"),
    ("R4", "review 1: a zero with nothing rounded away needs both bounds",
     "if d.slack > 0 && !(Swift.abs(reducedCost) > d.slack) {", "if !(Swift.abs(reducedCost) > d.slack) {"),
    ("R5", "review 1: any reduced cost with something rounded away needs both bounds",
     "if d.slack > 0 && !(Swift.abs(reducedCost) > d.slack) {", "if d.slack > 0 {"),
    ("R6", "review 8: only two parts that are both zero are a zero",
     "            if reducedCost == 0 { continue }\n", "            if d.sum == 0 && d.lost == 0 { continue }\n"),
    ("R7", "review 9: the low part's product rounded",
     "total.add(d.lost, times: bound)", "total.add(d.lost * bound)"),
    ("R8", "a product too small for its rounding is taken as exact",
     "            widen(by: Double.leastNonzeroMagnitude)\n", ""),
    ("R9", "a product with a factor of zero is taken as rounded",
     "if Swift.abs(product) < Self.exactProductFloor && a != 0 && b != 0 {", "if Swift.abs(product) < Self.exactProductFloor {"),
    ("R10", "only a product that is no normal double is taken as rounded",
     "static let exactProductFloor = 0x1p-968", "static let exactProductFloor = 0x1p-1022"),
    ("R11", "what may be off is added to the nearest double, not upwards",
     "slack = (slack + amount).nextUp", "slack = slack + amount"),
    ("R12", "second review 1: only what the error loses is kept, not what the low part loses",
     "let rounded = Swift.abs((lost - (kept - shadow)) + (error - shadow))", "let rounded = Swift.abs(error - shadow)"),
    ("R13", "second review 1: the rounding of the low part read as if the low part were the larger",
     "        let shadow = kept - lost\n        let rounded = Swift.abs((lost - (kept - shadow)) + (error - shadow))",
     "        let rounded = Swift.abs((lost - kept) + error)"),
    ("R14", "second review 2: what a product's rounding loses in the low part is not kept",
     "carry((-product).addingProduct(a, b))", "lost += (-product).addingProduct(a, b)"),
    ("R15", "second review 3: what may be off is the largest loss, not their sum",
     "slack = (slack + amount).nextUp", "slack = Swift.max(slack, amount).nextUp"),
    ("R16", "second review 7: the floor one power of two higher",
     "static let exactProductFloor = 0x1p-968", "static let exactProductFloor = 0x1p-967"),
    ("R17", "second review 7: every product below 1 is taken as rounded",
     "static let exactProductFloor = 0x1p-968", "static let exactProductFloor = 1.0"),
    # Four changes that the reviews hold to make no difference to any answer: each is run so
    # that the claim has a record. SURVIVED is the verdict that confirms it.
    ("E1", "claimed to make no difference (second review): in doubt only strictly below what may be off",
     "if d.slack > 0 && !(Swift.abs(reducedCost) > d.slack) {", "if d.slack > 0 && Swift.abs(reducedCost) < d.slack {"),
    ("E2", "claimed to make no difference (second review): the allowance of a small product is the step upwards alone",
     "widen(by: Double.leastNonzeroMagnitude)", "widen(by: 0)"),
    ("E3", "claimed to make no difference (first review): a row's bound that is not finite goes on to the last test",
     ROW + GUARD, ROW),
    ("E4", "claimed to make no difference (first review): a column's bound that is not finite goes on to the last test",
     COLUMN + GUARD, COLUMN),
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
