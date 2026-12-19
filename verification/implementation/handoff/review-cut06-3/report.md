# Review of CUT-06.3 (`gomoryCut`, first half), Opus 5.5 · high, 2026-12-12

The reviewer's report as it came (151,188 tokens, 30 tool calls, 5.6 minutes; read-only on frozen copies). Its transcription of the substitution and the cut type is kept in `models/`.

CUT-06.3 review (read-only; I wrote only in work/)

VERDICT
The step does what its row asks. The textbook cut comes out right from both rows, it agrees with the Lean theorems, and I found no path by which this step on its own makes a cut invalid. The flag lookup is at the right index for structural and logical basic columns, `1 + constant` is right for every sign combination, and nothing in new/ calls `gomoryCut`. The weaknesses are two test gaps (a basic logical's row is never tested, and neither is the order of the two checks), a false reason given for the new refusal in the doc and in the row, and a closure shape that CUT-06.4 will have to change a little.

FINDINGS (most severe first)

1. Medium · test gap · new/GomoryCuts.swift:1537. No test has a row whose basic column is a logical. Two mutants therefore survive: one that skips the check for logicals (`row.basicColumn >= lp.n || flags[...]`), and one that looks a logical up by its row number `i` instead of `n + i`.
 Model to paste (reasoned by hand, not run):
 - `denseMIP(c: [1, 0], rows: [[1, 1], [2, 0]], rl: [-.infinity, -.infinity], ru: [10, 3], xu: [10, 10], integer: [0], sense: .maximize)`
 - `Basis(status: [.basic, .atLower, .basic, .atUpper], basic: [0, 2])`, point (1.5, 0), the row of column 2 (the logical of row 0).
 - The tableau row is s0 − x1 − 0.5·s1 = 0. Row 0 sits on the continuous x1, so flag[2] is false and the expected result is `.continuousBasicColumn`.
 - Under either mutant, `gomoryRow` succeeds and gives `4·x1 ≥ −2`: s0 is measured from its activity bound 0 with γ = 2, x1 gets γ = 2, s1 at upper 3 gets γ = 1, and x0 cancels exactly.
 - The same model with `integer: [0, 1]` gives the cut `−2·x0 ≥ −2` (x0 ≤ 1) from that row. That is the integer-logical case worked by hand: it is right and it cuts off x0 = 1.5.

2. Medium · test gap · line 1537 against 1538. Swapping the two checks (calling `gomoryRow` first, then the flag) survives. In every refused case of the test, `gomoryRow` itself succeeds.
 Model (reasoned): `textbookExample(ru: [2, 24])` with `flags = integerFlags(of:)` and `flags[0] = false`, row of x0.
 - Expected `.continuousBasicColumn`; the mutant gives `.fraction`, because β = 2 has no fraction.
 - The row and the Built text do say the flag comes first, and the doc says "before any work", so the swap changes the refusal returned and the cost.

3. Low · test gap · line 1538. Only `.fraction` is checked as passed on. `.mapError { _ in .fraction }` survives (reasoned). One more refused case with another reason (for example `.unbounded` or `.crossedBounds`) would close it.

4. Low · wording, in the doc and in the row · lines 1520–1523 and the row text. "gomoryRow assumes an integer basic column and cannot see the flag of a column that is not among its terms" is false.
 - The basic column is in the row: its own entry is in `structural` or `logical`. `shifted` reads its flag like any other: `takesNoPart` needs it, and otherwise the column is a continuous term or is eliminated. `gomoryRow`'s guarantee does not depend on it.
 - Example (reasoned): x continuous in [0, 10] and basic, y integer at lower 0, row x + y = 2.5. `gomoryRow` gives 2·t_x ≥ 1, i.e. x ≥ 0.5, which is valid at y = 0, 1, 2.
 - The real reason to refuse is that the cut is never violated at x*: the basic column's own term γ_B·t_B* is at least 1 when it is measured from a bound. So the refusal is about cost and separation, not validity.
 - Side effect: a free continuous basic column that another row could eliminate might have given a violated cut, and the refusal loses it. That follows from the specification's choice and is rare.

5. Low · shape for CUT-06.4 · lines 1538–1550.
 - The place is right, but the closure is a `Result.map`, which cannot fail. CUT-06.4's `.unbounded` and `.cleaned` refusals need `.flatMap`.
 - `bounds` is not resolved in `gomoryCut`. It goes in as nil and `gomoryRow` builds it internally without returning it. CUT-06.4 needs the structural bounds for the coefficient moves and for `Cut.clean`, so it must hoist `let bounds = bounds ?? GomoryCuts.bounds(of: lp)` and pass it on, or the bounds are built twice.
 - Both changes are a few lines, not a redesign.

6. Low · wording, line 1500 onward.
 - "before any work": when `integer` is nil, `integerFlags(of:)`, which costs O(n + m + nnz), is built before the check.
 - "Its columns are `Substitution.columns`, ascending": not quite. `Cut.init` drops those whose coefficient is 0. The doc says so further down, so the two sentences contradict each other.
 - There is no cost line: O(n) for the dense substitution, plus the cost of the flags and bounds when they are not handed in.
 - The doc does not tell a caller with many rows to hand in `bounds` and `integer` once. `gomoryRow`'s doc does.
 - `lp`, `basis` and `x` are undocumented, and the doc of `bounds` does not say what they must hold at.

7. Low · the code · lines 1536–1537 against "Precondition: as `gomoryRow`".
 - Flags of length n on a basic logical trap with a bare "Index out of range" instead of `shifted`'s message.
 - With `integer` handed in and a scaled `lp`, a false flag returns `.continuousBasicColumn` and never reaches the trap for a scaled problem. (Reasoned.)

8. Low · the code, existing `Cut` behaviour reached through this step (I ran these in my transcription).
 - When every column cancels, the result is a success with an empty cut and `lower = 1 + C`. In my hand-made case, C = 2 gives the cut 0 ≥ 3. A cut like that from a real row would prove integer infeasibility, and `Cut.clean` will just throw it away. That is safe but loses information, and the doc already defers it.
 - `setEfficacy` stores 0 for a cut with a NaN coefficient (the norm is NaN) and NaN for one with an infinite coefficient. Through `gomoryRow` this is reachable only by overflow, and `clean` rejects both.

ANSWERS

A. My exact fractions match the test and the Lean theorems.
- Model: rows −x0 + x1 ≤ 2 and 8x0 + 2x1 ≤ 17, x in [0, 10]², both logicals at upper. B⁻¹ has the rows (−1/5, 1/10) and (4/5, 1/10).
- Row of x0: t_x0 − 0.2·t0 + 0.1·t1 = 1.3. Row of x1: t_x1 + 0.8·t0 + 0.1·t1 = 3.3. In both f₀ = 3/10, γ = 2/7 on t0 (fraction 0.8 is above f₀) and 1/3 on t1; γ on the basic column is 0.
- Substituted with C = −4/7 − 17/3: −(50/21)·x0 − (20/21)·x1 ≥ −110/21. Violation at x* is 1 and efficacy 21/√2900.
- The Lean `tbA`, `tbRu`, `tbRho0`/`tbRho1`, `tbX`, the logicals at upper with `sgn` −1, `const` and the cut `1 + C` agree exactly: same matrix, bounds, logical sides and sign of the constant.
- Tolerances: in my double transcription (γ rounded upward) the coefficients are off by 4.4e-16 and 2.2e-16 and the right-hand side is exact. 1e-9 is loose but honest; this step adds no error at that scale.
- The dyadic cases (−2x0 − 2x1 ≥ −4 and −2x0 ≥ −4, with x1 cancelling exactly) are right by hand. Every claim of the row is asserted as worded.

B. The index is right: j for a structural column, n + i for a logical, matching `integerFlags`.
- `integerFlags` flags the logical of an integer row as integer, and the cut of such a row is right (finding 1).
- Flags of length n: a basic structural reaches `shifted`'s precondition; a basic logical traps on the array index (finding 7).
- The order (the flag first, so the continuous refusal wins) is what the Built text says, but no test holds it (finding 2).

C. `1 + C` is right for every combination: C = Σ σ·γ·b, with σ = −1 at upper, for structural and logical terms alike. This is F3a/F3b, and the code's `addToConstant` uses the same sign.
- `Cut.init` sorts, merges duplicates, drops an exact 0 (including −0) and keeps a NaN.
- A column with coefficient 0 and an error is collected and then dropped (ran). Nothing is lost for CUT-06.4: the information stays in `substitution`, which CUT-06.4 reads before `Cut.init`, at the place the comment marks.
- `x` has n entries (`shifted` checks it). Efficacy is 0 for an empty cut, 0 for a NaN coefficient and NaN for an infinite one (ran).

D. Flags are resolved once and handed on. Bounds go in as nil and `gomoryRow` builds them once. Nothing is built twice in this step, but see finding 5 for CUT-06.4.
- The scaled-problem precondition is reached first only when `integer` is nil (finding 7).
- The flags depend on the matrix and the integer columns only, so they hold at any node. The logical bounds depend on the structural bounds through `bounds(of:lower:upper:)`, which the caller must build for a node; the default uses `lp.xl`/`lp.xu`.
- `shifted` assumes global bounds, while CUT-06.4's row allows node bounds with node-local cuts. That is worth reconciling at CUT-07.2.

E. The list of what is missing is complete and true: errors unused, `1 + C` to nearest, no relaxation, no cleaning, `minEfficacy` unread. It implies that `.unbounded` is not refused yet.
- No caller in new/; the only uses are in `CutTests.swift`.
- CUT-06.4 cannot refuse inside `.map`. It needs `.flatMap` and the bounds hoisted (finding 5); everything else its row asks fits at the comment.

F. Survivors: the logical index or skipping the check for logicals (finding 1, medium); the order of the checks (finding 2, medium); every refusal mapped to `.fraction` (finding 3, low); errors added to the coefficients, or `constantError` taken off, at about 1e-16 under the 1e-9 tolerance (equivalent in effect for now, since CUT-06.4 does that). The family mutant is killed (`cut.family == .gomory`).
- Ran: a transcription of `Substitution`, `Cut.init`/`violation`/`norm`/`setEfficacy` and the closure (work/t/lib.swift, work/t/main.swift): the textbook numbers, the cancelled column, the empty cut, and NaN/∞ efficacy.
- Reasoned only: every mutant through `gomoryRow`, because the full package cannot be built in this folder (it needs Atomics, Simplex and Numerics).

G. The Lean names exist and say what the doc says: `F3a_substitution_identity`, `F3b_cut_equivalent`, `F5_cut_coefficients`, `F5_cut_scaled`, and in the test comment `F5_*`. The false or over-strong sentences are in findings 4, 6 and 7. The `columns` doc and the test comments are right.

H. Cost: the dense `Substitution` (2·n doubles) and the O(n) scan in `columns`, per cut. `Tableau.row(ofBasicColumn:)` already loops over all n columns, so this adds nothing asymptotically. The `Substitution` type's doc states the O(n); `gomoryCut`'s doc has no cost line (finding 6). Nothing else found that can make the cut wrong or lose one, beyond findings 4 and 8.

NOT CHECKED
- I did not run `gomoryRow`/`shifted`/`Tableau` on the two new models; their results are worked by hand (settleSmallTerms may drop the γ = 0 terms, which changes nothing).
- I did not recompile the Lean.
- I did not check the 11 mutants or the gap tests in files I don't have.
- I did not look at the doubles of γ from CUT-05.12 beyond assuming they are rounded upward.
