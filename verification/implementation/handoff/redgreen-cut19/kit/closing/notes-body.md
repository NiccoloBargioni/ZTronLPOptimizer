Written on 2026-12-18. Proof: `verification/lean/MIRSubstitution.lean` (42 theorems: sections B,
V, C, I, S, O written before the code, section W before the repair of the closing review's
finding 1; compiled clean with the 4.36.0 binary). Logs, mutant tables and the kit of the run:
`handoff/redgreen-cut19/` (its `README.md` first). Reports: `handoff/review-cut19.1/` to
`review-cut19.5/` (one Opus 5.5 · high review a step) and `handoff/review-cut19/` (the closing
review of the group, Fable 5.2 · xhigh, with the repair's brief, report and diff). Nothing of
the group is called from the search.

**What CUT-20 is handed**

- **The chain.** `MIRCuts.mirBases(row:lp:)` → `[MIRBase]` (the upper side first, then the
  negated lower side); `MIRCuts.variableUpperBounds(of:)` once a problem;
  `MIRCuts.substituteContinuous(_:x:lp:vubs:integer:)` → `ContinuousSubstitution?`;
  `MIRCuts.substituteIntegers(_:x:lp:)` → `SubstitutedRow?`. `nil` and an empty list mean "no
  row", never an error. All in `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`.
- **`SubstitutedRow`**: `integerTerms` (`column`, `coefficient` a′, `complemented`, `upper`) in
  ascending column order, `continuousTerms` (`column`, `coefficient` c′, `kind`: `.lowerBound`,
  `.upperBound`, `.variableUpperBound(binary:bound:)`) in the order of the base, `rhs` b′.
- **The row stored is implied by the base, in doubles** (since the repair of the closing
  review's finding 1; `W5_stored_row_implied`, `W6_complement_after`): `rhs` is not below the
  exact side, the coefficient of a binary that gained from a variable upper bound is not above
  the exact sum, every other coefficient is the base's or its negation, exactly. It holds
  wherever the binaries that gained are at least 0. The sums are held to second order
  (`Tableau.addProduct`), so what is given away is nothing where the exact number is a double
  and nothing rounded on the way, less than one unit in the last place where it is not, and
  less than twice the sum's `error` and two units where an addition into the low part rounded
  (measured on rows whose products of size 1e12 to 9e15 cancel: 192 of 200 sides and 193 of
  200 coefficients exact, the others within 4.4e-16 and 8.9e-16). **CUT-20.6 owes the
  substitution no relaxation of its own**; what review CUT-19.5 handed on ("the rounding is of
  the size of the summands") is no longer so, and its two tests are replaced.
- **A variable upper bound holds at exact points only** (review CUT-19.4, finding 2; not
  touched by the repair). At a point admitted with a tolerance τ on the bound's row, x is above
  `u·y` by up to τ over the size of the column's coefficient there, and the distance
  `t = u·y − x` is below 0 by as much: 0.001 for a row missed by 1e-9 with a coefficient of
  1e-6. The cut's term `−s/(δ·(1 − f))` carries that into the cut, and the table does not hold
  that coefficient (open, below). (`atAPointAdmittedWithAToleranceTheDistanceIsBelowZero`.)
- **Integer bounds are rounded outward**: `L = ⌊xl⌋`, `U = ⌈xu⌉`, `x̄ = x − L` or `U − x`. On
  integer bounds this is §6.10 as written. It is not in row CUT-19.6; the reasons are `I3` to
  `I6` of the Lean file (x̄ stays an integer, and stays ≥ 0 at an integer point admitted within
  a tolerance below 1). **To undo a term**: `x = L + x̄` or `x = U − x̄` with the same floor and
  ceiling of `lp.xl[j]`, `lp.xu[j]`, not the bounds themselves; the term does not hold L or U
  (open, below). Nearness is measured from L and U too.
- **`upper` has three edges.** `+∞` for an integer column with one bound (measured from that
  bound wherever the point is; only a free one gives `nil`), and where `U − L` overflows; below
  the range by a rounding from 2⁵³ on (open, below); below 0 where the bounds cross by 1 or
  more. "x̄* strictly between its bounds" (row CUT-20.3) has no upper side at `+∞`, and such a
  term cannot be flipped the other way (row CUT-20.5).
- **A base can be without a term** (`0 ≤ rhs`, from a row without an entry), and a substituted
  row without an integer term: no divisor comes of it.
- **A binary can come out without a term.** The binary of a variable upper bound that is used
  is an integer column of the row whether the base held it or not; where the coefficient
  stored for it is exactly 0 it is left out.
- **The variable upper bound is rounded upward** (`Tableau.quotientUpward`), so `x ≤ u·y` stays
  a bound; one bound a column, the row of lowest index (the row's text; open, below).
- **`integer:` flags** of `substituteContinuous` (default `lp.integerMask()`) must agree with
  the mask the bounds were read with, and a column flagged integer is taken as one; nothing
  checks either (`aBinaryFlaggedContinuousComesOutTwice`,
  `aContinuousColumnFlaggedAsAnIntegerIsTakenAsOne`).
- **Every function but `mirBases` stops on a scaled copy** (`precondition(lp.scaling == nil)`).
  `mirBases` does not (open, below): hand it the problem itself.
- **A side of −0.0 comes back as +0.0**, and a side that would step above the largest double
  gives `nil`.
- **New constant**: `BranchAndBoundConstants.mirVubTightness` = 1e-6, the absolute distance
  from `u·y` within which a variable bound is "tight at x*" (`MIRCuts.vubTightness`). It is in
  `Sources/ZTronLPBranchAndBound/Constants.swift`, which the group's *Files* line did not name
  (the line is amended).
- **§6.10's last paragraph names `mixedOptimum`** where `worstCutViolation` is the function
  meant (the closing review, finding 8). Not edited.

**The oracle** (`IntegerEnumeration.mixedOptimum`, `worstCutViolation`, in
`Sources/ZTronLPTestSupport/Enumeration.swift`; the LP solver is a closure, the tests pass
`Simplex(.dual, presolve: false)`)

- Both answer `nil` for a refusal (an integer column without a bound, a box above `limit`, an
  LP status that is neither optimal nor infeasible) **and** for a model without a feasible
  assignment. A test of validity that reads `nil` as "valid" passes on a refusal (open, below).
- `worstCutViolation` is `+∞` where a minimum is unbounded.
- **It can report a violation too small** when the cut's coefficients are at or below about
  1e-7 on wide columns: the simplex stops within its own tolerance, by up to 2.95e-05 measured
  (84 of 3,000 random LPs with coefficients 1e-9 to 1e-7 and ranges up to 1e5; 0 of 3,000 with
  coefficients of size 1). A validity test of CUT-20 on such a cut can pass on an invalid cut
  (open, below).
- Row CUT-19.1 asks for 1e-7 against `BranchAndBound().solve`; the search's own gap is 1e-4.
  The test passes at 1e-7 on its 30 models (release) and 10 (debug): measured, not promised.

**Open, each with a test that fails on purpose** (`MIRCutReviewFindingTests`, 12 tests, 15
issues; none critical or high; they wait for the owner or the sweep)

- Review CUT-19.1, 1 (medium): `mixedOptimum` has one `nil` for a refusal and for a model
  without a point. `theMixedOptimumTellsARefusalFromAModelWithoutAPoint`.
- Review CUT-19.1, 2 b (low): from 2²³ on, an integer up to 1.86e-9 outside a bound is listed;
  the doc says 1e-9. On the strict side. `theToleranceOfAnIntegerBoundIsTheStatedOneAtEveryMagnitude`.
- Review CUT-19.2, 1 (medium): the worst violation can be below the exact one (above).
  `theWorstViolationIsNotBelowTheExactOne`.
- Review CUT-19.2, 2 (medium): `worstCutViolation` has one `nil` for a refusal and for a model
  without a feasible assignment; the reviewer's other answer is −∞.
  `theWorstViolationTellsAModelWithoutAPointFromARefusal`.
- Review CUT-19.3, 1 (the reviewer medium, the session low): `mirBases` does not stop on a
  scaled copy; every way from a base to a row passes a function that does.
  `theBasesOfAScaledProblemAreRefused`.
- Review CUT-19.3, 6 (low): no `assert` of the form of what `mirBases` returns.
  `aTransposeOutOfOrderStopsADebugBuild` (debug builds only).
- Review CUT-19.4, 7 (low, the owner's choice): one variable bound a column, the lowest row,
  where §6.10 wants the one that is tight at the point. HiGHS keeps several a column and takes
  the one nearest to the point (`HighsImplications.cpp`, read on 2026-12-18).
  `theBoundAPointIsTightOnIsToBeHad`.
- Review CUT-19.5, 7 (low): a base column outside the problem is not refused where the point
  and the flags are longer than the problem. `aBaseColumnOutsideTheProblemStopsTheProcess`.
- The closing review, 2 (medium): an integer term does not hold the bound it is measured from;
  (b) `upper` is `U − L` to nearest and can be below the range from 2⁵³ on.
  `anIntegerTermCarriesTheBoundItIsMeasuredFrom`, `theUpperOfAnIntegerTermIsNotBelowTheRange`.
- The closing review, 3 (low, the owner's choice): outward rounding reads a bound of
  2.9999999999 as 2, where the propagator, presolve rule 6 and the oracle read 3; the reviewer
  measured an efficacy of 0.139 against 0.530 on its row. HiGHS takes integer bounds as
  integral. `aBoundAHairOutsideAnIntegerIsThatInteger`.
- The closing review, 7 (low): a variable upper bound comes without the row it was read from
  and without the column's coefficient there. `aVariableUpperBoundCarriesItsRowAndItsCoefficient`.

**Choices of mine beyond the rows' letter, for the owner** (§13.17 item 49)

- Integer bounds rounded outward; the one-bound integer column; a tie between the two bounds
  shifts, as §6.10 and against row CUT-19.6's letter; nearness from L and U. A switch for the
  first can be built on the owner's word.
- The variable upper bound rounded upward; a row with an infinite or NaN entry gives no base;
  the extra parameter `integer:`; the type `ContinuousSubstitution` between the two
  substitutions; the tightness of a variable bound absolute, 1e-6 (HiGHS compares distances
  with its feasibility tolerance as the band of a tie; it has no absolute tightness).
- `S3_slack_kept` is proved with the merge of a binary's terms taken as given, and `I4` under
  the hypothesis that the point is within less than 1 of the bound.
- Every step was closed with `done --no-build`; the strict build was run at the group's end
  and again after the repair, in a scratch copy with the group's six files identical to the
  checkout's.
- The repair of finding 1 changed `MIRCuts.swift` after the snapshots of steps 5 and 6 were
  taken; the journal's review line of CUT-19.6 is where it is recorded.

**Costs.** The six steps: 371 s of the journal's clock. Agents: 1,259,493 tokens and 55.3
minutes in ten runs (the proof 100,676 and 3.2; five step reviews 518,712 and 16.7; the
closing review 288,610 and 19.5; the HiGHS source 44,521 and 0.5; section W 83,500 and 1.3; the
repair 223,474 and 14.1).
