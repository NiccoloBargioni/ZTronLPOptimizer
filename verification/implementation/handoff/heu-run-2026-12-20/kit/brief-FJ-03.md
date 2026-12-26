# Brief: group FJ-03 — Feasibility Jump: scores, moves and weights (steps FJ-03.1 to FJ-03.6)

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` and follow it.

- **Lane:** `fj`. **Your copy:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/fj`
  (built; groups FJ-01 and FJ-02 are in it, green).
- **Design:** §8.1 and §8.3 of `SPECIFICATION-v0.2.md` (`grep -n "^### 8.3" SPECIFICATION-v0.2.md`).
- **Rows:** `grep -n "^| FJ-03" SPECIFICATION-v0.2.md` (the group header is two lines above the
  first). Build FJ-03.1 to FJ-03.6, in that order, one at a time.
- **Read first, in full:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/notes-FJ-01.md`
  and `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/notes-FJ-02.md` (what the two
  authors before you left: the layout of the state, the invariants, the traps), then
  `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift` and the test file.
- **Files (yours alone):**
  - `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift`
  - `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift` (append to the suite, above
    its last section "Settled findings")
  - your section of `Sources/ZTronLPBranchAndBound/Constants.swift`, opened by
    `// MARK: - Feasibility Jump (§8.3)`: the 25 of the sample, the 0.001, the 1.01, the 1e20
    and the 1e-20 of the rows are named constants there, each with a `/// Protects:` line
    (lint D14 refuses a literal with a negative exponent outside a `Constants.swift`)
  - the findings suite `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift`
    (it exists; add yours below the others; change none of theirs)
- **The filter:** `swift test --filter FeasibilityJumpTests`
- **Snap after each step** (k = 1…6):
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh fj FJ-03.k Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift Sources/ZTronLPBranchAndBound/Constants.swift '?Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift'`
  Red and green logs go to `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FJ-03.k/`.
- After step 6 run `Scripts/lint.sh` in your copy and keep its output as `lint.log` in the
  step folder: none of its lines may name a file of yours (it exits 1 on files that are not).

## The mathematics

The jump values and scores are proved in
`/Users/admin/Documents/ZTronLPOptimizer/verification/lean/FeasibilityJump.lean` (group
FJ-02 built them). This group adds bookkeeping: which scores are stale after a move or a
weight change, and when. If you rest on a claim such as "a column's score can only change
when a row it is in changed its activity or its weight", that is the definition of the score
(it reads only the column's own rows, their activities and weights, `objectiveWeight` and the
column's value and bounds): say so in the doc comment and make the test of FJ-03.3 the check
(every `jumpValue` and `score` against a full recomputation after each move). Anything
beyond that is an assumption: COMMON.md says what to do then.

## HiGHS, and where the rows state another rule (the rows win; say what you did)

`highs/mip/feasibilityjump.hh` in `/private/tmp/claude-501/s/225754098142/scratchpad/highs-src/HiGHS`:
`selectVariable` (line 595), `updateWeights` (line 648), `doVariableMove`, `updateGoodMoves`.

- **The sample (FJ-03.2).** HiGHS draws `min(25, good.count)` indices with replacement,
  `rng() % good.count`, and keeps the first best score. The row: up to 25 draws, the best
  score, ties to the lower column; with probability 0.001 the first drawn. Say in which order
  the generator is consulted (it is part of what "equal seeds return equal columns" fixes).
- **Which columns are recomputed after a move (FJ-03.3).** The row says: every column of
  each row of the moved column "whose violation or slack changed". Every row of the moved
  column with a nonzero entry changes its activity, hence its slack, unless the move is by 0;
  read the row that way unless you can show a cheaper rule that keeps the test exact.
- **The weight bump (FJ-03.4).** HiGHS divides the increment by a decay below 1; the row
  multiplies by 1.01. HiGHS rescales the increment as well; the row says so too.
- **After a bump HiGHS forces a move** in a random violated row whatever its score. The
  rows' `step()` (FJ-03.6) only bumps. Build the rows.

## Points the rows leave open (settle each as COMMON.md says, and report it)

- **Liveness of a local minimum.** A step that bumps must cost work, or a run that can never
  improve never passes its budget (FJ-04.1 ends a run on `work`). Think of: a violated row
  with no entry (`0 ≥ 1`); a violated row whose columns are all at the bound that helps; no
  column at all. Decide what `bumpWeights()` and the handling of FJ-03.5 add to `work` so
  that every `step()` adds at least 1, say what HiGHS counts (`dt`, `totalEffort`), and write
  a test for the empty violated row. If the rows' letter leaves `work` unchanged there, that
  is a finding (a failing test), not something to repair silently: the letter of FJ-03.4 is
  "recompute the columns of those rows", and a recompute adds the column length.
- **`good` and ties.** `good` holds exactly the columns with `score > 0`. Its order is
  history order (swap-remove), which is deterministic; say so.
- **The rescale (FJ-03.4)** multiplies every weight, the increment and `objectiveWeight`;
  the scores and `weightedViolation` scale with them. Decide whether they are recomputed or
  scaled, and test that after the rescale every stored score equals a full recomputation.
- **A candidate (FJ-03.5)** stores the values and the objective as they are at that moment;
  FJ-04.3 will pass them to `IncumbentRule.admits`. "No violated row" is `violatedRows.isEmpty`.
- **`Step`** is an internal enum (`moved`, `bumped`, `candidate`).

## What later groups will do with this (read their rows, build none of it)

FJ-04: `run(budget:gate:)` calls `step()` with a gate tick each time and ends on `work`;
`search` restarts from the best point with unit weights; acceptance by `admits`. FPR-02.2
starts a run from a given assignment with a tenth of the budget.
