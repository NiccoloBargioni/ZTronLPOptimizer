#!/usr/bin/env python3
"""make_review.py <k>: the frozen files, the diff and the brief of the review of step CUT-20.<k>
(k = 6: the closing review of the whole group, from the files before CUT-20.1 to those after
CUT-20.6), under review/20.<k>/ (review/group/ for k = 6). The files are the step's own cut
(kit/steps), which is what the step applies to the checkout byte for byte."""
import os, shutil, subprocess, sys

S = '/private/tmp/claude-501/s/600476338267/scratchpad'
R = '/Users/admin/Documents/ZTronLPOptimizer'
k = int(sys.argv[1])
group = k == 6
D = f'{S}/review/' + ('group' if group else f'20.{k}')

ROWS = {
    1: "`relaxed(_ row: SubstitutedRow) -> RelaxedRow` (§6.10 step 2): continuous terms with c′ ≥ 0 are dropped; the others form s with weights −c′; integer terms and b′ are unchanged. Done when: `nonnegativeContinuousTermsAreDropped` (filter `MIRCutTests`): `2x̄ + 3t₁ − 4t₂ ≤ 5` keeps `2x̄` and the weight 4 on t₂; at 1,000 random nonnegative points the relaxed row holds wherever the row does.",
    2: "`mirRow(_ r: RelaxedRow, delta:) -> MIRRow?` (step 3): β = b′/δ, f its fraction, `nil` unless 0.05 ≤ f ≤ 0.95; integer coefficient `⌊ā⌋ + max(0, f_j − f)/(1 − f)`; each s-term gets `−weight/(δ·(1 − f))`; right-hand side ⌊β⌋. Done when: `theFormulaMatchesTheWorkedExample`: `1.9x̄₁ + 2.25x̄₂ − s ≤ 3.75` with δ = 1 gives `1.6x̄₁ + 2x̄₂ − 4s ≤ 3` to 1e-12; b′ = 3.99 gives `nil`.",
    3: "`divisors(_ r:at:) -> [Double]`: the distinct `abs(a′_j)` (equal to 1e-9 relative) of integer terms whose x̄* is strictly between 0 and its upper bound, largest x̄* first, at most 6. Done when: `theDivisorListIsBoundedAndOrdered`: 9 distinct eligible coefficients give the 6 with the largest x̄*; a term at a bound contributes none; equal coefficients appear once.",
    4: "`bestMIRRow(_ r:at:) -> (row: MIRRow, delta: Double)?`: the efficacy (violation over norm, in the substituted space) for each divisor, then for the best one divided by 2, 4 and 8; the highest positive efficacy wins, ties to the larger δ. Done when: `halvingIsTried`: on a hand-built row where only δ/2 gives a violated cut, that cut is returned; a row with no violated cut returns `nil`.",
    5: "Complementation pass (step 4): each integer term strictly between its bounds, in column order, is substituted the other way, and the change is kept when the efficacy of `bestMIRRow` rises by more than 1e-9. Done when: `complementingNeverLowersTheEfficacy` on 200 random rows (debug 50); on a hand-built row, flipping one named column raises the efficacy and is kept.",
    6: "`mirCut(base:x:lp:vubs:) -> Cut?`: steps 1–5 end to end, substitutions undone onto structural columns, `Cut(…atMost:family: .mir)`. `CutFamily.mir`; `Cuts.mir = false`; `clean` relaxes a `.mir` cut as it does a `.gomory` one. Done when: `theCutIsEquallyViolatedInBothSpaces` (1e-9, 100 random rows); `theFixedChargeRowGivesItsCover`: `x₁ + x₂ + x₃ ≥ 5` with `x_i ≤ 2y_i` at y* = 5/6 gives `y₁ + y₂ + y₃ ≥ 3`.",
}

