# Amendment of step STB-02.1, second part (2026-12-06): the limit on an answer that is kept.
# The owner's decision, put to them with the step ("Should an answer kept after a failed second
# run stay `.optimal` whatever the size of its violation, as §4.2 says now?"): "no, limit it,
# but document this choice as potentially problematic". What the limit is and how it is built
# are the orchestrator's (the recommendation the owner answered: a small multiple of the
# tolerances, the number from a measurement on supportcase35).
#
# 1. §4.2: the rule, the table with a column for a first answer that is not near, what a
#    failure made by the table claims, which violation remains, and a paragraph and a table
#    that say why the limit is a choice that can be wrong both ways, with the four measured
#    models (handoff/redgreen-stb02/stb02.1-limit-measurements.txt, stb02.1-supportcase35-miss.txt;
#    the exact statements in verification/lean/UnscaledResolve.lean, written by an Opus 5.5 ·
#    high agent and compiled by it and by the orchestrator before any test or code).
# 2. §4.9: the constant.
# 3. §13.17: item 12, the limit as an open question for the author.
# 4. Rows STB-02.1 (the function reads two flags; `isNear`) and STB-02.3 (its check could not
#    hold on `mixedRowLP`: the kept answer is 1 above the optimum; it now names a near miss and
#    a far one, both measured). The note of DEF-01 names the new labels.
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §4.2 -------------------------------------------------------------------------------------------
rep("""Rule: the second run repairs an answer that was already optimal within the scaled tolerances,
so it can replace that answer only by a better one.

| The second run ends | The strategy returns |
|---|---|
| `optimal`, and its unscaled violation is `nil` | the second answer |
| `optimal` with a violation, a limit, a numerical failure | the first answer, with the warning the engine already uses for an ill-conditioned optimum, naming the violation that remains |
| `infeasible` or `unbounded` with a verified certificate (§4.1) | that answer |
| `infeasible` or `unbounded` without one | the first answer, with a warning naming the unverified claim |

The violation that remains is the first answer's, measured on the problem as given: a second
run that stops or fails has no answer of its own to measure, and one that ends optimal with a
violation of its own is not the answer returned. The warning names it and says how the second
run ended; the warning of the last row names the claim and the same violation. A limit is an
iteration limit, a stop signal or a cutoff. Whichever answer is returned carries the
iteration and refactorization counts of both runs and the warnings of both engines, the first
run's first.

A kept answer is as good as the scaled run made it, and no better. On `supportcase35` it
misses a tolerance by 2.4e-7. On `mixedRowLP` (one row with the coefficients 1e-20 and 1) the
scaled run ends at the objective −10 with a reduced cost of the wrong sign by 1, where the
optimum is −11: a second run that fails there leaves `optimal`, −10, and the warning
(`whatIsKeptIsTheScaledAnswerHoweverFarFromTheOptimum`).
""", """Rule: the second run repairs an answer that was already optimal within the scaled tolerances,
so it can replace that answer only by a better one. And an answer that misses the problem as
given is returned as `optimal` only within a limit (the owner's decision of Dec 6, 2026): it
has to be *near*, which is to say that `Simplex.unscaledViolation` finds nothing at
`Simplex.nearMissFactor` = 10 times the feasibility tolerances (`Simplex.isNear`: an excess
within ten times its allowance is one within the allowance of ten times the tolerance,
`a3_near_iff_clean_scaled`).

| The second run ends | The strategy returns, the first answer near | The first answer not near |
|---|---|---|
| `optimal`, and its unscaled violation is `nil` | the second answer | the second answer |
| `optimal` with a violation | the first answer, with the warning the engine already uses for an ill-conditioned optimum, naming the violation that remains | the second answer if it is near, with that warning for its own violation; otherwise a numerical failure, "neither the scaled run nor the run without scaling ended in an answer that holds on the problem as given" |
| a limit, a numerical failure | the first answer, with the same warning | what the second run ended as, with a warning naming what the first answer missed by |
| `infeasible` or `unbounded` with a verified certificate (§4.1) | that answer | that answer |
| `infeasible` or `unbounded` without one | the first answer, with a warning naming the unverified claim | a numerical failure, the engine's own for a claim that nothing proves (§4.1), with a warning naming the claim |

With a near first answer the table is the one this section had before the limit. No answer
comes back as `optimal` with a violation beyond the limit, and a healthy second run is taken
whatever the first answer missed by (`verification/lean/UnscaledResolve.lean`:
`b1_new_eq_old_when_first_near`, `b2_optimal_is_clean_or_near`, `b4_healthy_untouched`). A
failure the table makes is the second run's outcome with nothing claimed: no feasibility, no
bound, no ray.

The violation that remains is the one of the answer returned. Where the first answer is
kept it is the first answer's, measured on the problem as given: a second run that stops or
fails has no answer of its own to measure, and one that ends optimal with a violation of its
own beside a near first answer is not the answer returned. The warning names it and says how
the second run ended; the warnings of the last row name the claim and the same violation. A
limit is an iteration limit, a stop signal or a cutoff. Whichever answer is returned carries
the iteration and refactorization counts of both runs and the warnings of both engines, the
first run's first.

**The limit is a choice, and potentially a problematic one** (§13.17, item 12). It bounds the
violation of what is returned as `optimal`, not its distance from the optimum, and it can be
wrong both ways. The model is `mixedRowLP` with a bound R on its row: min −x0 − c·x1 subject
to 1e-20·x0 + x1 ≤ R, 0 ≤ x0 ≤ 10, 0 ≤ x1 ≤ U. The scaled run ends at (10, 0) with the
objective −10 and the reduced cost of x1 of the wrong sign by c; the optimum is
−10 − c·(R − 1e-19) (`c9_N_optimum`). A second run that fails leaves, for both methods:

| c | R | The first answer misses by | It is above the optimum by | The strategy returns |
|---|---|---|---|---|
| 1 | 1 | 1e7 tolerances | 1 | the second run's failure (before the limit: `optimal`, −10) |
| 5e-7 | 1 | 5 tolerances | 5e-7 | `optimal`, −10, with the warning |
| 5e-7 | 1e9 | 5 tolerances | 500 | `optimal`, −10, with the warning: kept, and far from the optimum |
| 1e-5 | 1e-3 | 100 tolerances | 1e-8 | the second run's failure: refused, and as good as the optimum |

The distance from the optimum is the violation times how far the column can still move, and
the two can be set apart at will (`c10_gap_unbounded`, `c11_far_miss_small_gap`; the tests
are `KeptAnswerTests`). The number 10 is one decade above the tolerances. The answer the rule
was written for, the scaled optimum of `supportcase35`, misses by 2.384 tolerances (one
reduced cost of the wrong sign by 2.384e-7; measured with the step).
""")

