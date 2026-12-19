# PRE-10: repair three defects, then step 6

The owner's word, 2026-12-12, after reading the state of the group: **"Repair the three defects
first, then apply step 6"**. You are the author of PRE-10 (your steps 1 to 5 are applied to the
checkout as you built them; step 6 was held). This is the fix cycle. Same rules as your first
brief (`brief/BRIEF.md`): work only inside `/private/tmp/claude-501/s/917492272677/scratchpad/pre10/`,
never touch `/Users/admin/Documents/ZTronLPOptimizer`, no network, no downloads, no sub-agents,
no git command that changes anything. Plain sentences in every comment and report.

## Where you start

`pkg/Sources` and `pkg/Tests` were replaced by the checkout's as they stand now (a copy of that
state is `base2/`). That is your steps 1 to 5 (**P5 is not in `.all`**) plus test files the
coordinating session wrote from the step reviews. **Do not edit these four files**:

- `Tests/ZTronLPCoreTests/PresolveReviewFindingTests.swift`: the open findings, 21 tests that fail
  on purpose. The tests of the three defects are in it. They were written before the repair and
  must pass after it **unchanged**; the session moves them to the passing suite afterwards.
- `Tests/ZTronLPCoreTests/PresolveTests+ReviewGaps.swift` (`extension PresolveTests`): passing
  tests the reviews added. They must stay green; if one turns red, say why, do not edit it.
- `Tests/ZTronLPCoreTests/Support/SlackBasisFamily.swift`: a generator of small problems with
  slacks and a vertex of the reduced problem (you may use it in new tests).
- `Tests/ZTronLPSimplexTests/SlackColumnsEngineTests.swift`: P5 through the simplex, passing.

Your old kits are still in `kits/`. Your step 6 as you built it is `brief2/PRE-10.6.patch`
(`patch -p1` from `pkg/`; it applies to the state you start from). The reviews of steps 2 and 5
are `brief2/review-PRE-10.2.md` and `brief2/review-PRE-10.5.md`: read them.

## The three defects

### A. An infeasible problem comes out solved (review of PRE-10.2, F1, critical)

`widen` adds the larger of its two products to `rowShift`, and the empty-row check
(`emptyRowViolation`) and P1's verdict (`activityVerdictTolerance`) scale their tolerance by that
one number for both sides of the row. The product taken off one side so sets the tolerance of the
other side, which may have moved by nothing. `−5 ≤ x + y + s ≤ 0`, rows `x = 100`, `y = 100`,
s in [0, 1e10]: infeasible, and the presolve says solved with c0 = 200.

Tests (in `PresolveReviewFindingTests`, failing today):
`anEmptyRowAfterAWideningIsJudgedAtTheSizeOfItsOwnSide`,
`theUpperSideOfAWidenedRowCarriesNoShiftFromTheLowerSide`,
`aWidenedRowThatStillHasColumnsIsJudgedAtTheSizeOfItsOwnSide`.

**What to build: each side of a row is judged at the size of what was moved into that side.** A
widening moves `a·(the bound that supplies the side)` into each side: that product belongs to that
side's tolerance and to no other. What substitutions moved stays as it is, for both sides
(`substitute` moves the same product into both). How you store it is yours (a number per side
beside `rowShift`, or `rowShift` itself per side); every reader of `rowShift` must then say which
side it judges, or take what is right for it: grep them all (`emptyRowViolation`,
`activityVerdictTolerance` and its callers, and whatever else reads it) and say in the report
what each one reads now.

What must hold besides the three tests:

- **A fixed slack is a fixed column.** A slack with `xl = xu = v` removed by P5 leaves its row
  with the same bounds, the same rounding numbers and the same tolerance on both sides as the
  fixed-column rule leaves when it substitutes v. Write that test (several a and v, large and
  small), red before the repair if it is, and say if it was not.
