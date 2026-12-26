# Brief: group FJ-02 — Feasibility Jump: jump values (steps FJ-02.1 to FJ-02.6)

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` and follow it.

- **Lane:** `fj`. **Your copy:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/fj`
  (built; group FJ-01 is in it, green: 5 tests in `FeasibilityJumpTests`).
- **Design:** §8.1 and §8.3 of `SPECIFICATION-v0.2.md` (`grep -n "^### 8.3" SPECIFICATION-v0.2.md`).
- **Rows:** `grep -n "^| FJ-02" SPECIFICATION-v0.2.md` (the group header is two lines above the
  first). Build FJ-02.1 to FJ-02.6, in that order, one at a time.
- **Read first, in full:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/notes-FJ-01.md`
  (what the author of FJ-01 left for you: the layout of the state, the invariants, the traps;
  and how row FJ-01.2 was amended), then `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift`
  and the test file.
- **Files (yours alone):**
  - `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift`
  - `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift` (append to the suite)
  - your section of `Sources/ZTronLPBranchAndBound/Constants.swift`, opened by
    `// MARK: - Feasibility Jump (§8.3)` (not opened yet: FJ-01 needed no constant)
  - the findings suite `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift`
    (it exists, with the tests of the author of FJ-01; add yours below them; change none of
    theirs)
- **The filter:** `swift test --filter FeasibilityJumpTests`
- **Snap after each step** (k = 1…6):
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh fj FJ-02.k Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift Sources/ZTronLPBranchAndBound/Constants.swift '?Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift'`
  Red and green logs go to `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FJ-02.k/`.

## The mathematics of this group is proved: build what the Lean file states

`/Users/admin/Documents/ZTronLPOptimizer/verification/lean/FeasibilityJump.lean` (core Lean,
compiled, committed; read its header and the statements you use; do not change it). The
function of one column's value v, the others fixed, is
`F(v) = objectiveWeight·c_j·v + Σ_i w_i·violation_i(v)`, with the **plain** violation
`max(rl − act, act − ru, 0)` (row FJ-01.2 as amended: nothing is zeroed inside the tolerance).

- `A_interval`: the values for which a row holds are the interval of row FJ-02.1 (ends
  swapped for a < 0, an infinite side gives an infinite end). The row's two hand cases are
  `A_instance1` and `A_instance2`.
- `B_model`, `B_jump`: each row's term is `w·abs(a)` times the distance of v from that
  interval; the slope of F rises by `w_i·abs(a_ij)` at each finite end. **Hypothesis the rows
  do not state:** a ranged row's sides are in order, `rl ≤ ru` (`B_split`, `Ordered`). Decide
  what the code does with a row whose sides are crossed (a test for it; a finding if a
  generated model can hold one), and say so.
- `C3_base`: the slope to the left of every breakpoint is `objectiveWeight·c_j − Σ w_i·abs(a_ij)`
  over the rows **with a finite lower end**. That is what row FJ-02.2 means by "minus the
  weights of the rows violated to the left of everything": the sum carries `abs(a_ij)`, as the
  slope changes do.
- `C2_min`, `C4_walk`: the first breakpoint in [xl, xu] at which the slope turns nonnegative
  is a minimizer (row FJ-02.3); the slope between two neighbouring breakpoints is constant.
- `E_jump`: for an integer column the minimum over the integers in [xl, xu] is at `⌊p⌋` or
  `⌈p⌉`, p the continuous jump value: row FJ-02.4 **as amended** (read the row; its old text
  is refuted by `D_rule_false`). `E_flat`: on a flat stretch every point is a minimizer
  (row FJ-02.5's tie rule picks among them).

Anything you need beyond these statements is an assumption: COMMON.md says what to do then.

## Points the rows leave open (settle each as COMMON.md says, and report it)

- **An infinite bound and a slope that never turns.** Row FJ-02.3 says "a bound when it never
  does"; an infinite bound is not a value a column can take. HiGHS
  (`highs/mip/feasibilityjump.hh`, `JumpMove::updateValue`, lines 327–442) only ever returns a
  breakpoint, a finite bound, or the current value when there is no breakpoint. Take HiGHS's
  pick unless a row says otherwise, write a test for it, and say what you did.
- **Ties (FJ-02.5)** are among *equal* minimizers. Say in the doc comment how equality is
  decided in floating point (a slope that is exactly 0 on a stretch; two integers whose
  values of F are equal as computed) and keep the row's two cases exact.
- **FJ-02.6's score** is the fall of `weightedViolation + objectiveWeight·c·x`, and its test
  compares it with the measured difference of the totals around `move`, to 1e-9 relative.
  Compute the score from the same quantities `move` updates (so that the two agree to
  rounding), not from the breakpoint walk's running value if that differs by more.
- **`work`**: row FJ-02.6 adds the column length for a `recompute`. Count nothing else there
  and say what the sort costs beside it (it is not in `work` by the row's letter).
- The buffer of FJ-02.2 is owned by the engine: no array is allocated per call.

## What later groups will do with this (read their rows, build none of it)

FJ-03 keeps `good` (columns with `score > 0`) through `recompute(column:)`, recomputes the
columns of the rows of a moved column, bumps weights, raises `objectiveWeight`; FJ-04 runs
steps under a work budget. `recompute` is the inner loop of everything that follows.
