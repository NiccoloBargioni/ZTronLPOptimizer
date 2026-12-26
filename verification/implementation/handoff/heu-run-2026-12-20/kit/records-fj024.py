#!/usr/bin/env python3
"""Amends §8.3 and row FJ-02.4 of SPECIFICATION-v0.2.md and adds §13.17 item 54, then appends
the journal's note. Every old string must occur exactly once. Run: python3 -I records-fj024.py"""
import json, sys, time
REPO = "/Users/admin/Documents/ZTronLPOptimizer"
SPEC = REPO + "/SPECIFICATION-v0.2.md"
JOURNAL = REPO + "/verification/implementation/STEPS.jsonl"
t = open(SPEC, encoding="utf-8").read()

def sub(old, new):
    global t
    assert t.count(old) == 1, (old[:60], t.count(old))
    t = t.replace(old, new)

sub("""  by sorting the breakpoints and walking the slope. For an integer column each breakpoint is
  rounded to the integer on its feasible side.
""",
"""  by sorting the breakpoints and walking the slope. For an integer column the jump value is
  the better of the two integers around the continuous one
  (`verification/lean/FeasibilityJump.lean`, `E_jump`; rounding each breakpoint to the integer
  on its feasible side can miss the minimum, `D_rule_false`, §13.17 item 54).
""")

sub("| FJ-02.4 | Integer columns: each breakpoint is rounded to the integer on its row's feasible side; candidates are those integers and the bounds; the best candidate is returned. |",
    "| FJ-02.4 | Integer columns: the jump value is the better of the two integers around the continuous jump value p of step 3, ⌊p⌋ and ⌈p⌉ (both lie inside the bounds), each judged by the function itself: `verification/lean/FeasibilityJump.lean`, `E_jump`. **Amended 2026-12-20, before the step was built** (§13.17 item 54): the row read 'each breakpoint is rounded to the integer on its row's feasible side; candidates are those integers and the bounds; the best candidate is returned', which the row's own test refutes (`D_rule_false`: `x ≥ 10` at weight 1 and `x ≤ 2.5` at weight 1.1 on [0, 20] give the candidates 0, 20, 10 and 2, the best of them 8, and 3 gives 7.55). The test stands as written. |")

sub("""    did not name); no Lean file (no arithmetic is stated); step PRP-02.4 took 559 s on the
    journal's clock, 79 s over the limit of a step.

## Appendix A — Public declarations added
""",
"""    did not name); no Lean file (no arithmetic is stated); step PRP-02.4 took 559 s on the
    journal's clock, 79 s over the limit of a step.
54. **What row FJ-02.4 said and what it says now: the integer jump value of Feasibility
    Jump** (amended 2026-12-20, before the step was built; the Lean file was written first,
    at the owner's rule: `verification/lean/FeasibilityJump.lean`, core Lean 4.36.0, 25
    theorems). The row took as candidates the bounds and each breakpoint rounded to the
    integer on its row's feasible side, and its test asks for the minimum over every integer
    inside the bounds. The two disagree (`D_rule_false`: rows `x ≥ 10` at weight 1 and
    `x ≤ 2.5` at weight 1.1 on [0, 20]; the candidates 0, 20, 10 and 2 give 10, 19.25, 8.25
    and 8, and the integer 3 gives 7.55; at equal weights 10 ties 3, `D_tie`). The row now
    takes the better of the two integers around the continuous jump value (`E_jump`: for a
    convex function that is the minimum over the integers), its test stands as written, and
    §8.3 says the same. The file also proves the interval of a row, the slope change
    w·abs(a) at each end and the walk of rows FJ-02.1 to FJ-02.3 (`A_interval`, `B_model`,
    `B_jump`, `C2_min`, `C4_walk`), with one hypothesis the rows do not state: a ranged
    row's sides are in order (`B_split`).
    (a) *A difference from HiGHS, for the owner.* HiGHS rounds each end to its feasible
    side and walks the slope over the rounded ends (`highs/mip/feasibilityjump.hh`,
    `JumpMove::updateValue`, v1.16.1). That is exact for what HiGHS minimizes: the distance
    of the column from each row's interval, in steps of the column, weighted by the row's
    weight alone. Rows FJ-02.2 and FJ-02.6 measure in the row's own units, w·abs(a) for a
    step of the column, and for that measure the rounding is not exact. Which measure finds
    more points is not known; the panel of HEU-03 can tell. A switch between the two is not
    built (it can be, if the owner wants it).
    (b) *Two more places where the rows state another rule than HiGHS does*, read before
    the steps were built; the rows are built as written. HiGHS's jump value is never the
    column's current value, and row FJ-02.5 returns the current value when it is a
    minimizer. After a weight bump HiGHS moves a column of a random violated row whatever
    its score, and row FJ-03.6's `step()` only bumps.

## Appendix A — Public declarations added
""")
open(SPEC, "w", encoding="utf-8").write(t)
note = {"step": "FJ-02.4", "event": "note", "time": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "text": "Row amended before the step was built (the owner's rule: a claim that is an assumption gets a Lean proof first). verification/lean/FeasibilityJump.lean (Opus 5.5 high, 126,801 tokens, 7.8 min; compiled by the session with the 4.36.0 binary, 25 theorems, standard axioms only) refutes the row's candidate rule (D_rule_false) and proves the repair (E_jump: the better of the two integers around the continuous jump value). §8.3 amended to match; the row's test stands as written; §13.17 item 54 (the difference from HiGHS, which rounds each end to its feasible side and weighs by the row's weight alone)."}
with open(JOURNAL, "a", encoding="utf-8") as h:
    h.write(json.dumps(note, ensure_ascii=False) + "\n")
print("spec amended, note appended")
