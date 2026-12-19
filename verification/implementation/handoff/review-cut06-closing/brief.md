# Closing review of group CUT-06: from the cut of a tableau row to the finished cut

You are the closing reviewer of a group of steps of a Swift package (a linear and mixed-integer
solver). Group CUT-05, reviewed and closed before, builds for one basic integer column the
Gomory mixed-integer cut of its tableau row in the space of the shifted columns
(`GomoryCuts.gomoryRow`: `Σ γ_j·t_j ≥ 1 − relaxation`, t_j the distance of column j from the
bound its term carries, logicals among the columns). Group CUT-06, yours, turns that row into
the finished cut over the structural columns:

    GomoryCuts.gomoryCut(fromRow:lp:basis:x:bounds:integer:minEfficacy:)
      → gomoryRow                               (CUT-05; its refusal is passed on)
      → Substitution.substituteStructurals      (CUT-06.1)
      → Substitution.substituteLogicals         (CUT-06.2)
      → Substitution.payFreeColumns             (two fix cycles of a high finding, see below)
      → GomoryCuts.weakenedCut                  (CUT-06.4)
      → Cut.clean                               (§6.7, built in CUT-05.14; here: its use)

Every step has had its own review (Opus 5.5 · high). Yours is the review of the whole: what a
step's reviewer could not see because it lies between steps, or in the sum of them, and the
repair of the free columns, which no reviewer has seen.

Find what is wrong. Do not repair anything in the sources; say what you found, how you know,
and how severe it is.

## What you have

