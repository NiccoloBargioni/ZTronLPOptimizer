# Amendment of step STB-02.1 (2026-12-06), made during the step: the row could not be built as
# written. The orchestrator's; to be put to the owner with the step. No rule of the table of
# §4.2 changes: which answer is returned for which ending of the second run is as it was.
#
# 1. The signature. Row 2 of the table of §4.2 returns the first answer "with the warning the
#    engine already uses for an ill-conditioned optimum, naming the violation that remains".
#    The engine's warning (`SimplexEngine.refine`) names the violation of the answer it returns,
#    and here that is the first answer's. The row's function received the second run's
#    violation alone: a second run that stops or fails has none, and one that ends optimal
#    with a violation of its own is not the answer returned. The function gains
#    `firstViolation`; §4.2 says which violation remains, what a limit is, and what the
#    outcome carries (`theViolationNamedIsTheOneOfTheAnswerReturned`).
# 2. A `package` function cannot take an internal type: `Simplex.UnscaledViolation`
#    (`Simplex+UnscaledCheck.swift`) becomes `package`. The group's files and the table of
#    shared files gain that file; DEF-01 touches it later.
# 3. The note of DEF-01 names the function by its new labels.
# 4. §4.2 says what a kept answer is worth, measured while the step was built
#    (`whatIsKeptIsTheScaledAnswerHoweverFarFromTheOptimum`): on `mixedRowLP` the scaled run's
#    answer is 1 above the optimum, and it is what a failed second run leaves. Row STB-02.3's
#    check ("its objective the optimum to 1e-6") cannot hold on that model; the row is not
#    touched here, it is STB-02.3's to amend once the owner has seen the number.
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §4.2 -------------------------------------------------------------------------------------------
rep("""| `infeasible` or `unbounded` without one | the first answer, with a warning naming the unverified claim |

### 4.3 Absolute violations, and refinement to the rounding floor
""", """| `infeasible` or `unbounded` without one | the first answer, with a warning naming the unverified claim |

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

### 4.3 Absolute violations, and refinement to the rounding floor
""")

# ---- The table of shared files ----------------------------------------------------------------------
rep("""| `Sources/ZTronLPSimplex/Simplex.swift` | STB-02, STB-06, LU-08, LU-11, PRE-18, DEF-01, DEF-15, PAR-01 |
""", """| `Sources/ZTronLPSimplex/Simplex.swift` | STB-02, STB-06, LU-08, LU-11, PRE-18, DEF-01, DEF-15, PAR-01 |
| `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift` | STB-02 (the access level of `UnscaledViolation`), DEF-01 |
""")

# ---- STB-02 -----------------------------------------------------------------------------------------
rep("""*Files:* `Sources/ZTronLPSimplex/Simplex.swift` (`solveReduced`, the block that follows `unscaledWarning`), `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift` (new). · *Design:* §4.2 · *Needs:* STB-01""",
    """*Files:* `Sources/ZTronLPSimplex/Simplex.swift` (`solveReduced`, the block that follows `unscaledWarning`), `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift` (the access level of `UnscaledViolation`), `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift` (new). · *Design:* §4.2 · *Needs:* STB-01""")

rep("""| STB-02.1 | `package static func resolved(first:second:secondViolation:certified:) -> (outcome: SimplexOutcome, warning: String?)`: the table of §4.2 as a pure function; the outcome returned carries the summed iteration counts of both runs. | `theTableOfOutcomes`: hand-made outcomes for each row of §4.2 (clean optimal; optimal with a violation; limit; numerical failure; certified and uncertified infeasible and unbounded) give the outcome and warning the table names. |""",
    """| STB-02.1 | `package static func resolved(first:firstViolation:second:secondViolation:certified:) -> (outcome: SimplexOutcome, warning: String?)`: the table of §4.2 as a pure function. `firstViolation` is what the first answer violates on the problem as given, the violation that remains where that answer is kept; `Simplex.UnscaledViolation` becomes `package` for it. The outcome returned carries the summed iteration and refactorization counts of both runs and the warnings of both engines, the first run's first. | `theTableOfOutcomes`: hand-made outcomes for each row of §4.2 (clean optimal; optimal with a violation; limit; numerical failure; certified and uncertified infeasible and unbounded) give the outcome and warning the table names. `theViolationNamedIsTheOneOfTheAnswerReturned`: beside a second run that failed or stopped, which has no violation of its own, the warning names the first run's. Filter: `UnscaledResolveTests`. |""")

# ---- DEF-01 -----------------------------------------------------------------------------------------
rep("""if STB-02's `resolved(first:second:secondViolation:certified:)` exists, DEF-01.4 calls it instead.""",
    """if STB-02's `resolved(first:firstViolation:second:secondViolation:certified:)` exists, DEF-01.4 calls it instead.""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