BUILT = {
    1: """- `struct RelaxedRow` (integer terms as the substituted row has them, `slackTerms` with `column`, `weight = −c′`, `kind`, and `rhs`) and `MIRCuts.relaxed`. A term stays when "not `c′ ≥ 0`": so a NaN coefficient stays as a NaN weight (the later rounding gives no row for it), and ±0 is dropped. Nothing is computed.
- Tests under `// MARK: CUT-20.1`: the row's test (the 1,000 points are multiples of 1/8 so that every sum is exact, and the test also counts points of the relaxed row alone) and `whatTheRelaxationKeeps`.""",
    2: """- `struct MIRRow`: the relaxed row's terms one for one, `integerTerms[p].coefficient = G_p`, `slackTerms[q].weight = ω_q` (the row holds `−ω·t`), `rhs = ⌊β⌋`. A coefficient of 0 stays a term.
- `MIRCuts.mirRow`. **Not the formula to nearest: every number is rounded to the side on which the stored row is implied by the relaxed row** (`D5_stored_cut_implied` of the Lean file): β̂ = b′/δ upward, `k = ⌊β̂⌋`, `f = β̂ − k` upward; per term â = a′/δ downward, `n = ⌊â⌋`, `g = â − n` downward; `G = n` where `g ≤ f`, else `n + (g − f)/(1 − f)` with the difference downward, `1 − f` upward, the quotient downward, the sum downward; a weight is `(w/δ)/(1 − f)` with both quotients upward and `1 − f` downward; `rhs = k`. The window 0.05 ≤ f ≤ 0.95 is read on the computed f.
- New helper `MIRCuts.quotientDownward(_:_:)` (mirror of `Tableau.quotientUpward`, in `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`, which you should read with `sumUpward`), and two private signed variants.
- Registry entries `mirMinFraction`, `mirMaxFraction` in `Constants.swift`.
- Tests under `// MARK: CUT-20.2`: the row's test; exact dyadic rows; the window and the refusals; `theStoredRowIsNotStrongerThanTheFormula` (seven witnesses whose expected numbers were computed in exact fractions of the doubles: on each the formula to nearest is on the wrong side); a fraction that is no double; `quotientDownward` on 2,000 pairs.""",
    3: """- `struct MIRPoint` (`integer`: x̄* per integer term, `slack`: t* per slack term) and `MIRCuts.divisors(_:at:)`. Eligible: `0 < x̄* < upper` by exact comparisons of doubles (no tolerance; `upper = +∞` needs `x̄* > 0` alone; a NaN is not eligible), coefficient not 0 and finite. Order: x̄* descending, ties by position. Distinct: within `1e-9·max` of a divisor already taken, the first taken is the number returned. At most 6.
- Registry entries `mirMaxDivisors`, `mirDivisorTolerance`.
- Tests under `// MARK: CUT-20.3`.""",
    4: """- `MIRRow.violation(at:)` (`Σ G·x̄* − Σ ω·t* − rhs`) and `MIRRow.efficacy(at:)` (violation over `√(ΣG² + Σω²)`; `nil` where the norm is 0 or something is not finite), both to nearest: they choose among valid rows.
- `MIRCuts.bestMIRRow` (and `bestRounding`, the same with the efficacy). My readings, say if you read the row or §6.10 otherwise: (a) "the best one" of the list is the divisor whose row has the highest efficacy whatever its sign, among equal ones the larger δ; (b) its parts are `best/2`, `best/4`, `best/8` (each a division of the best divisor, not of each other's result), and a part replaces the holder only where strictly more efficacious; (c) the answer is returned only if its efficacy is above 0; (d) **where no divisor of the list gives a row, nothing is divided and the answer is `nil`**, though a part of a divisor could give a violated row (pinned by `whenNoDivisorGivesARowNothingIsHalved`).
- Registry entry `mirHalvings`.
- Tests under `// MARK: CUT-20.4`.""",
    5: """- `MIRCuts.complemented(_:term:at:)`: one integer term turned, `x̄ = R − x̄′` with R the term's `upper`: coefficient negated, `complemented` toggled, `rhs − a′·R` held with `Tableau.addProduct` and stored not below the exact value (the private `storedUpward` of CUT-19), the point's value `R − x̄*`. `nil` unless `0 ≤ upper < 2⁵³` (below 2⁵³ `upper` is the range `U − L` exactly; from there on it can be a double below the range, and x̄′ could be below 0: `K3_range_below_loses`).
- `MIRCuts.complementationPass(_:at:)`: terms in the row's order with `0 < x̄* < upper`; a change is kept when `bestRounding`'s efficacy rises by more than 1e-9 absolute over the one held (no rounding counts as 0); returns the row, the point and the best rounding after the pass.
- Registry entry `mirComplementationGain`.
- Tests under `// MARK: CUT-20.5`.""",
    6: """- `MIRCuts.point(of:x:lp:)`, `MIRCuts.cut(of:lp:)` (the way back) and `MIRCuts.mirCut(base:x:lp:vubs:integer:)`; `CutFamily.mir`, `Cuts.mir` (default `false`, a new initializer parameter after `knapsackCover`), `Cuts.none`, `Cuts.isOn`; `Cut.clean` part 3 as an exhaustive switch that relaxes `.gomory` and `.mir`; `CutPool.precedes` ranks `.mir` after `.knapsackCover`; `CutOptionsTests` in `BranchAndBoundTests.swift` adjusted (`Cuts.default.isOn(.mir)` is false).
- The way back: per integer term `±G` on its column and `G·L` / `G·U` to the side, with `L = ⌊xl⌋`, `U = ⌈xu⌉` read from `lp` again; per slack term `∓ω` on its column and `ω·xl` / `ω·xu` to the side, or for a variable upper bound `−ω·bound` on the binary. The side is summed with `Tableau.addProduct` and stored not below the exact value; a column reached by several terms gets its sum stored not above the exact value, which is the weak side only for a column that is at least 0 (so `nil` unless `lp.xl[column] ≥ 0`).
- `mirCut` returns the cut uncleaned, `efficacy` 0; `nil` where any step gives nothing.
- Tests under `// MARK: CUT-20.6`, among them validity by enumeration on small mixed models (`mirCutsHoldAtEveryPointOfSmallMixedModels`: 30 cuts on 34 models in a release build, the largest violation at a point of a model 8.9e-16).""",
}

