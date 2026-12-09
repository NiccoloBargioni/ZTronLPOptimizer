# Mutation run for the review of STB-01.2 (2026-12-05). The review named mutants that the tests
# of the step let through (G1 to G5); they are run once before the new tests (the gaps: SURVIVED
# expected) and once after (killed expected). C1 to C5 are the column tests as rewritten for the
# review's first finding. The source is restored whatever happens.
#   python3 -I verification/implementation/handoff/redgreen-stb01/stb01.2-review-mutants.py before|after
# Each mutant lists the forms of its line before and after the fix; the one present is used.
import io, os, re, subprocess, sys
PHASE = sys.argv[1]
assert PHASE in ("before", "after")
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))))
SRC = os.path.join(ROOT, "Sources/ZTronLPCore/Model/RayCheck.swift")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "stb01.2-review-mutants.%s.tsv" % PHASE)
LOWER = "if xl[j] != -.infinity && (tau > 0 ? -r > tau : ray[j] < 0) { fail(-r) }"
UPPER = "if xu[j] != .infinity && (tau > 0 ? r > tau : ray[j] > 0) { fail(r) }"
MUTANTS = [
    ("G1", "review 2: the row's limit 40% looser",
     [("limit = tau * Swift.max(1, size[i])", "limit = 1.4 * tau * Swift.max(1, size[i])")]),
    ("G2", "review 2: the column's limit 90% looser",
     [("let allowed = tau * largest", "let allowed = 1.9 * tau * largest"),
      (LOWER, LOWER.replace("-r > tau", "-r > 1.9 * tau"))]),
    ("G3", "review 2: the objective's limit 90% looser",
     [("let limit = tau > 0 ? -tau * Swift.max(1, magnitude) : 0",
       "let limit = tau > 0 ? -1.9 * tau * Swift.max(1, magnitude) : 0")]),
    ("G4", "review 3: a row is refused for a sum that is not finite, not for its size",
     [("guard size[i] < .infinity else {", "guard activity[i].isFinite else {")]),
    ("G5", "review 4: a sum that is not a number passes the upper side",
     [("if above && !(activity[i] <= limit)", "if above && activity[i] > limit")]),
    ("G6", "a sum that is not a number passes the lower side",
     [("if below && !(activity[i] >= -limit)", "if below && activity[i] < -limit")]),
    ("C1", "an entry at the tolerance fails, lower bound",
     [(LOWER, LOWER.replace("-r > tau", "-r >= tau"))]),
    ("C2", "an entry at the tolerance fails, upper bound",
     [(UPPER, UPPER.replace("? r > tau", "? r >= tau"))]),
    ("C3", "with no tolerance the scaled entry is read, its sign lost to an underflow",
     [(LOWER, LOWER.replace("(tau > 0 ? -r > tau : ray[j] < 0)", "-r > tau"))]),
    ("C4", "review 1: the entry as given compared with the rounded product of τ and the largest",
     [(LOWER, LOWER.replace("(tau > 0 ? -r > tau : ray[j] < 0)", "-ray[j] > tau * largest"))]),
    ("C5", "review 1, upper bound: the same",
     [(UPPER, UPPER.replace("(tau > 0 ? r > tau : ray[j] > 0)", "ray[j] > tau * largest"))]),
    ("C6", "a lower bound stops a rising entry",
     [(LOWER, LOWER.replace("(tau > 0 ? -r > tau : ray[j] < 0) { fail(-r) }", "(tau > 0 ? r > tau : ray[j] > 0) { fail(r) }"))]),
]
original = io.open(SRC, encoding="utf-8").read()
rows = []
try:
    for name, what, forms in MUTANTS:
        present = [(old, new) for old, new in forms if original.count(old) == 1]
        if not present:
            rows.append((name, "not in this code", what, "", "", ""))
            print(name, "not in this code", flush=True)
            continue
        old, new = present[0]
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
