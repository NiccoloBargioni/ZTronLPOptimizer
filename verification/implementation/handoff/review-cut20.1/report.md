<!-- Review of step CUT-20.1 by an Opus 5.5 · high sub-agent, 2026-12-18 (100,663 tokens, 12 tool uses, 3.0 min). The reviewer's final message, saved by the session; the reviewer read frozen copies of the step's files and wrote nothing in the project. -->

Review of CUT-20.1 (`MIRCuts.relaxed`, `RelaxedRow`, tests under `// MARK: CUT-20.1`)

I found nothing critical or high. On exact points of the problem the code is valid, and every mutant the brief names is killed. I found 4 findings, the most severe medium.

FINDINGS

1. MEDIUM: the relaxation is the first step that drops a term because t ≥ 0. At a point admitted with a tolerance on a simple bound, the dropped term's shortfall is multiplied by c′. Nothing records this.
   - File: after/Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift, the `relaxed` doc ("Validity", about line 578) and the `RelaxedRow` doc ("every t_k is at least 0").
   - The doc is correct where t ≥ 0 holds exactly. But review CUT-19.4 finding 2 is open only for variable upper bounds. The same mechanism applies to `.lowerBound` and `.upperBound` terms that this step drops. If c′ ≥ 0 and t = −E, the relaxed row is missed by c′·E more than the row itself.
   - T2_tolerance in MIRRounding.lean covers this only if its τ is read as the miss of the relaxed row (that is, it includes Σ_dropped c′·E). Neither T2 nor any doc says that.
   - Concrete case (exact, checked with Fraction in scratch/grid.py): base `x̄ + 1e9·x_c ≤ 0.5`, x̄ an integer in [0,1], x_c continuous with xl = 0, so it gets kind `.lowerBound` and c′ = 1e9, which is dropped.
     - Relaxed row: `x̄ ≤ 0.5`. The CUT-20.2 row with δ = 1, f = 0.5 then gives the cut `x̄ ≤ 0`.
     - Point x̄ = 1, x_c = −1e-9 (inside a 1e-9 bound tolerance): the base holds (1 − 1 = 0 ≤ 0.5). The relaxed row fails, and the cut is violated by 1.
   - Expected: either a doc or test stating this, or a bound on it. Actual: nothing.
   - Same class as the open VUB finding, now reaching simple bounds.

2. LOW: two doc sentences are false for a NaN weight, which `relaxed` produces on purpose.
   - `RelaxedRow` doc (about line 551): "Every weight is above 0, so `s` is at least 0 there."
   - `SlackTerm.weight` doc (about line 559): "`−c′`, above 0."
   - Input: a continuous term with coefficient `.nan`. Weight is NaN, and `NaN > 0` is false, so s is not "at least 0".
   - Side effect: `RelaxedRow ==` is not reflexive for such a row. The test already works around this with `isNaN`.

3. LOW: the doc states as fact something that unbuilt code is not required to do.
   - The `relaxed` doc (about line 585) and the test doc of `whatTheRelaxationKeeps` say a NaN weight "stops the rounding (`mirRow` gives no row for it)".
   - `mirRow` does not exist yet (no hit under Sources).
   - Row CUT-20.2 (SPECIFICATION-v0.2.md:5022) only requires `nil` unless 0.05 ≤ f ≤ 0.95. If CUT-20.2 is built to its row, a NaN weight gives an `MIRRow` whose s coefficient is NaN (−NaN/(δ(1−f))).
   - Nothing tests this, and no CUT-20.2 row or test inherits the obligation.
   - Not reachable from CUT-19's chain: c′ is ±a of a finite base coefficient, and a non-finite base entry makes `substituteContinuous` return nil. That is why it is low.

