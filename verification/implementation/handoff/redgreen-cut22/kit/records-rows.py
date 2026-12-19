#!/usr/bin/env python3
"""The "Built" texts of rows CUT-22.1 to CUT-22.5 and the amended Files line, by exact replacement.

Run from the package root: python3 -I records-rows.py [--check]. Each old text must occur once.
"""
import sys

PATH = "SPECIFICATION-v0.2.md"

FILES_OLD = ("`Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`, `HANDBOOK.md`. · *Design:* §6.10 · "
             "*Needs:* CUT-21, CUT-12, BEN-02")
FILES_NEW = ("`Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`, `HANDBOOK.md`; as built also "
             "`Sources/ZTronLPBranchAndBound/Cuts/Cuts.swift` (a doc comment), `Scripts/miplib/run-panel.py` "
             "(a paragraph of its docstring), `Tests/ZTronLPIntegrationTests/RunnerCutsFindingTests.swift` "
             "(the runner's tests), `Tests/ZTronLPBranchAndBoundTests/MIRCutTests+ReviewGaps.swift` (one test "
             "replaced) and `Tests/ZTronLPBranchAndBoundTests/MIRCutReviewFindingTests.swift` (failing tests "
             "of what is open). · *Design:* §6.10 · *Needs:* CUT-21, CUT-12, BEN-02")

B1 = (
    " Built 2026-12-19 by the session (Fable 5.2 · high) with steps 2 to 5, after group CUT-21 had ended: in a "
    "scratch copy first, tests first, each step's own cut of the files rehearsed there and then applied step by "
    "step (`handoff/redgreen-cut22/`, with the scripts in `kit/`). **No new proof was written, because the step "
    "adds no arithmetic:** every cut is one that `aggregatedMIRCuts` returns (CUT-20, CUT-21: "
    "`MIRRounding.lean`, `MIRAggregation.lean`) and that `Cut.clean` then relaxes, as it does a Gomory cut. As "
    "built: `MIRCuts.mirCuts(lp:x:limit:minEfficacy:)` and the same with `gate: inout WorkGate`. **Readings "
    "beyond the row's letter** (§13.17, item 52): (1) a parameter `minEfficacy:`, which `clean` needs and the "
    "row does not name; (2) `limit` counts the start rows tried and not the cuts returned, so one call can "
    "return more cuts than `limit`; (3) no call of `setEfficacy`: `clean(against:minEfficacy:at:)` stores the "
    "efficacy of the cleaned cut itself; (4) the gate is read after each start row, and a pending stop ends "
    "the separation with what was found so far; (5) a cut found from two start rows is returned twice, and "
    "the pool drops the second; (6) no tolerance is handed in, so items 50 (a) and 51 (b) stand as they were. "
    "The row's third clause is so read: the fixed-charge row of CUT-20.6 holds no integer column and is no "
    "start row; the start rows are the three variable-upper-bound rows, and the cover comes from one of them "
    "by one aggregation with the fixed-charge row. 3 tests more: the cuts are the cleaned cuts of the start "
    "rows, in their order; the efficacy handed in decides what is kept; a stop ends the separation after a "
    "start row. Red against a separator that returns nothing: 89 issues in 4 tests of 162; green: 162 of 162 "
    "pass (`cut22.1-*`). The step took 79 s."
)

B2 = (
    " Built 2026-12-19 by the session (Fable 5.2 · high), as step 1. As built: `CutLoop.separate(…gate:)` "
    "calls the separator after the Gomory round and the covers, when `options.isOn(.mir)` and no stop is "
    "pending: `MIRCuts.mirCuts(lp:x:limit: options.maxCutsPerRound, minEfficacy: options.minEfficacy, "
    "gate:)`; the cuts go to the pool with the others. Nothing else had to change: `CutSummary` counts by "
    "family since CUT-12, and the root runs the loop when `cuts.anyFamilyOn` since CUT-12 too. The separator "
    "reads the rows of the LP of the round, which holds the cuts of earlier rounds as rows; each of those is "
    "implied by the problem's rows and integrality (`C1` of `CutLoopRounds.lean`), so a cut read from them "
    "is too. **What is not the row's letter:** the doc comment of `Cuts.mir` in "
    "`Sources/ZTronLPBranchAndBound/Cuts/Cuts.swift`, a file the group's line did not name, said the loop "
    "separates no such cut and now says what it does; the test `mirAloneEntersTheLoopAndFindsNothing` of "
    "CUT-19, whose premise was that no separator exists, is replaced by `mirAloneEntersTheLoop`. 3 tests "
    "more: the round separates the three families in their order and MIR last; a gate that is stopped leaves "
    "the family untried; the loop applies the cuts and counts them. Red against the loop as it was: 82 "
    "issues in 4 tests of 166, the expectations with `mir` off passing before the step as the row says; "
    "green: 166 of 166 pass (`cut22.2-*`). The whole target `ZTronLPBranchAndBoundTests` after the step: 962 "
    "tests, 243 issues, the same failing names as before the group (`cut22.2-target.log`). A build with "
    "warnings as errors is clean in the scratch copy. The step took 108 s."
)

