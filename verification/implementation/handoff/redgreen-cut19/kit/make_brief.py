#!/usr/bin/env python3
"""Writes the reviewer's brief of step CUT-19.<k> to review/19.<k>/BRIEF.md (k = 6: the group's
closing review, review/group/BRIEF.md). Run with python3 -I make_brief.py <k>."""
import os, sys
S = os.path.dirname(os.path.abspath(__file__))
R = "/Users/admin/Documents/ZTronLPOptimizer"
k = int(sys.argv[1])

ROWS = {
    1: "`IntegerEnumeration.mixedOptimum(of:limit:lp:)`, `async rethrows`: an odometer over the integer columns (`nil` if one is unbounded or the box exceeds `limit`, default 20,000); the closure `lp` solves each assignment (`withColumnBounds`). Done when: `mixedOptimumAgreesWithBranchAndBound` (filter `MIRCutTests`): on 30 small mixed models (debug 10) its objective equals that of `BranchAndBound().solve` to 1e-7, or both find nothing.",
    2: "`IntegerEnumeration.worstCutViolation(columns:coefficients:atLeast:on:limit:lp:)`: per integer assignment, minimize `a·x` over the continuous columns (`withObjective`); the largest `atLeast − minimum` over feasible assignments, or `nil`. Done when: `aValidCutHasNoViolation`: for `x + t ≤ 2.5`, x integer in [0, 3], t in [0, 1], the cut `−x ≥ −2` gives at most 0 and `−x − t ≥ −2.4` gives 0.1 to 1e-9.",
    3: "`struct MIRBase` (`columns`, `coefficients`, `rhs`, read as Σ a_j·x_j ≤ rhs) and `mirBases(row:lp:) -> [MIRBase]`: the row with `ru` when it is finite, the negated row with `−rl` when it is finite. Done when: `aRangedRowGivesTwoBases`: `1 ≤ x + 2y ≤ 4` gives `x + 2y ≤ 4` and `−x − 2y ≤ −1`; a free row gives none; an equality gives two.",
    4: "`variableUpperBounds(of lp:) -> [Int32: (binary: Int32, bound: Double)]`: one scan of two-entry rows that read `x − u·y ≤ 0` on either side, x continuous, y binary, u > 0; the lowest such row of a column wins. Done when: `variableUpperBoundsAreFound`: `x − 5y ≤ 0` gives (y, 5); `−2x + 8y ≥ 0` gives (y, 4); `x − 5y ≤ 1` and a row on two continuous columns give none.",
    5: "`substituteContinuous`, per term a_j·x_j: a variable upper bound tight at x* (to 1e-6) gives `x = u·y − t` (y gains a_j·u, t gets −a_j); else the nearer simple bound, `x = xl + t` or `x = xu − t`, constant to `rhs`; `nil` if it is infinite. Done when: `continuousColumnsAreSubstituted`: one hand-built row per kind gives the stated coefficients and `rhs` to 1e-12; a free continuous column gives `nil`.",
    6: "`substituteIntegers`: `x = xl + x̄` when x* is nearer to `xl`, else `x = xu − x̄`. The result, `SubstitutedRow`, holds integer terms (column, a′, complemented, upper), continuous terms (column, c′, kind) and b′; `nil` on an infinite bound. Done when: `integerColumnsAreShiftedOrComplemented`: `3x + 2y ≤ 12.5`, x in [1, 4] at 3.6, y in [0, 5] at 0.2 gives `−3x̄ + 2ȳ ≤ 0.5`; `substitutionPreservesTheSlack` on 100 random rows to 1e-9.",
}

