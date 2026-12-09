# Review of STB-04.1 (`Violation`, `SolveRecord.violation`, forwarding)

Reviewer: one Opus 5.5 · high agent, read-only (no `swift`, no writes), 2026-12-08, on the
snapshot `refs/steps/STB-04.1` against `refs/steps/STB-04.1.start-41d951463dfa`. About 127k
tokens, 25 tool calls, 4.5 minutes.

Saved by the session that built the step, from the reviewer's final message (a sub-agent's
write of its report is refused by the harness). The text below the line is the reviewer's,
unchanged. After it came back, that session read the lines it cites for findings 1, 2, 4 and 6
and the list of record constructions (`grep -n "SolveRecord(" -r Sources`): they are as the
report says, except that the grep also shows `Simplex.swift:246` and `InteriorPoint.swift:120`,
which the report's inventory does not name. Nothing was fixed when this file was written.

Afterwards, the same day, at the owner's word ("Yes, do both"): the comments of findings 3 to 7
corrected, rows STB-04.2, 04.3 and 04.4 amended for findings 2, 1 and 4. The line numbers below
are those of `refs/steps/STB-04.1`, before the corrections. What stays open is in `NOTES.md`,
section "`Violation` and `SolveRecord.violation` (STB-04.1)".

---

The snapshots match the working tree, and `Analysis.before.swift` matches HEAD. The change does
what the row asks. I found no defect in the new code itself. Every finding is about a doc
sentence that is or will become false, or about code next to the step that the later rows (as
written) will get wrong.

## Findings

**1. Unsound claim, and a defect once STB-04.2 lands**
- Where: `Sources/ZTronLPCore/Solve/Analysis.swift:37-38`, against
  `Sources/ZTronLPInteriorPoint/InteriorPoint+StoppedCrossover.swift:23-28`.
- What is wrong: the protocol doc promises "`nil` without a primal solution".
  `InteriorPoint.answer(forCrossover:)` copies the simplex record with `var answer = record`,
  then sets `primal`, `objectiveValue`, `dual` and `reducedCosts` to nil. It leaves `violation`
  as it was.
- Scenario: the crossover simplex goes through `Simplex.postsolved` (`InteriorPoint.swift:411`),
  which STB-04.2 instruments "whenever a point is returned". A crossover stopped at a feasible
  vertex then yields `.noSolution(stoppedBy:)` with `primal == nil` but a non-nil `violation`.
  Both call sites are affected: `InteriorPoint.swift:240-242` and `:318-319`.
- Why nothing catches it: no STB-04 row names this function. STB-04.3's test only asserts
  non-nil on feasible models.
- What would settle it: put `answer.violation = nil` in `answer(forCrossover:)` in STB-04.3,
  with a red test (stopped crossover → `.noSolution` and `violation == nil`). Or weaken the doc
  sentence.

**2. Design question: STB-04.2's row names only `postsolved`, but Simplex returns points without it**
- Where: `Sources/ZTronLPSimplex/Simplex.swift:216-217` (unbounded, `primal: x`) and `:224-230`
  (a model presolve solves completely: `.optimal` with `primal: x`).
- What is wrong: both build a `SolveRecord` directly in `case .solved:` and never reach
  `postsolved`. If STB-04.2 is built as its row reads, these answers have a point and
  `violation == nil`. STB-04.2's test passes unless one of its 10 LPs is solved entirely by
  presolve.
- What would settle it: add "and the presolve-solved paths" to STB-04.2's row, plus one
  presolve-solved LP in `simplexAnswersCarryTheirViolation`.

**Record-construction inventory for STB-04.2/04.3 (you asked for this list).**
- No place copies a `SolveRecord` field by field, so none will silently drop `violation`. The
  only field-wise build is a test fixture: `Tests/ZTronLPOptimizerTests/PortfolioRankingTests.swift:53`.
- Sites that build a record with a point and must set `violation` explicitly:
  - `Simplex.swift:217`, `:225`, `:708` (`postsolved`)
  - `InteriorPoint.swift:171-172`, `:177-181`, `:275-278`, `:286-291` (the interior record)
  - `BranchAndBound.swift:237-239` (the single `finished(...)` helper)
  - `CPSAT.swift:322`