B3 = (
    " Built 2026-12-19 by a Sonnet 5.5 · high sub-agent in the scratch copy (91,774 tokens, 15 tool uses, "
    "11.0 minutes, which is over the 8 minutes of a step; brief in `handoff/redgreen-cut22/kit/brief-22.3.md`), "
    "then read, settled and applied by the session. **The test as the row states it fails, and the row's "
    "second clause is false as written** (§13.17, item 52; `cut22.3-row-as-stated-*`): with only `mir` on, "
    "`BranchAndBound` does not reach the objective of `mixedOptimum` on 1 of the 40 models of a debug build "
    "and on 3 of the 200 of a release build. On `mixed 4` and `mixed 20` the search ends with "
    "`.numericalFailure` (a node's LP point is integral within the tolerance, its integral point violates "
    "the problem, and no integer column is left to branch on), with both engines and with any gap; without "
    "cuts and with all three families it is optimal. That is the failure of item 48 with this family. On "
    "`mixed 94` the search reports `.optimal` at 43.938435271709245 where the oracle has 43.938436852427785: "
    "1.58e-6 below the minimum, with the right integers and a point that misses a row by 6.8e-8, inside the "
    "feasibility tolerance of 1e-7. **Settled without a repair, by the standing rule:** the test leaves "
    "these three models, by name, out of the comparison with `mir` on, and checks how many it left out; "
    "`theSearchWithMIRAloneLosesNoAnswer` (models 4 and 20) and "
    "`theSearchWithMIRReachesTheOptimumToTheRowsTolerance` (model 94) in `MIRCutReviewFindingTests.swift` "
    "fail on purpose. The first and third clauses hold: in a debug build 40 models, 37 with an optimal "
    "relaxation, a cut applied on 23 of them, 79 cuts, the largest `worstCutViolation` −1e-9; in a release "
    "build 200 models, 184, 104, 332 cuts, −1e-9; twenty runs are identical on four models. Red against "
    "cuts tightened by 5%: 244 issues in 6 tests of 167, 148 of them in this test "
    "(`cut22.3-red-mutant-scratch.log`); green: `MIRCutTests` 167 of 167 pass in a debug build of the "
    "checkout and in a release build of the scratch copy (the same bytes), and the finding suite has 30 "
    "failing names (29 in release) where it had 28. Applying it took 34 s."
)

B4 = (
    " Built 2026-12-19 by the session (Fable 5.2 · high), as step 1. As built: `cutsOptions(_:)` in the "
    "runner reads `on` as `Cuts.default`, `off` as `Cuts.none`, and a comma list of `gomory`, `cover`, `mir` "
    "as those families on top of `Cuts.none`; anything else, an empty value and an empty name of a list "
    "included, ends the runner with exit status 2 before the file is read and the line `Runner: "
    "ZTRONLP_CUTS=<value>: unknown name \"<name>\" (use on, off, or a comma list of gomory, cover, mir)`. The "
    "record's `cuts` is the value as it was given; `rootBoundBefore` and `rootBoundAfter` are written when a "
    "cut round ran and the numbers are finite. An unset variable still means no cuts (the finding of the "
    "review of CUT-18 stays open: the needle of its failing test, "
    "`anUnsetVariableLeavesTheInitializersDefault`, now reads the new line). **Files the group's line "
    "did not name:** the tests are in `Tests/ZTronLPIntegrationTests/RunnerCutsFindingTests.swift`, where "
    "the runner's tests are (`aListOfFamiliesIsEchoed`, `anUnknownNameIsAnErrorThatNamesIt`, "
    "`theRootBoundsAreRecorded`), and a paragraph of the docstring of `Scripts/miplib/run-panel.py`. Red "
    "against the runner as it was: 24 issues in 4 tests of 6; green: the three new tests and "
    "`RunnerCutsTests` pass, the two finding tests of CUT-18 fail on purpose (`cut22.4-*`). The row's "
    "command, with `--label cut22.4-mir`: `cuts` is `mir`, `rootBoundBefore` 983.167425263364, "
    "`rootBoundAfter` 1042.3154478607385, no solution at the limit of 15 s, 795 nodes (`cut22.4-panel.log`). "
    "The step took 70 s."
)

