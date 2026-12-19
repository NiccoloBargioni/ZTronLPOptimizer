# Closing review of group CUT-19: the base inequality and bound substitution of the MIR cuts

You are the code reviewer that the specification names for this group (one read, read-only on the
project). The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group
CUT-19 of `SPECIFICATION-v0.2.md` starts the mixed-integer rounding cuts of §6.10: a test oracle
for small mixed models, the base inequalities of a problem row, the variable upper bounds, and
the bound substitution. No cut is built yet (that is CUT-20), and nothing is called from the
search.

## The rows

- **CUT-19.1**: `IntegerEnumeration.mixedOptimum(of:limit:lp:)`, `async rethrows`: an odometer over the integer columns (`nil` if one is unbounded or the box exceeds `limit`, default 20,000); the closure `lp` solves each assignment (`withColumnBounds`). Done when: `mixedOptimumAgreesWithBranchAndBound` (filter `MIRCutTests`): on 30 small mixed models (debug 10) its objective equals that of `BranchAndBound().solve` to 1e-7, or both find nothing.
- **CUT-19.2**: `IntegerEnumeration.worstCutViolation(columns:coefficients:atLeast:on:limit:lp:)`: per integer assignment, minimize `a·x` over the continuous columns (`withObjective`); the largest `atLeast − minimum` over feasible assignments, or `nil`. Done when: `aValidCutHasNoViolation`: for `x + t ≤ 2.5`, x integer in [0, 3], t in [0, 1], the cut `−x ≥ −2` gives at most 0 and `−x − t ≥ −2.4` gives 0.1 to 1e-9.
- **CUT-19.3**: `struct MIRBase` (`columns`, `coefficients`, `rhs`, read as Σ a_j·x_j ≤ rhs) and `mirBases(row:lp:) -> [MIRBase]`: the row with `ru` when it is finite, the negated row with `−rl` when it is finite. Done when: `aRangedRowGivesTwoBases`: `1 ≤ x + 2y ≤ 4` gives `x + 2y ≤ 4` and `−x − 2y ≤ −1`; a free row gives none; an equality gives two.
- **CUT-19.4**: `variableUpperBounds(of lp:) -> [Int32: (binary: Int32, bound: Double)]`: one scan of two-entry rows that read `x − u·y ≤ 0` on either side, x continuous, y binary, u > 0; the lowest such row of a column wins. Done when: `variableUpperBoundsAreFound`: `x − 5y ≤ 0` gives (y, 5); `−2x + 8y ≥ 0` gives (y, 4); `x − 5y ≤ 1` and a row on two continuous columns give none.
- **CUT-19.5**: `substituteContinuous`, per term a_j·x_j: a variable upper bound tight at x* (to 1e-6) gives `x = u·y − t` (y gains a_j·u, t gets −a_j); else the nearer simple bound, `x = xl + t` or `x = xu − t`, constant to `rhs`; `nil` if it is infinite. Done when: `continuousColumnsAreSubstituted`: one hand-built row per kind gives the stated coefficients and `rhs` to 1e-12; a free continuous column gives `nil`.
- **CUT-19.6**: `substituteIntegers`: `x = xl + x̄` when x* is nearer to `xl`, else `x = xu − x̄`. The result, `SubstitutedRow`, holds integer terms (column, a′, complemented, upper), continuous terms (column, c′, kind) and b′; `nil` on an infinite bound. Done when: `integerColumnsAreShiftedOrComplemented`: `3x + 2y ≤ 12.5`, x in [1, 4] at 3.6, y in [0, 5] at 0.2 gives `−3x̄ + 2ȳ ≤ 0.5`; `substitutionPreservesTheSlack` on 100 random rows to 1e-9.

