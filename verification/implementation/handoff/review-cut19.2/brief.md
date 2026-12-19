# Review of step CUT-19.2

You are the code reviewer that the specification names for this step (one read, read-only on the
project). The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group
CUT-19 of `SPECIFICATION-v0.2.md` starts the mixed-integer rounding cuts of §6.10: a test oracle
for small mixed models, the base inequalities of a problem row, the variable upper bounds, and
the bound substitution. No cut is built yet (that is CUT-20), and nothing is called from the
search.

## The row

**CUT-19.2**: `IntegerEnumeration.worstCutViolation(columns:coefficients:atLeast:on:limit:lp:)`: per integer assignment, minimize `a·x` over the continuous columns (`withObjective`); the largest `atLeast − minimum` over feasible assignments, or `nil`. Done when: `aValidCutHasNoViolation`: for `x + t ≤ 2.5`, x integer in [0, 3], t in [0, 1], the cut `−x ≥ −2` gives at most 0 and `−x − t ≥ −2.4` gives 0.1 to 1e-9.

The group's note: the mixed oracle takes the LP solver as a closure, so `ZTronLPTestSupport`
imports nothing new; the tests pass `Simplex(.dual, presolve: false)`. Design: §6.10 of the
specification (read it; lines 1831 to 1872 of `SPECIFICATION-v0.2.md`).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.2/step.diff` (the step alone, from its start snapshot to its end).
- **The files after the step**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.2/after/` (frozen copies, same relative paths), and before it
  in `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.2/before/` where the file existed. Read these, not the project checkout, which moves on.
  What is under review: `Sources/ZTronLPTestSupport/Enumeration.swift` (`worstCutViolation`, the last function) and the section `CUT-19.2` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.2/MIRSubstitution.lean` (Lean 4, compiled clean by me:
  32 theorems, labels B, V, C, I, S, O). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): the specification, and for
  context `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` and `Cut.swift` (the
  house style of a separator and its doc comments), `Sources/ZTronLPCore/Model/CompiledLP.swift`.
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (and `struct`/`float.hex` for what a double is). Write scratch files only
  under `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.2/scratch/`.

## What was built (the claims to check)

1. The cut `Σ coefficients[t]·x[columns[t]] ≥ atLeast` is read with repeated columns summed; a coefficient or `atLeast` that is infinite or a NaN gives `nil`.
2. The assignments and their LPs are those of `mixedOptimum`, with the objective replaced by the cut's `a` through `withObjective`: for a maximization model `−a` is handed over, which that model maximizes, so that `a·x` is minimized in both senses.
3. Per assignment: `.infeasible` counts for nothing; `.optimal` gives `atLeast − a·x` at the point returned (summed here, the solver's own figure not read); `.unbounded` returns `+∞` at once; anything else returns `nil` at once.
4. The answer is the largest of those, negative when every feasible assignment has slack, `nil` when no assignment is feasible or nothing could be listed.
5. `mixedOptimum` is unchanged by the step.

## What I want from you

Find defects, ranked by what can happen to a user of the finished cuts (critical: a wrong answer,
e.g. an oracle that calls an invalid cut valid, or a substituted row that later yields a cut
which removes an integer-feasible point; high: a crash, a hang, a healthy row refused where the
specification wants it used; medium; low), with for each: the file and line, a concrete input (the
smallest you can construct, in doubles where rounding matters) with the expected and the actual
result, and how you established it (you cannot run the Swift; say "by reading" or show the Python).
In particular:

- **The sign.** `withObjective(_:constant:)` is in `Sources/ZTronLPCore/Model/CompiledLP.swift`; check that minimizing is what happens in both senses, and what a `−0.0` does.
- **Unbounded.** Is `+∞` right for `.unbounded`, and can an unbounded assignment be reported under another status by the simplex (then the answer is `nil`)? Is `nil` for a cut with a non-finite number defensible?
- **The number.** It is computed from the point the solver returned, so it carries the solver's tolerances; the doc says so. Is the doc's sentence about the direction of that error ("a little above the exact one") true in general?
- **Order of the early exits**: does a `+∞` or a `nil` depend on the order of the assignments in a way the doc does not say?
- **The tests**: would they fail if the flip for maximization were dropped, if `.unbounded` returned `nil`, if the largest were replaced by the last or the smallest, if repeated columns were not summed?
- **The docs** of the changed declarations: sentences that are false or say more than the code does.
- **The tests**: for each claim above, is there a test that fails when the claim is broken? For
  every gap you claim, name the mutant that survives (the exact change to the source).

Redo the arithmetic you rely on; do not take my word for any of the claims. Budget: about 10 minutes.
Return the report as your final message (plain text: findings numbered, most severe first, each
with its severity; then "checked and found sound"; then what you did not check). Do not write a
report file.

## Known from the review of CUT-19.1 (do not report these again; say only what is new for this step)

- `nil` of `mixedOptimum` does not tell a refusal from a model without a point (open, medium, held
  by a failing test). For `worstCutViolation`, say concretely what a caller of §6.10's validity
  tests can be misled into, and whether "no assignment is feasible" should be another answer than
  the refusals.
- From 2²³ on, `integerBox` lists an integer up to 1.86e-9 outside a bound (open, low).
- Gaps closed after that review, by tests that are in the checkout
  (`Tests/ZTronLPBranchAndBoundTests/MIRCutTests+ReviewGaps.swift`) and not in your frozen copies:
  the tolerance of the list, the odometer's order with two integer columns, what a stub may answer
  to `mixedOptimum`, a box that cannot be counted. Gaps of the same kind in the branches that are
  `worstCutViolation`'s own are still yours to name.