# ---- §4.9 -------------------------------------------------------------------------------------------
rep("""| `Violation.reportThreshold` | 1e-6 | the absolute row violation that earns a warning |
""", """| `Violation.reportThreshold` | 1e-6 | the absolute row violation that earns a warning |
| `Simplex.nearMissFactor` | 10 | the largest miss, in tolerances, of an answer returned as optimal after the second run (§4.2; a choice, §13.17 item 12) |
""")

# ---- §13.17 -----------------------------------------------------------------------------------------
rep("""    more than 2τ apart never pass; `g4_equality_within_tolerance`,
    `g5_near_diagonal_passes`): is that wording accepted?
""", """    more than 2τ apart never pass; `g4_equality_within_tolerance`,
    `g5_near_diagonal_passes`): is that wording accepted?
12. **The limit on an answer that is kept after the second run** (§4.2; STB-02.1). Decided by
    the author on Dec 6, 2026, in these words: "no, limit it, but document this choice as
    potentially problematic". The question had been whether an answer kept after a failed
    second run should stay `optimal` whatever the size of its violation: as first written,
    §4.2 returned `optimal`, −10, on `mixedRowLP`, where the optimum is −11. As built, an
    answer that misses the problem as given comes back as `optimal` only if it is near
    (nothing violated at `Simplex.nearMissFactor` = 10 times the tolerances); otherwise the
    solve returns what its second run ended as, or a numerical failure. Why this may be the
    wrong rule:
    (a) It bounds the violation, not the distance from the optimum. A kept answer 5
    tolerances out is 500 above the optimum (`theLimitKeepsAnAnswerFarFromTheOptimum`): the
    kind of answer the limit was asked for, and it passes.
    (b) It refuses answers that are right: 100 tolerances out and 1e-8 above the optimum
    (`theLimitRefusesAnAnswerCloseToTheOptimum`). That is the cost the author's own rule
    warns of (a defense must not refuse a healthy case). It falls only on solves whose second
    run stops or fails: a healthy second run is taken whatever the first answer missed by
    (`aHealthySecondRunIsTaken`).
    (c) The number rests on one instance and one decade: `supportcase35` misses by 2.384
    tolerances.
    (d) The allowance is relative (the tolerance times max(1, the size of the terms)), so ten
    tolerances are a wider absolute band on a model with large numbers.
    The alternative that would refuse nothing is to keep the answer and report how far from
    the optimum it can be; in the one-row model that is the violation times how far the column
    can still move (`c9_N_optimum`). For the general problem such a bound is neither stated
    nor proved, and it is finite only where the ranges are. To decide: keep the limit, change
    the number, or replace the limit by such a bound.
""")

