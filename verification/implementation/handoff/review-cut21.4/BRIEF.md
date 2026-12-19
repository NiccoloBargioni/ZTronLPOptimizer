# Review of step CUT-21.4

You are the code reviewer that the specification names for this step: one read, read-only on
the project. The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group CUT-21 of
`SPECIFICATION-v0.2.md` builds the aggregation of rows for mixed-integer rounding (MIR) cuts,
§6.10 "Aggregation", on top of groups CUT-19 (the base inequality of a row, `MIRBase`, and its
bound substitution) and CUT-20 (the rounding, the divisors, complementation and
`mirCut(base:x:lp:vubs:)`), all in the same file. Nothing is called from the search yet (the
separator of the cut loop is CUT-22).

## The row

**CUT-21.4**: `aggregate(_ base:row:multiplier:cancelling:lp:) -> MIRBase`: the base plus multiplier times the row's ≤ form, supports merged in column order, the cancelled column removed exactly. Done when: `aggregationCancelsTheColumn`: the column is absent from the result; on 100 random pairs the result's slack equals `slack(base) + multiplier × slack(row)` to 1e-9 at random points.

Design: §6.10 of the specification, lines 1831 to 1872 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (read
it; the paragraph "Aggregation" is the group's).

## Where things are

- **The diff**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/step.diff` (this step alone).
- **The files after the step**: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/after/` (frozen copies, same relative paths), and before
  it in `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/before/`. Read these, not the project checkout, which moves on. What is under review: the block `// MARK: - CUT-21.4` at the end of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-21.4` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`. The later steps of the group (CUT-21.5 on) are not in these
  files and not under review; where a claim below leans on one, it says so.
- **The proofs** the code cites: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/MIRAggregation.lean` (Lean 4, core only, compiled clean
  by me with no `sorry` and the three standard axioms: section A the aggregate in exact
  arithmetic, S the stored base in doubles, E the lot-sizing example), and CUT-19's and
  CUT-20's `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/MIRSubstitution.lean`, `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/MIRRounding.lean`. Read the statements you rely
  on; do not recompile.
- **The exact model** written before the code: `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/aggregate-model.py` (fractions; it models
  `partner`'s multiplier and `aggregate`, and checks that the stored base is implied).
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `productUpward`, `quotientUpward`, `addProduct`, `renormalized`,
  `smallestCertifiedProduct`), `Cut.swift`, `GomorySeparation.swift` (the precedent for "most
  fractional first"), `Sources/ZTronLPCore/Model/CompiledLP.swift`, and
  `verification/implementation/NOTES.md` (what CUT-19 and CUT-20 hand over; search for "CUT-20").
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/scratch/`.

## What was built (the claims to check)

- `MIRCuts.aggregate(_:row:multiplier:cancelling:lp:) -> MIRBase?`. **Not the row's signature: it returns an optional**, and it is **not the sum to nearest**. Every number is stored on the side on which the stored base is implied by the base, the row's side and the bounds of the columns, in doubles (the house rule of this file since CUT-19; theorems `S1` to `S8` of `MIRAggregation.lean`, the main one `S6_stored_base_implied`, the whole step `S7_whole_step`):
  - each `c_j = a_j + multiplier·r_j` is held to second order (`Tableau.addProduct`, `Tableau.renormalized`); exact → stored as is; else on a column with a finite lower bound the double not above it (private `storedDownward`) for the price `gap·max(0, −xl_j)` on the right-hand side, `gap` = the distance between the doubles on its two sides, rounded upward; else with a finite upper bound the double not below it for `gap·max(0, xu_j)`; else `nil`;
  - the cancelled column's residue δ: exactly 0 → dropped for nothing; `δ ≥ 0` and a finite lower bound → price `δ_above·max(0, −xl)`; `δ ≤ 0` and a finite upper bound → `|δ|_above·max(0, xu)`; sign not known (possible only where the accounting carries an error, i.e. products below 2⁻⁹⁶⁸) and both bounds → `max|δ|·max(|xl|, |xu|)`; else `nil`;
  - the right-hand side `b + multiplier·ρ + prices` stored not below its exact value.
- `nil` also for a multiplier not above 0 or not finite, a base or row without the column, a row without the cancelling side.
- Before the code: an exact model in fractions (`/private/tmp/claude-501/s/522799068946/scratchpad/review/21.4/aggregate-model.py`; 30,000 random cases: 20,240 aggregated, of which 0 not implied by the exact aggregate and the bounds; 9,760 refused, every one with a free column involved; with the multiplier to nearest 13,795 would be refused).
- Tests under `// MARK: CUT-21.4`: the row's test (with `partner`'s row and multiplier), and seven more with numbers worked in units of 2⁻⁵⁶.

## What I want from you

- **Validity.** Is the base returned implied, in exact arithmetic, by the base handed in, the row's side and the bounds `lp.xl ≤ x ≤ lp.xu`? Go through each stored number, name the side it is rounded to and the theorem that needs that side (`S1`/`S2`/`S3a`/`S3b` for a coefficient, `S4a` to `S4d` for the residue, `S6`/`S7` for the whole), and try to break it in exact fractions (`fractions.Fraction`, `math.nextafter`, `math.fma` if your Python has it, else emulate) with inputs of your own: mixed signs, negative lower bounds, positive and negative upper bounds, a coefficient that cancels to a tiny number, columns that are only in the base or only in the row, the cancelled column with both bounds / one / none, huge and tiny multipliers, subnormal products, overflow. Is `gap` really not below `c − below` and `above − c`? Is the price's sign right for `xl > 0` and for `xu < 0` (the code charges nothing there: is nothing owed)? Is the right-hand side's accumulation (`addProduct(price, 1)`) sound?
- **Do the theorems say what the code needs?** Read `S1` to `S8` and `A1`, `A5`, `A7`. Anything the code relies on that none covers?
- **The refusals** (`nil`): which healthy inputs are refused? The exact model says only those with a free column where something is rounded. Is that so in the code (e.g. the cancelled column with a lower bound alone and a residue below 0: when can `partner`'s multiplier produce that)? The owner's rule is that a defense must not refuse a healthy case where a weaker result would do: is there a weaker valid result available for a free column?
- **The merge**: order, a column in both that sums to exactly 0, a base with a 0 coefficient, the entry looked up in `lp.aT`, the side chosen consistently with `partner`.
- **The row's claim "removed exactly"** and the slack identity `A5_slack` to 1e-9: is the test's tolerance honest given the prices?
- The tests: which mutants survive (stored upward where downward is needed and the reverse, `gap` replaced by 0, a price dropped, `max(0, −xl)` replaced by `−xl` or `abs(xl)`, the residue's price dropped, the both-bounds branch removed, the right-hand side to nearest, the exact-zero column kept as a term)? Check the unit arithmetic (u = 2⁻⁵⁶) of the comments in exact fractions.

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about 10 minutes. Return the report as your final message.
