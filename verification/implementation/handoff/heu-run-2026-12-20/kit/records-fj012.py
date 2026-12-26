#!/usr/bin/env python3
"""Amends row FJ-01.2 of SPECIFICATION-v0.2.md and adds §13.17 item 54 (c), then appends the
journal's note. Every old string must occur exactly once. Run: python3 -I records-fj012.py"""
import json, time
REPO = "/Users/admin/Documents/ZTronLPOptimizer"
SPEC = REPO + "/SPECIFICATION-v0.2.md"
JOURNAL = REPO + "/verification/implementation/STEPS.jsonl"
t = open(SPEC, encoding="utf-8").read()

def sub(old, new):
    global t
    assert t.count(old) == 1, (old[:60], t.count(old))
    t = t.replace(old, new)

sub("`violation(row:)` = `max(rl − act, act − ru, 0)`, zero within the feasibility tolerance; `weights` all 1; the violated rows as an index list with a position array (O(1) insert and remove). |",
    "`violation(row:)` = `max(rl − act, act − ru, 0)`, as it is; a row is violated, and in the list, when its violation is above the feasibility tolerance; `weights` all 1; the violated rows as an index list with a position array (O(1) insert and remove). **Amended 2026-12-20, after the step was built** (§13.17 item 54 (c)): the row read 'zero within the feasibility tolerance', and a violation zeroed there is not convex in a column's value (the author's failing test `aRowsViolationIsConvexInAColumnsValue`: on `x ≤ 1` the violations at 1 + 0.5e-7, 1 + 1.25e-7 and 1 + 2e-7 were 0, 1.25e-7 and 2e-7), so the walk of FJ-02.3 and the scores of FJ-02.6 would rest on a claim that is false; HiGHS keeps the value and uses the tolerance for the list alone (`Constraint::score`, `Problem::resetIncumbent`). |")

sub("""    minimizer. After a weight bump HiGHS moves a column of a random violated row whatever
    its score, and row FJ-03.6's `step()` only bumps.
""",
"""    minimizer. After a weight bump HiGHS moves a column of a random violated row whatever
    its score, and row FJ-03.6's `step()` only bumps.
    (c) *Row FJ-01.2 amended after it was built: a violation is not zeroed inside the
    tolerance.* The row said `violation(row:)` is 'zero within the feasibility tolerance'.
    The author of FJ-01 built that and showed with a failing test
    (`aRowsViolationIsConvexInAColumnsValue`) that such a violation is not convex in a
    column's value, against §8.3 and against what the Lean file proves (its `viol` is the
    plain maximum). The row now keeps the value and uses the tolerance only for the list of
    violated rows, which is HiGHS's rule (`Constraint::score`; `violationTolerance` in
    `Problem::resetIncumbent` and `setValue`). What follows from it: the weighted violation
    of a point with no violated row need not be 0 (each row may miss by up to the
    tolerance), so "no row violated" is read from the list.
    (d) *Open, a failing test each, from the author of FJ-01*
    (`FeasibilityJumpFindingTests`): the running total of the weighted violation keeps
    rounding residue after moves that cancel (`noViolatedRowMeansNoWeightedViolation`,
    7.1e-15 on two rows); and the seeding of row FJ-01.5, `seed ^ (run·γ)` with γ the
    generator's own increment, makes run r + 1 draw run r's numbers one draw later when the
    seed is 0, the default of `BranchAndBound` (`twoRunsOfOneSeedDoNotShareTheirDraws`;
    `roundingHeuristic` seeds per node the same way). The row's own check holds. A repair of
    the second is one line (mix the pair through the finalizer) and changes every stream.
""")
open(SPEC, "w", encoding="utf-8").write(t)
note = {"step": "FJ-01.2", "event": "note", "time": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "text": "Row amended after the step was built and applied: violation(row:) keeps its value inside the tolerance; the tolerance decides the list of violated rows alone (HiGHS's rule, Constraint::score). Reason: the author's failing test aRowsViolationIsConvexInAColumnsValue (FeasibilityJumpFindingTests) shows that the zeroed violation is not convex in a column's value, which FJ-02.3 and FJ-02.6 and verification/lean/FeasibilityJump.lean rest on. The step is redone with start --again; the test turns green unchanged. §13.17 item 54 (c), (d). Group FJ-01 by one Fable 5.2 high sub-agent: 165,161 tokens, 13.7 minutes; its steps 159, 73, 59, 76, 116 s by its own clock; applied by the session in 43, 12, 12, 13, 39 s."}
with open(JOURNAL, "a", encoding="utf-8") as h:
    h.write(json.dumps(note, ensure_ascii=False) + "\n")
print("spec amended, note appended")