ASK = {
    1: """- Is anything of validity lost or assumed (the sign test, NaN, ±0, infinite coefficients)? Is `R2_relax` the claim the code needs, and does the doc cite it truly?
- Does `RelaxedRow` carry what the later steps need (the kind of each slack term for the way back, the integer terms' `complemented` and `upper`)?
- The tests: which mutants survive (`>` for `>=`, the weight not negated, the order reversed, the kind lost, `rhs` changed)? Is the row's "1,000 random nonnegative points" honestly met by points on a grid of 1/8?""",
    2: """- **The directions.** For each of the roundings listed above: is the stored number on the side `D5_stored_cut_implied` needs (`b/δ ≤ k + f`; `n + g ≤ a/δ`, `0 ≤ g < 1`; `G′ ≤ G(n, g, f)`; `ω′ ≥ (w/δ)/(1 − f)`)? Check in exact fractions on inputs of your own, including: a′ below 0; a′/δ an integer after rounding but not exactly; â in (−1, 0) and tiny; β̂ below 0; f at the ends of the window; δ very small or very large (overflow, underflow, subnormals); `−0.0`. Could `g` come out ≥ 1 or below 0, `f` below the exact fraction, `n` not an integer?
- **`quotientDownward`**: never above the exact quotient for every x ≥ 0, y > 0 (subnormal quotients, underflow to 0, the `smallestCertifiedProduct` rule, infinite and NaN operands)? Compare with `Tableau.quotientUpward`.
- **Does D5 say what the code needs?** Read its statement and those of D1 to D4 and M3. Anything the code relies on that no theorem covers (e.g. that `k = ⌊β̂⌋` rather than ⌊b′/δ⌋ is still sound; that x̄ are integers ≥ 0 is the caller's promise)?
- **The window on the computed f**, and what is refused that the row's letter would accept (3.95). The refusals: are any of them healthy rows?
- **What is given away**: is the doc's sentence on it true?
- The tests: which mutants survive (one direction flipped: f downward, g upward, a quotient to nearest, `1 − f` on the wrong side; `>=` for `>` in `g > f`; the window's ends exclusive)?""",
    3: """- "Strictly between" by exact comparisons, with no tolerance: at a point from an LP solver a value of 1e-12 is noise; say what that costs (the row's letter is what is built).
- The order and its ties; the distinctness rule (relative to the larger, first taken wins, not transitive: is the doc's example right?); the cap.
- Infinite `upper`, NaN values, negative `upper`, coefficients 0 / infinite / NaN / subnormal: anything that crashes (the `sorted` comparator must be a strict weak order: is it, given the filter before it?) or returns a divisor that `mirRow` cannot take?
- The tests: which mutants survive (ascending order, the cap at 5 or 7, absolute tolerance, `<=` for `<` at either bound, the last of a group returned instead of the first, `abs` dropped)?""",
    4: """- The four readings (a) to (d) above: is each the row and §6.10? Which is questionable?
- Ties: is "the larger δ" what the code does in the list and among the parts? Can a NaN efficacy, an efficacy of −0.0, or an infinite one slip through?
- `efficacy`: the norm (overflow, underflow of squares: a row with coefficients near 1e-170 has a norm of 0 and is refused; is that a healthy row lost?), the sign, the point's counts (preconditions: could a healthy caller trip one?).
- `first.delta / part`: exact but for underflow, as the doc says?
- The tests: do they pin each rule (a mutant that halves the wrong divisor, compounds the halvings, takes `>=` among the parts, returns a non-positive efficacy, skips the tie rule of the list)? Check the arithmetic of the comments of `halvingIsTried`, `theMostEfficaciousDivisorWins` and `amongEqualEfficaciesTheLargerDivisorWins` in exact fractions.""",
    5: """- **Validity of a turned row**: K1, K2, K3 against the code. Is `upper < 2⁵³` enough for `upper` to be the exact range, given how CUT-19 computes it (`U − L` to nearest from integer-valued doubles)? `upper` of 0; a term whose `upper` is finite but whose problem bounds have moved; the right-hand side's rounding direction.
- **The pass**: the order ("column order" = the order of `integerTerms`); eligibility read on the current row and point; the comparison `candidate > held + 1e-9` with `nil` as 0 (so a row with no violated rounding can gain one: intended); termination and cost; can the efficacy returned be lower than `bestMIRRow`'s on the input (the row's property)?
- Is the result consistent: the row, the point and the rounding belong together; a term turned twice cannot happen?
- The tests: is `complementingNeverLowersTheEfficacy` able to fail (a pass that keeps every change, one that keeps changes that lower the efficacy, one that compares with `>=`, one that forgets to move the point)? Check the hand-built row's arithmetic in exact fractions.""",
    6: """See "The closing review" below: this brief is the group's.""",
}