Folder `/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-06-closing/`:
- `spec.md` — §6.5 step 4 (back-substitution) and §6.7 (selection and safeguards) of the
  specification as they stand, the group's rows CUT-06.1 to CUT-06.5 with their "done when"
  and what was built and reviewed (rows are long; a row's cells end with the history), and
  the first lines of the rows of CUT-07, which will call `gomoryCut`.
- `reports/` — the four step reviews (`review-cut06.1.md` … `.4.md`) and the reports of the
  two fix cycles of the free columns (`free-columns-fix1.md`, `free-columns-fix2.md`, the
  second with the session's comparison of the two) with their briefs.
- `lean/` — the Lean files (exact rationals, core Lean, no Mathlib) the code's docs cite:
  `GomorySubstitution.lean` (F…), `GomoryUpward.lean` (G…), `CutAccounting.lean` (A…, S…),
  `GomoryFreeColumn.lean` (R…), and for the row before: `GomoryWholeRow.lean` (W…),
  `GomoryOwnColumn.lean`, `GomoryBasicLogicals.lean` (B…). They compile (Lean 4.36 at
  `/opt/homebrew/bin/lean`); you may recompile, and you may write and compile new Lean files
  in `work/` to settle a claim. Mathlib is not installed and must not be downloaded.
- `before/` — the lane's files as they were before the group.
- `tools/` — the session's own exact check of the finished cuts (`check_final.py`, and the
  scratch test that dumps problems and cuts, `ClosingScratchTests.swift.txt`). You may use
  them, distrust them, or write your own: an independent check is worth more than a second
  run of this one.
- **A package copy you may build, run and change freely**:
  `/private/tmp/claude-501/s/496794050816/scratchpad/pkgreview6` (the sources and tests as
  they stand; it is built). `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'` is
  the lane's filter (green: 175 tests); `--filter
  'ZTronLPBranchAndBoundTests.CutReviewFindingTests' --no-parallel` is the suite of open
  findings: every test in it fails on purpose (54 tests, 79 issues), one per finding that is not
  repaired, each saying what should hold. The lane files are
  `Sources/ZTronLPBranchAndBound/Cuts/{Tableau,GomoryCuts,Cut}.swift`,
  `Sources/ZTronLPBranchAndBound/Constants.swift`, and in
  `Tests/ZTronLPBranchAndBoundTests/`: `CutTests.swift` (the steps' tests),
  `CutTests+ReviewGaps.swift` (tests that closed gaps found by reviews),
  `CutTests+FreeColumns.swift` (the fix cycles' tests), `CutReviewFindingTests.swift`. You may
  add scratch tests and mutate sources there to run experiments; nothing in that copy is
  delivered. Grep a test log only for
  `^✔ Test run|^✘ Test run|^✔ Suite|^✘ Suite|: error: |^✘ Test .*failed`.
- `work/` in the review folder — for your scratch programs and notes. Python 3 is there
  (`python3 -I`, `fractions.Fraction` for exact arithmetic).

Do not read or write anything in `/Users/admin/Documents/ZTronLPOptimizer` (the repository).
No downloads, no other agents.

## What the group must deliver

1. **Validity.** The finished cut `Σ a_j·x_j ≥ lower` over the structural columns holds at
   every point that satisfies the rows and the bounds handed in (`bounds`, which may be a
   node's, tighter than the problem's) and has its integer columns integer, **for any
   multipliers ρ** the solve returns and with every rounding accounted for: the products and
   sums of the substitution, what is paid for a free column, the move of each coefficient to
   its weak side, the cleaning.
2. **A healthy input is not refused.** A row that `gomoryRow` accepts has its cut unless the
   rules of §6.7 reject it (`.cleaned`), a number overflows (`.notFinite`), or a column
   without a bound carries a rounding that no row can pay (`.unbounded`). An error weakens
   the cut by what it measures; it does not refuse it.
3. **The cut is worth having**: at the LP point it is violated by nearly 1, less what the
   errors and the cleaning take.

## The repair no reviewer has seen (weigh it hardest)

The specification said "a coefficient with rounding on a free column rejects the cut". The
review of CUT-06.2 found, and the session measured, that this refuses 213 of 1,554 healthy
rows on generated problems (every free basic column gets a rounding from the logicals'
terms). Repair, proved first in `lean/GomoryFreeColumn.lean` (R1 to R13): the rounding on a
free column k is paid by adding δ ≥ 0 times a side of a row that holds k,
`t = σ·(a_i·x − b) ≥ 0`: storing c′ on the side `sign(σ·a_ik)` of ĉ_k at least E_k away makes
column k exact for some δ in [0, Δ], `Δ = (|c′ − ĉ_k| + E_k)/|a_ik|`; the other columns of
the row take `Δ·|a_ij|` as error, the constant `Δ·|b|`. A coefficient below the floor of §6.7
is brought to exactly 0 where sides of the needed directions exist (the cleaning rejects a
small coefficient on a free column). Columns are paid from the lowest index up; a row that
holds a paid column is not used again.

This is **fix cycle 1**, and it is what the package copy holds (`payFreeColumns`). The
session's exact check of it: 22,200 finished cuts, 0 violations; 204 of the 213 rows have
their cut. A **second cycle** (a ranking of the columns) was built and **not applied**: it
wins 52 rows and loses 9 others; its report and the session's comparison are
`reports/free-columns-fix2.md`. What both leave is held by two failing tests
(`aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother`,
`anExactTinyCoefficientOnAFreeColumnThatNoRowCanBringToZeroKeepsItsCut`): known, do not
re-report them, but say whether they state what is left rightly and completely, and whether
you see a repair that is sound. The session's check used one generator; yours should not
repeat it.

## What to do (answer each, 1 to 10, in your report)

1. **End to end, against exact arithmetic, with the package's own code and your own
   generator.** Many small problems (2 to 7 columns, 1 to 5 rows; integer and continuous
   columns; bounds finite, one-sided, free; equal bounds; rows that are equalities, ranges,
   one-sided, free; logicals basic and nonbasic), with weight on what the repair touches:
   several free columns that share rows, in chains and in cycles; an integer free column as
   the row's own; a free column whose rows have one side only; entries that are tiny, huge,
   or cancel; bounds of 1e9 to 1e15; node bounds tighter than the problem's handed in as
   `bounds`; bases from the product's own factorization **and** bases whose solve is
   deliberately off (the seam `Tableau.init(lp:basis:x:scaled:factorization:)`; see
   `modelWithASolveThatIsOff` in `CutTests.swift`). Dump every finished cut in hexadecimal
   doubles and check in Python with `Fraction` that it holds at feasible mixed-integer
   points that satisfy the rows **exactly**, and, because a free column makes the feasible
   set unbounded, **far out along its rays** (a wrong coefficient on a free column shows only
   there). Report problems, cuts, points, and every violation with its instance.
2. **The seams between the steps.** For each call in the chain: does the caller establish
   what the callee's doc says it needs, and use what comes back as the callee's doc allows?
   In particular: the bound a term carries against `bounds` against the problem's own
   bounds; `lp.aT` against `lp.a` (the pay reads both); what `payFreeColumns` leaves for
   `weakenedCut` (errors moved onto columns with bounds, the constant's error; a free column
   it did not pay); the floor `payFreeColumns` computes before any change against the floor
   `Cut.clean` applies afterwards; the bounds and the threshold `gomoryCut` hands to `clean`;
   every case of `Refusal`: which code returns it, which test asserts it, is any unreachable
   or reachable without a test, and can a caller tell the sources of `.unbounded` and
   `.cleaned` apart where CUT-07 needs to.
3. **Lean against the code.** For every theorem the docs cite as the reason a piece of code
   is valid (F…, G…, A4d, R…): does the code at that place establish the theorem's
   hypotheses, in doubles (rounding direction of Δ, of the targets, of what is spread; the
   side's direction; a zero entry on a paid column; repeated entries; two pays to 0; several
   pays in a row)? Is there a step of the validity argument, from the row's cut to the
   cleaned cut, that rests on no theorem (the owner's rule: every mathematical claim has a
   Lean proof in exact arithmetic)? List each such claim with the place in the code. If one
   matters and is small, write and compile the Lean statement in `work/`.
4. **The step reviews' findings** (`reports/review-cut06.*.md`): for each, closed (name the
   code and the test), closed in part, or open with a failing test; say where you grade one
   differently when seen from the whole chain.
5. **Healthy input that is still refused, or a cut that is lost.** On the bundled netlib
   problems (`theCutsOfTheNetlibProblemsEndToEnd` in `CutTests.swift` shows how) and on your
   generated ones: which refusals are right, which refuse a row that has a useful cut? Known
   and open, each with a failing test, to be weighed as a whole and not re-reported: the
   rule of §6.7 (`Cut.clean` drops or raises a small coefficient for whatever it costs, and
   rejects a cut with a small coefficient on a free column: the owner's decision, do not
   design it); a term that is a rounding error only is raised to the floor by `clean`; the
   lower bound is taken first where both are finite. What is left `.unbounded` after the
   repair: is each such row truly without a row to pay with, or is there another order,
   another row, or a combination of rows that would keep the cut?
6. **The open findings as a set.** Run `CutReviewFindingTests`. For each failing test of this
   group (the marks `CUT-06.…`): is the grade its comment gives right? Name any you would
   grade high or critical, with the instance.
7. **Tests of the group as a whole.** Which claims of §6.5 step 4 (as amended in `spec.md`)
   and of the rows have no test that would fail if the claim were broken? Prove it with
   mutants you run in the package copy (restore the source after each; report name, change,
   tests that fail or "survives"). Aim at the repair and the seams: a sign, a side, a
   rounding direction, an index (`n + i`), a rank comparison, a guard. At least 25 mutants;
   for each survivor the smallest test that would kill it (inputs and expected values).
8. **Docs.** Any doc comment in `GomoryCuts.swift` from `Substitution` to `gomoryCut` that is
   false of the code as it stands, names something that does not exist, or promises more
   than the code does; and whether §6.5 step 4 in `spec.md` says what the code does. (Known
   and open: the sentences the failing tests `theDocOf…`/`theDocsOn…` read.)
9. **Cost.** `gomoryCut` is called once per row, up to `maxCutsPerRound` rows a round, on
   problems of up to a million columns. What does one call cost beyond the tableau row
   (dense arrays of n per cut, a scan of all columns, the rows of the free columns)? Measure
   on a large generated problem if you can; say what would not scale.
10. **Anything else** that can make a cut invalid, refuse a healthy row, or cost a cut its
   strength, that none of the above caught.

## Rubric

- **critical**: a cut can be invalid (violated at a feasible mixed-integer point).
- **high**: a bound the code claims fails in a reachable case; a healthy row is refused or a
  useful cut is lost on ordinary problems; a row's contract in `spec.md` is not met; staying
  code that no theorem and no test holds where an error would be an invalid cut.
- **medium**: a real test gap (a mutant that changes behaviour survives); a weakness that
  costs strength or time, not validity; a mathematical claim without a Lean proof that is
  true.
- **low**: wording; an unreachable corner; an equivalent mutant.

## Report (your final message is all that reaches me: plain text, no file)

- Verdict in five sentences at most: is the group done; what, if anything, must be repaired
  before CUT-07 builds on it.
- Findings, numbered, most severe first: grade · kind (the code / the specification / Lean
  gap / test gap / wording / cost), what, the concrete instance with its numbers (a model a
  test can be written from: rows, bounds, statuses, point), how you know (ran or reasoned),
  and for a test gap the smallest test that closes it, with inputs and expected values,
  exact where you can.
- Answers 1 to 10, a few lines each, with the counts of what you ran.
- What you did not check.

Be exact about what you ran and what you reasoned. Say where you are unsure and what would
decide it. Your scratch programs stay in `work/` and in the package copy; name the files.
Aim at 45 minutes; report at 70 whatever the state.