# ---- STB-02 -----------------------------------------------------------------------------------------
rep("""| STB-02.1 | `package static func resolved(first:firstViolation:second:secondViolation:certified:) -> (outcome: SimplexOutcome, warning: String?)`: the table of §4.2 as a pure function. `firstViolation` is what the first answer violates on the problem as given, the violation that remains where that answer is kept; `Simplex.UnscaledViolation` becomes `package` for it. The outcome returned carries the summed iteration and refactorization counts of both runs and the warnings of both engines, the first run's first. | `theTableOfOutcomes`: hand-made outcomes for each row of §4.2 (clean optimal; optimal with a violation; limit; numerical failure; certified and uncertified infeasible and unbounded) give the outcome and warning the table names. `theViolationNamedIsTheOneOfTheAnswerReturned`: beside a second run that failed or stopped, which has no violation of its own, the warning names the first run's. Filter: `UnscaledResolveTests`. |""",
    """| STB-02.1 | `package static func resolved(first:firstViolation:firstIsNear:second:secondViolation:secondIsNear:certified:) -> (outcome: SimplexOutcome, warning: String?)`: the table of §4.2 as a pure function. `firstViolation` is what the first answer violates on the problem as given, the violation that remains where that answer is kept; `Simplex.UnscaledViolation` becomes `package` for it. The two flags say whether an answer with a violation is within the limit: `package static func isNear(_:on:tolerances:) -> Bool`, `unscaledViolation` asked again at `Simplex.nearMissFactor` (10) times the tolerances. The outcome returned carries the summed iteration and refactorization counts of both runs and the warnings of both engines, the first run's first; a failure the table makes claims nothing. | `theTableOfOutcomes`: hand-made outcomes for each row of §4.2 (clean optimal; optimal with a violation, within the limit and beyond it; limit; numerical failure; certified and uncertified infeasible and unbounded), each beside a near first answer and beside one that is not, give the outcome and warning the table names. `noAnswerBeyondTheLimitComesBackAsOptimal`: over every ending and every flag. `theViolationNamedIsTheOneOfTheAnswerReturned`. `NearMissTests`: a reduced cost, a bound and a row 5 allowances out are near, 11 to 20 out are not, and the limit moves with the tolerances. `KeptAnswerTests`: the four models of §4.2's second table, both methods. Filters: `UnscaledResolveTests`, `NearMissTests`, `KeptAnswerTests`. |""")

rep("""| STB-02.3 | Inside `secondRun`, measure the second outcome with `unscaledViolation`, set `certified` from `farkasCheck` (infeasible) or `rayCheck` (unbounded, STB-01), and return `resolved(…)`; append its warning. | `aFailedSecondRunKeepsTheFirstAnswer`: with `faults.failingResidualChecks = 3` on `mixedRowLP` the answer is `.optimal`, its objective the optimum to 1e-6, with a warning that names the violation left. |""",
    """| STB-02.3 | Inside `secondRun`, measure both outcomes with `unscaledViolation` and `isNear`, set `certified` from `farkasCheck` (infeasible) or `rayCheck` (unbounded, STB-01), and return `resolved(…)`; append its warning. | `aFailedSecondRunKeepsANearFirstAnswer`: with `faults.failingResidualChecks = 3` on `mixedRowLP(k: 20, c1: 5e-7)`, where the first answer misses by 5 tolerances, the answer is `.optimal`, its objective the optimum to 1e-6, with a warning that names the violation left; on `mixedRowLP(k: 20)`, where it misses by 1e7 tolerances and is 1 above the optimum, the answer is the second run's numerical failure, with a warning that names what the first answer missed by. |""")

# ---- DEF-01 -----------------------------------------------------------------------------------------
rep("""if STB-02's `resolved(first:firstViolation:second:secondViolation:certified:)` exists, DEF-01.4 calls it instead.""",
    """if STB-02's `resolved(first:firstViolation:firstIsNear:second:secondViolation:secondIsNear:certified:)` exists, DEF-01.4 calls it instead.""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
