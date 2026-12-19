#!/usr/bin/env python3 -I
"""Builds handoff/amendments/amend_pre14_crossed_ends_repaired.json. Usage: build-amendment.py <red count of the checkout run> <minutes>"""
import json, sys, pathlib
red, = sys.argv[1:2]
ROOT = pathlib.Path("/Users/admin/Documents/ZTronLPOptimizer")
out = ROOT / "verification/implementation/handoff/amendments/amend_pre14_crossed_ends_repaired.json"
word = '"Repair duplicate row findings then PRE-17"'
data = {"step": "PRE-14.2"}
data["replace"] = [
 {"old": '''2. `E = Σ_j |r_j|·max(|xl_j|, |xu_j|) ≤` the removal tolerance of row k, a term with
   `r_j = 0` counting 0 whatever the bound (**a near multiple inside its box**).
''',
  "new": '''2. `2·E ≤` the removal tolerance of row k, with `E = Σ_j |r_j|·max(|xl_j|, |xu_j|)`, a
   term with `r_j = 0` counting 0 whatever the bound (**a near multiple inside its box**;
   twice E since Dec 14, 2026: "Where the ends cross" below says why).
'''},
 {"old": '''The verdict is given only when the gap between the ends exceeds the
row's verdict tolerance plus `E/|λ|`, with E finite; a pair with a gap beyond the
tolerance and no finite E is neither merged nor called infeasible. **Ends that cross
inside the tolerance** (one from each row, as when two equalities differ by the rounding
of `ru_k/λ`): the removed row's end is moved onto the kept row's, which makes the merged
row an equality at the kept row's end. Proofs: `verification/lean/DuplicateRowsMerge.lean`;
exact arithmetic and the measurement: `handoff/redgreen-pre14/`.
''',
  "new": '''The sentences that stood here until Dec 14, 2026 (a verdict beyond the kept
row's verdict tolerance plus `E/|λ|`; ends that cross inside that tolerance moved onto the
kept row's end) were wrong in three ways, two found by the reviews of the steps and one by
the repair (§13.17 item 34), and are replaced by the next paragraph. Proofs:
`verification/lean/DuplicateRowsMerge.lean`; exact arithmetic and the measurement:
`handoff/redgreen-pre14/`.

**Where the ends cross, and the end a near multiple gives (revised Dec 14, 2026, on the
owner's word: ''' + word + ''').** *The end of a near multiple.* A removed row k with
`|a_kᵀx − λ·a_iᵀx| ≤ E` over the box that asks `a_kᵀx ≤ U` says `a_iᵀx ≤ (U + E)/λ` there
and no less. The kept row therefore takes each end of a near multiple (case 2 above)
**moved out by `E/|λ|`**, rounded outward. The plain quotient `U/λ` is an end the removed
row does not imply, and a later verdict on it, of this rule or of any other, called a
problem with a point infeasible. A point of the merged row is then within `2·E` of the
removed row, which is why case 2 asks for twice E. The ends of a rounded multiple (case
1) are not moved out: it is read as the same row, and its E counts in this rule's verdict
on the pair and nowhere else. *Where the ends of a pair cross by a gap g* (one end from
each row), one of three:

- **the move:** with g within the removal tolerance of the kept row and `|λ|·g` (plus
  `2·E` for a near multiple) within that of the removed row, the removed row's end is
  moved onto the kept row's and the merged row is an equality there (as when two
  equalities differ by the rounding of `ru_k/λ`). Both rows then hold within their own
  removal tolerance at its points;
- **the verdict:** infeasible where g is beyond the verdict's tolerance in both rows'
  units, `max(τ_i, τ_k/|λ|)` with τ the verdict tolerance of each row, by more than what
  the crossed ends carry (`E/|λ|` of a rounded multiple, which must be finite, and the
  rounding numbers of the two ends). Then a point of the box that satisfies one row breaks
  the other by more than its tolerance;
- **otherwise** both rows are left as they are, for the rules and the solve that follow.

*Against HiGHS 1.16.1* (2,160 pairs run with and without its presolve, and its source,
`HPresolveParallelRowsAndCols.cpp`: `handoff/redgreen-pre17/highs/parallel-rows-in-highs.md`).
HiGHS judges the gap in the units of the row it keeps, with an absolute 1e-7, and within
that moves the end onto the kept row's end. On rows of one scale the verdict above is its
verdict (288 of 288 runs). On rows of two scales its answer changes with the order of the
rows, and on 18 models its presolve says infeasible where HiGHS without its presolve
answers optimal; the verdict above reads both rows' units and does not depend on the
order. **That difference, the stricter move, and the end of a near multiple (HiGHS merges
within 1e-9 and keeps nothing of the difference) are this package's own choices**, taken
because no second solve follows a presolve's verdict or move here. Proofs:
`verification/lean/DuplicateRowsCrossedEnds.lean` (21 statements); exact arithmetic:
`handoff/redgreen-pre17/exact-crossed-ends.py` (200,000 random pairs: no verdict on a pair
with a point, no verdict without its exact claim, no end that is not implied, no point
beyond the removed row's tolerance; the largest distance of a merged point from the
removed row measured at 1.002 removal tolerances, the excess being |λ| times the four
outward roundings of the end). Tests: `DuplicateRowsCrossedEndsTests`,
`DuplicateRowsCrossedEndsEngineTests`.
'''},
 {"old": '''**Two defects found by the reviews of the steps, neither repaired, each a failing test:**''',
  "new": '''**Two defects found by the reviews of the steps, each a failing test until both were repaired on Dec 14, 2026 ("Where the ends cross" above):**'''},
 {"old": '''problem is called infeasible (`PRE145ChainVerdictFindingTests`). Until both are settled
the rule must not join the default rules.
''',
  "new": '''problem is called infeasible (`PRE145ChainVerdictFindingTests`). Both are settled since
Dec 14, 2026: the three tests pass, and the whole suite has ''' + red + ''' failing names with the
repair in, the three gone and two new ones kept on purpose (§13.17 item 34).
'''},
 {"old": '''    (§7.2, P7; rows PRE-14.2 and PRE-14.5; Dec 13, 2026; neither repaired; the rule is
    not among the default rules and step PRE-14.6 is held back).** (a) *The move of''',
  "new": '''    (§7.2, P7; rows PRE-14.2 and PRE-14.5; Dec 13, 2026; both repaired on Dec 14, 2026:
    the last paragraph of this item).** (a) *The move of'''},
 {"old": '''    `PRE14FindingTests`: what substituted columns moved into the removed row's end does
    not follow the end into the kept row; the reason text of the activity test on a
    merged row; the rounding number of a merged end below the normal range.
''',
  "new": '''    `PRE14FindingTests`: what substituted columns moved into the removed row's end does
    not follow the end into the kept row; the reason text of the activity test on a
    merged row; the rounding number of a merged end below the normal range.
    **Repaired Dec 14, 2026 (owner: ''' + word + ''').** (a) as written
    above: the move needs the gap within the removal tolerance of the kept row and |λ|
    times the gap within that of the removed row; between that and the verdict both rows
    are left. (b) by the first reading, carried in the end itself: the end a near multiple
    gives is moved out by `E/|λ|`, so that it is implied by the removed row and every
    later verdict on it holds, this rule's and any other's; the merge test asks for twice
    E in exchange. (c) *Found by the repair, same line:* the verdict read the gap in the
    kept row's units alone, and `1000x + 1000y ≥ 9e-5` with `x + y ≤ 0` (a gap of 9e-8 in
    the second row's units) was called infeasible where all seven solves answer optimal;
    the verdict now asks for a gap beyond the tolerance in both rows' units. (d) *Found by
    the repair:* an end from a near multiple read by another rule made a feasible model
    infeasible (`anEndFromANearMultipleReadByAnotherRuleDoesNotMakeTheModelInfeasible`);
    (b) repairs it. **Open, as failing tests, not repaired**
    (`DuplicateRowsCrossedEndsEngineFindingTests`): the branch and bound ends the chain
    model with a numerical failure where the six linear solves answer optimal, with the
    default rules and without rule P7; and with presolve the pair `1000x + 1000y ≥ 9e-5`,
    `x + y ≤ 0` comes back at `x + y = 0`, the first row broken by 9e-5, which is the
    consequence already recorded for a row with one column read in the column's units
    (item 37, (9)). **Not closed:** a chain whose first merge is a rounded multiple with
    a column without a bound still gets this rule's verdict from the kept row's end (the
    reviewer's remark "by reading"); no model was built for it. Where HiGHS answers
    otherwise and why: §7.2, "Against HiGHS".
'''},
]
data["cells"] = [
 {"old": "Two test gaps closed by `PRE142ReviewGapTests`. | Fable 5.2 · xhigh",
  "add": " **The critical finding repaired 2026-12-14 (owner: " + word + "; written by the session, exact arithmetic and `DuplicateRowsCrossedEnds.lean` first, the tests red before the change).** The move needs the gap within the removal tolerance of both rows, each in its own units; the verdict needs the gap beyond the verdict tolerance in both rows' units; between the two both rows are left. `PRE142ReviewFindingTests` passes; `DuplicateRowsCrossedEndsTests` (11 tests). The merge test of a near multiple asks for twice E since then, and `aNearMultipleIsMergedOnlyInsideItsBox` was brought up to date."},
 {"old": "the chain rests on the hand-built rows. | Fable 5.2 · xhigh",
  "add": " **The high finding repaired 2026-12-14 (owner: " + word + ").** The end a near multiple gives is moved out by its deviation over the magnitude of λ, so that the removed row implies it; the chain of the review ends as one row with the ends 0.500001 and 0.50005 (`theChainOfTheReviewBecomesOneRow`), and `PRE145ChainVerdictFindingTests` passes."},
]
data["section"] = "## Rule P7 where the ends cross, and the end a near multiple gives (changed 2026-12-14) — for PRE-14.6, PRE-17, every rule that reads a row's end, the owner"
data["notes"] = '''The owner's word: ''' + word + '''. The two findings that held step PRE-14.6 back
(the critical one of the review of PRE-14.2, the high one of the review of PRE-14.5) are
repaired in `PresolveRules+DuplicateRows.swift` (specification §7.2, "Where the ends cross";
§13.17 item 34; the record: `handoff/redgreen-pre17/README.md`).

- **The rule.** (1) A near multiple that is not a rounded multiple is merged where `2·E` is
  within the removed row's removal tolerance, and each end it gives is moved out by `E/|λ|`
  (`mergedRange(kept:removed:ratio:movedOut:)`, `movedOut(deviation:ratio:)`): the end is
  then implied by the removed row. (2) Ends that cross by g are moved onto the kept row's
  end only where g is within `removalTolerance(row: kept)` and `|λ|·g` (plus `2·E` for a near
  multiple) within `removalTolerance(row: removed)`. (3) The run is infeasible only where g
  is beyond `max(rowMagnitudeTolerance(kept), rowMagnitudeTolerance(removed)/|λ|)` by more
  than what the crossed ends carry. (4) Otherwise both rows stay.
- **What a later rule may rely on.** An end of a row that rule P7 took from a near multiple
  is implied by the rows of the model over the working bounds: a verdict on it is a verdict
  on the model. An end from a rounded multiple is the plain quotient, as before.
- **What was measured first.** HiGHS 1.16.1 on 2,160 pairs (`highs/run-parallel-rows.py`),
  its source for the rule (`highs/parallel-rows-in-highs.md`), all seven solves on ten models
  (`p7-crossed-ends/engine-probe-1.txt`, `-2.txt`), exact arithmetic on 200,000 random pairs
  and on the 1,056 usable HiGHS models (`exact-crossed-ends.out.txt`), the proof
  (`verification/lean/DuplicateRowsCrossedEnds.lean`, 21 statements, compiled clean by the
  session).
- **Where this is not HiGHS, and it is the session's choice:** on rows of two scales (HiGHS
  reads the kept row's units and its answer changes with the order of the rows); the move
  (HiGHS moves within 1e-7 of the kept row's units, whatever that is in the other row); the
  near multiple (HiGHS merges within 1e-9 and keeps nothing).
- **Tests.** `DuplicateRowsCrossedEndsTests` (11; 8 red before the change),
  `DuplicateRowsCrossedEndsEngineTests` (3, the seven solves on seven models: they pin the
  answers of the default rules for step PRE-14.6), `PRE142ReviewFindingTests` and
  `PRE145ChainVerdictFindingTests` now pass. Red on purpose, found on the way and not
  repaired: `DuplicateRowsCrossedEndsEngineFindingTests` (2).
- **Whole suite** on the checkout with the change: ''' + red + ''' failing names
  (`p7-crossed-ends/whole-suite-checkout.red.txt`): the 181 of the run before, less the three
  tests of the two findings, plus the two of `DuplicateRowsCrossedEndsEngineFindingTests`.
- **Undo:** `patch -R -p1 < verification/implementation/handoff/redgreen-pre17/p7-crossed-ends/p7-crossed-ends.sources.diff`,
  remove the two new test files, and reverse `p7-crossed-ends/test-edits.py` by hand (three
  texts in `PresolveTests.swift`).
'''
data["note"] = ("The two findings that held PRE-14.6 back repaired on the owner's word (" + word + "): rule P7 moves crossed ends only within both rows' removal tolerances, "
                "gives its verdict only beyond the tolerance in both rows' units, leaves both rows between, and moves the end of a near multiple out by its deviation "
                "(merge test: twice E). HiGHS 1.16.1 on 2,160 pairs and its source read; exact arithmetic on 200,000 pairs; DuplicateRowsCrossedEnds.lean (21 statements) compiled clean. "
                "Whole suite on the checkout: " + red + " failing names. Record: handoff/redgreen-pre17/README.md.")
out.write_text(json.dumps(data, indent=1, ensure_ascii=False))
print("written", out)