- Sites that copy a whole record and keep its `violation`:
  - `InteriorPoint.swift:303-306`: `base = crossed.base` is correct, since the point is the vertex.
  - `InteriorPoint.swift:242`, `:319` and `StoppedCrossover.swift:23`: finding 1.
  - `NodeLPStrategy.swift:318`: `record = simplex.base`.
- Records built on the problem the engine holds, which will stay nil: `SimplexEngine.swift:348`
  (`analysis(from:)`, used for branch-and-bound root analyses via `NodeLPStrategy.swift:231` and
  `:317`). That matches "from an analysis that does not measure it".

**3. Wording: "What remains of the point's infeasibility" overclaims for MIP answers**
- Where: `Analysis.swift:36`.
- What is wrong: after STB-04.3, `BranchAndBound` and `CPSAT` fill `violation` from
  `maxViolation`, which measures bounds and rows only. An integrality excess is not counted, so
  `violation == (0, 0)` does not mean the MIP point is feasible.
- What would settle it: say "of its column and row bounds (integrality is not measured)".

**4. Wording / design question: the `reportThreshold` doc promises a warning from every engine**
- Where: `Sources/ZTronLPCore/Model/Violation.swift:19-21`.
- What is wrong: the doc says "a point that an engine accepted is reported with a warning".
  STB-04.4 builds the warning only in `Simplex`. `InteriorPoint` without crossover,
  `BranchAndBound` incumbents and `CPSAT` never get it.
- Also, no row requires STB-04.4 to use `Violation.reportThreshold` instead of a literal `1e-6`.
  `aViolationHoldsItsTwoMeasures` may end up pinning a constant nothing reads.
- What would settle it: narrow the doc to Simplex (§4.3 / STB-04.4), and have STB-04.4 read the
  constant.

**5. Wording: the doc on `Violation` claims more than `maxViolation` does**
- Where: `Violation.swift:11-12`.
- What is wrong: "`+∞` where a NaN leaves a comparison undecided" is broader than what
  `maxViolation` does. Its doc lists only a NaN coordinate, a NaN row activity or a NaN bound
  (`CompiledLP.swift:183-188`). A NaN that comes from `∞ − ∞` inside a bound difference is
  dropped: `Swift.max(0, .nan)` returns 0.
- Scenario: `x[j] = +∞` with `xu[j] = +∞` gives `bounds == 0`, not `+∞`.
- Related: "The two measures are those of `maxViolation`" is a provenance promise that nothing
  checks. The public init accepts negative or NaN values.
- What would settle it: copy `maxViolation`'s exact wording, and phrase the provenance as
  "engines fill it from…".

**6. Wording: the header's acceptance rule is not that of every engine**
- Where: `Violation.swift:3-4`.
- What is wrong: "An engine accepts a point under a relative rule: a tolerance times the sum of
  the magnitudes of a row's terms". `Simplex` uses `tol·max(1, Σ|a_ij x_j|)`
  (`Simplex+UnscaledCheck.swift:22-26`). `CPSAT` uses `1e-6·max(1, |activity|)`
  (`CPSAT.swift:358`), which is not the sum of magnitudes.
- What would settle it: "The simplex accepts…", or add the `max(1, ·)` and "for example".

**7. Wording: a test comment goes stale at the next step**
- Where: `Tests/ZTronLPCoreTests/ViolationTests.swift:9-10`.
- What is wrong: "No engine fills it yet (STB-04.2 and STB-04.3 do)" is false as soon as
  STB-04.2 lands. You asked that new comments stay true through STB-04.8.
- What would settle it: "This step fills no engine's record; STB-04.2/04.3 do."

