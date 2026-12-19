# Review of step PRE-16.5 (statuses through a merge), Opus 5.5 at high effort, 2026-12-14

Saved by the session from the reviewer's final message (a sub-agent cannot write here).
Cost as the task notification gives it: 117,979 tokens, 26 tool calls, 289,137 ms. What a
reviewer reports is not the owner's word.

**Count: 0 critical, 0 high, 0 medium, 0 low. Two gaps in the tests, each with a gap test
and a mutant; the two mutants were run together in one rebuild. The step can stand.**

## What the session ran and read

- `swift test --filter ReviewPRE165` in the checkout at the state after step 16.5
  (`logs/session-gap-and-probe-run.log`): `ReviewPRE165GapTests` 2 tests passed
  (`Tests/ZTronLPCoreTests/ReviewPRE165GapTests.swift`, unchanged);
  `ReviewPRE165SimplexProbeTests` 4 tests passed
  (`Tests/ZTronLPSimplexTests/ReviewPRE165SimplexProbeTests.swift`, unchanged: it needs the
  simplex). The lines it printed are the reviewer's numbers: planted, 60 runs, 418 merges,
  0 bases whose basic count is not m, 0 columns off their bound, 0 re-solves with an
  iteration, worst dual 1.4210854715202004e-14, worst gap 2.84217094304032e-14; λ = −2 and
  the free merged column under both rule sets: merged 1, basic 2, off 0, worst dual 0.0, 0
  iterations, gap 0.0; the case "costs 5e-8 apart": merged 0 under both rule sets.
- Read, the reviewer's logs: `gaps-on-step-code.log` 251 tests in 2 suites pass;
  `gaps-on-both-mutants.log` 251 tests, 3 issues, all in the two gap tests (2 in
  `aFixedMergedColumnOnARangeTakesTheEndThePointIsAt`, 1 in
  `aReducedMergedColumnIsNotPutOnAnInfiniteEnd`), the 249 tests of `PresolveTests` pass.
- **Not run by the session:** the two mutants (the reviewer's run, both at once).
- Why the pair with costs 5e-8 apart is not merged (the reviewer did not look): the pair's
  class comes from `classify`, whose cost band is 1e-10 relative; costs that far apart are
  a dominated pair, not a proportional one, so the merge's cost test is never asked. The
  merge's dual-tolerance branch is reached only between four rounding units and 1e-10
  relative.

## The reviewer's report

### Confirmations (run)

1. **The engine through the rule, λ = −2.** Test `aNegativeRatioThroughTheEngine`, with P8
   alone and with `.all ∪ .duplicateColumns`. x1's column is −2 times x0's, x0 in [1, 10],
   x1 in [0.5, 4], so z is in [−7, 9]; the optimum z = −1 takes the keptAtLower branch.
   `pre.reduced` solved with `Simplex(.dual, presolve: false)`, the basis expanded as the
   engine does (`expandBasis(_:duals:primal:)`), the problem as given re-solved from that
   basis. Statuses x0 atLower, x1 basic; basic count 2 = m; 0 columns off their bound;
   worst reduced cost against its status 0.0; the re-solve took 0 iterations, gap 0.0.
2. **A free merged column x⁺ − x⁻.** Both columns ≥ 0, ratio −1, costs 1 and −1; optimum
   z = −3. Under both rule sets: x0 atLower, x1 basic, basic count = m, 0 off bound, dual
   0.0, 0 iterations.
3. **Costs inside the dual tolerance** (c1 = −2·c0 + 5e-8). P8 did not merge this pair
   (fired 0 under both rule sets), so it does not test statuses through a merge; not looked
   into. Basis count = m and 0 iterations on the re-solve.
4. **30 planted instances (`.duplicateProportional`) through the engine, both rule sets: 60
   runs, 418 merges.** 0 bases with a basic count other than m; 0 nonbasic columns off the
   bound their status names; 0 re-solves needing any iteration; worst dual violation
   1.42e-14, worst objective gap 2.84e-14.
5. **The two walks stay in step (read, not run).** The branches handed out by
   `expandRowDefinedValues` are used in the same order the merge steps are undone: both
   walks go over `steps.reversed()`, and every merge step produces exactly one branch.
6. **Other rules' exchanges on z (read, not run).** A singleton row recorded after the
   merge makes z basic before the merge is undone; the split then decides. A singleton row
   recorded before the merge sees j at its tightened bound and makes it basic. A forcing
   row leaves z at an end of its range, and that end matches the split's
   lowerEnd/upperEnd. A domination that writes `.fixed` on z over a range is resolved by
   the branch.
7. **The existing suite.** `PresolveTests` plus the gap tests passed on the step's code:
   251 tests.

### Gaps (green on the code, red on the mutant)

Both mutants are in `Presolve.swift`, applied together in a single rebuild. With both
applied, only the two gap tests failed (3 issues); all 249 existing tests stayed green.

- **G1, `expandedBasis`, the `.fixed` case on a range.** Mutant
  `mutants/fixed-on-a-range.diff` disables the `branch == .upperEnd && range.lower !=
  range.upper` test. No existing test notices (z `.fixed` never occurred on the 100
  instances). Gap test `aFixedMergedColumnOnARangeTakesTheEndThePointIsAt`: z in [2, 18]
  marked `.fixed`, the point at 18; expects both columns `.atUpper`, where `expandPrimal`
  puts them ([10, 4]). The mutant gives atLower for both.
- **G2, `reduceBasis`, the `range.lower.isFinite` guard.** Mutant
  `mutants/reduce-lower-end-finite.diff` drops it. Gap test
  `aReducedMergedColumnIsNotPutOnAnInfiniteEnd`: A in (−∞, 10], B = 2·A in [0.5, 4], an
  original basis with both at lower; expects `.atUpper`, the one finite bound. The mutant
  gives `.atLower` on −∞. The upper-side guard is the mirror image; not mutated.

**Not a finding (read, not run).** In the forms without a point, a `.fixed` z over a range
that a later step put at the upper end falls back to the lower end, so x_k's status can
then name a bound the point is not at. The doc comment calls those forms a hint; with a
point it is right (G1). The same goes for `reduceBasis` giving one basic fewer when an
original basis has both columns of a near-multiple pair basic: its doc says the result is a
hint that the engine repairs.

**Effect on a caller who does not name `.duplicateColumns`:** none.

### Not checked by the reviewer

A chain of merges where the removed column was the kept one of an earlier merge. A merge
followed by a domination on the same kept column, run end to end (only read). Free column
singletons (P6) and slack columns (P5) on column j or k, run. `reduceBasis` with basic
counts on original bases that are not expansions. Rounded-product costs with λ < 0 actually
merged (the tolerance case did not merge). Duals with nonzero values in the by-hand forms.
The `.removedAtItsBound` tie of two bounds at equal distance from zero, against
`Basis.nonbasicStatus`. Mutants of the branch signs other than G1 and G2.
