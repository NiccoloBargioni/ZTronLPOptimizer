# The specification's text for the two repairs (SPECIFICATION-v0.2.md, 2026-12-12)

## §4.1, the paragraph added

**Revised 2026-12-12 (late), on the author's word** ("Yes, repair both first, then apply
step 6"; finding G2 of the closing review of group PRE-10 and the finding of step
PRE-11.2). Presolve's own claim of `unbounded` is checked like every other. The ray of the
column presolve recorded as improving forever (`Presolve.unboundedColumnRay()`: that column
and the columns presolve removed that move with it) is put to `rayCheck` on the problem as
given before an engine answers `unbounded` from the record. Where the ray passes, the
answer is `unbounded` as before, and the simplex returns that ray. Where it does not, the
record proves nothing: the problem as given is solved again without presolve, that run's
answer is the answer, and a warning says so. This holds for both engines at every place
they read the record: the model presolve solved alone, and the postsolved answer of the
reduced problem. The paragraph above (a withdrawn claim does not discard a proof that
presolve holds by itself) stands for a record whose ray passes the check. What this costs:
a second solve where the check refuses the ray; and the thin falls of finding F1 of STB-01
(a true ray whose fall is below τ for each unit of its largest entry), which presolve's
record answered `unbounded` since PRE-10.6, get the answer of the run without presolve
again, a withdrawn claim (§13.17 item 28).

## §7.2, rule P6 with its revision

**P6 — Free column singletons in equality rows** (continuous columns only). Column j in one
row i, rl = ru = b, and x_j free or with bounds that P1 shows the row implies ("implied
free"): the row defines x_j. Remove both; costs `c_k ← c_k − c_j·a_ik / a_ij` for the
other columns of the row; `c0 ← c0 + c_j·b / a_ij`. *Postsolve:*
`x_j = (b − Σ_{k≠j} a_ik·x_k) / a_ij`, basic; `y_i = c_j / a_ij`; logical nonbasic, fixed.

**Revised 2026-12-12, on the author's word** ("Yes, repair both first, then apply step 6";
the finding of step PRE-11.2). In doubles the update is `q = fl(c_j / a_ij)` once and, for
each other column k of the row, `fl(c_k − q·a_ik)`, one fused operation. Where the exact
cost is 0 (a column that pays for itself through the removed equation) the double is the
rounding of the quotient times the entry, of either sign, and a rule that reads the sign of
a cost (rule 4, P4, P5's "cost 0") reads that rounding as a cost: a problem that has an
optimum was recorded as improving forever (12 of 300 presolve runs on the 100 planted
problems of PRE-11). **A cost that the update leaves with `|cost| ≤ 2⁻⁵³·fl(|q·a_ik|)`, the
accounted rounding of the update, is written as 0.** Every cost that is 0 in exact
arithmetic is then written as 0; a cost that is kept has the sign of the exact cost; a cost
written as 0 is within `((1 + 2⁻⁵³)² + 1)·2⁻⁵³·|q·a_ik|` of the exact one (proof
`verification/lean/FreeColumnSingletonCost.lean`; exact arithmetic before it on 200,000
double cases, 0 failures). The choice has a switch, `Presolve.Options.zeroCost`:
`.withinAccountedRounding` (the default, the rule above) and `.withinRoundingFloor`, which
adds `CompiledLP.roundingFloorUnits` units in the last place of the larger of `|c_k|` and
`|q·a_ik|` to the threshold, for a cost whose own data were rounded (§13.17 item 28). The
postsolve does not change: the dual of the row is `q`, and the reduced cost of column k on
the problem as given is then the rounding that was written as 0. Presolve's claim that a
column improves forever is, besides, checked on the problem as given before an engine
answers `unbounded` from it (§4.1, revised the same day).

## §13.17, item 28

28. **How presolve's "unbounded" is checked, and when a cost it computed is 0 (§4.1, §7.2
    P6; the finding of step PRE-11.2 and finding G2 of the closing review of PRE-10, Dec 12,
    2026).** Decided by the author the same day, asked whether the ray check and the
    rounding-cost repair should be built before step PRE-11.6, in these words: "Yes, repair
    both first, then apply step 6". Built: (1) a cost that rule P6 computes and that is
    within the accounted rounding of its own update is written as 0, with a switch
    (`Presolve.Options.zeroCost`) whose other case adds a floor of
    `CompiledLP.roundingFloorUnits` units in the last place; (2) both engines put presolve's
    ray to `rayCheck` on the problem as given before they answer `unbounded` from its
    record, and solve again without presolve where the check refuses it. These choices may
    be a problem in three ways, each held by tests. (a) The check refuses true rays whose
    fall is thin (finding F1 of STB-01, open): such a problem, which presolve's record
    answered `unbounded` since PRE-10.6, gets the answer of the run without presolve again,
    a withdrawn claim. Not built: an objective test for presolve's ray that measures the
    fall against its own terms and not against 1, which would keep those answers; it can be
    a switch. (b) A cost written as 0 need not be 0 in exact arithmetic: a problem whose
    data, read as exact numbers, fall by a cost of the size of that rounding along a
    column with no bound is unbounded in exact arithmetic and is answered as having an
    optimum; an engine without presolve says the same within its dual tolerance. (c) The
    default case of the switch leaves the costs whose own data were rounded (the generator
    of the planted problems computed the compensation in another order on some seeds);
    there the presolve still records a column as improving forever, and the ray check is
    what stops the wrong answer. The floor catches them and is not the default.
