# Review of step CUT-19.3

You are the code reviewer that the specification names for this step (one read, read-only on the
project). The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group
CUT-19 of `SPECIFICATION-v0.2.md` starts the mixed-integer rounding cuts of §6.10: a test oracle
for small mixed models, the base inequalities of a problem row, the variable upper bounds, and
the bound substitution. No cut is built yet (that is CUT-20), and nothing is called from the
search.

## The row

**CUT-19.3**: `struct MIRBase` (`columns`, `coefficients`, `rhs`, read as Σ a_j·x_j ≤ rhs) and `mirBases(row:lp:) -> [MIRBase]`: the row with `ru` when it is finite, the negated row with `−rl` when it is finite. Done when: `aRangedRowGivesTwoBases`: `1 ≤ x + 2y ≤ 4` gives `x + 2y ≤ 4` and `−x − 2y ≤ −1`; a free row gives none; an equality gives two.

The group's note: the mixed oracle takes the LP solver as a closure, so `ZTronLPTestSupport`
imports nothing new; the tests pass `Simplex(.dual, presolve: false)`. Design: §6.10 of the
specification (read it; lines 1831 to 1872 of `SPECIFICATION-v0.2.md`).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.3/step.diff` (the step alone, from its start snapshot to its end).
- **The files after the step**: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.3/after/` (frozen copies, same relative paths), and before it
  in `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.3/before/` where the file existed. Read these, not the project checkout, which moves on.
  What is under review: the new `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift` (`MIRBase`, `MIRCuts.mirBases`) and the section `CUT-19.3` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`.
- **The proofs** the code cites: `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.3/MIRSubstitution.lean` (Lean 4, compiled clean by me:
  32 theorems, labels B, V, C, I, S, O). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): the specification, and for
  context `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` and `Cut.swift` (the
  house style of a separator and its doc comments), `Sources/ZTronLPCore/Model/CompiledLP.swift`.
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (and `struct`/`float.hex` for what a double is). Write scratch files only
  under `/private/tmp/claude-501/s/102467468737/scratchpad/review/19.3/scratch/`.

## What was built (the claims to check)

1. `mirBases(row:lp:)` reads the row through `lp.aT`: the stored entries that are not exactly 0, in ascending column order; an entry that is infinite or a NaN gives no base at all.
2. `ru` finite gives `Σ a_j·x_j ≤ ru`; `rl` finite gives `Σ (−a_j)·x_j ≤ −rl`; the upper side first; a NaN side is no side. Every number is exact (stored entries, negations).
3. A row without a nonzero entry gives its bases without a term (by the row's letter), which later steps must tolerate.
4. `MIRBase` promises strictly ascending columns and no zero coefficient; `isWellFormed` checks the first only.

## What I want from you

Find defects, ranked by what can happen to a user of the finished cuts (critical: a wrong answer,
e.g. an oracle that calls an invalid cut valid, or a substituted row that later yields a cut
which removes an integer-feasible point; high: a crash, a hang, a healthy row refused where the
specification wants it used; medium; low), with for each: the file and line, a concrete input (the
smallest you can construct, in doubles where rounding matters) with the expected and the actual
result, and how you established it (you cannot run the Swift; say "by reading" or show the Python).
In particular:

- Exactness and order of the terms; the upper side first; the handling of `−0.0`, NaN and infinite entries and sides; a row with no entry.
- Is "a row with an infinite or NaN entry gives no base" right, or should the row be read without that entry? (I say no base.)
- A base without a term (`0 ≤ rhs`): harmless for the next steps of §6.10, or a trap?
- `isWellFormed` does not check for zero coefficients although the type's doc promises none: say whether that matters.
- The tests: which mutants survive (the sides swapped, the negation of only the coefficients or only the side, zero entries kept)?
- **The docs** of the changed declarations: sentences that are false or say more than the code does.
- **The tests**: for each claim above, is there a test that fails when the claim is broken? For
  every gap you claim, name the mutant that survives (the exact change to the source).

Redo the arithmetic you rely on; do not take my word for any of the claims. Budget: about 10 minutes.
Return the report as your final message (plain text: findings numbered, most severe first, each
with its severity; then "checked and found sound"; then what you did not check). Do not write a
report file.

## Known from the reviews of CUT-19.1 and CUT-19.2 (not this step's subject)

The two oracle functions of the test support were reviewed with their steps; their open findings
(what `nil` stands for; a violation reported too small for cuts with coefficients below the
simplex's tolerance) are held by failing tests in the checkout and are not yours to report again.
This step is the first of `MIRCuts.swift`.
