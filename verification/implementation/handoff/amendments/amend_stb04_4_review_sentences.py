"""Row STB-04.4 of SPECIFICATION-v0.2.md and NOTES.md: the three sentences the row's review found
wrong (findings 9, 10, 11), corrected at the owner's word (2026-12-08, "Yes, do both"). Exact
replacements; nothing is written unless each anchor is found once in its file."""
import pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"

SPEC_EDITS = [
    # Finding 10.
    ("`rowTermMagnitudes(at:)` (`package`, new: the sum of the magnitudes of each row's terms, which the relative "
     "rule reads too);",
     "`rowTermMagnitudes(at:)` (`package`, new: the sum of the magnitudes of each row's terms; the warning's own test "
     "of the relative rule reads it, and `unscaledViolation`, the engine's rule, does not: it has its own loop, so "
     "the rule is written twice and the two copies can drift apart; corrected after the review, finding 10: this "
     "said \"which the relative rule reads too\");"),
    # Finding 9.
    ("a point outside the rule at any bound gets no warning whatever its violation (the point of a stopped run; a "
     "kept near miss, which has its own warning);",
     "a point outside the rule at any bound gets no warning whatever its violation, and a point inside it whose "
     "record carries a violation above the threshold gets the warning whatever the status of the answer (corrected "
     "after the review, finding 9: this gave the point of a stopped run and a kept near miss as points outside the "
     "rule; a run stopped at a primal feasible point is inside it and gets the warning, and a kept near miss, which "
     "is outside the rule on the presolved problem, can be inside it on the problem as given and then gets this "
     "warning beside its own);"),
    # Finding 11.
    ("the expectations of \"no warning\" pass against the stub too and were never seen red.",
     "the expectations that pass against the stub too were never seen red: those of \"no warning\", and (corrected "
     "after the review, finding 11: this named only those) the status, the point and the violation of the row's "
     "test, `Presolve.run(lp).outcome == .solved`, `warnings.first == \"before\"`, the absent names and "
     "`rows == 2e-3` of the test of several rows, and in the Core test the count of the floors, the cancelled "
     "activity and the two lines on the signs of the point."),
]
NOTES_EDITS = [
    ("  the expectations of \"no warning\" were never red (they pass against the stub).\n",
     "  the expectations that pass against the stub were never red: those of \"no warning\", and\n"
     "  also the status, point and violation of the row's test, the presolve outcome,\n"
     "  `warnings.first == \"before\"`, the absent names and `rows == 2e-3` of the test of several\n"
     "  rows, the count, the cancelled activity and the two sign lines of the Core test (corrected\n"
     "  after the review, finding 11: this named only the first).\n"),
    ("  - `CompiledLP.roundingFloors(at:)` (public): per row `4·ulp` of the sum of the magnitudes of\n"
     "    the row's terms. The sum itself is `CompiledLP.rowTermMagnitudes(at:)` (`package`, new):\n",
     "  - `CompiledLP.roundingFloors(at:)` (public): per row `4·ulp` of the sum of the magnitudes of\n"
     "    the row's terms. The sum itself is `CompiledLP.rowTermMagnitudes(at:)` (`package`, new;\n"
     "    read by the warning's test of the relative rule, not by `unscaledViolation`, which has its\n"
     "    own loop: the rule is written twice, review finding 10):\n"),
    ("- **How the row was read** (in the row too): \"inside the relative rule\" is the whole point's\n"
     "  primal side, so a point outside the rule at any bound has no warning whatever its violation;\n"
     "  a record without a violation has none.\n",
     "- **How the row was read** (in the row too): \"inside the relative rule\" is the whole point's\n"
     "  primal side, so a point outside the rule at any bound has no warning whatever its violation;\n"
     "  a record without a violation has none. A point inside the rule gets it whatever the status:\n"
     "  a run stopped at a primal feasible point does, and a kept near miss can, beside its own\n"
     "  warning, when it is inside the rule on the problem as given (review finding 9: the row gave\n"
     "  both as examples of points outside the rule).\n"),
]

texts = {}
for path, edits in ((SPEC, SPEC_EDITS), (NOTES, NOTES_EDITS)):
    text = path.read_text()
    for old, new in edits:
        if text.count(old) != 1:
            sys.exit(f"{path.name}: {text.count(old)} matches, nothing written: {old[:60]}")
        text = text.replace(old, new)
    texts[path] = text
for path, text in texts.items():
    path.write_text(text)
print("three sentences corrected in the row, three places in the notes")
