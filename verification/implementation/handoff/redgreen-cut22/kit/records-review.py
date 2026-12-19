#!/usr/bin/env python3
"""The records of the close of group CUT-22: the review's sentence in row CUT-22.5, a sentence of
row CUT-22.3, §13.17 item 52, the notes section and the handoff's first bullet.

Run from the package root: python3 -I records-review.py [--check]. Each old text must occur once.
"""
import sys

SPEC = "SPECIFICATION-v0.2.md"
NOTES = "verification/implementation/NOTES.md"
HANDOFF = "verification/implementation/HANDOFF.md"

REVIEW = (
    " **Review** (Opus 5.5 · high, the whole group, 2026-12-19; 156,039 tokens, 27 tool uses, 7.3 minutes; "
    "`handoff/review-cut22/report.md`; it read a copy of the package after step 5 and ran the release runner "
    "on 1,470 small models of its own, on both engines, against HiGHS): 6 findings, one high, one medium, four "
    "low; 4 settled and 2 open, with no line under `Sources` or `Scripts` changed after step 5 "
    "(`handoff/review-cut22/SETTLED.md`). No cut that removes an optimum was found: with `mir` alone none of "
    "2,940 runs reported an optimum more than 1e-6 (relative) from HiGHS's, and none a wrong infeasibility. "
    "**Finding 1, high, open and not repaired** (the standing rule: a finding is a failing test until the "
    "owner decides): with `gomory` and `mir` on together the search does not end on a lot-sizing model of "
    "four binaries that every other setting solves in at most 5 nodes. Reproduced by the session with the "
    "release runner: in 3 s, 195,976 nodes with 26 LP iterations in all, two nodes open, the incumbent "
    "69.9273 where the optimum is 63.9373; the status is `feasible` at the time limit and the bound reported "
    "is valid, so nothing wrong is claimed. `theSearchWithGomoryAndMIREnds` fails on purpose; the cause is "
    "not found; item 52 (b). `gomory,cover,mir`, the setting of this step's `cuts-mir`, is one of the two. "
    "**Settled:** (2, medium) the runner's tests let `mir` read as `gomory` and `cover` passed over: "
    "`eachNameTurnsOnItsOwnFamily` compares the runner's root bounds with the library's, bit for bit, for "
    "seven lists on a knapsack where each list leaves a bound of its own; both mutants were run, and each "
    "passes the older tests and fails this one (`handoff/redgreen-cut22/cut22-review-mutants.txt`); (3, low) "
    "the handbook now says that on `a1c1s1` the bound \"after\" is most likely that of the rounds that fit in "
    "15 s, read from the times, since the record has no count of rounds; (5, low) the three models that step "
    "3's test leaves out are held to what was measured on them; (6, low) a sentence of "
    "`mirAloneEntersTheLoop` that nothing asserted is asserted. **Open:** (4, low) `CutSummary.separated` "
    "counts a cut once for every start row that leads to it: `aCutFoundTwiceIsSeparatedOnce`; item 52 (e). "
    "**Beside its findings** the review measured item 48's failure with `mir` alone on 4 of about 490 "
    "lot-sizing models, the kind the cuts are for: `theSearchWithMIRAloneLosesNoAnswerOnALotSizingModel`; "
    "item 52 (c). **At the group's end:** `MIRCutTests` 168 of 168 in a debug build of the checkout and in a "
    "release build of a scratch copy with the same bytes; `MIRCutReviewFindingTests` 33 tests failing on "
    "purpose (32 in a release build), 5 of them this group's; `RunnerCutsTests` 5 of 5, the two failing tests "
    "of CUT-18 beside them; the build with warnings as errors clean in the scratch copy; the lint fails on "
    "lines of other files, none in the group's (`handoff/redgreen-cut22/README.md`)."
)

