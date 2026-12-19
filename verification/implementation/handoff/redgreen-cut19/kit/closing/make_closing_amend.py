#!/usr/bin/env python3
"""Builds the closing amendment of group CUT-19: the review text of row CUT-19.6, a sentence
added to row CUT-19.5, item 49 of §13.17, the NOTES.md section and the journal note.
usage: python3 -I make_closing_amend.py "<TestSupport n of n>" "<CutTests n of n>" """
import json, sys
S = "/private/tmp/claude-501/s/102467468737/scratchpad/closing/"
OUT = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/amendments/amend_cut19_6_review.json"
support, cuttests = sys.argv[1], sys.argv[2]
review = (
    " **Review** (Fable 5.2 · xhigh, the whole group, 2026-12-18; 288,610 tokens, 19.5 minutes;"
    " `handoff/review-cut19/report.md`): 8 findings. One is critical on extreme data by the reviewer and high by"
    " the session, and is repaired; seven are medium or low, 4 settled and 3 open."
    " **Finding 1, repaired in one cycle** (Opus 5.5 · max, 223,474 tokens, 14.1 minutes;"
    " `handoff/review-cut19/fix1-report.md`, `fix1-MIRCuts.diff`): both substitutions took each product off the"
    " right-hand side to nearest, so the row stored could be stronger than the base. Reproduced in exact fractions"
    " before anything was changed: with integer columns bounded near 6e15 a side of 0.30000000000000004 came back"
    " as 0.25, and a point of the base was cut off; with a coefficient of 0.3 at an upper bound of 1e9 the side was"
    " 1.1e-8 below the exact one. Now the side, and the coefficient of a binary that gained from a variable upper"
    " bound, are sums held to second order (`Tableau.addProduct`) and stored on the side on which the row stays"
    " implied by the base: the side not below the exact one, the coefficient not above it. Where nothing rounds,"
    " every number is the one it was; a side of −0.0 comes back as +0.0. Proof first: section W of"
    " `verification/lean/MIRSubstitution.lean` (10 theorems, 42 in the file, compiled clean; committed as 71575ab2"
    " on the standing rule for Lean files). Tests first: 5, red with 9 issues (`cut19-closing-finding1-red.log`);"
    " one of them asked for more than holds (the side or the next double; measured: never below, exact on 192 of"
    " 200 rows, at most 4.4e-16 above) and its upper clause was corrected. Two tests of review CUT-19.5 that"
    " pinned the old arithmetic are replaced. **Settled without a code line changed**: (4) a continuous column"
    " flagged integer, by sentences and a test that pins it; (5) seven gaps of this step, 8 tests; (6)"
    " `substitutionPreservesTheSlack` now compares the slacks at a second point too (the text above said"
    " \"at a second point\"; it had one) and the loop of the fractional-bound test reads the rows returned;"
    " (8) sentences. 23 mutants (`cut19-closing-mutants.txt`): 22 killed by the new tests alone; one survived the"
    " first run (a coefficient stored without the error of its sum), a test was written for it and it is killed."
    " **Open, each with a failing test in `MIRCutReviewFindingTests`**: (2, medium) an integer term does not hold"
    " the bound it is measured from, and `upper` can be below the range from 2⁵³ on; (3, low, the owner's choice)"
    " outward rounding reads a bound of 2.9999999999 as 2 where the rest of the package reads 3; (7, low) a"
    " variable upper bound comes without its row and its coefficient there. §13.17 item 49 has what the group"
    " leaves open. **At the group's end, with the repair**: `MIRCutTests` 64 of 64 in a debug and in a release"
    " build in the checkout (`cut19-closing-after-review.log`, `cut19-closing-release-checkout.log`);"
    " `MIRCutReviewFindingTests` 12 tests failing on purpose, 15 issues; the strict build with warnings as errors"
    " clean in a scratch copy with the group's six files identical to the checkout's"
    " (`cut19-closing-strict-build-scratch.txt`); `ZTronLPTestSupportTests` " + support + " and `CutTests` "
    + cuttests + " (`cut19-closing-regression-*.log`); the lint fails on the lines it failed on before the group,"
    " none in the group's files (`cut19-closing-lint.log`)."
)
added195 = (
    " **Superseded on 2026-12-18 by the closing review, finding 1 (row CUT-19.6)**: the sums are now held to"
    " second order and stored on the safe side, so the first of the two facts handed on here is no longer so and"
    " CUT-20.6 owes the substitution no relaxation of its own; the tests"
    " `aBinaryIsSummedOwnFirstThenItsGainsInTheOrderOfTheBase` and"
    " `theRoundingOfASubstitutedRowIsOfTheSizeOfItsSummands` are replaced by"
    " `theCoefficientOfABinaryIsTheExactSumWhereThatIsADouble` and `aSideThatCancelsKeepsWhatIsLeft`."
)
item49 = '''49. **What group CUT-19 leaves open: readings beyond the rows' letter, and what CUT-20 is not
    yet handed (§6.10; 2026-12-18; none critical or high).** Nothing of the group is called
    from the search, so no solve is concerned today. Each point has a test that fails on
    purpose in `MIRCutReviewFindingTests`, or a test that pins what is built; the records are
    `handoff/review-cut19.1/` to `review-cut19.5/` and `handoff/review-cut19/`, and the notes
    section of the group.
    (a) *The bounds of an integer column are rounded outward*, `⌊xl⌋` and `⌈xu⌉`, which is not
    in row CUT-19.6 and keeps x̄ an integer and at least 0 (`I3` to `I6` of
    `verification/lean/MIRSubstitution.lean`). It reads a bound of 2.9999999999 as 2 where the
    propagator, presolve rule 6 and the oracle read 3; the closing reviewer measured an efficacy
    of 0.139 against 0.530 on one row. HiGHS (`HighsTransformedLp.cpp`, read on 2026-12-18)
    takes the bounds of an integer column as integral and rounds nothing here. The other way:
    `⌈xl − τ⌉`, `⌊xu + τ⌋` with the integrality tolerance. A switch can be built.
    `aBoundAHairOutsideAnIntegerIsThatInteger`.
    (b) *One variable upper bound a column*, the row of lowest index, as row CUT-19.4 has it;
    §6.10 step 1 wants the bound that is tight at the point. HiGHS keeps several a column and
    takes the nearest (`HighsImplications.cpp`). `theBoundAPointIsTightOnIsToBeHad`.
    (c) *"Tight at x\\*" is absolute*, 1e-6 in the column's own unit
    (`BranchAndBoundConstants.mirVubTightness`), as the row has it. HiGHS compares the
    distances of the candidate bounds, with its feasibility tolerance as the band of a tie, and
    has no absolute tightness. `theTightnessIsAbsoluteInTheColumnsOwnUnit` pins what is built.
    (d) *What the types do not carry for CUT-20*: an integer term not the bound it is measured
    from, a variable upper bound not its row and the column's coefficient there; `upper` of a
    term can be below the range from 2⁵³ on. `anIntegerTermCarriesTheBoundItIsMeasuredFrom`,
    `theUpperOfAnIntegerTermIsNotBelowTheRange`,
    `aVariableUpperBoundCarriesItsRowAndItsCoefficient`.
    (e) *The oracle has one `nil`* for a refusal and for a model without a feasible point, in
    `mixedOptimum` and in `worstCutViolation` (the rows' text), and `worstCutViolation` can be
    below the exact violation by up to 2.95e-05 on cuts with coefficients of 1e-7 and less.
    `theMixedOptimumTellsARefusalFromAModelWithoutAPoint`,
    `theWorstViolationTellsAModelWithoutAPointFromARefusal`,
    `theWorstViolationIsNotBelowTheExactOne`.
    (f) *Smaller*: `mirBases` does not stop on a scaled copy; no `assert` of the form of its
    result; a base column outside the problem is not refused where the point and the flags
    are longer; the oracle's tolerance on an integer bound is 1.86e-9 from 2²³ on where its
    doc says 1e-9. One failing test each.
    (g) *Two sentences of this document that are told and not edited*: §6.10's last paragraph
    names `mixedOptimum` where `worstCutViolation` is the function meant; row CUT-19.6
    complements on a tie by its letter where §6.10 and the code shift.

'''
note = (
    "Closing review of group CUT-19 recorded (Fable 5.2 xhigh, 288,610 tokens, 19.5 min): 8 findings. Finding 1"
    " (reviewer: critical on extreme data; session: high): the substitutions rounded the side to nearest, so a"
    " stored row could be stronger than its base. Repaired in one cycle (Opus 5.5 max, 223,474 tokens, 14.1 min):"
    " sums held to second order with Tableau.addProduct, side stored upward, a gained binary coefficient downward;"
    " Lean section W first (committed 71575ab2), 5 red tests first. This changes MIRCuts.swift after the snapshots"
    " of steps 5 and 6. Settled without a code line: 4, 5, 6, 8 (12 tests more, 23 mutants, all killed). Open with"
    " failing tests: 2 (a term does not hold its bound; upper at 2^53), 3 (outward rounding of a bound a hair"
    " outside an integer), 7 (a VUB without its row). MIRCutTests 64 of 64 debug and release; finding suite 12"
    " failing on purpose; strict build clean in scratch. Spec 13.17 item 49 added."
)
anchor = "\n## Appendix A — Public declarations added\n"
data = {
    "step": "CUT-19.6",
    "cells": [
        {"old": "(`cut19-release.log`). The step took 161 s. | Fable 5.2 · xhigh", "add": review},
        {"old": "`MIRCutTests`: 46 of 46 (`cut19.5-after-review.log`). | Fable 5.2 · xhigh", "add": added195},
    ],
    "replace": [{"old": anchor, "new": "\n" + item49.rstrip("\n") + "\n" + anchor}],
    "section": "## The base inequalities and the bound substitution of MIR (CUT-19.1 to CUT-19.6) and their reviews — for CUT-20, CUT-21, CUT-22, the owner",
    "notes": open(S + "notes-body.md").read(),
    "note": note,
}
for cell in data["cells"]:
    assert "|" not in cell["add"], cell["add"][:40]
json.dump(data, open(OUT, "w"), ensure_ascii=False, indent=1)
print("written", OUT)
