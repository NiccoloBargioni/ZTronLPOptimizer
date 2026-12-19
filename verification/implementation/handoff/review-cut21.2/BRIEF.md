# Review of step CUT-21.2

You are the code reviewer that the specification names for this step: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-21 of
`SPECIFICATION-v0.2.md` builds the aggregation of rows for mixed-integer rounding (MIR) cuts,
§6.10 "Aggregation", on top of groups CUT-19 (the base inequality of a row, `MIRBase`, and its
bound substitution) and CUT-20 (the rounding, the divisors, complementation and
`mirCut(base:x:lp:vubs:)`), all in the same file. Nothing is called from the search yet (the
separator of the cut loop is CUT-22).

## The row

**CUT-21.2**: `columnToCancel(_ base:x:lp:) -> Int32?`: among the base's continuous columns whose x* is more than 1e-6 from both bounds, the one farthest from its nearer bound (an infinite distance first), ties to the lower column. Done when: `theFarthestContinuousColumnIsChosen`: distances 0.2, 1.5 and a free column choose the free one; without it, the 1.5 one; every column at a bound gives `nil`.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it; the paragraph "Aggregation" is the group's).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.2/step.diff` (this step alone).
- **The files after the step**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.2/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.2/before/`. Read these, not the project checkout, which moves on. What is under review: the block `// MARK: - CUT-21.2` at the end of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-21.2` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`. The later steps of the group (CUT-21.3 on) are not in these
  files and not under review; where a claim below leans on one, it says so.
- **The proofs** the code cites: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.2/MIRAggregation.lean` (Lean 4, core only, compiled clean
  by me with no `sorry` and the three standard axioms: section A the aggregate in exact
  arithmetic, S the stored base in doubles, E the lot-sizing example), and CUT-19's and
  CUT-20's `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.2/MIRSubstitution.lean`, `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.2/MIRRounding.lean`. Read the statements you rely
  on; do not recompile.
- **The exact model** written before the code: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.2/aggregate-model.py` (fractions; it models
  `partner`'s multiplier and `aggregate`, and checks that the stored base is implied).
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `productUpward`, `quotientUpward`, `addProduct`, `renormalized`,
  `smallestCertifiedProduct`), `Cut.swift`, `GomorySeparation.swift` (the precedent for "most
  fractional first"), `Sources/ZTronLPCore/Model/CompiledLP.swift`, and
  `verification/implementation/NOTES.md` (what CUT-19 and CUT-20 hand over; search for "CUT-20").
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.2/scratch/`.

## What was built (the claims to check)

- `MIRCuts.columnToCancel(_:x:lp:integer:)`: columns of the base not flagged integer, coefficient not 0, `x − xl > 1e-6` and `xu − x > 1e-6` (absolute); the largest `min(x − xl, xu − x)`, strict comparison in ascending column order (so a tie keeps the lower column, and two free columns too).
- My reading: the bounds are the simple bounds of `lp` only. A column on its variable upper bound `u·y` (which `mirCut`'s substitution measures it from) is cancelled all the same; recorded as an open choice.
- Registry entry `mirBoundDistance`.
- Tests under `// MARK: CUT-21.2`: the row's test and five more.

## What I want from you

- Is the choice the row's: "more than 1e-6 from both bounds", "farthest from its nearer bound (an infinite distance first)", "ties to the lower column"? A column with one infinite bound: is `min(below, above)` what the row means? Values outside the bounds, NaN values or bounds, fixed columns, a base with a coefficient of 0 (the type promises none).
- The simple-bounds reading: what does it cost (a column on its variable upper bound is cancelled although the substitution would treat it as at a bound)? What do HiGHS (`HighsCutGeneration` / `HighsTransformedLp`, bound distance) and SCIP (aggregation heuristic, "bounddist") use, if you know for certain?
- The tests: which mutants survive (`>=` for `>` in either distance test, `max` for `min`, only `below`, `>=` in the comparison of distances, integer columns not skipped, the zero coefficient not skipped)? Check the arithmetic of the comments.

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 10 minutes. Return the report as your final message.
