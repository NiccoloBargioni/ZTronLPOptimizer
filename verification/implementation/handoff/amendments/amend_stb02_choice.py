# Amendment of step STB-02.3 (2026-12-06), made with the step. The orchestrator's; to be put to
# the owner with the step. No rule of the table of §4.2 changes. What changes:
#
#   1. §4.2 says where the inputs of the table come from. The row said "set `certified` from
#      `farkasCheck` (infeasible) or `rayCheck` (unbounded)" and left three things open, which
#      the step had to decide and which are now written down, each with its Lean statement
#      (`verification/lean/UnscaledResolve.lean`, section D) and its test (`ChosenAnswerTests`):
#        - the dual ray or its negative certifies, and the ray returned is the one that does,
#          as `SimplexEngine.certifyInfeasibility` and `Simplex.postsolved` already have it;
#        - an "infeasible" without a ray is the engine's answer to a crossed bound, which no
#          combination of rows proves: it is certified by `CompiledLP.firstCrossedBound`;
#        - a problem that carries scale factors of its own is not measured (§4.1 already says
#          that it is not a problem before scaling). The step's first build measured it, and a
#          solve of `ScaledInputTests` (a finding older than the group: a problem that arrives
#          scaled, presolve off) went from `.optimal` to a numerical failure
#          (handoff/redgreen-stb02/stb02.3-scaled-input-red-run.txt). The second run's outcome
#          is returned there, as before the step; the finding itself is not repaired.
#      It also says where the table's warning goes: after the warnings of both engines, and to
#      the listener.
#   2. Row STB-02.3: its "Do" names the function that does the measuring,
#      `Simplex.resolved(first:second:on:tolerances:)`, which exists so that the measuring can
#      be handed outcomes no engine gives (an engine withdraws a claim it cannot prove before
#      it returns); its check gains the tests written beside the one it names, and the filter.
#   3. §13.17 item 12 (a): the kept answer's bound. An optimal outcome carries its objective as
#      its dual bound, so the answer kept 500 above the optimum reports -10 as a lower bound of
#      -510 (`theAnswerKeptCarriesItsObjectiveAsItsBound`). For §4.4 (STB-03).
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# 1. §4.2.
rep("""limit is an iteration limit, a stop signal or a cutoff. Whichever answer is returned carries
the iteration and refactorization counts of both runs and the warnings of both engines, the
first run's first.
""",
    """limit is an iteration limit, a stop signal or a cutoff. Whichever answer is returned carries
the iteration and refactorization counts of both runs and the warnings of both engines, the
first run's first; the table's own warning comes after them and is sent to the listener.

The inputs of the table are measured on the problem before scaling, at the strategy's
tolerances (`Simplex.resolved(first:second:on:tolerances:)`, which `Simplex.secondRun` asks):
both answers by `Simplex.unscaledViolation` and `Simplex.isNear`; an `infeasible` by
`CompiledLP.farkasCheck` of its dual ray or of the ray's negative, and the ray returned is
the one that proves it; an `infeasible` without a ray, which is the engine's answer to a
crossed bound, by `CompiledLP.firstCrossedBound`; an `unbounded` by `CompiledLP.rayCheck` of
its ray, the point not being measured, as in §4.1. In exact arithmetic each certificate
proves its claim, and the table fed with measured flags returns a claim with its certificate
and never without (`verification/lean/UnscaledResolve.lean`, section D:
`d2_farkas_proves_infeasible`, `d2_negated_farkas_proves_infeasible`, `d1_crossed_column`,
`d3_claim_only_with_certificate`, `d3_optimal_is_clean_or_near`). The engine makes the same
checks, on the same problem at the same tolerance, before it returns a claim: a claim of the
second run arrives certified, and one the engine could not prove arrives as its numerical
failure, the third row. The last row is what the table does should the two ever disagree. A
first answer that violates nothing is no reason for a second run; handed in all the same, it
is near and is never failed (`d3_clean_first_is_never_failed`).

A problem that carries scale factors of its own is not a problem before scaling (§4.1), and
nothing is measured on it: the second run's outcome is returned as it ended. A solve meets
one only when the problem arrives scaled and the presolve is off, where its answer is in
another space altogether (`ScaledInputTests`: a finding older than this section, which this
section does not repair).
""")

# 2. Row STB-02.3.
rep("""| STB-02.3 | Inside `secondRun`, measure both outcomes with `unscaledViolation` and `isNear`, set `certified` from `farkasCheck` (infeasible) or `rayCheck` (unbounded, STB-01), and return `resolved(…)`; append its warning. |""",
    """| STB-02.3 | Inside `secondRun`, measure both outcomes with `unscaledViolation` and `isNear`, set `certified` from `farkasCheck` (infeasible: the dual ray or its negative, the one that proves it being the one returned; without a ray, `firstCrossedBound`) or `rayCheck` (unbounded, STB-01), and return `resolved(…)`; append its warning after the warnings of both engines and send it to the sink. The measuring is `package static func resolved(first:second:on:tolerances:) -> (outcome: SimplexOutcome, warning: String?)`, so that it can be handed outcomes no engine gives. A problem that carries scale factors of its own is not measured: the second run's outcome is returned (§4.2). |""")
rep("""the answer is the second run's numerical failure, with a warning that names what the first answer missed by. | Fable 5.2 · high | no |""",
    """the answer is the second run's numerical failure, with a warning that names what the first answer missed by. `whatComesBackIsTheTableOnWhatIsMeasured`: the answer, the counters of both runs counted once, the warnings of both engines and then the table's, which the sink is sent last. `aHealthySecondRunIsTakenWithoutAWord`. On made-up outcomes, through `resolved(first:second:on:tolerances:)`: `anOptimalSecondAnswerIsMeasuredOnTheProblem`, `theRayOfAnUnboundedClaimIsCheckedOnTheProblem`, `theProofOfAnInfeasibleClaimIsCheckedOnTheProblem`, `anInfeasibleClaimWithoutARayIsProvedByACrossedBound`, `aFirstAnswerThatViolatesNothingIsKept`, `aProblemThatCarriesFactorsIsNotMeasured`; the tolerances are the strategy's (`theAnswersAreMeasuredAtTheTolerancesHandedIn`, `theRayIsCheckedAtTheTolerancesOfTheStrategy`, `theLimitIsInTheTolerancesOfTheStrategy`). Through the engine: `aCertifiedClaimOfTheSecondRunIsReturned`, and `aClaimTheSecondRunWithdrawsKeepsANearFirstAnswer`, which is `supportcase35` in small. Filter: `ChosenAnswerTests`. | Fable 5.2 · high | no |""")

# 3. §13.17, item 12 (a).
rep("""    tolerances out is 500 above the optimum (`theLimitKeepsAnAnswerFarFromTheOptimum`): the
    kind of answer the limit was asked for, and it passes.
""",
    """    tolerances out is 500 above the optimum (`theLimitKeepsAnAnswerFarFromTheOptimum`): the
    kind of answer the limit was asked for, and it passes. Its bound goes with it: an optimal
    outcome carries its objective as its dual bound, so that answer reports −10 as a lower
    bound of an optimum of −510 (`theAnswerKeptCarriesItsObjectiveAsItsBound`; for §4.4).
""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
