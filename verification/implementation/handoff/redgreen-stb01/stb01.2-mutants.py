# Mutation run for STB-01.2 (2026-12-05): each mutant of the row half of RayCheck.swift must be
# killed by `swift test --filter RayCheckTests`. The source is restored whatever happens.
# Run from anywhere: python3 -I verification/implementation/handoff/redgreen-stb01/stb01.2-mutants.py
import io, os, re, subprocess
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))))
SRC = os.path.join(ROOT, "Sources/ZTronLPCore/Model/RayCheck.swift")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "stb01.2-mutants.tsv")
MUTANTS = [
    ("R1", "no row has a lower bound",
     "let below = rl[i] != -.infinity", "let below = false"),
    ("R2", "no row has an upper bound",
     "let above = ru[i] != .infinity", "let above = false"),
    ("R3", "only a finite lower row bound counts as present",
     "let below = rl[i] != -.infinity", "let below = rl[i].isFinite"),
    ("R4", "only a finite upper row bound counts as present",
     "let above = ru[i] != .infinity", "let above = ru[i].isFinite"),
    ("R5", "the floor of 1 dropped from the row's limit",
     "limit = tau * Swift.max(1, size[i])", "limit = tau * size[i]"),
    ("R6", "the size of the terms dropped from the row's limit",
     "limit = tau * Swift.max(1, size[i])", "limit = tau"),
    ("R7", "the row's terms summed with their signs",
     "size[i] += Swift.abs(entry)", "size[i] += entry"),
    ("R8", "a row at its tolerance fails, lower bound",
     "!(activity[i] >= -limit)", "!(activity[i] > -limit)"),
    ("R9", "a row at its tolerance fails, upper bound",
     "!(activity[i] <= limit)", "!(activity[i] < limit)"),
    ("R10", "the excess of a fall reported with its sign",
     "{ fail(-activity[i]) }", "{ fail(activity[i]) }"),
    ("R11", "the excess of a rise net of the tolerance",
     "{ fail(activity[i]) }", "{ fail(activity[i] - limit) }"),
    ("R12", "the rows read the ray as given, not scaled",
     "let entry = a.values[p] * r", "let entry = a.values[p] * ray[j]"),
    ("R13", "a size that is not finite is used as the measure",
     "guard size[i] < .infinity else {", "guard size[i] < .infinity || true else {"),
    ("R14", "a row that cannot be measured is refused also with no tolerance",
     "            if tau > 0 {\n                // The tolerance is in units", "            if tau >= 0 {\n                // The tolerance is in units"),
    ("R15", "the lower side tested against the limit above",
     "!(activity[i] >= -limit)", "!(activity[i] >= limit)"),
    ("R16", "every entry added to the first row",
     "let i = Int(a.rowIndex[p])", "let i = Int(a.rowIndex[p]) * 0"),
    ("R17", "a row that cannot be measured has the excess 0",
     "fail(.infinity)\n                    continue", "fail(0)\n                    continue"),
    ("R18", "a row with no bound is read",
     "guard below || above else { continue }", "guard below || above || true else { continue }"),
    ("R19", "the rows are not read",
     "for i in 0..<m {", "for i in 0..<0 {"),
    ("R20", "the last row is not read",
     "for i in 0..<m {", "for i in 0..<Swift.max(0, m - 1) {"),
    ("R21", "the size of a row is its largest term, not the sum",
     "size[i] += Swift.abs(entry)", "size[i] = Swift.max(size[i], Swift.abs(entry))"),
]
original = io.open(SRC, encoding="utf-8").read()
rows = []
try:
    for name, what, old, new in MUTANTS:
        assert original.count(old) == 1, (name, original.count(old))
        io.open(SRC, "w", encoding="utf-8").write(original.replace(old, new))
        run = subprocess.run(["swift", "test", "--filter", "RayCheckTests"], cwd=ROOT, capture_output=True, text=True)
        text = run.stdout + run.stderr
        built = "error:" not in text
        failed = sorted(set(re.findall(r"✘ Test (\w+)\(\) failed", text)))
        verdict = "not built" if not built else ("killed" if run.returncode != 0 and failed else "SURVIVED")
        rows.append((name, verdict, what, old.replace("\n", "\\n"), new.replace("\n", "\\n"), " ".join(failed)))
        print(name, verdict, " ".join(failed), flush=True)
finally:
    io.open(SRC, "w", encoding="utf-8").write(original)
with io.open(OUT, "w", encoding="utf-8") as f:
    f.write("mutant\tverdict\twhat\tcode\tmutated to\ttests that failed\n")
    for row in rows:
        f.write("\t".join(row) + "\n")
print("restored; written", OUT)
