# Review of step CUT-19.5

You are the code reviewer that the specification names for this step (one read, read-only on the
project). The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group
CUT-19 of `SPECIFICATION-v0.2.md` starts the mixed-integer rounding cuts of §6.10: a test oracle
for small mixed models, the base inequalities of a problem row, the variable upper bounds, and
the bound substitution. No cut is built yet (that is CUT-20), and nothing is called from the
search.

## The row

**CUT-19.5**: `substituteContinuous`, per term a_j·x_j: a variable upper bound tight at x* (to 1e-6) gives `x = u·y − t` (y gains a_j·u, t gets −a_j); else the nearer simple bound, `x = xl + t` or `x = xu − t`, constant to `rhs`; `nil` if it is infinite. Done when: `continuousColumnsAreSubstituted`: one hand-built row per kind gives the stated coefficients and `rhs` to 1e-12; a free continuous column gives `nil`.

The group's note: the mixed oracle takes the LP solver as a closure, so `ZTronLPTestSupport`
imports nothing new; the tests pass `Simplex(.dual, presolve: false)`. Design: §6.10 of the
specification (read it; lines 1831 to 1872 of `SPECIFICATION-v0.2.md`).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.5/step.diff` (the step alone, from its start snapshot to its end).
- **The files after the step**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.5/after/` (frozen copies, same relative paths), and before it
  in `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.5/before/` where the file existed. Read these, not the project checkout, which moves on.
  What is under review: `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift` (`ContinuousSubstitution`, `MIRCuts.vubTightness`, `MIRCuts.substituteContinuous`), `Sources/ZTronLPBranchAndBound/Constants.swift` (the entry `mirVubTightness`) and the section `CUT-19.5` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.5/MIRSubstitution.lean` (Lean 4, compiled clean by me:
  32 theorems, labels B, V, C, I, S, O). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): the specification, and for
  context `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` and `Cut.swift` (the
  house style of a separator and its doc comments), `Sources/ZTronLPCore/Model/CompiledLP.swift`.
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (and `struct`/`float.hex` for what a double is). Write scratch files only
  under `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.5/scratch/`.

## What was built (the claims to check)

1. Per continuous term `a·x` of the base, in the base's order: if `vubs[column]` exists and `|u·y* − x*| ≤ 1e-6` (`MIRCuts.vubTightness`, from the new registry entry `BranchAndBoundConstants.mirVubTightness`), `x = u·y − t`: the binary gains `a·u`, the term is `(column, −a, .variableUpperBound(binary, u))`, `rhs` unchanged.
2. Otherwise the nearer simple bound: the lower one when it is finite and (`xu` is not finite or `x* − xl ≤ xu − x*`): `(column, a, .lowerBound)`, `rhs −= a·xl`; else the upper one when finite: `(column, −a, .upperBound)`, `rhs −= a·xu`; else `nil` (the whole row).
3. Integer columns of the base keep their terms. Per integer column the coefficient is its own first, then the gains in the base's order, summed to nearest; a sum that is exactly 0 is not stored; a sum or an `rhs` that is not finite gives `nil`. The integer columns come out strictly ascending.
4. `integer:` flags, when handed in, replace `lp.integerMask()`.
5. In exact arithmetic the row returned has the slack of the base at every point, and each `t ≥ 0` wherever the bound it is measured from holds. Products and sums are to nearest (no directed rounding here: §6.10 step 5 relaxes the cut's right-hand side later, CUT-20.6).

## What I want from you

Find defects, ranked by what can happen to a user of the finished cuts (critical: a wrong answer,
e.g. an oracle that calls an invalid cut valid, or a substituted row that later yields a cut
which removes an integer-feasible point; high: a crash, a hang, a healthy row refused where the
specification wants it used; medium; low), with for each: the file and line, a concrete input (the
smallest you can construct, in doubles where rounding matters) with the expected and the actual
result, and how you established it (you cannot run the Swift; say "by reading" or show the Python).
In particular:

- **The identities.** Check each branch against C1 to C3 and S1 of the Lean file, in exact fractions on an example of your own.
- **The tightness test** `abs(u·y* − x*) ≤ 1e-6`: absolute, as the row says; a NaN in the point; a variable bound used when the column is at 0 with the binary at 0 (the simple lower bound would do too): is anything lost for validity either way?
- **The nearer bound**: ties, a point outside its bounds, one infinite bound, a NaN bound, a fixed column.
- **The merge of the integer terms**: the order (own first, then gains in the base's order), the sort's stability, a binary that the base does not hold, two columns through one binary, exact cancellation to 0, a sum that overflows.
- **Preconditions** (`lp.scaling == nil`, `isWellFormed`, counts): could a healthy caller trip one? A base column that is not a column of `lp`.
- **Rounding**: every product and sum is to nearest. For the cut that CUT-20 builds from this row, is anything here worse than "the base up to rounding", e.g. cancellation that loses all digits of `rhs`?
- **The constant**: is the registry entry `mirVubTightness` true to what the code does with it?
- The tests: mutants that survive (the tightness test dropped or made relative, `<=` for `<` in the nearer-bound rule, the gain's sign, `rhs` not updated for one kind, the zero sum kept).
- **The docs** of the changed declarations: sentences that are false or say more than the code does.
- **The tests**: for each claim above, is there a test that fails when the claim is broken? For
  every gap you claim, name the mutant that survives (the exact change to the source).

Redo the arithmetic you rely on; do not take my word for any of the claims. Budget: about 10 minutes.
Return the report as your final message (plain text: findings numbered, most severe first, each
with its severity; then "checked and found sound"; then what you did not check). Do not write a
report file.

## Known from the reviews of CUT-19.1 to CUT-19.4 (not this step's subject; do not report again)

- The two oracle functions of the test support have open findings held by failing tests in the
  checkout (what `nil` stands for; a violation reported too small for cuts whose coefficients are
  below the simplex's tolerance).
- `mirBases` does not stop on a scaled working copy and does not assert its result's form (open,
  failing tests). `variableUpperBounds` keeps one bound per column, the lowest row, as its row
  says, where §6.10 step 1 wants the bound that is tight at the point (open, the owner's choice).
- A variable upper bound holds at the points that satisfy its row exactly; at a point admitted
  with a tolerance τ on that row the distance `u·y − x` can be below 0 by τ / |a_x|. This is
  written in the doc of `variableUpperBounds` and handed to CUT-20 (the cut's relaxation). Report
  it again only if this step's code or docs claim something that contradicts it.
- Lessons of the earlier reviews that apply to this step's tests: `SparseCSC.fromTriplets` and
  the test helper `denseMIP` never store an entry that is exactly 0, so a test that means to hand
  a function a stored zero must build the matrix from its arrays (`MIRBase` values, though, are
  built by hand in tests and can hold anything); a reviewer's claim about what a guard lets
  through was once wrong on reading alone (`quotientUpward(5, ∞)` is 0, not 5e-324), so where you
  can, compute the arithmetic of a claimed counterexample in Python before reporting it.