ITEM52 = '''
52. **What group CUT-22 leaves open: what the search does with the mixed-integer rounding cuts,
    and choices beyond the rows' letter (§6.10; found by the row's own test and by the review
    of the group, 2026-12-19; one high).** `Cuts.mir` is off by default and so are cuts
    (`cuts: .none`), so only a search that was asked for the family is concerned. No cut that
    removes a point of its model was found: every cut the loop applied on 200 small models
    holds at every point by the mixed enumeration, and of 2,940 runs of the reviewer's with
    `mir` alone none reported an optimum more than 1e-6 (relative) from HiGHS's. Each point
    has a test that fails on purpose in `MIRCutReviewFindingTests`, or a test that pins what is
    built; the records are `handoff/redgreen-cut22/README.md` and `handoff/review-cut22/`
    (`report.md`, `SETTLED.md`).
    (a) *The optimum reported can be below the true one by more than 1e-6* (low). On
    `mixedModel(94)` the search with `mir` alone ends `.optimal` at 43.938435271709245 where
    the minimum is 43.938436852427785, with the right integers: the point is that of the
    loop's last re-solve, it misses a row by 6.8e-8, inside the feasibility tolerance of 1e-7,
    and on this model that much of a row is worth 1.58e-6 of the objective. Row CUT-22.3 asks
    for 1e-6, which the search does not promise. The ways: the row's number read against the
    tolerance (what the test does now for this model, 2e-6); or the incumbent's point solved
    once more without the cuts. `theSearchWithMIRReachesTheOptimumToTheRowsTolerance`.
    (b) *With `gomory` and `mir` on together the search does not end* (high: an answer lost,
    though nothing wrong is claimed). On a lot-sizing model of four periods (the reviewer's
    seed 1283: capacity 11.5, demands 5.7, 5.92, 1.85, 5.12) the search without cuts is
    optimal in 5 nodes and with each family alone in at most 3; with `gomory,mir` and with
    all three families it runs to its limit: in 3 s, 195,976 nodes with 26 LP iterations in
    all, two nodes open, the incumbent 69.9273 where the optimum is 63.9373, the bound
    63.93729769. A tree over four binaries has 31 nodes at most, so nodes are processed again
    without an LP being solved. One model of the reviewer's 1,470. The cause is not found;
    the review's guess is a cut aggregated from the rows of Gomory cuts. `gomory,cover,mir`
    is the setting of the panel's `cuts-mir` (CUT-22.5), so the gate that decides whether
    `mir` joins the defaults is measured with it. `theSearchWithGomoryAndMIREnds`; the half
    that holds is `theReviewsLotSizingModelsAreSolvedByTheOtherSettings`.
    (c) *Item 48's failure with this family alone* (high by the rubric; the owner's word on
    item 48 is that it waits for the sweep). With `mir` alone the search ends
    `.numericalFailure` ("integral within the integrality tolerance, but its integral point
    violates the problem as given and no integer column is left to branch on") on 2 of the 200
    small mixed models of row CUT-22.3 (`mixedModel(4)`, `mixedModel(20)`), which is why that
    row's test as stated fails, and on 4 of about 490 lot-sizing models of the reviewer's
    (its seeds 50, 695, 779, 977), the kind of model these cuts are for. Without cuts each is
    optimal. `theSearchWithMIRAloneLosesNoAnswer`,
    `theSearchWithMIRAloneLosesNoAnswerOnALotSizingModel`; `mirCutsAreValidInTheLoop` leaves
    the three models of (a) and (c) out of the row's comparison by name and holds them to
    what was measured.
    (d) *The separator beyond the row's letter* (CUT-22.1): `limit` counts the start rows
    tried, so a call can return more cuts than `limit` (up to five a start row); a parameter
    `minEfficacy:`; no `setEfficacy`, since `clean` stores it; the gate is read between start
    rows and nowhere below; no tolerance is handed in, though the loop has the search's
    (items 50 (a) and 51 (b) stand: a search with another integrality tolerance branches on a
    column that no row starts from).
    (e) *`CutSummary.separated` counts a cut once for every start row that leads to it* (low):
    the count is taken before the pool drops what it holds already, and on the fixed-charge
    model one round counts 3 where 1 cut was found. The ways: count after the pool; a
    separator that returns a cut once; or the summary's comment says that duplicates count.
    `aCutFoundTwiceIsSeparatedOnce`.
    (f) *What the two panel runs show and do not decide* (CUT-22.5; quick panel, 15 s,
    `bbdual`): the root gap closed on `aflow30a` is 39.4% with MIR against 11.8%, and its node
    rate falls from 164 to 36 a second; on `a1c1s1` it is 35.8% against 43.0%, most likely
    because fewer of the more costly rounds fit in the limit (one node and the whole 15 s in
    both records); `gt2` takes 5147 nodes and 0.58 s with MIR against 146 and 0.08 s. The
    record has neither the number of rounds nor the loop's seconds, so the panel cannot say
    when a loop was ended by the limit: a field each is the reviewer's repair, not built (the
    row names two fields).
    (g) *What a round costs is not measured*: up to 100 start rows a round, up to five bases
    each, a complementation pass that is quadratic in the row (item 50 (g)), and no gate below
    a start row. On a MIPLIB-sized row a round could outlast a pending stop by the time of
    one start row.
    (h) *The runner beyond the row's letter* (CUT-22.4): an empty value and an empty name in
    a list are unknown names; `on` and `off` are whole values and unknown inside a list; the
    record does not name the families that ran, so the test of the names compares root
    bounds; `anUnknownNameIsAnErrorThatNamesIt` uses `clique` as an unknown name, which row
    CUT-23.5 makes a known one.
'''

