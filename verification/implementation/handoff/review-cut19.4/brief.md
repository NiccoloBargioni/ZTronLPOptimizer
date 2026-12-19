# Review of step CUT-19.4

You are the code reviewer that the specification names for this step (one read, read-only on the
project). The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group
CUT-19 of `SPECIFICATION-v0.2.md` starts the mixed-integer rounding cuts of §6.10: a test oracle
for small mixed models, the base inequalities of a problem row, the variable upper bounds, and
the bound substitution. No cut is built yet (that is CUT-20), and nothing is called from the
search.

## The row

**CUT-19.4**: `variableUpperBounds(of lp:) -> [Int32: (binary: Int32, bound: Double)]`: one scan of two-entry rows that read `x − u·y ≤ 0` on either side, x continuous, y binary, u > 0; the lowest such row of a column wins. Done when: `variableUpperBoundsAreFound`: `x − 5y ≤ 0` gives (y, 5); `−2x + 8y ≥ 0` gives (y, 4); `x − 5y ≤ 1` and a row on two continuous columns give none.

The group's note: the mixed oracle takes the LP solver as a closure, so `ZTronLPTestSupport`
imports nothing new; the tests pass `Simplex(.dual, presolve: false)`. Design: §6.10 of the
specification (read it; lines 1831 to 1872 of `SPECIFICATION-v0.2.md`).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.4/step.diff` (the step alone, from its start snapshot to its end).
- **The files after the step**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.4/after/` (frozen copies, same relative paths), and before it
  in `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.4/before/` where the file existed. Read these, not the project checkout, which moves on.
  What is under review: `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift` (`MIRCuts.variableUpperBounds`) and the section `CUT-19.4` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.4/MIRSubstitution.lean` (Lean 4, compiled clean by me:
  32 theorems, labels B, V, C, I, S, O). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): the specification, and for
  context `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` and `Cut.swift` (the
  house style of a separator and its doc comments), `Sources/ZTronLPCore/Model/CompiledLP.swift`.
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (and `struct`/`float.hex` for what a double is). Write scratch files only
  under `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.4/scratch/`.

## What was built (the claims to check)

1. A row is read when it has exactly two stored entries that are not 0, one on a continuous column x (not an integer column) and one on a binary y (an integer column whose bounds in `lp` are exactly 0 and 1), and either `ru == 0` with `a_x > 0`, `a_y < 0`, or `rl == 0` with `a_x < 0`, `a_y > 0`. Then `x ≤ u·y` with `u = |a_y| / |a_x|`.
2. The bound stored is that quotient rounded upward (`Tableau.quotientUpward`, in `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`, written for x ≥ 0, y > 0), so that it is never below the exact quotient of the two stored doubles; a quotient that is not finite gives no bound.
3. The row of lowest index that gives a bound for a column wins; the rows are scanned once in order.
4. Everything else gives no bound: a side that is not 0, the other sign patterns, two continuous columns, an integer x, an integer y that is not binary (including a binary fixed by its bounds), one or three entries, a NaN or infinite entry.
5. `precondition(lp.scaling == nil)`.

## What I want from you

Find defects, ranked by what can happen to a user of the finished cuts (critical: a wrong answer,
e.g. an oracle that calls an invalid cut valid, or a substituted row that later yields a cut
which removes an integer-feasible point; high: a crash, a hang, a healthy row refused where the
specification wants it used; medium; low), with for each: the file and line, a concrete input (the
smallest you can construct, in doubles where rounding matters) with the expected and the actual
result, and how you established it (you cannot run the Swift; say "by reading" or show the Python).
In particular:

- **The reading.** Redo V1 and V2 for the four sign patterns and the two sides; is any valid bound refused that the row's sentence includes, or any bound read that does not hold? An equality row at 0.
- **Rounding.** Is `Tableau.quotientUpward(abs(a_y), abs(a_x))` never below the exact quotient for every pair of finite nonzero doubles (subnormals, overflow, underflow to 0)? Read its definition. The test with 0.7 / 0.1 claims the quotient to nearest is below the exact one: redo it in exact fractions.
- **"x continuous, y binary".** A continuous column with bounds, a negative lower bound, a fixed binary, an integer column that happens to have bounds [0, 1] but is not in `integerColumns`.
- **The loop over the two orders** and the `found[x.column] == nil` guard: can a later row overwrite an earlier one, or the second order undo the first?
- **Validity downstream**: the bound is used later as `x = u·y − t` with `t ≥ 0`. With u rounded upward, is `t ≥ 0` at every point of the problem, including points a solver admits with a row tolerance of about 1e-9? Say what margin, if any, that leaves to CUT-20.
- The tests: mutants that survive (nearest instead of upward, `<=` for `<`, the first row replaced by the last, the binary test dropped).
- **The docs** of the changed declarations: sentences that are false or say more than the code does.
- **The tests**: for each claim above, is there a test that fails when the claim is broken? For
  every gap you claim, name the mutant that survives (the exact change to the source).

Redo the arithmetic you rely on; do not take my word for any of the claims. Budget: about 10 minutes.
Return the report as your final message (plain text: findings numbered, most severe first, each
with its severity; then "checked and found sound"; then what you did not check). Do not write a
report file.

## Known from the reviews of CUT-19.1 to CUT-19.3 (not this step's subject; do not report again)

- The two oracle functions of the test support have open findings held by failing tests in the
  checkout (what `nil` stands for; a violation reported too small for cuts whose coefficients are
  below the simplex's tolerance).
- `mirBases` does not stop on a scaled working copy (open, a failing test); this step's function
  does (`precondition(lp.scaling == nil)`).
- A lesson of the review of CUT-19.3 that applies to this step's tests: `SparseCSC.fromTriplets`
  and the test helper `denseMIP` never store an entry that is exactly 0, so a test that means to
  hand the function a stored zero must build the matrix from its arrays. Check whether any test
  of this step relies on a stored zero that is not there.
