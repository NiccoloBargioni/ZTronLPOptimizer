# Brief: repairs in the dual proofs, group TRE-02 (the tolerance of a row that is a sum of rows)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief.

- PKG = `/private/tmp/claude-501/s/149215044765/scratchpad/lanes/t2/pkg` (a fresh copy: the
  first build is a full one), S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre2`.
- Read: `R/SPECIFICATION-v0.2.md` §13.17 item 79 (all of it); the reports
  `R/verification/implementation/handoff/review-tre-02/step<k>-report.md` (5, 3, 7, 2
  first); `R/verification/lean/DualProofs.lean` and its report
  `R/verification/implementation/handoff/redgreen-tre-02/lean/REPORT.md`; the author's
  report `handoff/redgreen-tre-02/authors/report-tre02.md` (finding 1 and the open
  choices); design §8.9; how `LinearPropagator` gives a MATRIX row its room (the
  propagator's allowances: `accepted`, `setBounds`, the 3r·Σ|a·b| term) in
  `Sources/ZTronLPCore/Model/Propagation.swift`.
- Test files to bring in (target `ZTronLPBranchAndBoundTests`; step 5's may belong to
  `ZTronLPCoreTests`: read their imports): the seven
  `review-tre-02/tests/ReviewTRE02Step<k>Tests.swift`. Already in PKG:
  `DualProofFindingTests.swift` (the author's four). Expected red before you: step 1: 3,
  2: 2, 3: 2, 4: 3, 5: 4, 6: 3, 7: 6.
- Whole targets before and after: `--filter ZTronLPBranchAndBoundTests` and `--filter
  ZTronLPCoreTests`.
- Your files: `Sources/ZTronLPBranchAndBound/DualProofPool.swift`,
  `Sources/ZTronLPCore/Model/Propagation.swift` (only `tightenExtra` and what it calls;
  the behaviour of matrix rows must not move by one bit: pin it before you start), the
  targets' `Constants.swift`. **Not yours** (another agent repairs them now):
  `TreeSearch.swift`, `BranchAndBound.swift`, `NodeLPStrategy.swift`, `SearchTree.swift`.
  If a repair needs a line there (a caller that must hand over the multipliers, say),
  write that change as a unified diff in `S/authors/needed-in-search.diff`, build your part
  so that it works without it where it can, and say so first in the report. New finding
  tests go into `Tests/ZTronLPBranchAndBoundTests/DualProofRepairFindingTests.swift`.

## The findings (item 79 (a)); kits `REP-79a-i`, `REP-79a-ii`, `REP-79a-iii`, `REP-79a-iv`

A pooled row is `(Aᵀy)·x ≥ ρ`; the rows are valid, but what is propagated from them is
stricter than what the package admits a point with. Its honest tolerance is Σ|y_i| times
the rows'.
- **(i) critical by the review's scale, rare.** `tightenExtra` allows at most 1e-7 however
  large the terms: an exactly feasible integer point with values near 7e6 misses
  `1552x − 9312z ≥ 0` (multiplier 1/3) by 4.8e-7 and its box is answered `false`; a matrix
  row gets 3r·Σ|a·b| on top, an extra row does not (step 5, F1).
- **(ii) high.** The room τ·Σ|a| of continuous columns is missing: a matrix row passed as an
  extra row closes a box that `propagate` keeps (step 5, F2).
- **(iii) high.** `cleaned`'s relaxation 1e-9·(1 + |constant|) does not cover the rounding of
  the coefficients where large terms cancel: a whole-number point that satisfies every row
  misses the cleaned row by 4.9e-7 at values of 1e10 (step 3).
- **(iv) in a whole search** (step 7; the author's finding 1): on models built at the edge
  of the tolerance a search with `dualProofs` loses a point that is feasible within the
  tolerance only (−24.7 without the option, −23.6 with it): the pooled row needs Σ|y_i|·τ,
  and a pooled row does not keep its multipliers (in `fromRay`, or a new field: Σ|y_i| is
  one number per row).
Repairs the reviews saw, none built: 3r·Σ|a·b| and τ·Σ|a| over continuous terms in the
slack; the constant lowered by 2^-52·Σ|p_j|·max(|l_j|, |u_j|); Σ|y_i|·τ carried with the
row. **Each of these is a claim: prove in Lean what the slack must cover** (a point that
satisfies every row of the LP within τ satisfies the aggregated row within Σ|y_i|·τ, in
exact arithmetic; the rounding terms are floating-point and are argued in a comment with
the measured worst case, not in Lean) **before the code.** A looser row is still valid;
say what the looser slack costs (rows that no longer close a node, on the reviews' 300
mixed models and the author's 100 integer models).

Not to repair, leave red (medium and low; say so): item 79 (c) (healthy rows refused by
`cleaned` on unbounded continuous columns; `InteriorPoint` reports no ray), (f), the
theorem names in comments except in functions you edit (there make them true).
