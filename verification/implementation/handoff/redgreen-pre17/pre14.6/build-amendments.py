#!/usr/bin/env python3
"""Builds three amendment files for handoff/amendments/amend_step.py:
  amend_pre14_moved_end_repaired.json   (step PRE-14.2: the third repair of rule P7)
  amend_pre14_6_applied.json            (step PRE-14.6)
  amend_pre17_1_applied.json            (step PRE-17.1)
usage: build-amendments.py <red names of the whole suite on the checkout> <tests of the filter after 14.6> <after 17.1>
"""
import json, pathlib, sys
red, tests146, tests171 = sys.argv[1:4]
ROOT = pathlib.Path("/Users/admin/Documents/ZTronLPOptimizer")
OUT = ROOT / "verification/implementation/handoff/amendments"
word = '"Repair duplicate row findings then PRE-17"'

moved = {"step": "PRE-14.2"}
moved["replace"] = [
 {"old": '''  equalities differ by the rounding of `ru_k/λ`). Both rows then hold within their own
  removal tolerance at its points;
''',
  "new": '''  equalities differ by the rounding of `ru_k/λ`). Both rows then hold within their own
  removal tolerance at its points. **The moved end keeps the rounding number of the
  removed row's own end, and the gap is not added to it** (revised a second time on
  Dec 14, 2026, after the rehearsal of step PRE-14.6). A rule that reads an end reads it
  outward by its rounding number; with the gap added, as step PRE-14.2 built it, the
  singleton-row rule gave the column the room of a second gap, and `x + y = 1` with
  `x + y = 1 + 9e-8` came back at 1 − 9e-8, the second row missed by 1.8e-7, from all
  three solves with presolve. The moved end lies outside the removed row's end, so the
  removed row implies it already (`verification/lean/DuplicateRowsMovedEnd.lean`).
  HiGHS sets the end to the kept row's and answers x = 1, y = 0, as this rule now does;
''' },
 {"old": '''    (b) repairs it. **Open, as failing tests, not repaired**
''',
  "new": '''    (b) repairs it. (e) *Found by the rehearsal of step PRE-14.6, with the rule among
    the default rules:* the amount of a move was written into the moved end's rounding
    number, and a rule that reads the end read it a second gap further out
    (`DuplicateRowsMovedEndTests`, seven tests); repaired the same day, on my reading of
    the same word of the owner: the moved end keeps the rounding number of the removed
    row's own end. **Open, as failing tests, not repaired**
''' },
]
moved["cells"] = [
 {"old": "The merge test of a near multiple asks for twice E since then, and `aNearMultipleIsMergedOnlyInsideItsBox` was brought up to date. | Fable 5.2 · xhigh",
  "add": " **A third defect repaired 2026-12-14, found by the rehearsal of PRE-14.6 (owner: " + word + "; taken under that word by the session).** A moved end carried the gap as its rounding number, and the singleton-row rule read the end a second gap further out: with the rule among the default rules `x + y = 1`, `x + y = 1 + 9e-8` came back at 1 − 9e-8 from the three solves with presolve. Now the moved end keeps the rounding number of the removed row's own end; `mergedEndRounding(bound:ratio:record:)` has no parameter for the move. Exact arithmetic `handoff/redgreen-pre17/p7-moved-end/exact-moved-end.py` (144,414 moves: farthest allowed point 2.00 removal tolerances as it was, 1.00 repaired); proof `DuplicateRowsMovedEnd.lean` (eight statements); tests `DuplicateRowsMovedEndTests` (six red before, seven green) and `aMovedEndComesBackWithinTheToleranceOfBothRows` in the engine suite; the pin of the rounding number in `duplicateRowsWithDisjointRangesAreInfeasible` brought up to date."},
]
moved["section"] = "## Rule P7 among the default rules, the rounding number of a moved end, and the order of a pass (2026-12-14, evening) — for every rule that reads a row's end, PRE-17, the owner"
moved["notes"] = f'''
The owner's word: {word}. Steps PRE-14.6 and PRE-17.1 are applied; the record is
`handoff/redgreen-pre17/README.md` from "Step PRE-14.6 rehearsed" on.

- **A moved end has no room of its own.** Where rule P7 moves a crossed end onto the kept
  row's end, the stored end keeps the rounding number of the removed row's own end (the
  rounding of the quotient and the removed row's record). The gap is not in it. A reader
  of a row's end may go on reading it outward by its rounding number: for an end P7 wrote,
  that gives an end the rows of the model imply, and at most a rounding beyond the stored
  one. Until this change the gap was in the number, and the singleton-row rule gave a
  column the room `[end − g, end]`. Proof: `verification/lean/DuplicateRowsMovedEnd.lean`.
- **What the default rules do now.** `.duplicateRows` is in `Presolve.Options.Rules.all`.
  On the 100 planted instances the default rules merge 587 rows (13 planted rows leave by
  another rule first); on the 60 random problems of the invariant test P7 fires once, on
  the 120 constructed ones 28 times. A verdict of P7 is not counted as a firing.
- **The order of a pass (PRE-17.1).** P7 runs after the empty rows and columns and before
  P8. Two rows of one column that stand at the start of a pass go to the singleton-row
  rule, which reads a row against a bound as HiGHS does (the column takes the row's
  value). A pair that comes to be within a pass, after P4, P5 or P6 took a column, is
  P7's at the end of that pass, and P7 keeps the first row's end. Measured on one model
  (`PRE16NoteTests.thePointOutsideItsBoundsByRuleSet`): x1 = 1 with P7, 1 + 1e-8 without,
  each within 1e-8 of every row and bound. Not measured: whether the two readings can
  differ by more than the tolerance on another model.
- **Tests whose premise was "the default presolve leaves duplicate rows alone".** Four in
  the simplex target: `aColumnThatImprovesForeverInAnInfeasibleModelIsInfeasible`,
  `aWithdrawnClaimLeavesPresolvesOwnProof`,
  `afterAPresolveThatReducesTheWarningIsMeasuredOnTheProblemAsGiven` (brought up to date:
  the premise is asked of the rules without P7, and what the default rules do is asserted
  beside it), and the finding test of G5,
  `theWarningOfAWithdrawnClaimDoesNotCallAColumnOfARowAColumnInNoRowWithTheSecondBlockKept`,
  which passes again without G5 being repaired (P7 merges the two inequalities its model
  was rewritten into; a comment says so; no new model was built).
- **The scratch copies have no corpus files.** A whole-suite run in a scratch copy skips
  the MIPLIB and SATLIB tests (they record a known issue, "has not been fetched") unless
  `.corpora` is linked into the copy. Before this evening no rehearsal of a rule that
  joined the default rules had run them.
- **Whole suite on the checkout with both steps:** {red} failing names.
'''
moved["note"] = ("A third defect of rule P7 repaired (found by the rehearsal of PRE-14.6; taken by the session under the owner's word "
                 + word + "): a moved end keeps the rounding number of the removed row's own end, not the gap. "
                 "Exact arithmetic, DuplicateRowsMovedEnd.lean (8 statements, compiled clean), DuplicateRowsMovedEndTests (6 red before, 7 green).")