4. LOW: one test sentence is false, and one mutant survives.
   - The doc of `whatTheRelaxationKeeps` says the term 1e-300 is "the smallest one above 0" and that a negative coefficient "stays, however small". 1e-300 is a normal double; the smallest positive double is about 4.9e-324. Only −1e-300 is tested.
   - Surviving mutant: `where !(term.coefficient >= -1e-310)`. It drops negative coefficients in (−1e-310, 0), for example −5e-324, and passes both tests.
   - Dropping a term with c′ < 0 makes the relaxed row stronger than the row (invalid, though only by |c′|·t here).
   - Expected: a subnormal negative such as `-Double.leastNonzeroMagnitude` is kept. Actual: not pinned by any test.

CHECKED AND SOUND

- **Sign test and validity.**
  - Keeping a term iff "not c′ ≥ 0" keeps c′ < 0 and NaN. +0 and −0 are dropped (`-0.0 >= 0` is true).
  - c′ = +∞ is dropped and c′ = −∞ becomes weight +∞. Neither is reachable from CUT-19.
  - The weight is the exact negation, so the stored relaxed row is exactly the rational relaxation of the stored row. No rounding happens.
- **The proofs cited.**
  - R2_relax states exactly what the code needs. Its conclusion is `I − Σ_N (−c)·t ≤ b` together with s ≥ 0, which M1 needs as hw. The only unstated step, that the row's interleaved terms are I + ΣP + ΣN, is commutativity.
  - R1_drop, R3_example and R4_not_conversely are cited truly.
  - The cited path verification/lean/MIRRounding.lean exists, and its first 200 lines (sections up to R) are identical to the copy in the brief.
- **What later steps get from `RelaxedRow`.**
  - Integer terms are passed through whole (column, a′, `complemented`, `upper`).
  - Slack terms keep column and kind. The VUB kind carries binary and bound, which the way back (U2) needs. Simple-bound values must be re-read from `lp` (unrounded for continuous columns), which matches how CUT-19 measured them.
  - Order is kept. Dropped terms need nothing on the way back (their cut coefficient is 0, and the VUB binary's gain is already inside a′).
  - Steps 3 and 4 need x̄* and t*, which are not carried, so those functions will have to take x and lp. This is not a defect.
  - Caveat for CUT-20.5: `upper` is U − L rounded to nearest, so it must not be used as the range in the rhs shift b′ − a′·R (K3). Recompute from `lp` with directed rounding. NOTES already lists this as open.
- **Mutants the brief named**, all killed:
  - `>` for `>=`: the 0 and −0 terms would be kept.
  - Weight not negated: caught by weights 4, 0.5 and 2.
  - Order reversed: caught by the [1, 5, 6] list.
  - Kind lost or constant: caught by `.upperBound` and the VUB kind.
  - `rhs` changed: caught in both tests.
  - Integer terms altered: caught by ==.
  - `c < 0` instead of `!(c >= 0)`: caught by the NaN case.
  - "Nothing dropped": caught by the equality checks and by `relaxedOnly`.
  - `abs(c)` as the weight is an equivalent mutant on the kept terms.
- **The 1,000 points.**
  - x̄ ∈ {0..4}, t₁, t₂ ∈ {0, 1/8, …, 2}; every sum is exact in doubles.
  - Over the 1,445 grid points: 983 satisfy the row (all of them also satisfy the relaxed row) and 326 satisfy only the relaxed row. That is 680 and 226 expected per 1,000 draws, consistent with the measured 667 and 227, so the thresholds 500 and 100 are safe.
  - The row's "random nonnegative points" is met fairly, though it is a bounded box, and 1,000 draws visit only about half the 1,445 points; enumerating them all would be complete.
  - The loop catches nothing the exact equality checks above it do not already catch.

NOT CHECKED

- I did not compile or run anything, by the rules.
- I did not recompile the Lean, and read only sections R, K and T plus the helpers R uses.
- I did not check how §6.7 cleaning or the cut pool treats a non-finite coefficient.
- I did not check what bound tolerance the project actually admits points with, so the 1e-9 in finding 1 is an assumed tolerance.

Scratch file: /private/tmp/claude-501/s/600476338267/scratchpad/review/20.1/scratch/grid.py