NOTES_SECTION = '''
## MIR in the loop (CUT-22.1 to CUT-22.5) and its review — for CUT-23, the sweep, the owner

Written on 2026-12-19. Records: `handoff/redgreen-cut22/README.md` (the order of the work, the
logs, the kit), `handoff/review-cut22/` (`report.md`, the review of the group by
Opus 5.5 · high; `SETTLED.md`, what became of its six findings). No Lean file: the group adds no
arithmetic (every cut is one of CUT-20 and CUT-21, relaxed by `Cut.clean` as a Gomory cut is;
the loop's rows are implied, `C1` of `CutLoopRounds.lean`). Nothing is committed. Open, told to
the owner once: §13.17 item 52.

**What was built**

- `MIRCuts.mirCuts(lp:x:limit:minEfficacy:)` and the same with `gate: inout WorkGate`
  (`Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, section "CUT-22.1"): the integer flags
  and `variableUpperBounds` once, `startRows(...).prefix(limit)`, `aggregatedMIRCuts` for each,
  every cut through `clean(against:minEfficacy:at:)`; the gate is read after each start row.
  `limit` counts start rows, not cuts. The same cut can come back once a start row.
- `CutLoop.separate(…gate:)` calls it third, after Gomory and the covers, when
  `options.isOn(.mir)` and no stop is pending, with `options.maxCutsPerRound` and
  `options.minEfficacy`. Nothing else of the loop changed; `CutSummary` counts by family and
  the root runs the loop when `cuts.anyFamilyOn`, both since CUT-12.
- The runner: `ZTRONLP_CUTS` is `on`, `off` or a comma list of `gomory`, `cover`, `mir` on top
  of `Cuts.none` (`cutsOptions` in `Scripts/miplib/Sources/Runner/main.swift`); another name
  ends the runner with status 2 before the file is read; the record echoes the value and has
  `rootBoundBefore` and `rootBoundAfter` when a round ran.
- `HANDBOOK.md` has a section "Gates of v0.2" with the two panel runs of CUT-22.5.

**What CUT-23 is handed**

- **A family enters the loop in four places**: a case of `CutFamily`, a switch in `Cuts` (off in
  `Cuts.none`, whose comment says so, and in `isOn`, which does not compile until the case is
  handled), a block in `CutLoop.separate(…gate:)` guarded by `options.isOn(...)` and
  `gate.pendingStop == nil`, and a name in the runner's `cutsOptions`. The tests to copy the
  form of: `theRoundSeparatesMIRCutsAfterTheOthers` (the order of the families, by calling
  `separate` with one family and with all), `aStoppedGateLeavesTheMIRFamilyUntried`,
  `theLoopAppliesMIRCuts`, and in the runner's tests `eachNameTurnsOnItsOwnFamily`.
- **`anUnknownNameIsAnErrorThatNamesIt` uses `gomory,clique` as its unknown name.** Row
  CUT-23.5 makes `clique` a known one: that line of the test must take another name then, and
  the error text of the runner lists the names.
- **`eachNameTurnsOnItsOwnFamily` compares with the library bit for bit**: a debug build of
  the tests against the release runner, on a knapsack of six binaries on which the seven
  lists leave seven bounds. A new name wants a model on which its family moves the root
  bound, and the check that the lists still differ.
- **The runner must be rebuilt** (`swift build -c release --package-path Scripts/miplib`)
  before its tests mean anything; without the binary the suite is skipped.
- **Row CUT-22.3's test fails as the row states it.** If CUT-23.6 is written the same way
  ("the optimum equals … with `clique` on and off"), expect item 48's failure to show there
  too, and say so in the row before the test is bent.

**What is open** (each a failing test in `MIRCutReviewFindingTests`, section "Group CUT-22")

- With `gomory` and `mir` together the search does not end on a lot-sizing model of four
  binaries (high; item 52 (b)): `theSearchWithGomoryAndMIREnds`, 2 s a setting while it fails.
  `MIRCutTests.reviewLotSizing1283()` is the model, read from the MPS text the runner read, so
  rows and columns are in the same order. Not looked into: which node is processed again.
  Where to start: `nodesOpen` stays 2 and no LP iteration is spent, so the tree takes a node,
  solves nothing and puts it or its like back.
- With `mir` alone the search gives up (item 48's failure) on `mixedModel(4)`, `mixedModel(20)`
  and on lot-sizing models (`reviewLotSizing50()`); item 52 (c).
- On `mixedModel(94)` the optimum reported is 1.58e-6 below the true one; item 52 (a).
- `separated` counts duplicates; item 52 (e).

**Costs of the agents**: the test of step 3, 91,774 tokens and 11.0 minutes (Sonnet 5.5 · high);
the comparison and the handbook section of step 5, 61,598 tokens and 1.8 minutes
(Sonnet 5.5 · medium); the review of the group, 156,039 tokens and 7.3 minutes
(Opus 5.5 · high). The five steps took 551 s on the journal's clock (79, 108, 34, 70, 260); the
agent of step 3 ran before its step was opened in the journal, and its 11 minutes are over the
8 of a step.
'''

