# Mutation run for the review of STB-01.1 (2026-12-05): each mutant of RayCheck.swift must be
# killed by `swift test --filter RayCheckTests`. The source is restored whatever happens.
# Run from anywhere: python3 -I verification/implementation/handoff/redgreen-stb01/mutants.py
# Since the review of STB-01.2 the column tests are written differently: M5, M6, M11 and M14 name
# lines that are gone (this script stops at its first assert). Their successors are C1 to C6 of
# stb01.2-review-mutants.py; mutants.tsv stays as the record of the run of 2026-12-05.
import io, os, re, subprocess
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))))
SRC = os.path.join(ROOT, "Sources/ZTronLPCore/Model/RayCheck.swift")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mutants.tsv")
MUTANTS = [
    ("M1", "review 1: the size of the terms dropped from the limit",
     "let limit = tau > 0 ? -tau * Swift.max(1, magnitude) : 0", "let limit = tau > 0 ? -tau : 0"),
    ("M2", "review 1: the terms summed with their signs",
     "magnitude += Swift.abs(term)", "magnitude += term"),
    ("M3", "review 2: the last excess, not the largest",
     "worst = Swift.max(worst ?? counted, counted)", "worst = counted"),
    ("M4", "review 3: a falling objective reported as it is",
     "fail(objective > 0 || objective.isNaN ? objective : 0)", "fail(objective)"),
    ("M5", "review 4: an entry at the tolerance fails, upper bound",
     "ray[j] > allowed { fail(r) }", "ray[j] >= allowed { fail(r) }"),
    ("M6", "review 4: an entry at the tolerance fails, lower bound",
     "-ray[j] > allowed { fail(-r) }", "-ray[j] >= allowed { fail(-r) }"),
    ("M7", "the floor of 1 dropped from the limit",
     "-tau * Swift.max(1, magnitude)", "-tau * magnitude"),
    ("M8", "only a finite lower bound counts as present",
     "xl[j] != -.infinity", "xl[j].isFinite"),
    ("M9", "only a finite upper bound counts as present",
     "xu[j] != .infinity", "xu[j].isFinite"),
    ("M10", "a tolerance below 0 or NaN used as given",
     "let tau = tolerance > 0 ? tolerance : 0", "let tau = tolerance"),
    ("M11", "review 5: the scaled entry compared, its sign lost to an underflow",
     "-ray[j] > allowed { fail(-r) }", "-r > tau { fail(-r) }"),
    ("M12", "review 6: the limit multiplied out also with no tolerance",
     "let limit = tau > 0 ? -tau * Swift.max(1, magnitude) : 0", "let limit = -tau * Swift.max(1, magnitude)"),
    ("M13", "the objective test not strict",
     "if !(objective < limit) {", "if !(objective <= limit) {"),
    ("M14", "a lower bound stops a rising entry",
     "-ray[j] > allowed { fail(-r) }", "ray[j] > allowed { fail(r) }"),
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
        rows.append((name, verdict, what, old, new, " ".join(failed)))
        print(name, verdict, " ".join(failed), flush=True)
finally:
    io.open(SRC, "w", encoding="utf-8").write(original)
with io.open(OUT, "w", encoding="utf-8") as f:
    f.write("mutant\tverdict\twhat\tcode\tmutated to\ttests that failed\n")
    for row in rows:
        f.write("\t".join(row) + "\n")
print("restored; written", OUT)
