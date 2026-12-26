# Review of step TRE-01.2 (the global bounds of the tree)

Reviewer: `claude-opus-5-6`. Tree: `step2/tree`, after step 6. Line numbers are that tree's.

The row is met as worded. One finding, about a sentence; no wrong behaviour found in the code
of the step, with the option off or on.

## Findings

### 1. Medium: the contract of the one-column call admits bounds that make the tree claim too much

`Sources/ZTronLPBranchAndBound/SearchTree.swift`, the last paragraph of the documentation of
`tightenGlobal(column:lower:upper:)` (before line 707).

- **The sentence:** "What is written here has to be valid: every point of the search problem
  that is worth having lies inside it". A bound valid only below a cutoff meets that wording.
  It was harmless at step 2. Since step 4 the tree keeps `globalCutoff`, documented as "`+∞`
  while every write was valid for every point of the problem", and only
  `tightenGlobal(_:below:)` lowers it. The two sentences contradict each other.
- **What happens to a writer who follows it (ran):** on y ≥ x over two binaries, y ≤ 0 is
  written as a bound valid below 7, and the node x ≥ 1 is processed. Through
  `tightenGlobal(_:below: 7)` the closed node hands over 7. Through the one-column call it
  hands over +∞ ("no point here at all"), and `prunedBound` is not lowered either. That is the
  overclaim of `N6c_infinity_overclaims`.
- **No caller does this today (read).** The one-column call has two callers: `propagateRoot`,
  which starts from the problem's own bounds, so its bounds hold for every point; and
  `tightenGlobal(_:below:)` itself. The later groups that write global bounds are the risk.
- The same paragraph says of crossed bounds only that "the tree does not end the search for
  it", not what they mean: no point below `globalCutoff`, which is "infeasible" only while
  that is +∞. It also cites `N2_looser` for a stale snapshot; with cutoff-dependent bounds the
  theorem is `N2_looser_below`, below the snapshot's own cutoff.
- **Smallest repair:** words only. "What is written here has to hold for every point of the
  search problem. A bound that holds only below a cutoff goes through `tightenGlobal(_:below:)`,
  which records the cutoff. Bounds that pass each other mean: no point below `globalCutoff`."
- **Test:** `ReviewTRE01Step2FindingTests/theOneColumnCallAsksForBoundsThatHoldForEveryPoint`
  (red; reads the source). The two numbers are pinned by the green
  `aBoundThatHoldsBelowACutoffNeedsTheCallWithTheCutoff`.

## The author's readings

- **2a, any amount is a change; one step of the version per call.** Safe. A threshold would
  save refreshes for tiny gains; not measured.
- **2b, no rounding.** Safe with the present reader: `LinearPropagator.setBounds` rounds an
  integer column's bounds inward itself.
- **2c, crossed bounds are written.** Safe. Each worker's base level is then infeasible, and
  each node is closed and hands over its snapshot's cutoff. The cost is one take-out per open
  node instead of closing the tree at once.
- **2d, a snapshot is two references.** True (ran, by storage address).

## Checked and found sound

- **Isolation (read; the last point ran).** `SearchTree` is an actor; the arrays, the version and
  the cutoff are its `private(set)` state. The two tightening calls and
  `globalBounds(ifNewerThan:)` have no suspension inside, so each is one turn: no half-written
  pair, and the batch call never shows bounds without their cutoff. The only reader in the
  sources is `propagateNode`, which takes the whole snapshot. Eight writers beside eight readers
  showed no mixed pair (8 ms run: a smoke test, the actor is the argument).
- **Stale snapshots (read).** No reader assumes its snapshot is the newest: the cutoff travels
  with it, and a closed node hands over that cutoff, not the tree's present one. `globalCutoff`
  cannot fall without a version step.
- **Odd input (ran).** NaN, a missing column, a looser or equal bound, and zeros of either sign
  change nothing. A lower bound of +∞, also on a column without an upper bound, is written and
  closes the node.
- **Option off (read; memory ran).** The new fields are written once, in the initializer, and
  nothing reads them. The tree shares the problem's two arrays and copies neither, so a search
  without the option pays two references and not 2n doubles.
- **`lp.xl`, `lp.xu` (read).** They are the searched problem's bounds: `appendingRows` keeps them.
- **Doc comments elsewhere (read).** I found none that this step makes false.

## Mutants

All ran, in one instrumented build with the mutant chosen by an environment variable, against
`NodePropagationTests` (27) and my suites. "Step's tests" are the three of TRE-01.2.

| Mutant | Step's tests | Group's 27 | Killed by |
|---|---|---|---|
| `!=` for `>` in `globalBounds(ifNewerThan:)` | pass | pass | `aVersionAboveTheTreesGetsNoSnapshot` |
| length of `upper` not checked | pass | pass | `boundsOfAnotherLengthOnEitherSideAreNotTaken` |
| a change must exceed 1e-9 | pass | pass | `aBoundTighterByOneUlpIsAChangeAndIsStoredAsGiven` |
| bounds rounded inward | pass | fail (step 6's `continuousBoundsThatPassEachOtherAreNotGivenToTheLP`) | the same test of mine |
| a lower bound past the upper is refused | pass | pass | `aLowerBoundPastTheUpperOneIsWrittenAndClosesTheNode` |
| `runSearch` gives the tree no bounds | pass | pass | `theSearchGivesItsTreeTheProblemsBounds` (reads the source) |

- The last one changes no answer today, since every worker intersects with the problem's bounds.
  TRE-04.1 will read the tree's own. Its test is red in every instrumented build because the
  source line differs there: that is a check of the text, not of behaviour.
- Read, not run; the step's own tests catch each: a version never raised, raised on a no-op, or
  raised once per side; a snapshot for the current version.
- `SearchTree.swift` and `BranchAndBound.swift` were edited for this and put back; `cmp` against
  `scratch/` is clean for all four files.

## For other steps (no test)

- **Steps 5 and 6:** three theorem names cited in `TreeSearch.swift` are in no file of
  `verification/lean`: `N8_work_limit_stop` (the file has `N8a_stopped_anywhere`),
  `N6d_child_inherits` and `N6e_continuous_for_this_lp` (it has `N6d_tightened_lp` and
  `N6e_children_without_continuous`).

## Not checked

- A whole search with several workers and the option on; a release build; any time measurement.
- F1 (step 6's), and the validity of what steps 3 and 4 write.
- The whole branch-and-bound target. After the sources were restored I ran only my own two
  suites; the 27 ran in the instrumented build with no mutant chosen, green.

## Test file

`Tests/ZTronLPBranchAndBoundTests/ReviewTRE01Step2Tests.swift`: 9 tests, 1 red (the finding), 8
green. It uses `problem`, `rig`, `implication`, `node` and `up` of `NodePropagationTests`, which
are internal, not private. Output: `step2/review.log`; mutants: `step2/mutant-0.log` to
`mutant-6.log`.