CLAIMS = {
    1: """1. The integer columns are listed in ascending order with the integers of `[xl − 1e-9, xu + 1e-9]` each (the rule of the older `box(of:)` in the same file); `nil` when an integer column has a bound that is infinite, NaN or beyond 2⁵³, when the product of the counts overflows, or when it is above `limit` (a product equal to `limit` is listed); an integer column with crossed bounds gives no assignment and no LP.
2. One LP per assignment, in odometer order (last integer column fastest): the model with each integer column fixed at its value and no integer column left (`relaxed()`), handed to the closure; nothing else is asked of the closure.
3. `.infeasible` skips the assignment; `.optimal` with a point of `lp.n` values is a candidate whose objective is `lp.objective(at:)` of the point (the solver's own figure is not read); any other status, an optimal answer without a point, or an objective that is not finite returns `nil` at once.
4. The best candidate is the largest for a maximization model and the smallest for a minimization model; the first listed wins a tie; `nil` when no assignment is feasible.
5. What the closure throws is rethrown at once.
6. The older functions of the file (`box`, `boxSize`, `feasiblePoints`, `optimum`) are untouched.""",
    2: """1. The cut `Σ coefficients[t]·x[columns[t]] ≥ atLeast` is read with repeated columns summed; a coefficient or `atLeast` that is infinite or a NaN gives `nil`.
2. The assignments and their LPs are those of `mixedOptimum`, with the objective replaced by the cut's `a` through `withObjective`: for a maximization model `−a` is handed over, which that model maximizes, so that `a·x` is minimized in both senses.
3. Per assignment: `.infeasible` counts for nothing; `.optimal` gives `atLeast − a·x` at the point returned (summed here, the solver's own figure not read); `.unbounded` returns `+∞` at once; anything else returns `nil` at once.
4. The answer is the largest of those, negative when every feasible assignment has slack, `nil` when no assignment is feasible or nothing could be listed.
5. `mixedOptimum` is unchanged by the step.""",
    3: """1. `mirBases(row:lp:)` reads the row through `lp.aT`: the stored entries that are not exactly 0, in ascending column order; an entry that is infinite or a NaN gives no base at all.
2. `ru` finite gives `Σ a_j·x_j ≤ ru`; `rl` finite gives `Σ (−a_j)·x_j ≤ −rl`; the upper side first; a NaN side is no side. Every number is exact (stored entries, negations).
3. A row without a nonzero entry gives its bases without a term (by the row's letter), which later steps must tolerate.
4. `MIRBase` promises strictly ascending columns and no zero coefficient; `isWellFormed` checks the first only.""",
    4: """1. A row is read when it has exactly two stored entries that are not 0, one on a continuous column x (not an integer column) and one on a binary y (an integer column whose bounds in `lp` are exactly 0 and 1), and either `ru == 0` with `a_x > 0`, `a_y < 0`, or `rl == 0` with `a_x < 0`, `a_y > 0`. Then `x ≤ u·y` with `u = |a_y| / |a_x|`.
2. The bound stored is that quotient rounded upward (`Tableau.quotientUpward`, in `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`, written for x ≥ 0, y > 0), so that it is never below the exact quotient of the two stored doubles; a quotient that is not finite gives no bound.
3. The row of lowest index that gives a bound for a column wins; the rows are scanned once in order.
4. Everything else gives no bound: a side that is not 0, the other sign patterns, two continuous columns, an integer x, an integer y that is not binary (including a binary fixed by its bounds), one or three entries, a NaN or infinite entry.
5. `precondition(lp.scaling == nil)`.""",
    5: """1. Per continuous term `a·x` of the base, in the base's order: if `vubs[column]` exists and `|u·y* − x*| ≤ 1e-6` (`MIRCuts.vubTightness`, from the new registry entry `BranchAndBoundConstants.mirVubTightness`), `x = u·y − t`: the binary gains `a·u`, the term is `(column, −a, .variableUpperBound(binary, u))`, `rhs` unchanged.
2. Otherwise the nearer simple bound: the lower one when it is finite and (`xu` is not finite or `x* − xl ≤ xu − x*`): `(column, a, .lowerBound)`, `rhs −= a·xl`; else the upper one when finite: `(column, −a, .upperBound)`, `rhs −= a·xu`; else `nil` (the whole row).
3. Integer columns of the base keep their terms. Per integer column the coefficient is its own first, then the gains in the base's order, summed to nearest; a sum that is exactly 0 is not stored; a sum or an `rhs` that is not finite gives `nil`. The integer columns come out strictly ascending.
4. `integer:` flags, when handed in, replace `lp.integerMask()`.
5. In exact arithmetic the row returned has the slack of the base at every point, and each `t ≥ 0` wherever the bound it is measured from holds. Products and sums are to nearest (no directed rounding here: §6.10 step 5 relaxes the cut's right-hand side later, CUT-20.6).""",
    6: """Step CUT-19.6 itself:
1. Per integer term `a·x` of the row, with `L = ⌊xl⌋`, `U = ⌈xu⌉` (rounded **outward** to integers; identity on integer bounds): complemented, `(column, −a, true, upper)`, `rhs −= a·U`, when `U` is finite and (`L` is not finite or `U − x* < x* − L`); otherwise shifted, `(column, a, false, upper)`, `rhs −= a·L`, when `L` is finite; otherwise `nil`. A tie goes to the shift. `upper = U − L`, or `+∞` when either is not finite.
2. So a column with one bound is measured from that bound wherever the point is, and only a free integer column disqualifies the row. This is my reading of the row's "`nil` on an infinite bound" by §6.10's sentence "A column with no finite bound on the side needed disqualifies the row"; say if you read it otherwise.
3. The outward rounding is not in the row. Its reasons are in the doc comment and in the Lean file (I3, I4, I5, I6). Judge it.
4. The continuous terms pass through unchanged.

The group as a whole (this is the closing review of CUT-19.1 to CUT-19.6):
5. The two oracle functions in the test support, the bases, the variable upper bounds and the two substitutions, as the per-step claims in the doc comments state them.""",
}

