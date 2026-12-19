#!/usr/bin/env python3
"""make_amend6.py: the amendment of row CUT-21.6 for the closing review: the row's review text,
the changes to §13.17 item 51, the group's section of NOTES.md and the journal's note."""
import json, sys, pathlib
S = '/private/tmp/claude-501/s/522799068946/scratchpad/settle/'
sys.path.insert(0, S)
from item51_edits import EDITS
A = pathlib.Path('/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/amendments')
review = (" **Review** (Fable 5.2 · xhigh, the whole group, 2026-12-18; 295,124 tokens, 31 tool uses, 13.2 minutes; `handoff/review-cut21/report.md`; it read the checkout after the settlement of the five step reviews, and checked a port of `partner` and `aggregate` in exact fractions): no critical or high finding; no exact point of the problem removed by a returned cut, no trap, no hang (87,546 aggregations in chains of up to four over five ranges of magnitude, none not implied). 11 findings, 2 medium (both of failing tests of the settlement) and 9 low; 10 settled and 1 open, with no line of code changed (`handoff/review-cut21/SETTLED.md`). The two medium ones: three failing tests pinned one repair, or could not pass by the natural one, and now ask for the outcome alone (`aRoundingResidueIsNotTheNextColumnToCancel`) or take the tolerance and the variable bounds as an argument (`aColumnTheSearchBranchesOnIsFractional`, `aColumnOnItsVariableBoundIsNotTheOneToCancel`). Test gaps: 7 tests more in `MIRCutTests+ReviewGaps.swift` (the price of a residue of unknown sign, and of one that is no double; the `integer:` flags of `aggregatedMIRCuts`; a stored zero and the order of a column's rows in `partner`; a multiplier that does not cancel; a product too small to certify), with 11 mutants in a scratch copy: 10 killed by their new test, each passing every test there was before, 1 that cannot be told from the code (`cut21-group-mutants.tsv`). Sentences: eight passages corrected, among them that `aggregate` takes any multiplier and drops what is left on the column for its price, and that the two runs of this row's test share a process and could not show an order taken from a hashed collection (the code takes none). **Open:** (7, low) the lower bound pays wherever a column has one, whatever it costs (0.056 on a column in [−1e15, 5], where the upper bound would pay 2.8e-16): `theCheaperBoundPaysForWhatIsRounded` fails on purpose; §13.17, item 51 (j). The reviewer would also have \"the next farthest column is not tried\" among the open findings: it has its failing test now (`whenTheFarthestColumnHasNoRowTheNextIsTried`, item 51 (h)). At the end: `MIRCutTests` 158 of 158 in a debug and in a release build (the counted tests of the release build: a cut that needs an aggregation on 100 of 100 lot-sizing models; 180 cuts on the 100 mixed models of this row, 106 of them of aggregated bases on 36 models, the largest violation at a point of a model 2.2e-16); `MIRCutReviewFindingTests` 28 tests failing on purpose, 9 of them of this group.")
assert '|' not in review
notes = open(S + 'notes_cut21.md').read()
state = """**State at the end**: `MIRCutTests` 158 of 158 in a debug and in a release build;
`MIRCutReviewFindingTests` 28 tests failing on purpose (12 of CUT-19, 7 of CUT-20, 9 of CUT-21;
27 in a release build, where one of CUT-19 is not compiled); `CutTests`, `CutOptionsTests` and
the three other green cut suites 456 of 456 after the step reviews were settled (what came
after changed comments and tests of this group alone); the build with warnings as errors clean
in a scratch copy of the final state; `Scripts/lint.sh` names no file of the group; reviews
owed: none. Only `verification/lean/MIRAggregation.lean` is committed (51802551).

**Costs of the agents**: the Lean file 130,743 tokens, 4.5 minutes (Opus 5.5 · high); one read
of HiGHS's source, 42,735 tokens and 0.9 minutes for its first turn (the second, a
correction, was not reported); the five step reviews 534,199 tokens, 21.4 minutes together
(Opus 5.5 · high); the closing review 295,124 tokens, 13.2 minutes (Fable 5.2 · xhigh). The six
steps took 783 s on the journal's clock."""
assert notes.count('@STATE@') == 1 and notes.count('@') == 2
notes = notes.replace('@STATE@', state)
note = ("Closing review of group CUT-21 recorded (Fable 5.2 xhigh, 295,124 tokens, 13.2 min; it read the checkout after the settlement of the five step reviews): no critical or high finding; 87,546 aggregations in chains of up to four in exact fractions, none not implied. 11 findings (2 medium, both of failing tests of the settlement; 9 low): 10 settled with no code line changed (three failing tests stated anew so that they ask for the outcome and not for one repair; 7 tests more in MIRCutTests+ReviewGaps.swift; 8 passages of comments; 11 mutants in the scratch copy, 10 killed, 1 that cannot be told from the code), 1 open (finding 7: the lower bound pays whatever it costs; theCheaperBoundPaysForWhatIsRounded; 13.17 item 51 (j)). A failing test more for item 51 (h), at the reviewer's word (whenTheFarthestColumnHasNoRowTheNextIsTried). At the end MIRCutTests 158 of 158 in debug and release; MIRCutReviewFindingTests 28 failing on purpose (9 of CUT-21). Records: handoff/review-cut21/report.md, SETTLED.md, SETTLED-steps.md; handoff/redgreen-cut21/README.md.")
data = {"step": "CUT-21.6",
        "cells": [{"old": "green: 140 of 140 pass (`cut21.6-*`). The step took 75 s. | Fable 5.2 · high", "add": review}],
        "replace": [{"old": o, "new": n} for o, n in EDITS],
        "section": "## The aggregation of rows of MIR (CUT-21.1 to CUT-21.6) and their reviews — for CUT-22, the owner",
        "notes": notes, "note": note}
(A / 'amend_cut21_6_review.json').write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n")
print('written', len(review), len(notes))
