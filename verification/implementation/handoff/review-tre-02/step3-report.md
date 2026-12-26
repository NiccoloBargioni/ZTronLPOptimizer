# Review of TRE-02.3 (`DualProofRow.cleaned`), this step alone
Reviewer model: claude-opus-5-6.

Test file: `tree/Tests/ZTronLPBranchAndBoundTests/ReviewTRE02Step3Tests.swift`, 11 tests: 2 red (findings), 9 green
(confirmations), 1.9 s in debug; output `review.log`. All names it uses exist in kit TRE-02.8. One finding test reads
`verification/lean/DualProofs.lean`; the frozen tree had no such file, I copied `authors/DualProofs.lean` there.
The step's own 11 tests stay green (`review-final.log`).

## Findings

### F1. The relaxation does not cover the rounding of the coefficients (critical by the letter of the brief for the row, no search seen to lose anything: I grade it **high**)
`DualProofPool.swift:108-111` ("pays for the roundings of the sums that made it"), `Constants.swift:66-72` ("far above one
rounding of each"), code line 158. Test: `theCleanedRowKeepsAnExactlyFeasiblePointOfLargeValues`. RAN.
- One rounding of p_j moves the row by up to 1.1e-16·|p_j x_j|. The constant does not bound that: where large terms cancel it
  is 0 and the relaxation is 1e-9.
- The model: `A − 8S − w·z ≥ 0`, `9S − 5B ≥ 0`, whole data, all columns integer and bounded. The dual simplex's own ray of
  the node z = 1 is (0.25, 2/9). The point satisfies every row exactly (`IncumbentRule.admits` with feasibility 0). It misses
  the cleaned row by **4.92e-7** at B = 1e10 and **4.93e-6** at B = 1e11. The slack `tightenExtra` gives the row is 1e-7.
- With random multipliers on two equations: first misses over 1e-7 at values of 1e4 with coefficients to 1e6 (563 of 1,983 rows,
  worst 1.2e-6), at 1e6 with coefficients to 1e3 (4 of 2,000), at 1e8 with coefficients to 10 (5 of 2,000).
- The package admits points of this size on purpose: `IncumbentRule.roundoff` adds 2.2e-12 of Σ|a x|. Nothing in the row does.
- **What it does to a search** (RAN with the sources of kit TRE-02.8 put in the tree for the probe, then taken out):
  `tightenExtra` sums upward, which hides most of it. Of 26,766 rows of engine rays at values of 2e10 to 8e10, 1,777 miss an
  exactly feasible point by more than the slack; 149 answer `false` on the box that holds that point alone.
  4,560 whole searches on 152 models chosen because they have such a row, Σ|a x| below 4e11, optimum by enumeration:
  **0 wrong**, with `dualProofs` or without. So: a pooled row can close a node with a feasible point; I did not
  produce a search that loses its optimum by it.
- A trap for whoever repeats this: above Σ|a x| = 4.5e11 searches with and without `dualProofs` differ (4 of 1,800). That is the
  allowance of the incumbent rule exceeding 1 (1.41 and 1.44 there): both report infeasible points. By enumeration the plain search is the
  wrong one in 3 of the 4. Not this group's.
- Smallest repair (not built): lower the constant also by 2⁻⁵²·Σ|p_j|·max(|l_j|, |u_j|) over the kept terms with finite bounds.
  `aRelaxationByTheTermsOwnRoundingWouldKeepThePoint` computes it: the point is kept at B = 1e7, 1e10, 1e11, at a cost of at most
  1e-4 in the constant. A kept term on a column without that bound has no finite allowance; then the sentence should say so.

### F2. Four theorem names in the comments do not exist, and a fifth is another theorem (**medium**: false sentences)
Test: `theTheoremsTheCommentsOfCleanedNameExist`. RAN.
| Written | Where | In `DualProofs.lean` |
|---|---|---|
| `R4_clean` | DualProofPool.swift:98 | `R4a_drop` |
| `R4b` for the missing bound | :99 (and `R4b_missing_bound`, DualProofTests.swift:408) | `R4d_missing_bound`; `R4b_relaxation` is the relaxation |
| `R4f_relax` | :109, Constants.swift:70 | `R4b_relaxation`; `R4f_raise_*` is raising a coefficient |
| `R4d_cutoff_bounds_fail` | :121 | `R4e_cutoff_bound_breaks_enumeration` |
| `R4h_cleaned_may_not_close` | :124 (and DualProofTests.swift:437) | `R4g_cleaned_row_may_not_close` |
The statements themselves are proved; only the names are wrong. The later kits repeat them (`TreeSearch.swift` of kit 8:
`R4d_cutoff_bounds_fail`, `R4h_cleaned_may_not_close`; by grep also `R3_with_cuts`, `R2b_valid_row_closes`, `R5_tighten`,
`R5c_one_missing_bound`, which belong to the reviews of those steps). Repair: the names of the right column.

### F3. The step's tests let the wrong column's bound through (**medium**; closed by my green test)
RAN. Every row of the step's tests has column t at place t, so `globalUpper[t]` in place of `globalUpper[columns[t]]` passes all four
tests; on a real ray it drops a term at another column's bound, an invalid row. By the letter of the brief this is a high
(a test green with the thing broken); the code is right and `theBoundReadIsTheColumnsOwnAndTheEndTheSignsOwn` kills it.

## Known refusal (noise on a column without an upper bound): the smallest valid alternative
No constant makes the row without the term valid (`R4d_missing_bound`), and keeping or raising the term leaves a row whose largest
activity is infinite, which closes nothing. What works needs **no change of `cleaned`**: hand it bounds the rows imply without a cutoff,
which its comment already admits ("tightened ones that were derived without the cutoff"). RAN, on a mixed family of mine (60 models, 18
columns, continuous ones in [0, ∞)): 68 checked rays, 41 refused at the problem's bounds (noise at most 2.9e-16 of the largest); with the bounds of
one `LinearPropagator(lp).propagate` on the untouched problem **41 of 41 kept, 41 of 41 still close their node**, the worst miss at the
planted point is −2.7e-9 (holds). Cost: one root propagation per search. In step 6: `keepProof` passes those bounds in place of `lp.xl`, `lp.xu`; not
the tree's global bounds once an incumbent exists. A column the rows do not bound stays refused. Test:
`boundsImpliedWithoutACutoffKeepTheRowsTheProblemsOwnRefuse`. Not run on the 491 rays of the review of step 6.

## Found sound
- **End and sign:** all four cases by hand, also with both ends on one side of zero; 2,000 random rows by enumeration (4,000 dropped terms worth
  up to 80 each, 0 points lost; the other end loses more than 1,000). A missing bound at the end read gives `nil`, at the other end is not read.
- **Whose bounds:** the comment says what the caller owes, correctly. `usesCutoff` passes through; no code sets it to true up to kit 8 (read).
- **Limits:** 1e-12 is relative to the largest (scales 1e-14 to 1e14); support and span after the drop. Terms between 1e-12 and 1e-8 of the
  largest refuse the row though a finite bound would let them go: as the row words it; 0 of 905 rays met it.
- **The absolute 1 in 1e-9·(1 + |c|):** harmless on engine rays. In 20 unit changes (rows 1e±6, columns 1e-6 to 1e3) their largest
  coefficient is 3 to 6 and x ≤ 0.5 becomes at most 0.5000004 (columns times 1e6: 0.50018).
- **Dropped terms' rounding:** lowered by `Cut.loweredBound`, to the bit, over 500 random terms up to 9.
- **A row without a term** gives `nil`, also for 0 ≥ 1; the root LP is infeasible then, so nothing is lost.
- **"A cleaned row may no longer close its node":** nothing in kits 3 to 8 assumes it (read: `keepProof`, `addProof`, `propagateNode`).
- **Constants:** five, each once in `Constants.swift`, named and used (read). Integer strengthening: not asked, not done.

## Mutants (17 variants behind one switch, in one build)
| Mutant | Step's 4 tests | Mine |
|---|---|---|
| other end; missing bound read as 0; term dropped with no move | killed | killed |
| relaxation added, left out, or without the 1 | killed | killed |
| span before the drop | killed | killed |
| support before the drop; `>` for `>=` at the floor; missing column skipped | killed | - |
| **bound of the place, not of the column** | **survives** | killed |
| **absolute 1e-12** | **survives** | killed |
| **`usesCutoff` set to false**, `lastActive` set to 0 | **survive** | killed |
| relaxation of the constant before the drop | survives | killed |
| plain subtraction for `loweredBound` (within the relaxation, harmless) | survives | killed |

The 17th variant is the unmutated code, the control.

## On the author's first finding (rows admitted within a tolerance)
Not taken further: the searches above have optima that are exactly feasible and none was lost. Whether an optimum
feasible only within the tolerance can be lost in a whole search I did not run.

## Not checked
Cut rows in the problem; several workers; release build; models of the corpus; `InteriorPoint`; rows whose limits come from n above 300;
whether the later kits' tests kill the surviving mutants; the 163 rays of the review of step 6 themselves.

## State of the tree
`Constants.swift`, `DualProofPool.swift`, `NodeLPStrategy.swift` restored, `cmp` equal to `scratch/`. `SearchTree.swift`, `TreeSearch.swift` and Core's
`Propagation.swift`, replaced for the search probe, are back and equal to `base/`. The probe is out of the tree
(`probe-source.txt`, logs `probe*.log`; the source holds the last probe only), the switch is `mutate.py`. Added to the tree: the test file and `verification/lean/DualProofs.lean`.
