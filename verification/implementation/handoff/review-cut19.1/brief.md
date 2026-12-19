# Review of step CUT-19.1

You are the code reviewer that the specification names for this step (one read, read-only on the
project). The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group
CUT-19 of `SPECIFICATION-v0.2.md` starts the mixed-integer rounding cuts of §6.10: a test oracle
for small mixed models, the base inequalities of a problem row, the variable upper bounds, and
the bound substitution. No cut is built yet (that is CUT-20), and nothing is called from the
search.

## The row

**CUT-19.1**: `IntegerEnumeration.mixedOptimum(of:limit:lp:)`, `async rethrows`: an odometer over the integer columns (`nil` if one is unbounded or the box exceeds `limit`, default 20,000); the closure `lp` solves each assignment (`withColumnBounds`). Done when: `mixedOptimumAgreesWithBranchAndBound` (filter `MIRCutTests`): on 30 small mixed models (debug 10) its objective equals that of `BranchAndBound().solve` to 1e-7, or both find nothing.

The group's note: the mixed oracle takes the LP solver as a closure, so `ZTronLPTestSupport`
imports nothing new; the tests pass `Simplex(.dual, presolve: false)`. Design: §6.10 of the
specification (read it; lines 1831 to 1872 of `SPECIFICATION-v0.2.md`).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.1/step.diff` (the step alone, from its start snapshot to its end).
- **The files after the step**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.1/after/` (frozen copies, same relative paths), and before it
  in `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.1/before/` where the file existed. Read these, not the project checkout, which moves on.
  What is under review: `Sources/ZTronLPTestSupport/Enumeration.swift` (the part under `// MARK: Mixed models`, up to and including `mixedOptimum`) and the new `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.1/MIRSubstitution.lean` (Lean 4, compiled clean by me:
  32 theorems, labels B, V, C, I, S, O). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): the specification, and for
  context `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` and `Cut.swift` (the
  house style of a separator and its doc comments), `Sources/ZTronLPCore/Model/CompiledLP.swift`.
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (and `struct`/`float.hex` for what a double is). Write scratch files only
  under `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.1/scratch/`.

## What was built (the claims to check)

1. The integer columns are listed in ascending order with the integers of `[xl − 1e-9, xu + 1e-9]` each (the rule of the older `box(of:)` in the same file); `nil` when an integer column has a bound that is infinite, NaN or beyond 2⁵³, when the product of the counts overflows, or when it is above `limit` (a product equal to `limit` is listed); an integer column with crossed bounds gives no assignment and no LP.
2. One LP per assignment, in odometer order (last integer column fastest): the model with each integer column fixed at its value and no integer column left (`relaxed()`), handed to the closure; nothing else is asked of the closure.
3. `.infeasible` skips the assignment; `.optimal` with a point of `lp.n` values is a candidate whose objective is `lp.objective(at:)` of the point (the solver's own figure is not read); any other status, an optimal answer without a point, or an objective that is not finite returns `nil` at once.
4. The best candidate is the largest for a maximization model and the smallest for a minimization model; the first listed wins a tie; `nil` when no assignment is feasible.
5. What the closure throws is rethrown at once.
6. The older functions of the file (`box`, `boxSize`, `feasiblePoints`, `optimum`) are untouched.

## What I want from you

Find defects, ranked by what can happen to a user of the finished cuts (critical: a wrong answer,
e.g. an oracle that calls an invalid cut valid, or a substituted row that later yields a cut
which removes an integer-feasible point; high: a crash, a hang, a healthy row refused where the
specification wants it used; medium; low), with for each: the file and line, a concrete input (the
smallest you can construct, in doubles where rounding matters) with the expected and the actual
result, and how you established it (you cannot run the Swift; say "by reading" or show the Python).
In particular:

- **The list.** Can an assignment be missed or listed twice (the odometer, `advance`, a model with no integer column, an integer column listed twice in `lp.integerColumns`, a count of 1)? Is the tolerance rule of the values what the doc says (a value within 1e-9 outside a bound moves that bound)?
- **The statuses.** Is anything other than `.optimal` and `.infeasible` able to slip through as an optimum, or an infeasible answer able to hide an optimum? What does the function answer when the first assignment is unbounded, and is `nil` there defensible (the doc says it is a refusal that the function does not tell apart from "infeasible")?
- **The objective.** `lp.objective(at:)` for both senses and with a constant. A NaN.
- **`rethrows` and Swift 6 concurrency**: anything wrong with a non-`Sendable` closure here?
- **The row's test.** The search's default gap is 1e-4 relative; the test asserts 1e-7 and says in its comment that this was measured on its models, not promised. Is the comment true to what the test can show? Would the test fail if `mixedOptimum` returned a worse candidate (first instead of best), ignored the sense, or skipped the last assignment?
- **The docs** of the changed declarations: sentences that are false or say more than the code does.
- **The tests**: for each claim above, is there a test that fails when the claim is broken? For
  every gap you claim, name the mutant that survives (the exact change to the source).

Redo the arithmetic you rely on; do not take my word for any of the claims. Budget: about 10 minutes.
Return the report as your final message (plain text: findings numbered, most severe first, each
with its severity; then "checked and found sound"; then what you did not check). Do not write a
report file.
