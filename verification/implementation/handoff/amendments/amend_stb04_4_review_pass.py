"""Row STB-04.4 of SPECIFICATION-v0.2.md: what became of the review's findings (2026-12-08, at the
owner's word). One exact replacement; nothing is written unless the anchor is found once."""
import pathlib, sys

SPEC = pathlib.Path(__file__).resolve().parents[4] / "SPECIFICATION-v0.2.md"
OLD = ("Recorded as 0 fixed: nothing repaired, no test added, put to the owner. | Fable 5.2 · xhigh | "
       "Opus 5.5 · high, this step |\n| STB-04.5 |")
PASS = (
    " After the review, at the owner's word (asked \"Should I correct the three sentences and have one Opus 5.5 · "
    "xhigh sub-agent close the six test gaps and write failing tests for findings 1 and 8?\": \"Yes, do both\"): the "
    "sentences of findings 9, 10 and 11 corrected in this row and in the notes by the session, no line of code "
    "changed; the tests by one Opus 5.5 · xhigh sub-agent, tests only (279k tokens, 95 tool calls, 17.8 minutes; "
    "quoted 250k and 20). `RoundingFloorWarningTests` has 17 tests. For the gaps: `theFloorPrintedIsTheNamedRowsOwn` "
    "(2), `aColumnsAllowanceGrowsWithItsValue` and `aRowsAllowanceIsTakenFromItsTermsAtThePoint` (3), "
    "`theRuleIsTheSolvesOwnTolerances` (4), `afterAPresolveThatReducesTheWarningIsMeasuredOnTheProblemAsGiven` (5), "
    "`anInfeasibleAnswerWithoutAViolationHasNoWarning` (6), `theNumbersOfTheWarningAreTheViolationAndTheFloor`, with "
    "`theNumbersOfATextAreReadWhole` for its reader of numbers (7). Four demonstrations: a run stopped at a primal "
    "feasible point gets the warning (the corrected sentence of finding 9); a row whose magnitudes overflow is warned "
    "with a floor of NaN; the model of finding 1 without presolve; −∞ at an infinite lower bound earns none. "
    "`ViolationTests` has 13 (the floor of NaN). Nine mutants, run in a copy of the package "
    "(`handoff/redgreen-stb04/stb04.4-review-mutants.py`, `.tsv`): each passes the step's tests and is killed by the "
    "new ones. Findings 1 and 8 are bare failing tests in a suite of their own, `RoundingFloorWarningFindingTests` "
    "(2 tests, 3 failing expectations; `stb04.4-review-findings-red.txt`). Run, finding 1 is as the review computed "
    "with presolve (optimal, a row violation of 1.05e-6, no warning); without presolve the answer is \"infeasible\" "
    "with a ray that certifies, not the kept near miss the review predicted: the two settings disagree on the status "
    "itself. Checked by the session: every file of `Sources/` equals `refs/steps/STB-04.4`; `ZTronLPSimplexTests` "
    "221 tests, failing only in `RoundingFloorWarningFindingTests` (3 issues) and `CheckedDualBoundFindingTests` "
    "(13), `ZTronLPCoreTests` 513, failing only in `DualBoundReviewFindingTests` (14) "
    "(`stb04.4-review-gaps-simplex-core-targets.txt`); the new tests read; the mutants not run again. Recorded as 9 "
    "fixed of 12 (2 to 7, 9 to 11). Open: 1 and 8 (the repair is the owner's), 12 (cost). Shown by no test: a kept "
    "near miss that is inside the rule on the problem as given (no model at hand)."
)
text = SPEC.read_text()
if text.count(OLD) != 1:
    sys.exit(f"{text.count(OLD)} matches, nothing written")
cell, rest = OLD.split(" | ", 1)
SPEC.write_text(text.replace(OLD, cell + PASS + " | " + rest))
print("row STB-04.4: the pass after the review written")
