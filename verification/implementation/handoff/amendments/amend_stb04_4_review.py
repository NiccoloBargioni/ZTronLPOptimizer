"""Row STB-04.4 of SPECIFICATION-v0.2.md: the row's review (2026-12-08). One exact replacement;
nothing is written unless the anchor is found once."""
import pathlib, sys

SPEC = pathlib.Path(__file__).resolve().parents[4] / "SPECIFICATION-v0.2.md"
OLD = "an interior point answer end to end. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |\n| STB-04.5 |"
REVIEW = (
    " Review (Opus 5.5 · high, 2026-12-08; `handoff/review-stb04-4/report.md`): 12 findings, two at edges of the "
    "step's code, six test gaps, three sentences of this row, one of cost. 1: a model presolve solves completely is "
    "accepted under presolve's own rule, tolerance × (1 + t), which is wider than the warning's tolerance × max(1, t); "
    "a point between the two comes back optimal with a row violation above the threshold and no warning (x fixed at "
    "1, the row 10·x ≥ 10.00000105; read and computed, not run), and the comment at `case .solved` (\"where the "
    "relative rule let a row pass\") is not true of it. 2 to 7, test gaps, each with a mutant that would pass: the "
    "floor printed is never shown to be the named row's (every named row has the floor of row 0, and all competing "
    "rows have equal terms); every warned point is (1, 1), so the column allowance max(1, abs(x_j)) and the "
    "dependence of t on the point are untested; no test shows that the call sites hand the solve's own tolerances; "
    "`postsolved` is only run with an identity presolve; the infeasible answer without a violation is not run "
    "through `postsolved`; the numbers of the text are matched as substrings (\"0.0019765625\" contains \"0.001\"). "
    "8: with an infinite coordinate the warning's rule is not `unscaledViolation`'s, and it is asymmetric (+∞ at an "
    "infinite upper bound passes, −∞ at an infinite lower bound does not); no engine path was found that returns "
    "one. 9 to 11, sentences above: the examples of reading (1) are too wide (a run stopped at a primal feasible "
    "point is inside the rule and gets the warning; a kept near miss can be inside the rule on the problem as given "
    "and get it beside its own); `unscaledViolation` does not read `rowTermMagnitudes`, it has its own loop, so the "
    "rule exists twice; more expectations than those of \"no warning\" were never red. 12: on the warning path the "
    "row sums are computed twice (`4 * terms[row].ulp` would do) and the first name read materialises every column "
    "and row name. Also noted: a row whose sum of magnitudes is not finite has a floor of NaN, which the text would "
    "print. The cited lines read again by the session, nothing run. Recorded as 0 fixed: nothing repaired, no test "
    "added, put to the owner."
)
text = SPEC.read_text()
if text.count(OLD) != 1:
    sys.exit(f"{text.count(OLD)} matches, nothing written")
cell, rest = OLD.split(" | ", 1)
SPEC.write_text(text.replace(OLD, cell + REVIEW + " | " + rest))
print("row STB-04.4: review written")
