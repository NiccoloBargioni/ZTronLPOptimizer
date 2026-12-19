# Review of PRE-14.3 (Opus 5.5 at high effort, 2026-12-13): the reviewer's report, then what the session ran

By the harness: 107,021 tokens, 22 tool uses, 7.3 minutes. Brief: `../brief.md`.

**Findings: 0 critical, 0 high, 0 medium, 1 low (a sentence in a comment). 2 test gaps,
one of which matters for PRE-14.5. The step can stand as it is.**

## Finding (low, wording)

The doc comment of `expandDual` (`Presolve.swift`) says the reduced cost of every column
"is the same either way for an exact pair". In doubles it is not: `fl(fl(y/λ)·λ)` need
not equal y. Smallest example: `x + y ≥ 1` and `10x + 10y ≥ 30`, x, y in [0, 10],
c = (y₀, y₀) with y₀ = 3.1105351684147062: the reduced problem's column reduced costs
are exactly [0, 0]; after postsolve (duals [0, y₀/10]) they are [−4.44e-16, −4.44e-16].
The doc of `duplicateDualGoesToRemoved` has it right ("adds at most 0.89 units"); the two
comments disagree. Harmless at the tolerances used. Test:
`findings/PRE143ReviewFindingTests.swift`,
`theReducedCostsOfAnExactPairAgreeAfterTheDualMoves` (red).

## Gaps in the tests (the suite of 224 stays green under both mutants)

1. **The NaN rule is untested.** The author's decision that a NaN dual stays on the kept
   row is in two doc comments and no test. Mutant `mutants/nan-goes-to-removed.diff`
   (`y > 0` to `!(y <= 0)`): suite green; `aNaNDualStaysOnTheKeptRow` (dual point and ray)
   fails with 3 issues.
2. **Several merges into one row are untested.** The comment's claim "a later merge that
   supplied the end takes the dual, and the earlier ones then see 0" rests on reading
   `full[kept]` rather than the reduced problem's dual. Mutant
   `mutants/merged-dual-from-reduced-problem.diff` reads the reduced problem's dual for
   the kept row and gives both removed rows a dual: suite and the 100 planted instances
   green; `threeCopiesTheLastSupplierTakesTheDual` fails. (The reviewer saw step 3's
   package only; whether step 5's test closes this is the session's to run.)

The killing tests are `mutants/PRE143GapTests.swift`.

## Confirmations, run

- The suite is green on the step; the author's figures are reproduced for all three rule
  sets: 601 merges, 16 with an end from the removed row, 11 removed rows with a dual,
  worst violation 5.68e-14. So the row's sentence that no planted duplicate supplies an
  end is false, as the author reports.
- Three copies, both later rows supplying the lower end: duals come back exactly
  [0, 0, 1/3], optimal. Three copies, the second supplying the lower end and the third
  the upper: y = 1 gives [0, 0.5, 0], y = −1 gives [0, 0, −1/3].
- λ = −2: a dual of −0.0 gives [0, 0]; +∞ gives [0, −∞]. A NaN dual gives [NaN, 0] for a
  point and for a ray.
- The Lean file compiles with no `sorry`; the cited theorems exist and say what the doc
  says.

## Confirmations, read and not run

- The sign rule is right for λ < 0. Ties keep the kept row's end; the flags are strict.
- `movedOntoTheKeptEnd` keeps the flags, so a y > 0 on an equality at the kept row's end
  goes to the removed row, and complementarity misses only by the rounding it moved,
  which is recorded.
- The order with later steps on the kept row is right (they are undone first and leave
  their dual in `full[kept]`): P6, P5, a forcing row, a singleton row, a side relaxed by
  P2, a merge of the kept row into another row.
- The ray takes the same path; a removed end used by a ray is finite (the reduction
  guards it). `.duplicateRow` appears in every switch.
- Not a finding: a finite dual can become ±∞ when |y/λ| exceeds the largest double (with
  λ = 2⁻⁹⁰⁰ this needs y above about 2¹²⁴); underflow of `y/λ` to 0 loses a negligible
  amount.

## Not checked by the reviewer

The "up to 1e-10" claim for a near multiple inside its box and the measured "0.89 units";
a pair that is not exact with a dual on the removed row, beyond the planted worst case;
any engine on a reduced problem; which seeds supply an end and why; the basis exchange.
