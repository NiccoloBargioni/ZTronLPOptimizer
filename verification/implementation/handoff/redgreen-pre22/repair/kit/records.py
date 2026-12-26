#!/usr/bin/env python3
"""records.py [--check]: the records of the repair of §13.17 item 57 (a), (b) in the
specification. Each edit refuses unless its old text is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
E = [
("""Two things this design did not foresee are open (§13.17 item 57): the judgement of P3
carries a rounding-size slack that can be a whole integer step, and a row freed by P2 is
gone for every later rule and for the incumbent rule, also when a later rule moves a column
out of the box the row was judged redundant on.
""",
"""Two things this design did not foresee were found by the group's review and repaired on
2026-12-22 (§13.17 item 57 (a), (b)). The judgement of P3 carries a rounding-size slack
that can be a whole integer step: an integer column of a forcing row is fixed only where
that slack is below its step, `|a_ij| > |d| + E`, strictly, and keeps its bounds otherwise
(in mode `.full`, where the row goes with all its columns, such a row is left alone). A
row freed by P2 is gone for every later rule, also when a later rule moves a column out of
the box the row was judged redundant on: every freed side is judged again over the final
bounds of the run, and where one fails the passes run again from the start with that row
kept (a third run frees no row; three runs at most). Giving the side back at the end
would not do: P4 has fixed columns meanwhile. Open: the incumbent rule reads the presolved
problem, and a point outside a bound by the tolerance can miss a freed side (item 57 (c)).
"""),
("through the singleton-row rule: §13.17 item 57 (b)).",
 "through the singleton-row rule: §13.17 item 57 (b), repaired 2026-12-22: every side freed is remembered and judged again over the final bounds of the run, and a run of which one fails is made again with that row kept, `end_check_keeps_opt`)."),
("**Open, critical (the review): the judgement's rounding-size slack is a whole integer step for an integer column of large bound and small coefficient (§13.17 item 57 (a)).**",
 "**Repaired 2026-12-22 (the review's critical finding, §13.17 item 57 (a)):** the judgement's rounding-size slack can be a whole integer step for an integer column of large bound and small coefficient, so an integer column is fixed only where `|a_ij| > |d| + E`, strictly (`forcingFixes(_:reach:)`; `slack_below_step_forces_integer`, `slack_equal_step_not_forced`), and keeps its bounds otherwise; the other columns of the row are fixed as before, and an exactly forcing row fixes every column."),
("decided the default search carries (a) and (b).",
 """decided the default search carries (a) and (b).
    **2026-12-22: (a) and (b) are repaired** (the owner, 2026-12-20: "Repair both now";
    paused that evening, taken up again on 2026-12-22 on the owner's "Yes, continue").
    Proofs first: `verification/lean/BoundRulesAsBounds.lean`, sections E and F (compiled,
    committed e4263273). The reviewer's two tests pass unchanged; 17 new tests
    (`PresolveM2RepairTests`); the failing names of the Core, branch-and-bound and Simplex
    targets are otherwise the ones from before. (h) is corrected with it. (c), (d), (e),
    (g) stay open as they are. No review of the repair was run. Records:
    `verification/implementation/handoff/redgreen-pre22/repair/README.md`."""),
("(a) *Critical: P3 cuts off an integer optimum.*",
 """(a) *Critical, repaired 2026-12-22: P3 cut off an integer optimum.* The repair: an
    integer column of a forcing row is fixed only where its step is above what the row's
    distance can be, `|a_ij| > |d| + E`, strictly (the `|d| + E` the judgement already
    forms); a column that fails it keeps its bounds and the rest of the row is fixed as
    before; in mode `.full` such a row is left alone, since there a column cannot be left
    out of the removal (the same loss was seen there on this model with its integer
    marks). An exactly forcing row and a forcing row over small bounds are treated as
    before (tests say so). Lean: `slack_below_step_forces_integer`,
    `fixing_forced_integers_keeps_opt` (needs the fixed value within the column's own
    bounds: the existing guard), `seen_plus_unseen_bounds_slack`,
    `slack_equal_step_not_forced`. HiGHS has one absolute tolerance for the row
    (`max(feastol/dynamism, eps)`, 5e-15 on this model) and no test per column. What
    follows is the finding as it was written."""),
("(b) *High: a row freed by P2 is missed.*",
 """(b) *High, repaired 2026-12-22: a row freed by P2 was missed.* The repair is not the one
    this point proposed below: giving the side back at the end leaves no point, because P4
    has meanwhile fixed a column the freed row no longer held
    (`restoring_alone_is_not_enough`). Built instead: every side freed is remembered; at
    the end of a `.boundsOnly` run each is judged again over the final bounds by P2's own
    test; where one fails, the passes run again from the start with those rows kept, and
    if that run fails too a third frees no row (`end_check_keeps_opt`,
    `freed_sides_redundant_over_box_same_mfeasible`). A run without a crossing inside the
    tolerance is the result of one run, bit for bit. Of 200 planted models 3 ran a second
    time, of 120 family instances none. The statistics of the result are the last run's.
    Not measured: the cost of a second and third run on a large model. What follows is the
    finding as it was written."""),
("(h) *Sentences the group made stale or false, not corrected:*",
 "(h) *Sentences the group made stale or false, corrected 2026-12-22 with the repair (wording only; old and new in `handoff/redgreen-pre22/repair/authors/part-c-changes.json`):*"),
]
for old, new in E:
    if t.count(old) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(old), old[:50]))
if "--check" in sys.argv:
    sys.exit(0)
for old, new in E:
    t = t.replace(old, new)
open(p, "w").write(t)
print("applied", len(E), "edits")
