*Files:* `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Tests/ZTronLPSimplexTests/HotStartTests.swift` (new). · *Design:* §5.11 · *Needs:* nothing

| SPX-04.1 | `SimplexEngine.holdsBasicSet(of parent: Basis) -> Bool`: `hasFactor`, and `pos[j] >= 0` exactly where `parent.status[j] == .basic`, in one pass over n + m. | `theBasicSetTestIsExact`: true for the basis the engine just returned; false after two statuses are swapped; false on an engine without a factorization. Filter `HotStartTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-03.4 | Audit on the corpus: `auditInfeasibilityList` on for the three smallest netlib instances in debug and all 13 in release. | `theInfeasibilityListMatchesTheFullScanOnNetlib` passes; `ZTronLPSimplexTests` passes. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### SPX-04 — Node hot start
*Files:* `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Tests/ZTronLPSimplexTests/HotStartTests.swift` (new). · *Design:* §5.11 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SPX-04.1 | `SimplexEngine.holdsBasicSet(of parent: Basis) -> Bool`: `hasFactor`, and `pos[j] >= 0` exactly where `parent.status[j] == .basic`, in one pass over n + m. | `theBasicSetTestIsExact`: true for the basis the engine just returned; false after two statuses are swapped; false on an engine without a factorization. Filter `HotStartTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-04.2 | Package counters `hotStarts`, `coldStarts`, incremented in the `.incremental` case of the start preparation; the path itself is unchanged. | `everyIncrementalStartIsCountedCold`: 5 incremental runs give `coldStarts == 5`, `hotStarts == 0`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-04.3 | Hot path of §5.11: when `holdsBasicSet(of: parent)`, keep `head`, the factorization with its updates and the DSE weights; `resetBoundsToProblem()`; nonbasic statuses from `parent` (`basisHash` kept right); `applyBoundChanges`. | `aChildSolvedHotEqualsTheChildSolvedCold`: 30 random MILP nodes (root, then one bound change on a fractional column): same status, objective to 1e-9, with `.dual`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