GROUP = """## The closing review

This is the closing review of the whole group (rows CUT-20.1 to CUT-20.6), by the profile the
specification names. The five step reviews are done (steps 1 to 5; step 6 has had no review
of its own: this is it). Their reports are in `@D@/step-reviews/` with what became of each of
their 23 findings (`SETTLED.md`: 16 settled by corrected sentences and new tests, 7 open with a
failing test each). The files in `after/` are the checkout after that settlement, so they hold
the corrected comments, the gap tests (`MIRCutTests+ReviewGaps.swift`, the sections "Review of
CUT-20.x") and the open findings (`MIRCutReviewFindingTests.swift`, the same sections; those
tests fail on purpose). Do not repeat a finding that is recorded there unless you disagree with
how it was settled or graded; say so then. The step briefs, with the readings I named to each
reviewer, are in `@D@/step-briefs/`.

What I want first, in this order:

1. **Validity end to end.** From a problem row to the `Cut`: is there a point of the problem
   (exact: rows and bounds satisfied exactly, integer columns at integers) that a cut of
   `mirCut` removes? Go through the chain `substituteContinuous` → `substituteIntegers` →
   `relaxed` → `complementationPass` (`complemented`, `bestRounding`, `mirRow`) → `cut(of:lp:)`
   and for each stored number name the side it is rounded to and the theorem that needs that
   side. Try to break it in exact fractions with inputs of your own (python3 with
   `fractions.Fraction`; a double's exact value is `Fraction(x)`): tiny and huge coefficients,
   negative right-hand sides, a binary reached by several variable upper bounds and by its own
   term, a complemented binary, columns with one bound, bounds that are not integers, `upper`
   near 2⁵³.
2. **The way back** (`cut(of:lp:)`): the signs of each of the five kinds of term, the side's
   products, the rule for a column reached by several terms (is "stored not above, valid
   because the column is at least 0" right in every case that can arise from the
   substitutions? can a column be reached by several terms without being a binary of a
   variable upper bound?), `Cut.init(atMost:)` on the result, a cut without a term.
3. **Points admitted with a tolerance.** `mirCut`'s doc says the cut is for exact points and
   quantifies what a tolerance does (`T1` to `T3`); it leaves the 1e-9 relaxation of
   `Cut.clean` as the only allowance. The review of step 1 found the same and that a dropped
   term multiplies the miss by its coefficient; it is open (medium), with the test
   `aPointAdmittedWithAToleranceIsNotCutOffByMoreThanThat`. Judge the grade against what the
   project does for its other cuts (the cover cuts keep a margin for the points its test
   oracle admits: `coverOracleFeasibility` in `Constants.swift`; the Gomory cuts: read
   `Cuts/GomoryCuts.swift` for what they allow), and say what the smallest sound repair
   would be that refuses no healthy row.
4. **The family.** `CutFamily.mir`, `Cuts.mir`, `Cuts.none`, `isOn`, `CutPool.precedes`,
   `Cut.clean`: anything that now behaves differently for a caller who does not set `mir`
   (source compatibility of `Cuts.init`, `Hashable`, `CaseIterable` consumers in `Sources/`
   and in the benchmark and script targets)? `Cuts.mir` is read by nothing until CUT-22: is
   that said where a user would look?
5. **The tests of step 6 and of the group.** Which mutants survive: a sign of one kind of term
   on the way back, the side's product for one kind, the binary's gain, `storedDownward`
   replaced by to-nearest, the lower-bound guard dropped, `mirCut` skipping the pass, the
   family left `.gomory`, `clean` not relaxing `.mir`? Is `theCutIsEquallyViolatedInBothSpaces`
   able to fail for each? Is `mirCutsHoldAtEveryPointOfSmallMixedModels` strong enough to be
   called a validity test (its models have no variable upper bound)?
6. **The docs** of every declaration of the group and the two file headers: sentences that are
   false or say more than the code does; references to Lean theorems that do not say what they
   are cited for (read the statements in `MIRRounding.lean`).
7. **The specification**: anything in §6.10 or in the rows that the code contradicts beyond the
   readings named in the step briefs (`@D@/step-briefs/`).
"""