**8. Test gap (process): 4 of the 9 tests were never seen red**
- Where: `ViolationTests.swift:74-88`, `:110-116`, `:138-142`.
- What is wrong: the stub kept the full `Violation` type and the `SolutionAnalysis` default. So
  these four never failed: `aViolationHoldsItsTwoMeasures`,
  `violationsCompareAndHashByBothMeasures`, `aRecordBuiltAsBeforeHasNoViolation`,
  `anAnalysisThatDeclaresNoViolationHasNone`.
- By reading, they do kill their mutants:
  - threshold `1e-5`
  - `==` that ignores `bounds`
  - default parameter `Violation(bounds: 0, rows: 0)`
  - a `SolutionAnalysis` default that returns non-nil when `primal != nil` (`Bare` has a primal,
    which is what kills it)

  But that is not demonstrated.
- `aRecordBuiltAsBeforeHasNoViolation` adds nothing beyond line 56 of `theRecordCarriesAViolation`.
- The 13 red expectations are a fair red for what the stub removed.
- What would settle it: if the owner's rule wants it, run once against a stub with the threshold
  and the default changed.

**9. Process: the package's warnings-as-errors gate was not run (choice 6)**
- I could not build. Reading the new code, I see nothing likely to warn.
- The full `swift test` rebuild that recompiled every dependent of `ZTronLPCore` with 0 warnings
  is strong evidence but not the gate.
- What would settle it: `swift build --build-tests -Xswiftc -warnings-as-errors`.

**No surviving mutant within the step's scope.** All of these are killed:
- init assigns `nil`
- decorator extension removed
- erasure line removed
- requirement moved into the extension only (static dispatch inside `extension AnalysisDecorator`
  then reaches the `nil` default, so line 62 fails)
- decorator forwarding `(base as? SolveRecord)?.violation` (killed by `Outer`, line 123)
- erasure forwarding `(wrapped as? SolveRecord)?.violation` (killed at line 149)
- `let` instead of `var` (compile error at line 67)
- parameter not last (compile error at line 97)
- `public` dropped from either extension (the test module stops compiling)

## Checked and found sound
- The row is built as written: struct, two fields, the threshold, a stored `violation` that is
  the last init parameter and defaults to nil, the protocol default, and the decorator forwarding.
- Choice 1: `static let reportThreshold` matches the spec's constants table
  (`SPECIFICATION-v0.2.md:832`). A stored instance property would have entered `==` and the hash.
- Choice 2: the two protocol-extension defaults are not ambiguous. The `AnalysisDecorator`
  extension is the more specialized witness. The requirement makes `base.violation` and
  `wrapped.violation` dispatch dynamically for concrete, generic, existential and nested reads,
  and for the generic decorators `ConditionedAnalysis<Inner>` (forwards its `Inner`) and
  `BranchAndBoundAnalysis<Root>` (forwards `base`, the incumbent record, not `root`, which is
  correct).
- Choice 3: the line in the erasure is required, not extra. Without it, `Automatic` and
  `PortfolioAnalysis` (whose `base` is `AnySolutionAnalysis`) would report nil.
- Choice 4: `maxViolation` never returns NaN (it starts at 0, and `max` drops NaN or uses `+∞`),
  so synthesized `Hashable` is sound for engine values. NaN only matters for hand-built values.
- Choice 5: leaving `violation` off `Solution<V, A>` is consistent. It has no `bound` or
  `warnings` either, and `analysis` is public.
- No conformer in Sources/ or Tests/ overrides `primal`, so no decorator would forward the
  violation of a point it replaced. `PortfolioAnalysis` overrides only `seconds`, and
  `Overriding` only `warnings`.
- No conformer and no analysis type declares a member called `violation`. No other type is
  called `Violation`. No `Mirror` reflection over records, no `SolveRecord.init` used as a
  function reference, and no trailing-closure or positional call to the init.
- All ~50 `SolveRecord(` call sites use labeled arguments in order; the new last parameter has a
  default and is not a closure.

**Count: 9 findings.**
- 1 unsound claim that becomes a defect at STB-04.2 (#1)
- 2 design questions (#2, #4; #4 is also a wording issue)
- 4 wording (#3, #5, #6, #7)
- 1 test gap (process) (#8)
- 1 unverified process gate (#9)
