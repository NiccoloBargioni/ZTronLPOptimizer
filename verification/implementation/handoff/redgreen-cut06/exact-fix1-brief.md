# Fix cycle 1 of a high finding: an exact small coefficient on a free column

You repair one finding in a Swift package (a linear and mixed-integer solver; Swift 6, Swift
Testing). Work only in the scratch copy `/private/tmp/claude-501/s/496794050816/scratchpad/pkgfix`
(the repository's state; build it first). Do not read or write anything in
`/Users/admin/Documents/ZTronLPOptimizer`. No downloads, no other agents, no commits. Aim at
25 minutes; hand back at 40 whatever the state, saying what is done and what is not.

## The finding (closing review of group CUT-06, finding 1, high)

`GomoryCuts.Substitution.payFreeColumns(of:lp:bounds:)` in
`Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift` looks only at the free columns whose
coefficient carries an error (`coefficientError != 0`). A free column whose coefficient is
**exact** (error 0) and below the floor of the cleaning is left alone even where a row side
of the needed direction exists; `Cut.clean` (`Cuts/Cut.swift`) then returns `nil` for a
coefficient below its floor on a column without a finite bound, and `gomoryCut` answers
`.cleaned`. The specification says: "a coefficient below the floor of §6.7 is brought to
exactly 0 where the rows allow it"; step 3 of the function's doc and the doc of `gomoryCut`
say the same.

The red test, which your repair must turn green **unchanged** (do not edit that file):
`CutReviewFindingTests/anExactSmallCoefficientOnAFreeColumnIsBroughtToZeroByARowThatCan` in
`Tests/ZTronLPBranchAndBoundTests/CutReviewFindingTests.swift` (read its comment: the
instance, the numbers before the pays, the row that can pay). Today it fails with `.cleaned`.

The mathematics is proved: `R11_known_sign_reaches_zero` in
`verification/lean/GomoryFreeColumn.lean` (in the copy), with E = 0: an exact coefficient
above 0 goes to 0 by a side that lowers it, one below 0 by a side that raises it, with
δ = |c| / |a| ≥ 0; each other column of the row takes the error Δ·|a_j| and the constant
Δ·|b|, as in every pay. No new mathematics is needed for a pay of this kind. If your repair
needs a claim that R1 to R13 do not cover, stop and report it instead of building on it.

## What the reviewer measured (4,000 generated problems, all bases)

- Bringing exact small coefficients to 0 as well gives a cut to 303 of the 754 rows refused
  as `.cleaned` (39 of 87 at the product's optimum); the 332 new or changed cuts have no
  violation in exact arithmetic.
- Done unconditionally (the reviewer's experiment switch `c6ZeroExact`, in
  `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-06-exact-fix1/reviewer-experiment-switches.diff`,
  material only), it is **not** a pure gain: 44 `.cleaned` rows become `.unbounded` and 11
  cuts that exist today are lost, because bringing a column to 0 through a row that holds
  another free column charges that column, which then needs a row of its own.

## What the repair must guarantee (the requirement; the design is yours)

1. Every row that has a cut today has **the same cut, bit for bit** (columns, coefficients,
   right-hand side, efficacy).
2. Every row refused today is refused with the same refusal, **or** has a cut that is valid.
3. The red test above passes unchanged.
4. No cut is invalid: every pay is `R10` or `R11`/`R12` as the code already applies them
   (targets outward, Δ and every product and sum upward, a row holding a paid column not
   used again).

One design that gives 1 and 2 by construction, offered and not prescribed: leave the path of
today untouched; only where it ends in `.cleaned`, run the substitution again with a second
phase after the pays of today, which brings each free column that is still exact, not 0 and
below the floor to 0 by a usable side of the direction its sign needs (the loop of today
then pays any free column this charged), and take that result only if it is a cut; else
answer `.cleaned` as today. If you choose another design, show 1 and 2 by test.

Keep the change small. Do not touch `Cut.clean`, `weakenedCut`, the rows' elimination, or
the order and choice of sides of today's pays. Do not add a parameter or a switch to the
public or internal signatures (`gomoryCut` keeps its signature).

## Tests

- Your own tests go into `Tests/ZTronLPBranchAndBoundTests/CutTests+FreeColumns.swift`
  (yours from the earlier cycle; inside its `extension CutTests`). Do not edit
  `CutReviewFindingTests.swift` or `CutTests+ReviewGaps.swift`.
- Write them before the code and show them red on the code as it stands (keep the filtered
  log). At least: an exact coefficient above 0 and one below 0, each brought to 0 by the
  side its sign needs, with every expected double derived in a comment; no side of the
  needed direction: the result of today (`.cleaned` through `gomoryCut`); a second free
  column charged by the second phase and paid by a row of its own (a cut); a second free
  column charged and left without a row (the answer of today, not `.unbounded`); a row that
  has a cut today and holds an exact coefficient that is small for the pay's floor: the
  same cut bit for bit (pin the bits from the code as it stands, before your change).
- The other tests must stay as they are: `swift test --filter
  'ZTronLPBranchAndBoundTests.CutTests'` is green today with 180 tests; `swift test
  --filter 'ZTronLPBranchAndBoundTests.CutReviewFindingTests' --no-parallel` has 62 tests,
  all failing on purpose, 91 issues: after your repair 61 failing and 90 issues, the red
  test passing and nothing else changed (compare the lists of failing tests).

## Docs

Correct, in `GomoryCuts.swift`, the sentences the repair makes true or leaves false, so
that each says what the code does: step 3 of the doc of `payFreeColumns`; the paragraph
"The free columns are paid first" in the doc of `gomoryCut`; the sentence of the doc of
`Substitution` "`payFreeColumns` makes the coefficient of every column without a finite
bound exact" (false: only of those that carry an error, and the step may refuse). Cite the
theorem each new pay rests on.

## Done, and what to deliver

- `swift build --build-tests -Xswiftc -warnings-as-errors` complete;
- both filters as above; `bash Scripts/lint.sh` shows only its two known lines about
  `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift` (the copy may lack `Scripts/`: say so
  if it does);
- grep a test log only for
  `^✔ Test run|^✘ Test run|^✔ Suite|^✘ Suite|: error: |^✘ Test .*failed`.

Deliver in `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-06-exact-fix1/`:
`files/Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift`,
`files/Tests/ZTronLPBranchAndBoundTests/CutTests+FreeColumns.swift`, `red.log` (your new
tests and the finding's test on the code before), `green.log`, `findings.log`, `build.log`,
and `change.diff` (against the files as you found them).

Your final message is all that comes back: what you changed and why it gives guarantees 1
to 4; the tests with their red and green runs; anything you measured; anything in this
brief that you found wrong; what is not done. If the requirement cannot be met as stated,
say so with the instance that shows it: do not weaken a test or the requirement.