before = f'{S}/kit/base' if (group or k == 1) else f'{S}/kit/steps/20.{k - 1}/final'
after = f'{S}/kit/steps/20.{k}/final'
shutil.rmtree(D, ignore_errors=True)
os.makedirs(f'{D}/scratch')
names = []
for root, _, files in os.walk(after):
    for f in files:
        rel = os.path.relpath(os.path.join(root, f), after)
        names.append(rel)
EXTRA = ['Tests/ZTronLPBranchAndBoundTests/MIRCutTests+ReviewGaps.swift', 'Tests/ZTronLPBranchAndBoundTests/MIRCutReviewFindingTests.swift']
if group:  # every file the group touched: the union over the steps, and the settlement's two test files
    names = sorted({os.path.relpath(os.path.join(r, f), f'{S}/kit/steps/20.{j}/final')
                    for j in range(1, 7) for r, _, fs in os.walk(f'{S}/kit/steps/20.{j}/final') for f in fs} | set(EXTRA))
    import json
    START = [json.loads(l) for l in open(f'{R}/verification/implementation/STEPS.jsonl') if '"CUT-20.1", "event": "start"' in l][-1]['snapshot']
    os.makedirs(f'{D}/step-reviews'); os.makedirs(f'{D}/step-briefs')
    for j in range(1, 6):
        shutil.copyfile(f'{R}/verification/implementation/handoff/review-cut20.{j}/report.md', f'{D}/step-reviews/20.{j}-report.md')
        shutil.copyfile(f'{R}/verification/implementation/handoff/review-cut20.{j}/BRIEF.md', f'{D}/step-briefs/20.{j}-BRIEF.md')
    shutil.copyfile(f'{R}/verification/implementation/handoff/review-cut20/SETTLED-steps.md', f'{D}/step-reviews/SETTLED.md')
diff = ''
for rel in sorted(names):
    src_after = f'{R}/{rel}' if group else f'{after}/{rel}'   # the group: the checkout, after the settlement
    src_before = f'{before}/{rel}' if os.path.exists(f'{before}/{rel}') else f'{S}/kit/base/{rel}'
    if group and rel in EXTRA:  # the two test files of the settlement, as they were before CUT-20.1
        src_before = f'{D}/scratch/before-{os.path.basename(rel)}'
        open(src_before, 'w').write(subprocess.run(['git', '-C', R, 'show', f'{START}:{rel}'], capture_output=True, text=True, check=True).stdout)
    for src, side in ((src_before, 'before'), (src_after, 'after')):
        os.makedirs(os.path.dirname(f'{D}/{side}/{rel}'), exist_ok=True)
        shutil.copyfile(src, f'{D}/{side}/{rel}')
    out = subprocess.run(['diff', '-u', '--label', f'a/{rel}', '--label', f'b/{rel}', f'{D}/before/{rel}', f'{D}/after/{rel}'],
                         capture_output=True, text=True).stdout
    diff += out