QUESTIONS = {
    1: """- **The list.** Can an assignment be missed or listed twice (the odometer, `advance`, a model with no integer column, an integer column listed twice in `lp.integerColumns`, a count of 1)? Is the tolerance rule of the values what the doc says (a value within 1e-9 outside a bound moves that bound)?
- **The statuses.** Is anything other than `.optimal` and `.infeasible` able to slip through as an optimum, or an infeasible answer able to hide an optimum? What does the function answer when the first assignment is unbounded, and is `nil` there defensible (the doc says it is a refusal that the function does not tell apart from "infeasible")?
- **The objective.** `lp.objective(at:)` for both senses and with a constant. A NaN.
- **`rethrows` and Swift 6 concurrency**: anything wrong with a non-`Sendable` closure here?
- **The row's test.** The search's default gap is 1e-4 relative; the test asserts 1e-7 and says in its comment that this was measured on its models, not promised. Is the comment true to what the test can show? Would the test fail if `mixedOptimum` returned a worse candidate (first instead of best), ignored the sense, or skipped the last assignment?""",
    2: """- **The sign.** `withObjective(_:constant:)` is in `Sources/ZTronLPCore/Model/CompiledLP.swift`; check that minimizing is what happens in both senses, and what a `−0.0` does.
- **Unbounded.** Is `+∞` right for `.unbounded`, and can an unbounded assignment be reported under another status by the simplex (then the answer is `nil`)? Is `nil` for a cut with a non-finite number defensible?
- **The number.** It is computed from the point the solver returned, so it carries the solver's tolerances; the doc says so. Is the doc's sentence about the direction of that error ("a little above the exact one") true in general?
- **Order of the early exits**: does a `+∞` or a `nil` depend on the order of the assignments in a way the doc does not say?
- **The tests**: would they fail if the flip for maximization were dropped, if `.unbounded` returned `nil`, if the largest were replaced by the last or the smallest, if repeated columns were not summed?""",
    3: """- Exactness and order of the terms; the upper side first; the handling of `−0.0`, NaN and infinite entries and sides; a row with no entry.
- Is "a row with an infinite or NaN entry gives no base" right, or should the row be read without that entry? (I say no base.)
- A base without a term (`0 ≤ rhs`): harmless for the next steps of §6.10, or a trap?
- `isWellFormed` does not check for zero coefficients although the type's doc promises none: say whether that matters.
- The tests: which mutants survive (the sides swapped, the negation of only the coefficients or only the side, zero entries kept)?""",
    4: """- **The reading.** Redo V1 and V2 for the four sign patterns and the two sides; is any valid bound refused that the row's sentence includes, or any bound read that does not hold? An equality row at 0.
- **Rounding.** Is `Tableau.quotientUpward(abs(a_y), abs(a_x))` never below the exact quotient for every pair of finite nonzero doubles (subnormals, overflow, underflow to 0)? Read its definition. The test with 0.7 / 0.1 claims the quotient to nearest is below the exact one: redo it in exact fractions.
- **"x continuous, y binary".** A continuous column with bounds, a negative lower bound, a fixed binary, an integer column that happens to have bounds [0, 1] but is not in `integerColumns`.
- **The loop over the two orders** and the `found[x.column] == nil` guard: can a later row overwrite an earlier one, or the second order undo the first?
- **Validity downstream**: the bound is used later as `x = u·y − t` with `t ≥ 0`. With u rounded upward, is `t ≥ 0` at every point of the problem, including points a solver admits with a row tolerance of about 1e-9? Say what margin, if any, that leaves to CUT-20.
- The tests: mutants that survive (nearest instead of upward, `<=` for `<`, the first row replaced by the last, the binary test dropped).""",
    5: """- **The identities.** Check each branch against C1 to C3 and S1 of the Lean file, in exact fractions on an example of your own.
- **The tightness test** `abs(u·y* − x*) ≤ 1e-6`: absolute, as the row says; a NaN in the point; a variable bound used when the column is at 0 with the binary at 0 (the simple lower bound would do too): is anything lost for validity either way?
- **The nearer bound**: ties, a point outside its bounds, one infinite bound, a NaN bound, a fixed column.
- **The merge of the integer terms**: the order (own first, then gains in the base's order), the sort's stability, a binary that the base does not hold, two columns through one binary, exact cancellation to 0, a sum that overflows.
- **Preconditions** (`lp.scaling == nil`, `isWellFormed`, counts): could a healthy caller trip one? A base column that is not a column of `lp`.
- **Rounding**: every product and sum is to nearest. For the cut that CUT-20 builds from this row, is anything here worse than "the base up to rounding", e.g. cancellation that loses all digits of `rhs`?
- **The constant**: is the registry entry `mirVubTightness` true to what the code does with it?
- The tests: mutants that survive (the tightness test dropped or made relative, `<=` for `<` in the nearer-bound rule, the gain's sign, `rhs` not updated for one kind, the zero sum kept).""",
    6: """- **Step 6.** The rule for complementing and its ties; `upper`; NaN bounds and points; the outward rounding (is `x̄` an integer ≥ 0 at every integer point the problem and a tolerance below 1 admit? is anything lost?); bounds beyond 2⁵³; crossed bounds; what `nil` covers.
- **The slack test** `substitutionPreservesTheSlack`: it recomputes `x̄` and `t` with the same floor and ceiling the code uses. Is it able to fail on a wrong substitution of each kind? Name the mutants that survive.
- **The group for CUT-20** (rows CUT-20.1 to CUT-20.6 in the specification): does `SubstitutedRow` carry what `relaxed`, `mirRow`, `divisors`, `bestMIRRow`, the complementation pass and `mirCut(base:x:lp:vubs:)` need (in particular: undoing the substitution onto structural columns, flipping one integer column the other way, `x̄*` strictly between 0 and `upper`)? Anything shaped so that CUT-20 must redo it?
- **Validity end to end**: from a problem row to the substituted row, is there any point of the problem (exact, or admitted by a solver with tolerances of about 1e-9 on rows and bounds and 1e-6 on integrality) at which the substituted row with `x̄, t ≥ 0` says something the problem row does not? Where rounding to nearest enters, say what the largest error is in terms of the data.
- **The two oracle functions** as the later groups will use them (§6.10's last paragraph): can they call an invalid cut valid?
- **The docs** of every declaration of the group and the header comments: sentences that are false or say more than the code does. The references to the Lean theorems: do the theorems say what the comments cite them for?
- **The specification**: anything in §6.10 or the rows CUT-19.1 to CUT-19.6 that the code contradicts, beyond the two departures I named (the outward rounding; one-bound integer columns)."""
}

