"""STB-04.3: its review, written into the row. Run once from the repository root:
python3 -I <this file>."""
import pathlib

p = pathlib.Path("SPECIFICATION-v0.2.md")
s = p.read_text()
old = ("the build with warnings as errors was not run. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |")
new = ("the build with warnings as errors was not run. Review (Opus 5.5 · high, 2026-12-08): 6 findings, none in "
       "the logic of the step (`handoff/review-stb04-3/report.md`): 1 no test asserts that an answer without a point "
       "has no violation in these engines; 2 the sentence above about `BranchAndBoundAnalysis.root` holds for the "
       "simplex engine only: with `BranchAndBound(engine: InteriorPoint())` the root is the interior point's own "
       "analysis and carries a violation, measured on the copy with tightened bounds; 3 the loop over crossover "
       "settings in `theInteriorPointsOwnRecordsCarryTheirViolation` repeats one path, and the branch that returns "
       "the interior solution after a crossover that did not end optimal is reached by no test; 4 on the pure-LP "
       "path a root point of the wrong length, from a user's node engine that breaks its contract, now traps where "
       "it was passed on unread; 5 the README still names eight fields of a record; 6 one comment line of the step "
       "is 161 characters long. Recorded as 0 fixed: nothing repaired, put to the owner. "
       "| Fable 5.2 · xhigh | Opus 5.5 · high, this step |")
assert s.count(old) == 1, s.count(old)
p.write_text(s.replace(old, new))
print("row STB-04.3 amended")