The group's note: the mixed oracle takes the LP solver as a closure, so `ZTronLPTestSupport`
imports nothing new; the tests pass `Simplex(.dual, presolve: false)`. Design: §6.10 of the
specification (read it; lines 1831 to 1872 of `SPECIFICATION-v0.2.md`).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/group/group.diff` (from the snapshot before CUT-19.1 to the one after CUT-19.6).
- **The files after the group**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/group/after/` (frozen copies, same relative paths), and before it
  in `/private/tmp/claude-501/s/102467468737/scratchpad/review/group/before/` where the file existed. Read these, not the project checkout, which moves on.
  What is under review: `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift` (`SubstitutedRow`, `MIRCuts.substituteIntegers`) and the section `CUT-19.6` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`; and, for the group, everything in the group's diff.
- **The proofs** the code cites: `/private/tmp/claude-501/s/102467468737/scratchpad/review/group/MIRSubstitution.lean` (Lean 4, compiled clean by me:
  32 theorems, labels B, V, C, I, S, O). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): the specification, and for
  context `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` and `Cut.swift` (the
  house style of a separator and its doc comments), `Sources/ZTronLPCore/Model/CompiledLP.swift`.
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (and `struct`/`float.hex` for what a double is). Write scratch files only
  under `/private/tmp/claude-501/s/102467468737/scratchpad/review/group/scratch/`.

## What was built (the claims to check)

Step CUT-19.6 itself:
1. Per integer term `a·x` of the row, with `L = ⌊xl⌋`, `U = ⌈xu⌉` (rounded **outward** to integers; identity on integer bounds): complemented, `(column, −a, true, upper)`, `rhs −= a·U`, when `U` is finite and (`L` is not finite or `U − x* < x* − L`); otherwise shifted, `(column, a, false, upper)`, `rhs −= a·L`, when `L` is finite; otherwise `nil`. A tie goes to the shift. `upper = U − L`, or `+∞` when either is not finite.
2. So a column with one bound is measured from that bound wherever the point is, and only a free integer column disqualifies the row. This is my reading of the row's "`nil` on an infinite bound" by §6.10's sentence "A column with no finite bound on the side needed disqualifies the row"; say if you read it otherwise.
3. The outward rounding is not in the row. Its reasons are in the doc comment and in the Lean file (I3, I4, I5, I6). Judge it.
4. The continuous terms pass through unchanged.

The group as a whole (this is the closing review of CUT-19.1 to CUT-19.6):
5. The two oracle functions in the test support, the bases, the variable upper bounds and the two substitutions, as the per-step claims in the doc comments state them.

## What I want from you

Find defects, ranked by what can happen to a user of the finished cuts (critical: a wrong answer,
e.g. an oracle that calls an invalid cut valid, or a substituted row that later yields a cut
which removes an integer-feasible point; high: a crash, a hang, a healthy row refused where the
specification wants it used; medium; low), with for each: the file and line, a concrete input (the
smallest you can construct, in doubles where rounding matters) with the expected and the actual
result, and how you established it (you cannot run the Swift; say "by reading" or show the Python).
In particular:

- **Step 6.** The rule for complementing and its ties; `upper`; NaN bounds and points; the outward rounding (is `x̄` an integer ≥ 0 at every integer point the problem and a tolerance below 1 admit? is anything lost?); bounds beyond 2⁵³; crossed bounds; what `nil` covers.
- **The slack test** `substitutionPreservesTheSlack`: it recomputes `x̄` and `t` with the same floor and ceiling the code uses. Is it able to fail on a wrong substitution of each kind? Name the mutants that survive.
- **The group for CUT-20** (rows CUT-20.1 to CUT-20.6 in the specification): does `SubstitutedRow` carry what `relaxed`, `mirRow`, `divisors`, `bestMIRRow`, the complementation pass and `mirCut(base:x:lp:vubs:)` need (in particular: undoing the substitution onto structural columns, flipping one integer column the other way, `x̄*` strictly between 0 and `upper`)? Anything shaped so that CUT-20 must redo it?
- **Validity end to end**: from a problem row to the substituted row, is there any point of the problem (exact, or admitted by a solver with tolerances of about 1e-9 on rows and bounds and 1e-6 on integrality) at which the substituted row with `x̄, t ≥ 0` says something the problem row does not? Where rounding to nearest enters, say what the largest error is in terms of the data.
- **The two oracle functions** as the later groups will use them (§6.10's last paragraph): can they call an invalid cut valid?
- **The docs** of every declaration of the group and the header comments: sentences that are false or say more than the code does. The references to the Lean theorems: do the theorems say what the comments cite them for?
- **The specification**: anything in §6.10 or the rows CUT-19.1 to CUT-19.6 that the code contradicts, beyond the two departures I named (the outward rounding; one-bound integer columns).
- **The docs** of the changed declarations: sentences that are false or say more than the code does.
- **The tests**: for each claim above, is there a test that fails when the claim is broken? For
  every gap you claim, name the mutant that survives (the exact change to the source).

Redo the arithmetic you rely on; do not take my word for any of the claims. Budget: about 20 minutes.
Return the report as your final message (plain text: findings numbered, most severe first, each
with its severity; then "checked and found sound"; then what you did not check). Do not write a
report file.

## Known from the per-step reviews of CUT-19.1 to CUT-19.5 (do not report these again)

Each step but the last had its own review (Opus 5.5 · high); their reports are in
`/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/review-cut19.1/`
to `review-cut19.5/` (`report.md`: the reviewer's text, then my grading). 33 findings, none
critical or high; 25 settled by tests and corrected sentences (the tests are in the frozen
`MIRCutTests+ReviewGaps.swift`), 8 open, each held by a test that fails on purpose in the frozen
`MIRCutReviewFindingTests.swift`. Read those two test files before claiming a test gap. The open
ones and the facts handed on:

- `mixedOptimum` and `worstCutViolation` answer `nil` both for a refusal and for a model without
  a feasible assignment; the tolerance of an integer bound is not the stated one at every
  magnitude; `worstCutViolation` can report a violation too small (by up to 2.95e-05 measured)
  for cuts whose coefficients are at or below 1e-7 on wide columns, because the simplex stops
  within its own tolerance.
- `mirBases` does not stop on a scaled working copy (the other three functions do) and does not
  assert the form of what it returns.
- `variableUpperBounds` keeps one bound per column, the lowest row, as its row says, where
  §6.10 step 1 wants the bound that is tight at the point.
- `substituteContinuous` does not refuse a base column outside the problem where the point and
  the flags are longer than the problem.
- Handed to CUT-20: a variable upper bound holds at the points that satisfy its row exactly; at
  a point admitted with a tolerance τ on that row the distance `u·y − x` is below 0 by up to
  τ/|a_x|. The rounding of a substituted row is of the size of its summands (not of what is left
  of them) and the row does not record how large they were. The tightness of a variable bound is
  absolute, 1e-6 in the column's own unit, as the row says.

What I still want on those subjects is only what is new: the same weaknesses in step 6
(`substituteIntegers`) if they are there, anything in how the pieces fit together that no
per-step reviewer could see, and whether a hand-off above is in fact a defect of this group
rather than a requirement on CUT-20.

Two lessons of those reviews for your own claims: `SparseCSC.fromTriplets` and the test helper
`denseMIP` never store an entry that is exactly 0 (a `MIRBase` or a `ContinuousSubstitution`
built by hand in a test can hold anything); and one reviewer's claim about what a guard lets
through was wrong on reading alone (`Tableau.quotientUpward(5, ∞)` is 0, not 5e-324), so compute
the arithmetic of a claimed counterexample in Python before reporting it.