FILES = {
    1: "`Sources/ZTronLPTestSupport/Enumeration.swift` (the part under `// MARK: Mixed models`, up to and including `mixedOptimum`) and the new `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`",
    2: "`Sources/ZTronLPTestSupport/Enumeration.swift` (`worstCutViolation`, the last function) and the section `CUT-19.2` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`",
    3: "the new `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift` (`MIRBase`, `MIRCuts.mirBases`) and the section `CUT-19.3` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`",
    4: "`Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift` (`MIRCuts.variableUpperBounds`) and the section `CUT-19.4` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`",
    5: "`Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift` (`ContinuousSubstitution`, `MIRCuts.vubTightness`, `MIRCuts.substituteContinuous`), `Sources/ZTronLPBranchAndBound/Constants.swift` (the entry `mirVubTightness`) and the section `CUT-19.5` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`",
    6: "`Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift` (`SubstitutedRow`, `MIRCuts.substituteIntegers`) and the section `CUT-19.6` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`; and, for the group, everything in the group's diff",
}

group = k == 6
D = os.path.join(S, "review", "group" if group else f"19.{k}")
diff = "group.diff" if group else "step.diff"
title = ("Closing review of group CUT-19: the base inequality and bound substitution of the MIR cuts"
         if group else f"Review of step CUT-19.{k}")