with open(f'{D}/' + ('group.diff' if group else 'step.diff'), 'w') as f: f.write(diff)
for lean in ('MIRRounding.lean', 'MIRSubstitution.lean'):
    shutil.copyfile(f'{R}/verification/lean/{lean}', f'{D}/{lean}')

title = 'Closing review of group CUT-20: the MIR formula, the divisor, complementation, the cut' if group else f'Review of step CUT-20.{k}'
rows = '\n'.join(f'- **CUT-20.{j}**: {ROWS[j]}' for j in range(1, 7)) if group else f'**CUT-20.{k}**: {ROWS[k]}'
built = '\n\n'.join(f'**CUT-20.{j}**\n{BUILT[j]}' for j in range(1, 7)) if group else BUILT[k]
ask = GROUP.replace('@D@', D) if group else ASK[k]
brief = f"""# {title}

You are the code reviewer that the specification names for this {'group' if group else 'step'}: one read, read-only on
the project. The package is a Swift LP/MIP solver, `{R}`. Group CUT-20 of
`SPECIFICATION-v0.2.md` builds the mixed-integer rounding (MIR) cut of one base inequality,
§6.10 steps 2 to 5, on top of group CUT-19 (the base inequality of a row and its bound
substitution: `MIRBase`, `ContinuousSubstitution`, `SubstitutedRow` in the same file). Nothing
is called from the search yet (the aggregation of rows is CUT-21, the separator CUT-22).

## The row{'s' if group else ''}

{rows}

Design: §6.10 of the specification, lines 1831 to 1872 of `{R}/SPECIFICATION-v0.2.md` (read
it). A substituted row is `Σ a′_j·x̄_j + Σ c′_j·t_j ≤ b′` with every x̄ an integer ≥ 0 and
every t ≥ 0 at the points of the problem.

## Where things are

- **The diff**: `{D}/{'group' if group else 'step'}.diff` ({'the whole group' if group else 'this step alone'}).
- **The files after the {'group' if group else 'step'}**: `{D}/after/` (frozen copies, same relative paths), and before
  it in `{D}/before/`. Read these, not the project checkout, which moves on.{'' if group else f" What is under review: the block `// MARK: - CUT-20.{k}` of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, what the diff changes elsewhere, and the section `// MARK: CUT-20.{k}` of `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`."}
- **The proofs** the code cites: `{D}/MIRRounding.lean` (Lean 4, core only, compiled clean by
  me with no `sorry` and the three standard axioms: sections R relaxation, M the rounding, D
  the divisor and directed rounding, K complementation, U the way back, T tolerances) and
  `{D}/MIRSubstitution.lean` (CUT-19). Read the statements you rely on; do not recompile.
- The rest of the project is there to read (never to write): `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`
  (`sumUpward`, `quotientUpward`, `addProduct`, `renormalized`), `Cut.swift`, `Cuts.swift`,
  `CutPool.swift`, `Sources/ZTronLPBranchAndBound/Constants.swift`, and
  `verification/implementation/NOTES.md` from line 7029 (what CUT-19 hands over).
- **Do not build or run Swift.** Argue from the code; for arithmetic use `python3 -I` with
  `fractions.Fraction` (`Fraction(x)` is the exact value of the double x; `math.nextafter`).
  Write scratch files only under `{D}/scratch/`.

## What was built (the claims to check)

{built}

## What I want from you

{ask}

Rank the findings by what can happen to a user of the finished cuts: **critical** (a wrong
answer: a cut that removes a point of the problem); **high** (a crash, a hang, a healthy row
refused where the specification wants it used); **medium**; **low**. For each: the file and
line, a concrete input (the smallest you can construct, in doubles where rounding matters) with
the expected and the actual result, and why. A test that cannot fail for the defect it names,
and a sentence of a doc comment that is false, are findings too. Do not propose style changes.
Then say what you checked and found sound (so that I know what the silence covers), and what
you did not check. Budget: about {'20' if group else '10'} minutes. Return the report as your final message.
"""
with open(f'{D}/BRIEF.md', 'w') as f: f.write(brief)
print(D, len(diff.splitlines()), 'diff lines;', sorted(names))
