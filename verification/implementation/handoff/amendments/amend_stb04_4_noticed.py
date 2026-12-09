"""Row STB-04.4 of SPECIFICATION-v0.2.md: the four things noticed while the review's gaps were
closed, written as tests at the owner's word (2026-12-08, "Yes, write them"). One exact
replacement; nothing is written unless the anchor is found once."""
import pathlib, sys

SPEC = pathlib.Path(__file__).resolve().parents[4] / "SPECIFICATION-v0.2.md"
OLD = ("Shown by no test: a kept near miss that is inside the rule on the problem as given (no model at hand). | "
       "Fable 5.2 · xhigh | Opus 5.5 · high, this step |\n| STB-04.5 |")
ADDED = (
    " Noticed by the sub-agent on the way, and written as tests by the session at the owner's word (\"Yes, write "
    "them\"), no agent, no line of code changed; all four reproduced first. Three are findings, bare failing tests in "
    "`LargeTermRowFindingTests` (`Tests/ZTronLPSimplexTests/`, new; 8 failing expectations, "
    "`handoff/redgreen-stb04/stb04.4-noticed-red.txt`): `theStatusOfAModelDoesNotDependOnPresolve` (the model of "
    "finding 1 at the default tolerances and the large-term row missed by 1.5e-4 at a tolerance of 1e-16 are "
    "\"optimal\" with presolve and \"infeasible\" without); `aViolationThatNothingCanMoveIsNotBlamedOnConditioning` "
    "(two fixed columns, a basis that is the row's logical column: the refinement's warning says \"the problem is "
    "ill-conditioned\"); `aBasisWithAConditionEstimateOfOneIsNotCalledIllConditioned` (at a tolerance of 1e-16 "
    "`warnIfIllConditioned` warns of every basis, with \"condition estimate 1.0\"). One is a demonstration, green, "
    "in `RoundingFloorWarningTests` (18 tests now): `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound` (x "
    "in [0, 1] returned as 1.0000000000000009, inside the tolerance; `violation.bounds` reports it). "
    "`ZTronLPSimplexTests` 225 tests, failing only in `LargeTermRowFindingTests` (8 issues), "
    "`RoundingFloorWarningFindingTests` (3) and `CheckedDualBoundFindingTests` (13) "
    "(`stb04.4-noticed-simplex-target.txt`). Not review findings: the review stays at 9 fixed of 12."
)
text = SPEC.read_text()
if text.count(OLD) != 1:
    sys.exit(f"{text.count(OLD)} matches, nothing written")
cell, rest = OLD.split(" | ", 1)
SPEC.write_text(text.replace(OLD, cell + ADDED + " | " + rest))
print("row STB-04.4: the noticed items written")