budget = "about 20 minutes" if group else "about 10 minutes"
brief = f"""# {title}

You are the code reviewer that the specification names for this {'group' if group else 'step'} (one read, read-only on the
project). The package is a Swift LP/MIP solver, `/Users/admin/Documents/ZTronLPOptimizer`. Group
CUT-19 of `SPECIFICATION-v0.2.md` starts the mixed-integer rounding cuts of §6.10: a test oracle
for small mixed models, the base inequalities of a problem row, the variable upper bounds, and
the bound substitution. No cut is built yet (that is CUT-20), and nothing is called from the
search.

## The row{'s' if group else ''}

{chr(10).join(f'- **CUT-19.{j}**: {ROWS[j]}' for j in range(1, 7)) if group else f'**CUT-19.{k}**: {ROWS[k]}'}

The group's note: the mixed oracle takes the LP solver as a closure, so `ZTronLPTestSupport`
imports nothing new; the tests pass `Simplex(.dual, presolve: false)`. Design: §6.10 of the
specification (read it; lines 1831 to 1872 of `SPECIFICATION-v0.2.md`).

## Where things are

- **The diff**: `{D}/{diff}` ({'from the snapshot before CUT-19.1 to the one after CUT-19.6' if group else 'the step alone, from its start snapshot to its end'}).
- **The files after the {'group' if group else 'step'}**: `{D}/after/` (frozen copies, same relative paths), and before it
  in `{D}/before/` where the file existed. Read these, not the project checkout, which moves on.
  What is under review: {FILES[k]}.
- **The proofs** the code cites: `{D}/MIRSubstitution.lean` (Lean 4, compiled clean by me:
  32 theorems, labels B, V, C, I, S, O). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): the specification, and for
  context `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` and `Cut.swift` (the
  house style of a separator and its doc comments), `Sources/ZTronLPCore/Model/CompiledLP.swift`.
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (and `struct`/`float.hex` for what a double is). Write scratch files only
  under `{D}/scratch/`.

## What was built (the claims to check)

{CLAIMS[k]}

## What I want from you

Find defects, ranked by what can happen to a user of the finished cuts (critical: a wrong answer,
e.g. an oracle that calls an invalid cut valid, or a substituted row that later yields a cut
which removes an integer-feasible point; high: a crash, a hang, a healthy row refused where the
specification wants it used; medium; low), with for each: the file and line, a concrete input (the
smallest you can construct, in doubles where rounding matters) with the expected and the actual
result, and how you established it (you cannot run the Swift; say "by reading" or show the Python).
In particular:

{QUESTIONS[k]}
- **The docs** of the changed declarations: sentences that are false or say more than the code does.
- **The tests**: for each claim above, is there a test that fails when the claim is broken? For
  every gap you claim, name the mutant that survives (the exact change to the source).

Redo the arithmetic you rely on; do not take my word for any of the claims. Budget: {budget}.
Return the report as your final message (plain text: findings numbered, most severe first, each
with its severity; then "checked and found sound"; then what you did not check). Do not write a
report file.
"""
os.makedirs(D, exist_ok=True)
open(os.path.join(D, "BRIEF.md"), "w").write(brief)
print(os.path.join(D, "BRIEF.md"), len(brief.split()), "words")