- **No healthy case is newly refused** (a standing rule of the owner: a defense that refuses a
  healthy case is not good). A side that a widening did move by a large product keeps a tolerance
  of that size, as a substituted column of that size gives it today. Show it with a test on a
  model where the judged side moved by 1e10 and the row is missed by an amount inside the relative
  tolerance: the verdict is the one the same row gets when the column is fixed at the supplying
  bound and substituted.
- Rows that no widening touched are judged bit for bit as before (the existing tests).
- The other reading, "a widening adds nothing to the shift", is **not** to be built. Say in one
  line of the report what it would change on your two new tests.
- Your own `aSlackIsRemovedAndItsRowWidened` pins `rowShift` after a widening: bring it up to
  date and say so. Doc comments of everything you touch must be true afterwards (`widen`,
  `rowShift`, the two readers).

### B. A ray that is no ray (found by you at step 6)

`min −x`, `x − s = 0`, x ≥ 0, s ≥ 0 is unbounded along (1, 1). With P5 the improving column is
recorded and the ray on that column alone, (1, 0), breaks the row by 1. The simplex builds that
ray by hand in two places (`Sources/ZTronLPSimplex/Simplex.swift`, search `pre.unboundedDirection`)
and maps an engine's own ray with `pre.expandPrimalRay`, which leaves a removed slack at 0: the
same defect for a ray of the reduced problem (`min −x − y`, `x − s = 0`, `x − y ≤ 5`: the reduced
ray (1, 1) comes back as (1, 1, 0); the problem's is (1, 1, 1)).

**Do not write the code of B before the session tells you the proof compiled** (the owner's rule:
a Lean proof before the mathematics). The proof is being written now; you will get a second
message. The rule it proves, so that you can prepare tests: with ρ the direction of the row's
activity over the columns the row had when the rule took the slack, and the row's bounds of the
step, the slack's direction is **0 if that keeps the row's recession** (`rl` finite → ρ ≥ 0,
`ru` finite → ρ ≤ 0), **else −ρ/a** (the row then does not move); the slack's own bounds allow
that direction whenever ρ is a recession direction of the widened row.

What to build when told:

- `expandPrimalRay(_:)` gives every removed slack its direction: the steps walked in reverse, as
  `expandSlackColumns` walks them for a point (the same `present` logic; say how you share it).
- A function of `Presolve` that returns the presolve's own ray for its recorded improving
  column: `unboundedDirection` on `unboundedColumn`, the removed slacks following by the same
  walk; `nil` when no column is recorded. Name it as the file's names go
  (`unboundedColumnRay()` is a suggestion).
- The simplex uses that function in the two places where it builds the ray by hand. Check
  whether the interior point returns a ray anywhere from `unboundedColumn` (the session read
  that it does not) and say what you found.
- In doubles the quotient leaves the row's direction a rounding away from 0. Measure with
  `CompiledLP.rayCheck` what that gives on generated unbounded problems with slacks (both signs,
  entries that are not ±1, large and small) and say the worst excess; if a side of the row is
  the only finite one, you may round the quotient so that the finite side holds exactly: say
  what you did and why.
- The dual ray: by the proof a certificate of infeasibility of the reduced problem is one of the
  problem as given with the same multipliers (`expandDual(_:objective: false)` hands the row's
  entry through, as step 4 built it). Confirm it with a test through the engine on generated
  infeasible problems with slacks, judged by `CompiledLP.farkasCheck` on the problem as given
  (`Sources/ZTronLPCore/Model/FarkasCertificate.swift`); if it fails, that is a finding: write
  the failing test and do not repair it.

Tests of B: the Core finding test
`aColumnThatImprovesForeverAfterItsSlackWasTakenHasARayOfTheProblemAsGiven` builds the ray by
hand, as the simplex does today; it is not yours to edit, and it cannot pass by a correct design
(the hand-built ray stays wrong): the session deals with it. Write the tests of the new
function and of `expandPrimalRay` in `PresolveTests`, red before (a stub that returns the
hand-built ray; `expandPrimalRay` as it is) and green after. The engine tests
`theRayOfAnOrdinaryModelHolds` and `findingAScaledInputWithoutPresolveReturnsARayOfAnotherSpace`
are red only with P5 in `.all`: see "Red runs" below.

### C. The simplex gets a basis that names a bound the slack is not on (review of PRE-10.5, F1, high)

The forms of `expandBasis` without the point choose a bound by the bounds alone; you showed that
statuses cannot decide it. The repair is at the call sites: **the simplex passes the reduced
point** to the forms you added (`Simplex.swift`: the call with `outcome.basis`, and the two
calls with an empty basis on the solved path). Check that the point it passes is the reduced
problem's own, in the same space and scaling as the basis (the comment there says engine values
are unscaled and in the minimization form; confirm it in the code and say so). Any other caller
of `expandBasis` in `Sources/`: list them and what each passes.