B5 = (
    " Built 2026-12-19: the two runs by the session, one after the other, with the release runner of the "
    "checkout (`cut22.5-panel-*.log`; records `.corpora/miplib2017/panel/cuts-base.jsonl` and "
    "`cuts-mir.jsonl`); the comparison and the handbook section by a Sonnet 5.5 · medium sub-agent (61,598 "
    "tokens, 6 tool uses, 1.8 minutes; brief in `handoff/redgreen-cut22/kit/brief-22.5.md`), its numbers "
    "read against the records by the session. `compare.py cuts-base cuts-mir` prints both and lists no "
    "regression. Root gap closed with `bbdual`: `aflow30a` (reference 1158, root bound 983.167425263364) "
    "11.8% without MIR and 39.4% with; `a1c1s1` (reference 11503.444125, root bound 997.5295833333208) "
    "43.0% without and 35.8% with. All four runs end at the limit of 15 s without a solution. **What the "
    "runs show beside the row's numbers** (§13.17, item 52): on `a1c1s1` the root bound is lower with MIR "
    "than without; `gt2` is solved in 146 nodes and 0.08 s without MIR and in 5147 nodes and 0.58 s with; "
    "the node rate on `aflow30a` falls from 164 to 36 a second. Two runs of 15 s decide none of these. The "
    "handbook had no section \"Gates of v0.2\"; it has one now, with this subsection. The step took 260 s."
)

ROWS = [
    ("an integral x* gives `[]`; the fixed-charge model of CUT-20.6 gives its cover. | Fable 5.2 · high | no |",
     "an integral x* gives `[]`; the fixed-charge model of CUT-20.6 gives its cover." + B1
     + " | Fable 5.2 · high | no |"),
    ("is positive; with `mir` off the summary is what it was. | Fable 5.2 · high | no |",
     "is positive; with `mir` off the summary is what it was." + B2 + " | Fable 5.2 · high | no |"),
    ("with `mir` on and off; twenty deterministic runs are identical. | Sonnet 5.5 · high | no |",
     "with `mir` on and off; twenty deterministic runs are identical." + B3 + " | Sonnet 5.5 · high | no |"),
    ("writes a record with `cuts` equal to `mir` and both root bounds. | Fable 5.2 · high | no |",
     "writes a record with `cuts` equal to `mir` and both root bounds." + B4 + " | Fable 5.2 · high | no |"),
    ("on `aflow30a` and `a1c1s1` for both labels. | Sonnet 5.5 · medium | Opus 5.5 · high, the whole group |",
     "on `aflow30a` and `a1c1s1` for both labels." + B5
     + " | Sonnet 5.5 · medium | Opus 5.5 · high, the whole group |"),
]


def main() -> int:
    check = "--check" in sys.argv
    text = open(PATH, encoding="utf-8").read()
    pairs = [(FILES_OLD, FILES_NEW)] + ROWS
    for old, new in pairs:
        if "|" in new.replace(" | Fable 5.2 · high | no |", "").replace(" | Sonnet 5.5 · high | no |", "") \
                     .replace(" | Sonnet 5.5 · medium | Opus 5.5 · high, the whole group |", ""):
            print("a pipe inside a cell:", old[:50])
            return 1
        count = text.count(old)
        if count != 1:
            print(f"{count} occurrences of: {old[:70]}")
            return 1
        text = text.replace(old, new)
    if check:
        print("all", len(pairs), "texts found once; nothing written")
        return 0
    open(PATH, "w", encoding="utf-8").write(text)
    print("written:", len(pairs), "replacements")
    return 0


if __name__ == "__main__":
    sys.exit(main())