HANDOFF_BULLET = '''- **CUT-22 built, applied and reviewed on 2026-12-19; CUT-23 is not started: its needs are
  not built** (at the owner's word, "From specification-v0.2.md implement CUT-22 and CUT-23";
  Fable 5.2, the rows' agents for steps 3 and 5, the row's review by Opus 5.5 · high).
  The separator `MIRCuts.mirCuts(lp:x:limit:minEfficacy:)` is in `Cuts/MIRCuts.swift`,
  `CutLoop.separate` calls it third when `Cuts.mir` is on (off by default), the runner's
  `ZTRONLP_CUTS` takes `on`, `off` or a comma list of `gomory`, `cover`, `mir` and records the
  root bounds, and `HANDBOOK.md` has "Gates of v0.2" with the two quick-panel runs (root gap
  closed: `aflow30a` 11.8% without MIR and 39.4% with; `a1c1s1` 43.0% and 35.8%). **One high
  finding of the review is open and not repaired: with `gomory` and `mir` on together the
  search does not end on a lot-sizing model of four binaries** (§13.17 item 52 (b);
  `theSearchWithGomoryAndMIREnds`; reproduced, the cause not looked for). Row CUT-22.3's test
  fails as the row states it (item 48's failure with `mir` alone on 2 of 200 models, and an
  optimum 1.58e-6 off on a third): three models are left out by name and held to what was
  measured, with failing tests. State: `MIRCutTests` 168 of 168 (debug in the checkout,
  release in a scratch copy); `MIRCutReviewFindingTests` 33 tests **failing on purpose** (5
  of them this group's); `RunnerCutsTests` 5 of 5; strict build clean in a scratch copy;
  reviews owed: none. No Lean file (no new arithmetic). **Nothing is committed.**
  **CUT-23 (clique cuts) cannot start**: `python3 -I Scripts/step.py start CUT-23.1` refuses,
  "CUT-23 needs PRB-02 … CUT-23 needs MPR-02": the clique table (PRB-02) does not exist, and
  neither PRB-01, MPR-01 nor MPR-02 has a step started; the presolve lane they stand on is
  stopped at PRE-21 (item 42). Put to the owner on 2026-12-19, once. Read the notes section
  "MIR in the loop (CUT-22.1 to CUT-22.5) and its review" before CUT-23. For the owner, told
  once: §13.17 item 52. Records: `handoff/redgreen-cut22/README.md`,
  `handoff/review-cut22/report.md`, `handoff/review-cut22/SETTLED.md`.
'''