(OUT / "amend_pre14_moved_end_repaired.json").write_text(json.dumps(moved, indent=1, ensure_ascii=False))

s146 = {"step": "PRE-14.6"}
row146 = "`.duplicateRows` joins `.all`. | The two invariant suites pass with the rule on; filter `PresolveTests`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |"
do146 = (" **Built and applied 2026-12-14 (owner: " + word + ").** Held back since 2026-12-13 for two findings of the step reviews; both repaired that day, and a third defect of the same move, found by this step's whole-suite rehearsal, too (row PRE-14.2). The author's kit: the line in `Rules.all`, the comments, `duplicateRowsAreInTheDefaultRules`, four pins of the default rules in `PresolveTests`. Added by the session after the rehearsal: three tests of the simplex target whose premise was that the default presolve leaves duplicate rows alone, the note `thePointOutsideItsBoundsByRuleSet` with both measurements, a comment on the finding test of G5, which passes again without a repair. Record: `handoff/redgreen-pre17/README.md`.")
done146 = (" **Green: " + tests146 + " tests of the filter.** The invariant tests print what the rule did: P7 fired once on the 60 random problems and 28 times on the 120 constructed ones. Whole suite with this step and PRE-17.1: " + red + " failing names, none of them a test that was green before.")
assert "|" not in do146 and "|" not in done146
s146["replace"] = [{"old": row146,
  "new": "`.duplicateRows` joins `.all`." + do146 + " | The two invariant suites pass with the rule on; filter `PresolveTests`." + done146 + " | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |"}]
s146["note"] = "Applied with PRE-17.1 after a whole-suite rehearsal in a scratch copy (179 failing names there, 180 before; the corpus tests run separately with the corpus linked in)."
(OUT / "amend_pre14_6_applied.json").write_text(json.dumps(s146, indent=1, ensure_ascii=False))

s171 = {"step": "PRE-17.1"}
s171["cells"] = [
 {"old": "repeat while something changed, at most `maxPasses` times. | `theRulesRunToAFixedPoint` and",
  "add": " **Built and applied 2026-12-14.** One line moved: P7 ran after P1's test and now runs after the empty rows and columns, before P8; nothing else was out of the order. The doubleton equations of `.reduceMILP` (§7.4) are not in `runPasses` and were left."},
 {"old": "`theRulesRunToAFixedPoint` and `aChainLongerThanThePassLimitLeavesAConsistentRemainder` pass with all rules on. | Fable 5.2 · high | no |",
  "add": " **Green: " + tests171 + " tests of the filter; both named tests pass unchanged (they passed before the move too).** New test `theRulesRunInTheOrderOfTheSpecification`: two rows of one column go to the singleton-row rule and not to P7 (2 firings and 1; red on the old order with 1 and 2). It shows P7 after the singleton rows only. Two counts brought up to date: the default rules merge 587 rows on the 100 planted instances, were 601 (13 planted rows leave by another rule first)."},
]
s171["note"] = "Built by Fable 5.2 at high effort in 4 minutes (112,146 tokens); with it RowAgainstABoundTests.theVerdictIsReadInTheColumnsUnits is green again under the default rules."
(OUT / "amend_pre17_1_applied.json").write_text(json.dumps(s171, indent=1, ensure_ascii=False))
print("three files written")