The two forms without the point stay as they are; their two tests in `PresolveReviewFindingTests`
(`theBasisFormsWithoutThePointNameTheValuesOfTheSlacks`,
`aSlackWhoseRowIsARangeIsNamedAtTheBoundItsValueIsOn`) stay red, and what becomes of those forms
is the owner's to decide. Make their doc comments say plainly that for a slack in a row that is
not an equation they are a hint that can name a bound the value is not on, and that an engine
passes the point.

Test of C, through the engine, red only with P5 in `.all`: on generated problems with slacks in
rows that are not equations (ranges and one-sided rows, both signs, finite and infinite slack
bounds), `Simplex.solve` with the default presolve returns a basis whose statuses name the values
of its own point: every nonbasic column and row on the bound its status names (to 1e-9
relative), exactly m basic, and the basis factors. Both methods. Put it in a new suite in
`Tests/ZTronLPSimplexTests/` (not in `SlackColumnsEngineTests.swift`, which is not yours to
edit).

## Red runs (before any repair)

The engine tests of B and C bite only with P5 among the default rules. So, first: apply
`brief2/PRE-10.6.patch` to `pkg` as it stands (no repair yet), add your new engine tests, and run
them and the two existing ray tests: all red. Keep the logs in `kits2/RED-with-step6/`. Then take
the patch out again (`patch -p1 -R`, and check the three files equal `base2/`) and build the
repair on the state without step 6.

## What you hand back: two kits

- `kits2/REPAIR/`: `files/` holds every file you changed or added, at its path, **as it must be
  in the checkout before step 6** (P5 not in `.all`); `red.log`, `green.log`
  (`swift test --filter ZTronLPCoreTests.PresolveTests`), `findings-after.log`
  (`swift test --filter ZTronLPCoreTests.PresolveReviewFindingTests`: say which tests pass now
  and which still fail), `report.md`.
- `kits2/PRE-10.6/`: step 6 on top of the repair (your patch applied again, brought up to date
  where the repair touched the same lines): `files/` as the checkout must be after step 6;
  `green.log`; the whole `ZTronLPCoreTests`, `ZTronLPSimplexTests` and
  `ZTronLPInteriorPointTests` before (state `base2/`) and after, compared by the tests that
  record an issue, as you did before (`before/`, `after/`, lists and diffs). For **every** test
  that is red after and was not red before: one line saying what it is, read from the test and
  its failure (the wrong-ray tests must be gone; the two that pin a reduction and the four whose
  known issue is no longer recorded are expected to remain: do not edit them; the interior
  point's `onTheReviewsModelTheInteriorPointAnswersUnbounded` was "not looked into" last time:
  look into it now and say what it pins). `report.md`.

`report.md` of each kit starts with "Not as the brief asks" (everything that deviates, or
"nothing"), then what you built, the decisions you took where the brief is silent, the tests with
red and green, what you measured with numbers, what you did not check.

## Order and time

**Phase 1 (now): the red runs, then A and C.** Hand back when they are done, or at 25 minutes,
with what stands. Your final message of this phase says where the files are and what is open.
**Phase 2 (after the session's second message): B, then the two kits and the suites.** Hand
back at 30 minutes with what stands.

A step is meant to be a small package: if A alone grows past what you can show in 15 minutes,
stop and say where it stands rather than widening it.
