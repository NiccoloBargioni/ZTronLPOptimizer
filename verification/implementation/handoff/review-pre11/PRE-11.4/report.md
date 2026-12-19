# Review of step PRE-11.4 (Opus 5.5 at high effort, 2026-12-12)

The reviewer's final message, saved by the session as it came. Brief: `../brief.md`.

**PRE-11.4 review: 0 critical, 0 high, 1 medium, 1 low. The step can stand as it is.** The dual it writes is right, and the row's test holds the row's claim. The medium finding is a hand-on for PRE-11.5: the basis expansion with duals does not read the new dual. It should be fixed before rule P6 joins `.all` in PRE-11.6.

## Findings

**1. Medium: `expandBasis(_:duals:)` (and the form that also takes `primal:`) never writes the dual of a row that P6 removed.**
- **Where:** `Presolve.swift`, `expandedBasis(_:duals:primal:)`. It builds its own copy of the duals, described as "rebuilt step by step as `expandDual` does", but `writeFreeSingletonDuals` is private to `expandDual` and is not called there. The `.freeColumnSingleton` arm of that function leaves the entry at 0.
- **What follows:** a singleton row undone in the basis walk reads a reduced cost without y_i. It then decides a status that contradicts the duals `expandDual` returns. Two comments become false: "rebuilt step by step as `expandDual` does" and "The row's dual, from the vector `expandDual` builds: the same bits".
- **Smallest example:**
  - Columns z in [0, 5] and t free, with costs 1 and 3.
  - Rows: r0 says z ≥ 5; r1 says z + t = 4.
  - Rules: singleton rows and P6.
  - The reduction leaves z alone, fixed at 5, with cost −2.
- **Measured:**
  - `expandDual([])` gives y = (0, 3) and d_z = −2. So z should rest on its upper bound and r0 should not bind.
  - `expandBasis(Basis(status: [.fixed], basic: []), duals: [])` gives z `.basic` and r0's logical `.atLower`. That is a basic column with reduced cost −2 under the duals returned beside it.
- **Why medium and not high:** P6 is reached only with `rules` given explicitly until PRE-11.6, and the basis is a warm-start hint. Row PRE-11.5 names only the statuses, so this could be missed there.
- **Test:** `findings/FreeSingletonDualBasisFindingTests.swift`. It is red on the code: `z: .basic` and `logical of r0: .atLower`, logged in `findings/run-code.log`.

**2. Low (wording): a rounding bound in the rule file's header is too small by up to a factor of 2.**
- **Where:** the header of `PresolveRules+FreeColumnSingletons.swift`. It says "In doubles the singleton's reduced cost c_j − a·fl(c_j/a) is … at most 2⁻⁵³·|c_j|".
- **Why it is wrong:** that holds for the exact expression. As computed in doubles (`reducedCosts(forDuals:)`, `singletonClaim`), the product rounds too, and the value can reach 2⁻⁵²·|c_j|.
- **Measured:** with c = 0.5142922361015265 and a = 0.5124309363887909, d_j = −1.11e-16 against the stated bound 5.71e-17 (1.94 times it).
- **Test:** `findings/FreeSingletonDualRoundingWordingTests.swift`, red (`findings/run-code-rounding.log`).

## Gaps in the tests

I found none in this step's code. Each of four mutants is killed by the existing suite; each run is logged in `mutants/run-M*.log`.
- **M1** (`mutants/M1-dual-written-in-the-walk.diff`): writes the dual at the step's place in the walk instead of before it. Killed by `aSingletonRowReadsTheDualOfARemovedEquation` and by the row's test `theFreeSingletonDualZeroesItsReducedCost`.
- **M2** (`mutants/M2-forcing-reads-without-p6.diff`): the forcing row reads the duals without P6's. Killed by `theFreeSingletonDualZeroesItsReducedCost`, which reaches the case through its default-rules run. So the author's "forcing row after a firing: no test" is covered in effect.
- **M3** (`mutants/M3-original-cost.diff`): uses `original.c[column]` instead of the step's cost. Killed with 26 issues, 24 of them on the 100 instances, so instances where an earlier firing changed the cost do occur.
- **M4** (`mutants/M4-ray-gets-the-dual.diff`): a dual ray also gets c_j/a. Killed only by the hand test `aFreeSingletonGivesItsRowTheDualThatPaysItsCost`.

I also wrote `mutants/FreeSingletonDualGapTests.swift`, a hand-solved forcing-row-after-firing case (y = (−1, 6, 0), optimality violation 0). It is green on the code (`mutants/run-code.log`) and red on M1 and M2. It is worth adding as a direct test.

## Confirmations

- **The dual and where it is written** (run):
  - The suite is green with 182 tests.
  - In finding 1's example, `expandDual` gives exactly y = (0, 3) and d_z = −2.
  - My forcing example confirms the claim that writing before the walk is needed for forcing rows as well as singleton rows.
- **The author's choice of cost** (run): using the working cost when the rule fired, not "the original cost" as the row says, is sound by measurement. M3 breaks the chain test and 24 instance checks. Section 7.2 itself says only `y_i = c_j / a_ij`, so the row's word "original" should be amended. The other reading is wrong whenever an earlier firing changed the cost.
- **The proof** (run, plus reading): `FreeColumnSingletons.lean` compiles cleanly. Its two-firing theorem assumes the second singleton has no entry in the first row (`ajl = 0`), so a true chain is covered only by applying the one-firing theorems to the reduced problem in turn. That composition is sound because each dual depends on its step alone; read, not run.
- **Rays** (read, plus M4 run): giving the row 0 in a ray is right, because a free column's only entry must carry nothing.
- **Doubles** (read, not run):
  - The quotient is recomputed from the step's cost and entry, so it is the same double the reduction took, and finite by the reduction's guard.
  - NaN and infinite entries or costs are declined at the reduction. A stored zero or −0.0 is skipped.
  - `singletonClaim`'s threshold includes |a_ik·y_i|, so the mismatch between the fused cost update and the unfused postsolve sum stays below the threshold.
- **The "must keep" list in `notes.md`** (read): items 4 and 6 hold. The step says which costs each postsolve reads, and the `Step` switch in `expandDual` has the arm. No row or column bounds are touched.

## What I did not check

- Maximization models (I trusted that the working costs and `original.c` are both in minimization form).
- Interaction with P5 slack columns on the same row (P5 can widen an equation by zero width with `.fixedColumns` off, and P6 could then fire on that row).
- The interior-point and simplex callers end to end.
- Scaled models.
- One line on an earlier step: the doc comment on `Rules.freeColumnSingletons` in `Presolve.swift` still says "(reserved)".
