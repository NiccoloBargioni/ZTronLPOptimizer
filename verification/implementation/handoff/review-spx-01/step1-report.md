# Review of step SPX-01.1 (the tie order made explicit, the pivot trace hash)

Reviewer: claude-opus-5-6. 2026-12-22. Tree: `step1/tree` (debug). Logs: `review.log`, `measure.log`.

**Verdict: the step is sound. 0 critical, 0 high, 2 medium (both false sentences), 2 low.**
No status and no objective moved in any comparison with the routine before the step.

## Is it today's order?

No, and the row could not be met in both halves.
- The old order was a defined one: `sort { $0.ratio < $1.ratio }` is stable, and the standard
  library documents it as such, so it was (ratio, arrival in the pivot row). The old Harris pass
  took a strictly larger magnitude walking that order: (magnitude, ratio, arrival).
- A row computed column-wise lists its columns ascending: there the step's order IS the old one
  (transcribed routine, 2,000 tied lists, 0 picks differ; in the engine, 0 of the ratio tests on a
  dense row had a tie out of column order).
- A row computed row-wise lists them as `rowTouched` does. There equal ratios can arrive out of
  column order, and the step decides them differently in three places: which boxed column the long
  step passes first, which remains for the Harris pass, and which of equal magnitude and ratio
  enters. This is a change of the pivot rule and not a rendering of it.
- The row asks for "today's order" and names (ratio, column). Those are two orders. The author
  built the named one, which design §5.10 also says ("lower column index"), and reported both moved
  records. That is the right reading: an order by arrival would have forbidden the heap of step 5.

## What it costs (RAN: the old routine as a switch in the same build, both orders on each LP)

| set | runs | sequences moved | points moved | status or objective differs | iterations |
|---|---|---|---|---|---|
| 420 seeded LPs, 7 families; cold scaled + 6 hot starts each, and cold unscaled | 3,084 | 296 (9.6%) | 245 | **0** (worst 5.4e-16 relative) | 24,965 → 25,019 |
| of these, cold and unscaled | 420 | 87 (20.7%) | 40 | 0 | in the row above |
| of these, the 5 families with small integer costs | 300 | 85 (28%) | 38 | 0 | in the row above |
| netlib, scaled, 4 perturbation rules, with hot starts under `.onStall` | 130 | 0 | 0 | 0 | equal |
| netlib, unscaled, the same (`israel` under `.off` left out) | 129 | 7 (4 `stocfor1`, 3 `israel`) | 10 (all `stocfor1`) | 0 | `stocfor1` 131 → 124 |
| 120 deterministic searches (60 set packing, 60 knapsack) | 120 | 19 (8 with more LP iterations) | not compared | 0 | nodes 1,956 → 1,957 |

Of the 24,965 ratio tests under the old order 12,345 had equal ratios and 587 (2.4%) had them out of
column order. No ratio was "not a number" in any of these runs. LPs with free columns, equalities,
range rows and infeasible ones are among them.

The two re-read records, RAN under both orders:
- `israel`, no scaling, `.onStall`, hook 1,400: phase 1 1,325 → 1,238, whole run 1,475 → 1,346;
  optimal, −896644.8218630463 both times. With the default budget both orders take 544 iterations.
  Under `.off` both are still in phase 1 at 3,000 pivots.
- `packing1`: the old strings came back with the old order; status and the point's hash are equal,
  so the objective is too. `none` and `mir`: n3 i111 → n4 i131. The other three: i23 → i22 and the
  bound's last digits 503 → 505.
- The author's name lists before and after step 1 (READ): the only new names besides these two are
  the two the report explains.

## Findings

**Medium 1. A doc denies a promise the standard library makes.** `SimplexEngine+Dual.swift`, doc of
`breakpointPrecedes` ("which the standard library's sort keeps without promising to"); the author's
report says the same. The documentation shipped with this toolchain (Swift 6.4, the `.swiftdoc` of
the SDK) says of `sort`: "The sorting algorithm is guaranteed to be stable." The sentence matters because
it presents the step as settling an undefined order; it replaced a defined one. Still there after
step 7. RAN. Test: `theDocOfTheTieOrderDoesNotDenyThatTheSortIsStable` (red; it reads the source).
Repair: "which the standard library's sort keeps (it is stable)", and say that the order of a
row-wise row changed.