def main() -> int:
    check = "--check" in sys.argv
    spec = open(SPEC, encoding="utf-8").read()
    notes = open(NOTES, encoding="utf-8").read()
    handoff = open(HANDOFF, encoding="utf-8").read()

    def once(text, old, new, name):
        count = text.count(old)
        if count != 1:
            raise SystemExit(f"{count} occurrences in {name} of: {old[:70]!r}")
        return text.replace(old, new)

    if "|" in REVIEW:
        raise SystemExit("a pipe inside a cell")
    spec = once(spec, "The step took 260 s. | Sonnet 5.5 · medium | Opus 5.5 · high, the whole group |",
                "The step took 260 s." + REVIEW + " | Sonnet 5.5 · medium | Opus 5.5 · high, the whole group |", SPEC)
    spec = once(
        spec,
        "the test leaves these three models, by name, out of the comparison with `mir` on, and checks how many it "
        "left out;",
        "the test leaves these three models, by name, out of the row's comparison with `mir` on, checks how many it "
        "left out, and since the review of the group holds them to what was measured (the search gives up, or it "
        "ends within 2e-6);", SPEC)
    spec = once(spec, "`theCheaperBoundPaysForWhatIsRounded`.\n\n## Appendix A — Public declarations added",
                "`theCheaperBoundPaysForWhatIsRounded`.\n" + ITEM52 + "\n## Appendix A — Public declarations added", SPEC)
    if "## MIR in the loop (CUT-22.1 to CUT-22.5)" in notes:
        raise SystemExit("the notes section is there already")
    notes = notes.rstrip("\n") + "\n" + NOTES_SECTION
    handoff = once(handoff, "- **CUT-21 built, applied and reviewed on 2026-12-18** (at the owner's word,",
                   HANDOFF_BULLET + "- **CUT-21 built, applied and reviewed on 2026-12-18** (at the owner's word,",
                   HANDOFF)
    handoff = once(handoff, "**Nothing calls them yet: CUT-22 (the\n  separator and its wiring into the cut loop) is next in this line.**",
                   "**CUT-22 (the\n  separator and its wiring into the cut loop) calls them since 2026-12-19: the bullet above.**", HANDOFF)
    if check:
        print("every text found once; nothing written")
        return 0
    open(SPEC, "w", encoding="utf-8").write(spec)
    open(NOTES, "w", encoding="utf-8").write(notes)
    open(HANDOFF, "w", encoding="utf-8").write(handoff)
    print("written:", SPEC, NOTES, HANDOFF)
    return 0


if __name__ == "__main__":
    sys.exit(main())