**Medium 2. A stale count in a test's doc.** `PhaseOneRunTests.swift` line 614, doc of
`theHookReplacesTheBudget`: "1,325 iterations in phase 1". The run it describes makes 1,238. The
report leaves lines 518 and 614 as "the state when the finding was made": true of 518, which is
written in the past tense, not of 614. RAN. Test:
`theDocOfTheHookTestGivesTheCountOfTheRunItDescribes` (red). Repair: the number.

**Low 3. The long step's tie order had no test in the step's suite.** With the breakpoints sorted by
the ratio alone and the Harris rule explicit, `DualLoopTests` passes (RAN) and so do the `packing1`
fingerprints; of the tests run, only the iteration count of `israel` went red. The netlib pin of
step 2 cannot see it either: the 13 scaled dual runs hold 5 ratio tests with ties out of column order
(`kb2` 1, `beaconfd` 1, `degen2` 3) and the whole old order gives the same 26 hashes. So "the pin
holds" says little about ties in steps 3 to 7. Closed by the green test
`tiedBoxedColumnsPassInColumnOrder`.

**Low 4. The step's tests let through a fold that ignores the leaving column** (RAN: `DualLoopTests`
passes). The row's own test is weaker: its two LPs differ in their number of pivots, so a bare count
would pass it; the author's fold test rules the count out. The literals of step 2 would differ under
such a fold (by reading). Closed by the green test
`theFoldReadsTheLeavingColumnAndIsTheSameInEveryProcess`.

## Found sound

- `breakpointPrecedes` is a strict total order on both zeros, a subnormal, +∞ and numbers that are
  none (two signs, two payloads), all pairs and triples; `harrisPrefers` too, with finite magnitudes
  (`bothOrdersAreStrictAndTotal`). Every comparison is exact; the one tolerance is the Harris bound,
  a minimum over the candidates, which no scan order changes.
- The pick does not depend on the scan, 2,000 lists by 4 shuffles
  (`theHarrisPickDoesNotDependOnTheScan`): step 5 may rely on it.
- A ratio that is no number needs a reduced cost that is none (or infinite over an infinite entry);
  the loop's ratios are 0 or more otherwise (READ).
- The hash: SplitMix64's finalizer, no per-process seed, pinned here as a literal; (q, p) differs
  from (p, q), and the order counts. `exchange` is the only place that replaces one basic column by a
  pivot; it is called by both loops and by crossover, and folds also when the update is refused. The
  other writers of `head` load, repair or reset a basis and are named in the doc (READ). A bound flip
  folds nothing (`aBoundFlipLeavesTheHash`).
- No run resets the hash: a kept engine's second run starts from the first's (the author's test).
  A pin must take a fresh engine, or set it to 0; `DualLoopTests.traced` takes a fresh one.
- The dual method agrees with the primal one on the 420 LPs in status and objective
  (`theDualMethodAgreesWithThePrimalOne`).

## Not this step's

The doc of `phaseOneBudgetFactor` gives `stocfor1` 125 phase-1 pivots of 228 (0.548). I measured 130
(0.570) with either order, so an earlier step moved it.

`theObservedEngineIsTheSearchOfSimplexItself(.dual)` is intermittent, as the author says: three runs
of one build of the step gave green, green, red (RAN).

## Mutants

| mutant | `DualLoopTests` at step 1 | elsewhere |
|---|---|---|
| the whole old order | not run (red by the author's report) | `packing1` strings and the `israel` count go red |
| sort by ratio only, Harris rule explicit | passes | `israel` count red, `packing1` green |
| fold without the leaving column | passes | no other test reads the hash at step 1 |

## The test file

`Tests/ZTronLPSimplexTests/ReviewSPX01Step1Tests.swift`: 2 finding tests red, 8 confirmation tests
green. Every name it uses exists in the kit of step 7 (READ: `traced` returns two more
fields there, which the tests do not touch); it was not compiled against that kit.

Sources restored: `cmp` equal for the three files of `scratch/`; the two measuring tests are removed.

## Not checked

A release build. Netlib files beyond the 13. Searches beyond the 120. Whole test targets (the brief
forbids them). The loop fed a reduced cost that is not a number. The cause of the intermittent test
named above.
