# Execution of the fix plan (VERIFICATION-FIXES.md)

Started 2026-11-26 on branch `claude/verification-findings` @ `3130157`, working tree uncommitted.
Plan sources: `verification/design-recovered/plan/<TRACK>/<ISSUE>.md` (global order CM, IO, SXA,
SXB, IPA, IPB, BBA, BBB, CPA, CPB, RTA, RTB, PI). Owner decisions: the plan's defaults (§5.3,
first option of every row; IP-04 over IP-03's decision 4).

Tooling in this folder: `exec.py` (applies one package to the working tree, all or nothing, with
a backup under `backups/<ID>/`), `run.sh` (build with warnings as errors, lint, filtered tests;
logs under `logs/`), `state.json` (status of every package).

Per package: apply → `run.sh build` → `run.sh lint` → the package's "done when" filter
(pins must record their known issues before any fix of the issue is applied) → MUTATE blocks
applied, observed and reverted where the package has them. Any deviation from the plan's text
is recorded below with its reason.

Baseline (before any package): build with `-warnings-as-errors` green (62 s cold); full debug suite `swift test` with corpora green in 223 s (13 targets, 546 tests, 0 known issues).

## Log
- 2026-11-26 09:01 **CM-01.1** done (pin) Pin: presolve moves large bounds of integer columns outward — pin reproduces: 2 known issues (built + run with all staged pins, pins1 log)
- 2026-11-26 09:01 **CM-01.2** done (pin) Pin: branch and bound and Automatic answer outside large integer bounds — pin reproduces: 2 known issues
- 2026-11-26 09:01 **CM-02.1** done (pin) Pin: presolved optimal bases are not optimal — pin reproduces: 7 known issues (6 simplex + 1 crossover)
- 2026-11-26 09:01 **CM-03.1** done (pin) Pin: a NaN coordinate, activity or bound reports zero violation — pin reproduces: 6 known issues
- 2026-11-26 09:01 **CM-04.1** done (pin) Pin: contradictory one-variable constraints make compile throw — pin reproduces: 4 known issues
- 2026-11-26 09:01 **CM-05.1** done (pin) Pin: tied lowered constraints double count the reduced cost — pin reproduces: 6 known issues
- 2026-11-26 09:01 **IO-01.1** done (pin) Pin: the MPS reader accepts unusable values — pin reproduces: 1 known issue (MPS)
- 2026-11-26 09:01 **IO-01.2** done (pin) Pin: the LP reader accepts unusable values — pin reproduces: 1 known issue (LP); suite total 2
- 2026-11-26 09:01 **IO-02.1** done (pin) Pin: colliding names change the problem written to LP — pin reproduces: 3 known issues
- 2026-11-26 09:01 **IO-02.2** done (pin) Pin: the LP reader accepts two rows with one name — pin reproduces: 1 known issue; suite total 4
- 2026-11-26 09:01 **IO-04.1** done (pin) Pin: range rows that no RHS and RANGES pair reproduces — pin reproduces: 2 known issues (verified before IO-01..03 fixes; rechecked by later target runs)
- 2026-11-26 09:01 **IO-05.1** done (pin) Pin: names the free-format writer cannot hold — pin reproduces: 2 known issues (verified early, see IO-04.1)
- 2026-11-26 09:01 **IO-06.1** done (pin) Pin: a column that is in no line of the LP file — pin reproduces: 2 known issues (verified early)
- 2026-11-26 09:01 **SX-01.1** done (pin) Pin: the simplex solves crossed bounds to `.optimal` — pin reproduces: known issues in the 3 named tests (68+3+4), no other failure (verified early, before CM/IO fixes)
- 2026-11-26 09:01 **SX-01.2** done (pin) Pin: an LP file and branch and bound with a crossed row — pin reproduces: 3 + 2 known issues in the 2 named tests
- 2026-11-26 09:01 **SX-02.1** done (pin) Pin: feasible LPs are answered `.infeasible` — pin reproduces: 2 wrapped tests record 3 known issues (Klee-Minty fails for both methods)
- 2026-11-26 09:01 **SX-03.1** done (test) The finder's planted LP, in the test target — PlantedProbeLPTests passes
- 2026-11-26 09:01 **SX-03.2** done (pin) Pin: the dual method stalls to its iteration limit — pin reproduces: 1 wrapped test, 2 known issues (both configurations), 7.4 s
- 2026-11-26 09:01 **SX-04.1** done (pin) Pin: an unbounded result carries an objective value — pin reproduces: known issues in unboundedResultHasNoObjective (2 cases, 6) and engineLevelAnalysisHasNoObjective (1)
- 2026-11-26 09:01 **SX-06.1** done (pin) Pin: a basis replaced inside the pass becomes the answer — pin reproduces: 10 known issues in the 4 wrapped cases
- 2026-11-26 09:01 **SX-07.1** done (pin) Pin: a recomputed vertex outside the tolerances is answered `.optimal` — pin reproduces: known issues in all 3 wrapped cases (4+2)
- 2026-11-26 09:01 **SX-08.1** done (pin) Pin: a row with coefficients 1e16 apart gives `.optimal` at a non-optimal vertex — pin reproduces: 8 known issues in both cases
- 2026-11-26 09:01 SX-05.1 note — test passes with no known issue; mutation still to run
- 2026-11-26 09:02 **CM-01.3** done (fix) Fix: the snapping distance of rule 6 never exceeds the integrality tolerance — pins pass with no known issue; Core/B&B/Optimizer targets green
- 2026-11-26 09:02 **CM-02.2** done (fix) `Presolve.expandBasis(_:duals:)`: decide a fixed column by its reduced cost — PresolveBasisTests 4 pass; Core green
- 2026-11-26 09:03 **CM-02.3** done (fix) The engines expand the optimal basis with its duals — pins pass; Simplex+IP targets green
- 2026-11-26 09:04 **CM-02.4** done (docs) Docs: the postsolve of a basis takes duals — README row; Core/Integration/B&B green
- 2026-11-26 09:04 **CM-03.2** done (fix) Fix: a NaN operand makes the violation infinite — MaxViolationTests pass; Core green
- 2026-11-26 09:05 **CM-04.2** done (fix) Fix: a conflicting one-variable constraint stays a row — LoweredConflictTests pass; Core green (CompileTests changed as planned)
- 2026-11-26 09:05 **CM-04.3** done (test) Test: the conflicting models solve to `.infeasible` — LoweredConflictSolveTests 2 pass
- 2026-11-26 09:05 **CM-04.4** done (docs) Docs: what lowering does with a contradictory constraint — docs; build + Core green
- 2026-11-26 09:05 **CM-05.2** done (fix) Fix: one owner per bound among tied lowered constraints — LoweredDualTests pass; Core green
- 2026-11-26 09:09 **GATE CM**: lint clean; full debug suite green in 225 s (known issues only from staged later pins: 111 simplex, 5 optimizer, 12 core)
- 2026-11-26 09:09 **IO-01.3** done (fix) Fix: the MPS reader refuses unusable values — built with IO-01.4/5; ReaderValueTests MPS pin passes
- 2026-11-26 09:09 **IO-01.4** done (fix) Fix: the LP reader refuses unusable values — ReaderValueTests pass with no known issue; Core+FixtureTests green
- 2026-11-26 09:09 **IO-01.5** done (docs) Document which values the readers refuse — docs; build + Core green
- 2026-11-26 09:10 **IO-02.3** done (fix) Fix: the writer names range columns apart and renames no row — LPRangeNameTests: 1 known issue left (reader pin); Core green
- 2026-11-26 09:10 **IO-02.4** done (fix) Fix: the LP reader refuses a repeated row label — LPRangeNameTests pass, no known issue; Core+Fixture green
- 2026-11-26 09:10 **IO-03.1** done (pin) Pin: structure the MPS reader lets through — pin reproduces (with IO-03.2): 4 MPS known issues
- 2026-11-26 09:10 **IO-03.2** done (pin) Pin: structure the LP reader lets through — pin reproduces: suite 7 known issues
- 2026-11-26 09:11 **IO-03.3** done (fix) Fix: MPS right-hand sides and ranges survive any section order — ReaderStructureTests 5 known issues as planned; Core+Fixture green
- 2026-11-26 09:11 **IO-03.4** done (fix) Fix: MPS requires ENDATA and at most four BOUNDS fields — ReaderStructureTests 3 known issues as planned; Core+Fixture green
- 2026-11-26 09:11 **IO-03.5** done (fix) Fix: LP requires End, one objective section, and nothing after a bound — ReaderStructureTests pass, no known issue; Core green
- 2026-11-26 09:11 **IO-03.6** done (fix) Fix: a second RHS or RANGES value for a row is refused (decision D2) — new duplicate-value tests pass (12 tests, 3 suites); Core+Fixture green
- 2026-11-26 09:11 **IO-03.7** done (docs) Document the structure the readers require — docs; built with IO-04.2; Core green
- 2026-11-26 09:11 **IO-04.2** done (fix) Fix: without an exact width, anchor the range row at its smaller bound — MPSRangeRowTests pass, no known issue; Core+Fixture green
- 2026-11-26 09:11 **IO-04.3** done (docs) README: what the MPS round trip keeps — README docs
- 2026-11-26 09:11 **IO-05.2** done (fix) Fix: one rule for what a name may not contain, and a repair that follows it — MPSNameTests pass, no known issue; Core green
- 2026-11-26 09:12 **IO-06.2** done (fix) Fix: a column that would be in no line gets a zero objective term — LPColumnTests pass; Core green (0 known issues left in Core)
- 2026-11-26 09:12 **IO-06.3** done (docs) Document what the exports keep (README §2.2 and §4, HANDBOOK 14) — docs; greps print 2 and 1
- 2026-11-26 09:16 **GATE IO**: lint clean; full debug suite green in 224 s (known issues only from staged later pins: 111 simplex, 5 optimizer)
- 2026-11-26 09:16 **SX-01.3** done (fix) The rule: `CompiledLP.firstCrossedBound` — CrossedBoundTests 3 pass; Core green
- 2026-11-26 09:17 **SX-01.4** done (fix) Fix: `Simplex.solve` answers `.infeasible` on crossed bounds — known issues left only in theEngineItselfReportsCrossedBounds and branchAndBoundOnACrossedRowIsInfeasible; Simplex green
- 2026-11-26 09:18 **SX-01.5** done (fix) Fix: the engine reports crossed true bounds — both suites pass, no known issue; Simplex/B&B/CPSAT green
- 2026-11-26 09:18 **SX-01.6** done (fix) Fix: `InteriorPoint.solve` answers `.infeasible` on crossed bounds — CrossedBoundsInteriorPointTests pass; IP target green
- 2026-11-26 09:18 **SX-01.7** done (docs) Document crossed bounds — docs; grep 2; CrossedBound suites pass, no known issue
- 2026-11-26 09:19 **SX-02.2** done (fix) The check: `CompiledLP.farkasCheck` — builds
- 2026-11-26 09:19 **SX-02.3** done (test) Tests of the check, and a mutation that shows they test exactness — 6 tests pass; mutation: theValueIsExact fails (2 issues); reverted, passes again
- 2026-11-26 09:19 **SX-02.4** done (fix) Fix: `Simplex` and `InteriorPoint` hand out `.infeasible` only with a certificate — FalseInfeasibilityTests pass, no known issue; Simplex green
- 2026-11-26 09:20 **SX-02.5** done (fix) Fix: the engine does not end a run on an unproven "infeasible" — gate tests pass (3 tests, parameterized); Simplex + CertificateTests green
- 2026-11-26 09:21 **SX-02.6** done (fix) The other method gets a second opinion before the engine gives up — gate + FalseInfeasibility pass, no known issue; k15 now ends .optimal (objective 11.8844332565 vs 11.8844332531); Simplex/B&B/CPSAT green
- 2026-11-26 09:22 **SX-02.7** done (docs) Document the certificate — docs; grep 2; Simplex+Core green
- 2026-11-26 09:22 **SX-03.3** done (fix) Fix: the dual method answers a stall of its objective — DualStallTests pass, no known issue (1.4 s); Simplex green; Liveness deferred to the SXA gate
- 2026-11-26 09:23 **SX-04.2** done (fix) Fix: no objective value without a solution — UnboundedObjectiveTests pass; Simplex+Core green
- 2026-11-26 09:23 **SX-05.1** done (test) Test: a maximization reports its reduced costs in its own sense — passes; mutation: maximizationReportsItsOwnSense fails (12 issues), SimplexBasicsTests passes; reverted
- 2026-11-26 09:27 **GATE SXA**: lint clean; full debug suite green in 222 s, Liveness included (known issues only from staged SXB pins: 24 simplex)
- 2026-11-26 09:27 **SX-06.2** done (fix) A check of an answer that needs no factorization — DEVIATION: AnswerCheckTests copied the ~Copyable SimplexEngine (var moved = engine); rewritten to perturb the one engine and restore saved values. AnswerCheckTests pass; RefinementBasisSwapTests keeps its 10 known issues
- 2026-11-26 09:28 **SX-06.2** done (fix) A check of an answer that needs no factorization — DEVIATION: AnswerCheckTests copied the ~Copyable SimplexEngine (var moved = engine); rewritten to perturb the one engine and restore saved values. AnswerCheckTests pass; RefinementBasisSwapTests keeps its 10 known issues
- 2026-11-26 09:28 **SX-06.3** done (fix) The pass keeps the method's answer when the basis is replaced — RefinementBasisSwapTests pass, no known issue; RefinementTests + Simplex green
- 2026-11-26 09:29 **SX-06.4** done (docs) Say what the pass does with a basis it cannot factor — docs; grep 1
- 2026-11-26 09:29 **SX-07.2** done (fix) A recomputed vertex outside the tolerances is not the answer — RefinementUnprovedVertexTests pass, no known issue; Refinement suites + Simplex green
- 2026-11-26 09:29 **SX-07.3** done (docs) Say what the pass does with a vertex it cannot accept — docs; grep 1
- 2026-11-26 09:29 **SX-08.2** done (fix) The measure of an answer on the unscaled problem — UnscaledViolationTests pass; ScalingOptimalityTests keeps 8 known issues
- 2026-11-26 09:29 **SX-08.3** done (fix) Solve again without scaling when the scaled optimum does not hold unscaled — ScalingOptimality + UnscaledViolation pass, no known issue; Simplex green (0 known issues)
- 2026-11-26 09:30 **SX-08.4** done (docs) README: where the tolerances apply and what `Simplex` checks unscaled — docs; grep 1; Netlib/Corpus/IllConditioned pass; no test output contains 'without scaling'
- 2026-11-26 09:32 **SX-09.1** done (docs) README: what can be trusted beyond κ ≈ 1e11 — README docs
- 2026-11-26 09:32 **SX-09.2** done (test) Test: a generic objective on the Hilbert matrices gets a feasible point and a warning — DEVIATION + NEW FINDING: the test did not pass as the plan expected. On HilbertForm.equalityFree with the generic objective the simplex answers .unbounded (order 9: both methods without presolve/scaling; order 10: every simplex configuration and Automatic) - false, H is nonsingular so the only feasible point is H^-1 b. Same 9 answers on a pristine copy of HEAD (pre-existing, not a regression). Per SX-09 item 10 the test was kept and the false-ray expectation wrapped in withKnownIssue as a pin; everything else in the test passes (optimal answers feasible within 1e-6 and warned)

## New findings met during execution (not in VERIFICATION-FINDINGS.md)

- **N-1 (from SX-09.2)**: `Simplex` (both methods, with and without presolve/scaling, LU and sparse
  QR) and `Automatic()` answer `.unbounded` on `InstanceGenerator.hilbert(order: 10, form:
  .equalityFree)` with the objective `c_j = 0.5 + frac((j+1)/φ)`; at order 9 only the runs without
  presolve and scaling do. The system `H·x = b`, x free, has exactly one feasible point, so no ray
  exists. Reproduced identically on a pristine copy of HEAD `3130157`, so it predates the plan.
  Pinned in `IllConditionedGenericObjectiveTests.aGenericObjectiveGetsAFeasiblePointAndAWarning`
  (`withKnownIssue`, 2 known issues). No fix designed.

Read-only review of the whole diff after the last track (workflow `review-fix-plan-diff`: four
subsystem reviewers, each followed by a skeptic that tried to refute every finding; nothing built
or run; details in `logs/review-findings.json`). None of these is in the plan; none was fixed.

- **N-2 (CP-01.2, regression against HEAD, confirmed)**: `CPModel.scaledFloor` saturates at
  `.max`/`.min` when `|bound·scale| ≥ 2^63` *before* the floored division by the row's common
  divisor (`CPModel.swift:197/199` before `:204`), although the reduced side fits in Int64.
  `CPModel.init` then compares the saturated side with the reduced row's activity bounds: a binding
  `≥` side makes the model `.infeasible`, a binding `≤` side is dropped. Reproduction:
  2^23·x + 2^24·y ≥ 2^64 − 2^24, x, y integer in [0, 2^40] (reduced row x + 2y ≥ 2^41 − 2, feasible)
  → `CPSAT` answers `.infeasible`; HEAD solved it. The design text orders the steps the same way,
  so the defect is in the design as well; `ScaledFloorTests` pins saturation only with divisor 1.
  **Reproduced by running it** (probe `verification/probes/cycle-A/Slots/V240`, same code against the
  scratchpad copy of HEAD): `≥` row → `.infeasible` with both CP-SAT configurations (HEAD: optimal
  2^40 − 1); `≤` row, `CPSAT()` → stopped at the 10 s limit at 227,332 (HEAD: optimal 1,649,267,441,663,
  the bound proved by the LP worker, which now never sees the dropped row). Small-coefficient controls agree.
- **N-3 (IO-04.2, confirmed)**: `MPSFormat.write` turns a crossed range row (finite rl > ru, which
  `LPFormat.read` accepts by SX-01's design) into a feasible row: `exactRange` never returns a
  negative width, so the fallback writes `range = hi − lo < 0`, and the reader takes |R|.
  `5 <= x + y <= 3` reads back as [1, 3]. The L branch did this at HEAD already; IO-04.2's new G
  branch does it too. IO-04's proof assumes lo < hi.
- **N-4 (IO-04.3, docs, confirmed)**: the new round-trip sentences (MPSFormat header and write doc,
  README) name one exception (a range row's second bound), but a free row is dropped by the default
  reader and a finite bound or side of magnitude ≥ 1e20 comes back infinite (both pre-existing).
- **N-5 (CM-04.4, docs, confirmed)**: `CompileOptions.lowerSingletonConstraints`'s doc and README
  say a contradicting one-variable constraint makes the solve report `.infeasible`; a crossing within
  the engines' feasibility tolerance solves `.optimal` (as `LoweredConflictTests` pins).
- **N-6 (IP-09.3 / IP-10.x, docs, confirmed)**: the `crossover` doc comment and README §2.5 / defect 10
  say a limit or cancellation that stops crossover-lite at a feasible vertex gives `.noSolution`; on
  the converged path the analysis says `.optimal` with the interior point (IP-01's designed fallback,
  which IP-09's own text mentions). HANDBOOK states the actual rule. (A sibling finding — that this
  fallback answers `.optimal` on primal evidence only — was refuted as IP-01 decision 1's documented
  design; the skeptic notes it is a fair question to reopen with the owner.)
- **N-7 (PI-02.1, test support, confirmed)**: `HilbertTable` folds with `Swift.max`, which drops NaN:
  a NaN component or objective of an engine's answer prints as a finite number, so PI-02.4's stop
  condition "a measured row contains nan" cannot fire for an engine NaN (only orders 9 and 11 are not
  also covered by `IllConditionedTests`' NaN-safe checks).
- **N-8 (RT-03.1, test diagnostic, confirmed)**: `timeLimitsAreHonouredPromptly` halves 0.25 s and
  stops at 0.0039 s, never at the documented 2 ms floor; its failure message prints the halved 0.00195 s
  as "last tried". Pass/fail unaffected.
- **N-9 (MIPLIB 2017 sweep, liveness, confirmed; older than the fixes)**: `InteriorPoint()` overruns its
  time limit by more than 25× on large models. Sweep (`.corpora/miplib2017/sweep`, limit 60 s, threads 2):
  the runner was killed at its 1,620 s process timeout, with Simplex primal and dual reported at ~60 s and
  nothing after, on 7 models for the current tree (opm2-z10-s4, neos-3209462-rhin, ns1904248,
  neos-4724674-aorere, ns1116954, sorrell3, neos-5081619-ganges; 131k–187k rows) and on 12 for HEAD
  (those minus neos-4724674-aorere, plus neos8, tanglegram4, rocII-8-11, rocII-10-11,
  chromaticindex1024-7, supportcase10). **Reproduced** 2026-11-28 00:43: `Runner sorrell3.mps sorrell3 1
  60 4096 'InteriorPoint()'` (runner-current); `sample` at 30 s and 64 s shows every sample in
  `IPMWorker.run` → `startingPoint` → `factorNormalEquations` (IPMWorker.swift:454) →
  `SparseSymmetricSolver.factor` (Sparse.swift:276) → `_SparseRefactorSymmetric_Double`; RSS 3.06 GB →
  3.50 GB; still inside the call past the limit; probe killed. Cause: the gate is checked before and
  while M = AΘAᵀ is formed, but the numeric sparse factorization is one uninterruptible Accelerate call
  whose cost nothing bounds before it starts (sorrell3: m = 169,162, n = 1,024, each column in ~330
  rows, so M's pattern alone is ~Σ zⱼ²/2 ≈ 56M entries before fill; no column reaches the 30 % dense-
  column threshold). README's "Cancellation latency" limit names one factorization as the stretch that
  is not cut, but that stretch is unbounded. Side effect on the sweep: on those models the six strategies
  after `InteriorPoint()` were never run.

## Log (continued)
- 2026-11-26 09:33 **SX-10.1** done (docs) Correct the doc comment of `SparseQRBasis` — doc comment
- 2026-11-26 09:33 **SX-10.2** done (test) Test: the factorization is chosen by row count only — passes; mutation: automaticPicksByRowCountOnly fails at the boundary; reverted; Simplex green
- 2026-11-26 09:37 **GATE SX**: lint clean; full debug suite green in 230 s (known issues: the 2 of the N-1 pin only)
- 2026-11-26 09:37 **IP-01.1** done (pin) Pin: an infeasible model is answered optimal — pin reproduces: known issues in the 3 named tests only (28, 2, 6)
- 2026-11-26 09:37 **IP-01.2** done (fix) Measure a point against the problem as given — UnexplainedViolationTests pass
- 2026-11-26 09:37 **IP-03.1** done (pin) Pin: a feasible bounded model is answered "infeasible or unbounded" — pin reproduces: theSimplexFinishesWhatTheIterationCouldNot only (20)
- 2026-11-26 09:37 **IP-06.1** done (pin) Pin: a large box changes the objective that is reported as optimal — pin reproduces: aLargeBoxDoesNotChangeTheReportedOptimum (8 issues, 1 test)
- 2026-11-26 09:37 **IP-09.1** done (pin) Pin: a time limit inside the finishing simplex is answered `.feasible` — pin reproduces: aLimitInsideTheFinishingSimplexIsNeverAnsweredFeasible (12 issues)
- 2026-11-26 09:38 **IP-01.3** done (fix) An interior point stands in for the vertex only if nothing contradicts it — InfeasibleModelTests: known issues only in withoutCrossover... (6); IP target green; IllConditioned+NetlibCorpus green (2 known = N-1 pin)
- 2026-11-26 09:38 **IP-02.1** done (test) Test: a stalled run never ends in an unproven "infeasible" — StalledVerdictTests 4 pass (needs SX-02, applied)
- 2026-11-26 09:41 **IP-03.2** done (fix) With crossover, the simplex decides a run that did not converge — NonConvergenceTests pass; IP target green; IllConditioned/Liveness/B&B green
- 2026-11-26 09:41 **IP-03.3** done (test) Test: infeasible and unbounded models get the simplex's verdict — NonConvergenceVerdictTests 3 pass
- 2026-11-26 09:41 **IP-03.4** done (docs) Document who decides when the iterations do not — docs; greps 0/1/1 as required
- 2026-11-26 09:41 **IP-04.1** done (pin) Pin: large magnitudes are answered "infeasible or unbounded" without crossover — pin reproduces: withoutCrossoverTheRunIsNotBlamedOnTheModel only (12); mutation: theDefaultReachesTheOptimum fails; reverted
- 2026-11-26 09:42 **IP-04.2** done (fix) A run that proved nothing is not a status of the model — LargeMagnitudeTests pass; IP target green; IllConditioned+Liveness run after IP-05.3
- 2026-11-26 09:42 **IP-05.1** done (test) Test: the default finishes badly scaled models with the simplex — 3 pass; mutation: theDefaultFinishesWithTheSimplex fails (4 issues); reverted
- 2026-11-26 09:42 **IP-05.2** done (pin) Pin: without crossover a residual above 1e-4 is blamed on the model — pin reproduces: aResidualAboveTheCeilingIsNotBlamedOnTheModel only (5)
- 2026-11-26 09:45 **IP-05.3** done (fix) Above the ceiling the run "did not converge"; it says nothing about the model — BadlyScaled+NonConvergence pass, no known issue; IP/IllConditioned/Liveness green (also covers IP-04.2's wide filter)
- 2026-11-26 09:45 **IP-05.4** done (docs) Document what `crossover: .none` answers when the iterations do not converge — docs; greps 0/1/0 as required
- 2026-11-26 09:45 **IP-06.2** done (fix) Measure an interior point's duals and gap on the problem as given — InteriorPointCheckTests 4 pass
- 2026-11-26 09:45 **IP-06.3** done (fix) The worker can be asked to go on past its relative test — IP target green; same known-issue tests (only IP-09.1's timing pin varies 12/6/5)
- 2026-11-26 09:48 **IP-06.4** done (fix) Without crossover, optimal is claimed only for a point that holds on the problem as given — InteriorObjectiveTests pass; mutation: aLargeBox... fails (8); reverted; IP/IllConditioned/Liveness green; NetlibInteriorPointTests (convergesWithinFortyIterations) passes
- 2026-11-26 09:48 **IP-07.1** done (test) Test: an optimal interior point satisfies the rows of the model — 13 cases pass; mutation: fails for beaconfd and scagr7 exactly (2 issues); reverted
- 2026-11-26 09:49 **IP-07.2** done (test) Test: without crossover an infeasible model is no longer called optimal — InfeasibleModelTests pass, no known issue
- 2026-11-26 09:49 **IP-07.3** done (docs) Say what `primalResidual` and `dualResidual` measure — doc comment; grep 1; IP green
- 2026-11-26 09:49 **IP-08.1** done (test) Test: what `.optimal` without crossover promises on an ill-conditioned model — InteriorIllConditionedTests passes
- 2026-11-26 09:49 **IP-08.2** done (docs) Document what `crossover: .none` returns and checks — docs; greps 0/1/1
- 2026-11-26 09:49 **IP-09.2** done (fix) The strategy's answer for a stopped crossover, as a function — StoppedCrossoverRecordTests pass
- 2026-11-26 09:52 **IP-09.3** done (fix) A crossover stopped at a feasible vertex is answered `.noSolution` — StoppedCrossover suites pass, no known issue; IP/Liveness/B&B green
- 2026-11-26 09:52 **IP-10.1** done (test) Test: who decides, and that the iteration limit is a limit — 2 pass; mutation: theIterationLimitIsALimitWithEitherSetting fails (2); reverted
- 2026-11-26 09:52 **IP-10.2** done (docs) Say that the iterations never decide, and who does — docs; greps 0/1/2; IP green
- 2026-11-26 09:53 **IP-11.1** done (test) "Without looping" means a verdict before the cap; the loose netlib allowance goes — passes; mutation: infeasibleAndUnboundedAreReportedWithoutLooping fails (4) (plus 3 other IP tests); reverted; IP green
- 2026-11-26 09:54 **IP-11.2** done (test) An `.optimal` without crossover on the Hilbert systems is looked at — IllConditionedTests pass; mutation: theInteriorPointDoesNotMistakeAStallForInfeasibility fails (7); reverted; IP+IllConditioned green
- 2026-11-26 09:58 **GATE IP**: lint clean; full debug suite green in 233 s (known issues: the 2 of the N-1 pin only)
- 2026-11-26 09:58 **BB-01.1** done (pin) Pin: big-M models are reported optimal at an infeasible point — pin reproduces: roundingAnLPPointMustNotBreakARow (1 test, 8 issues)
- 2026-11-26 09:58 **BB-05.1** done (pin) Pin: a completed search reports a bound below the optimum — pin reproduces: aCompletedSearchReportsTheBoundOfWhatItPruned (6 issues)
- 2026-11-26 09:58 **BB-09.1** done (pin) Pin: one thread and several give different deterministic runs — pin reproduces: theSearchIsTheSameAtEveryThreadCount (1)
- 2026-11-26 09:58 **BB-10.1** done (pin) Pin: the report exceeds the pivots made — pin reproduces: theCountIncludesThePivotsTheProbesMade (8)
- 2026-11-26 09:58 **BB-11.1** done (pin) Pin: bound events of a parallel search can arrive stale — EventOrderTests passes; this run recorded no known issue (intermittent pin, allowed)
- 2026-11-26 09:59 **BB-01.2** done (fix) The acceptance rule, not yet called — IncumbentRuleTests pass; RoundedLPPointTests keeps 1 known-issue test
- 2026-11-26 10:00 **BB-01.3** done (fix) Fix: the rounded LP point passes the rule or the node is branched — RoundedLPPoint/IncumbentRule/UnresolvedPoint pass, no known issue; B&B + CorpusTests green
- 2026-11-26 10:00 **BB-02.1** done (pin) Pin: the incumbent's objective is the LP's and the optimum is pruned — pin reproduces (1 test with known issues)
- 2026-11-26 10:01 **BB-02.2** done (fix) Fix: offer the point's objective; close the node by the cutoff — IncumbentObjectiveTests pass; B&B green; CorpusTests run after BB-03.2
- 2026-11-26 10:01 **BB-03.1** done (pin) Pin: a rounded point that misses a row by whole units is the incumbent — pin reproduces: aRoundedPointMustMeetTheRows (14)
- 2026-11-26 10:02 **BB-03.2** done (fix) Fix: the heuristics use the acceptance rule — HeuristicIncumbentTests pass; B&B + Corpus + Metal green (Corpus also covers BB-02.2)
- 2026-11-26 10:02 **BB-03.3** done (docs) README: what a branch-and-bound incumbent satisfies — README; grep 1
- 2026-11-26 10:03 **BB-04.1** done (pin) Pin: a cost of 1e-9 gives a step of 1 and a false optimum — pin reproduces (1 test)
- 2026-11-26 10:03 **BB-04.2** done (fix) Fix: a cost is on the lattice only up to rounding, and never as 0 — ObjectiveStep (+SearchTree in target) pass; B&B green; Corpus run after BB-05
- 2026-11-26 10:04 **BB-05.2** done (fix) The workers hand the tree the bound of what they close — SlackPrunedBoundTests keeps its known issue; B&B green; Liveness run with BB-05.3
- 2026-11-26 10:07 **BB-05.3** done (fix) The driver reports the tree's bound — SlackPrunedBoundTests pass; B&B/Liveness/Corpus/BoundContract green (Corpus also covers BB-04.2)
- 2026-11-26 10:07 BB-05.3 note — BoundContractTests filter matched no test at this point (suite does not exist yet)
- 2026-11-26 10:07 **BB-06.1** done (pin) Pin: a stop inside the root's expansion drops the root's bound — pin reproduces: aStopDuringTheRootsExpansionKeepsTheRootsBound (9)
- 2026-11-26 10:07 **BB-06.2** done (fix) Fix: an interrupted root hands over its LP bound — RootStopBoundTests pass; B&B green
- 2026-11-26 10:08 **BB-07.1** done (test) Test: the loose-gap bound on both cutoff paths — 2 cases pass; mutation: case false fails on its last expectation (bound >= best - 1e-6), case true passes; reverted
- 2026-11-26 10:09 **BB-07.2** done (test) Test: every closing site hands over a bound — passes; mutation: fails on the pruned expectations of the slack cases (lines 128/131/132/136), step control holds; reverted; B&B green
- 2026-11-26 10:09 **BB-08.1** done (test) Test: the degrade-then-stop rule at the node pool — 4 pass; mutation: the 2 named tests fail (and withNothingLeftToDrop... too), old BranchAndBoundLimitsTests + L7MemoryBudgetTests still pass under it; reverted
- 2026-11-26 10:10 **BB-08.2** done (test) Test: two kilobytes must stop the search — passes; mutation: memoryBudgetDegradesThenStops fails (status not memoryBudget, no open nodes); reverted
- 2026-11-26 10:13 **BB-08.3** done (test) Test: sixteen megabytes that bind — passes; mutation (BB-08.1's): fails on tight.status; reverted; B&B + Liveness green
- 2026-11-26 10:14 **BB-09.2** done (fix) Fix: deterministic probes always run on private engines — DeterminismAcrossThreadsTests pass; B&B green
- 2026-11-26 10:14 **BB-10.2** done (fix) A probe that reports its pivots — CountedProbeTests pass; LPIterationCountTests keeps its known issue
- 2026-11-26 10:14 **BB-10.3** done (fix) Fix: the search adds up what its probes report — LPIterationCount + CountedProbe pass, no known issue; B&B green (0 known issues); Liveness with BB-11.2
- 2026-11-26 10:17 **BB-10.4** done (docs) Docs: the published pivot counts predate the fix — README; grep 1
- 2026-11-26 10:17 **BB-11.2** done (fix) Fix: the tree queues its events and one task delivers them — EventOrder + EventQueue pass, no known issue; B&B + Liveness green (also covers BB-10.3)
- 2026-11-26 10:17 **BB-12.1** done (test) Test: the relation between `bound` and `objectiveValue`, engine by engine — BoundContractTests 4 pass
- 2026-11-26 10:17 **BB-12.2** done (docs) Docs: what `bound` is, for every engine — doc comment; builds; BoundContract passes
- 2026-11-26 10:17 **BB-13.1** done (pin) Pin: a search that ends at the limit is reported as stopped — pin reproduces: 2 wrapped tests record known issues (2 and 8)
- 2026-11-26 10:19 **BB-13.2** done (fix) Fix: what ends a search is applied before the node limit — NodeLimitBoundaryTests pass; B&B + Liveness green
- 2026-11-26 10:20 **BB-14.1** done (test) Test: an unbounded relaxation is answered `.infeasibleOrUnbounded` — 2 pass; mutation: anUnboundedRelaxationIsAnsweredInfeasibleOrUnbounded fails (12); reverted
- 2026-11-26 10:20 **BB-14.2** done (docs) Docs: both sources of `.infeasibleOrUnbounded` — docs; build + tests pass. PLAN SLIP: done-when expects grep 'homogeneous self-dual' = 0 but the package's own REPLACE text contains that phrase mid-line (count 1); 'self-dual' = 1 as expected; old wording gone
- 2026-11-26 10:24 **GATE BB**: lint clean; full debug suite green in 231 s (known issues: the 2 of the N-1 pin only)
- 2026-11-26 10:24 **CP-01.1** done (pin) Pin: bounds and row sides at 2^50 and more are widened — pin reproduces: 4 tests with known issues
- 2026-11-26 10:24 **CP-05.1** done (pin) Pin: the store closes the gap 49 steps early; two models are `.optimal` off the optimum — pin reproduces: 2 tests with known issues
- 2026-11-26 10:24 **CP-06.1** done (pin) Pin: a propagation runs past the memory budget — pin reproduces: aPropagationThatOutgrowsTheMemoryBudgetStops (2 issues)
- 2026-11-26 10:24 **CP-01.2** done (fix) Add `CPModel.scaledFloor` (nothing calls it yet) — ScaledFloorTests pass; BoundConversion keeps its 4 known-issue tests
- 2026-11-26 10:35 **CP-01.3** done (fix) Column bounds are read exactly — DEVIATION (test only; source as designed). The plan's BoundConversionTests had two slips that made this done-when fail: (1) the helper passed the cost as CompiledLP.c with sense .maximize, but c is the minimization form, so every 'maximize: true' solve minimized (high returned the lower bound; capped returned 2^50); the helper now builds with zero cost and calls withObjective(cost) (the API for the model's own sense, as in CP-05's helper). (2) With the sign right, max x over 10 values at 2^50/2^52 stops at lower+1 with bound = upper: CP-SAT's relative gap 1e-4·|objective| (~1e11 here; kept by CP-05 rule 2) accepts it — probe: [1001,1010] exact, [100001,100010] stops at 100002. The 'high' solve now uses withObjective([1], constant: -upper) so |objective| < 10 and the plan's assertion high.primal == [upper] stands verbatim. Departs from §3.5's letter (revert on failing done-when): kept because both causes are in the test, the oracle is unchanged and reverting would block CP-02/03/04. Done-when now holds: BoundConversionTests passes with 2 known-issue tests (rowSides 3, anOptimumSatisfies 5 incl. capped → 2^50+6 as the finders saw); AcceptanceTests passes.
- 2026-11-26 10:36 **CP-01.4** done (fix) Row sides are read exactly, in the model and in the LP worker — BoundConversionTests passes with no known issue (7 tests); ZTronLPCPSATTests passes (102 tests; 4 known issues = staged pins GapRuleTests, PropagationStrideTests). Test file carries the CP-01.3 deviation (helper sign, objective constant on 'high').
- 2026-11-26 10:47 **CP-02.1** done (pin) Pin: unreadable coefficients are accepted and rounded — pin reproduces: 3 tests with known issues (rejections 6, theSolveReportsUnsupported 1, aLargeDecimal 1 via integralScale). Note: the helper 'row' has the CP-01.3 sign slip (cost passed as CompiledLP.c with .maximize), so the solve-level 'max x' check of aLargeDecimal is vacuous here; corrected at CP-02.3. Correcting it at the pin stage makes the pinned solves on the unfixed code run > 10 min (stopped), so the pin keeps the plan's text.
- 2026-11-26 10:48 **CP-02.2** done (fix) Add `CPModel.scaledInteger` (nothing calls it yet) — ScaledIntegerTests passes; CoefficientReadingTests still 3 known-issue tests
- 2026-11-26 10:49 **CP-02.3** done (fix) Coefficients are read with `scaledInteger`; `snapTolerance` goes — done-when holds as written (CoefficientReadingTests 5 tests, no known issue; ZTronLPCPSATTests 107 tests, 4 known issues = staged pins). DEVIATION (test only): then corrected the 'row' helper's sign slip as in CP-01.3 (withObjective), so aLargeDecimalIsReadExactly's 'max x' solve really maximizes; CoefficientReadingTests still passes, 5 tests, no known issue.
- 2026-11-26 10:49 **CP-02.4** done (docs) Document the conversion rule — build passes; grep prints 1
- 2026-11-26 10:56 CP-02.3 note — Sign correction of the 'row' helper WITHDRAWN during CP-03.1: with it, a coefficient-reading regression (CP-03.1's mutation) makes theSolveReportsUnsupported / aLargeDecimalIsReadExactly search without end (>400 s, stopped) instead of failing. The helper is the plan's text again; aLargeDecimal's 'max x' solve check stays vacuous (minimizes) — reported as a test weakness.
- 2026-11-26 10:56 **CP-03.1** done (test) `scalingToleratesFloatingPointNoiseOnly` reaches the magnitudes of the finding — AcceptanceTests passes; MUTATE: scalingToleratesFloatingPointNoiseOnly fails on exactly the four new '== nil' lines (262, 263, 265, 266) and CoefficientReadingTests fails; reverted, green again
- 2026-11-26 10:57 **CP-03.2** done (test) `columnBoundsRoundInward` and `largeButRepresentableDataIsAccepted` at the limits — AcceptanceTests passes; MUTATE: columnBoundsRoundInward fails on the 'large' lines (218, 219) and BoundConversionTests fails (incl. the corrected 'high' check of CP-01.3, so it is not vacuous); reverted, green again
- 2026-11-26 10:59 **CP-03.3** done (test) `dataNearTheLimitsOfInt64IsHandled` uses data at 2^52 — DEVIATION (test only), same cause as CP-01.3 (2): as written the test failed — min −x−y at 4.5e15 without the LP worker stops at its first point −2^52, which the relative gap 1e-4·|objective| accepts. Added c0 = 2^52+5 (|objective| < 20) and expect objectiveValue == 0, the same fact x + y = 2^52+5. Then LPPropagatorTests passes (18), ZTronLPCPSATTests passes (107; 4 staged known issues). Check: under CP-03.2's mutation (widened bounds) the corrected expectation fails for both LP settings; reverted.
- 2026-11-26 11:00 **CP-04.1** done (test) Pin the documented limit of 2^53 on both sides — DEVIATION (test only), same two causes as CP-01.3: the 'column' helper passed c = [1] with .maximize (minimized; high returned p53-10), and with the sign right the relative gap stops at p53-9. Helper now c = [maximize ? -1 : 1]; 'high' uses withObjective([1], constant: -(p53-1)); assertion high.primal == [p53 - 1] verbatim. BoundLimitTests passes; MUTATE: boundsBelowTheLimitAreAcceptedAndExact fails — at distance 1 with the thrown 'too large' error, which ends the test, so distances 2-4 are not reached individually (plan wording slip); reverted; ZTronLPCPSATTests passes (109; 4 staged known issues).
- 2026-11-26 11:01 **CP-05.2** done (fix) The gap that ends the search is the relative one; the bound never passes the incumbent — GapRuleTests passes, 3 tests, no known issue; ZTronLPCPSATTests passes (109 tests; 2 known issues = staged CP-06.1 pin)
- 2026-11-26 11:02 **CP-05.3** done (fix) Remove the unused absolute gap from `IncumbentStore` — ZTronLPCPSATTests passes with the same counts (109 tests, 2 known issues)
- 2026-11-26 11:02 **CP-05.4** done (docs) Docs: what CP-SAT's `.optimal` proves — build passes; ZTronLPCPSATTests passes (109, 2 staged known issues)
- 2026-11-26 11:02 **CP-06.2** done (fix) `propagate(stride:)` can pause and resume (nothing passes a stride yet) — PropagationStrideTests passes, 2 tests, 1 test with known issues (the CP-06.1 pin, 2 issues as before); InternalsTests passes (12)
- 2026-11-26 11:05 **CP-06.3** done (fix) The search loop propagates in strides and checks its limits between them — PropagationStrideTests passes, 3 tests, no known issue; ZTronLPCPSATTests passes (111, no known issue); ZTronLPLivenessTests passes (24); MUTATE: aTimeLimitEndsALongPropagation and aPropagationThatOutgrowsTheMemoryBudgetStops fail; reverted, green
- 2026-11-26 11:06 **CP-07.1** done (fix) `winningWorker` names the prover, else the worker whose solution is returned — WinningWorkerTests passes (2); MUTATE: theRuleNamesTheWorkerWhoseSolutionIsReturned fails (and theEventSourceAndTheFieldAgree); reverted; ZTronLPCPSATTests passes (113)
- 2026-11-26 11:06 **CP-08.1** done (test) Test: `bound` on `.optimal`, within the gap and after a complete proof — BoundOnOptimalTests passes (2)
- 2026-11-26 11:06 **CP-08.2** done (docs) Docs: what `bound` is on a CP-SAT result — build passes; BoundOnOptimalTests passes (2)
- 2026-11-26 11:07 **CP-09.1** done (test) SATLIB tests record a known issue when files are missing — empty ZTRONLP_CORPORA: SATTests/satlib passes, 3 tests, 4 known issues, nothing skipped; with .corpora/satlib: the 'SATTests' filter (which also matches the CPSAT module) passes, 115 tests, no known issue
- 2026-11-26 11:11 **GATE CP**: build clean (-warnings-as-errors); lint clean; full debug suite green in 232 s, 13 targets, 763 tests (known issues: the 2 of the N-1 pin only)
- 2026-11-26 11:14 RT-01.10 note — BEFORE (tree through CP, before RT-01.1; 11:13, load 2.5 decaying from the CP gate, nothing else running; log logs/rt0110-before.log): dense-detail 6500 1.0 — iteration gaps 609 ms (start→iteration 0) and 567 ms, time-limit overshoot 291 ms; ipmdense cancel latency 374 / 269 / 272 ms (finding: 141–663 ms); presolve-ipm 819 / 796 ms; presolve (simplex) 160 / 183 ms.
- 2026-11-26 11:14 **RT-01.1** done (fix) `WorkGate.pendingStop` — PendingStopTests passes (1)
- 2026-11-26 11:14 **RT-01.2** done (fix) `ztlp_dtrsm` in the shim — build passes (-warnings-as-errors)
- 2026-11-26 11:14 **RT-01.3** done (fix) A dense Cholesky that asks its gate — InterruptibleCholeskyTests passes (4)
- 2026-11-26 11:15 **RT-01.4** done (pin) Pin: a stop inside an iteration and inside the set-up is not honoured — pin reproduces: 3 known issues (aStopRaisedDuringAnIterationEndsThatIteration 2 cases, aSolveWhoseLimitHasPassedSetsNoWorkerUp 1)
- 2026-11-26 11:15 **RT-01.5** done (fix) The worker asks its gate inside an iteration — InteriorPointStopTests passes, 3 tests, 1 known issue (pin 2); ZTronLPInteriorPointTests passes (58; the same 1 known issue)
- 2026-11-26 11:15 **RT-01.6** done (fix) Presolve and scaling take a question — SetUpStopTests passes (2); ZTronLPCoreTests passes (225)
- 2026-11-26 11:18 **RT-01.7** done (fix) The interior point's set-up honours a stop — COMPILE FIX (plain, local, §3.5): 'conditional initialization or destruction of noncopyable types' in IPMWorker.init — the package's new throw inside the pattern loop and the existing throw of the sparse analysis left different stored properties initialized. All stored properties are now assigned after the last throw (locals first; same values, same order of work). Then InteriorPointStopTests passes, 3 tests, no known issue; ZTronLPInteriorPointTests passes (58); ZTronLPBranchAndBoundTests passes (63).
- 2026-11-26 11:20 **RT-01.8** done (fix) The simplex's set-up honours a stop — SimplexStopTests passes (1); ZTronLPSimplexTests passes (86); ZTronLPLivenessTests passes (24)
- 2026-11-26 11:20 **RT-01.9** done (docs) README: the new entry points and what a stop still waits for — both greps print 1
- 2026-11-26 11:22 **RT-01.10** done (gate) Measure latency and the cost of the blocked Cholesky — AFTER (tree through RT-01.9; 11:22, load 2.4 settling; log logs/rt0110-after.log; before: logs/rt0110-before.log): dense-detail 6500 1.0 — warning→iteration 0 628 ms after vs 609 ms before (ratio 1.03 ≤ 1.3), time-limit overshoot 2 ms (291 before); ipmdense cancel latency 5.8 / 3.0 / 1.1 ms (before 374 / 269 / 272; finding 141–663 ms); presolve-ipm 47.8 / 7.5 ms (before 819 / 796); presolve 49.4 / 2.2 ms (before 160 / 183). Only one iteration fits in 1 s at m = 6500, so the gap compared is warning→iteration 0 in both runs. The plan asks for both outputs in RT-01.9's commit message: nothing is committed (owner's call); they are in the two logs and here.
- 2026-11-26 11:23 **RT-02.1** done (pin) Pin: a stopped solve is analyzed all the same — pin reproduces: 2 known issues (aCancelledSolveIsNotAnalyzed, aSolveThatRanOutOfTimeIsNotAnalyzed)
- 2026-11-26 11:23 **RT-02.2** done (fix) A report can say that it was stopped — ZTronLPConditioningTests passes
- 2026-11-26 11:23 **RT-02.3** done (fix) The analyzer checks a gate between its parts — AnalysisStopTests passes (2); ZTronLPConditioningTests passes (37)
- 2026-11-26 11:25 **RT-02.4** done (fix) `Conditioned` gives the analysis what is left of the time limit — ConditionedStopTests passes, 3 tests, no known issue; ZTronLPOptimizerTests passes (31); ZTronLPLivenessTests passes (24)
- 2026-11-26 11:25 **RT-02.5** done (docs) README: the report of a stopped solve — both greps print 1
- 2026-11-26 11:29 **RT-03.1** done (test) A limit must stop the solve — debug: timeLimitsAreHonouredPromptly passes; release: passes; MUTATE (release): fails 'no limit from 0.25 s down to 0.002 s stopped the solve' in all 3 runs; reverted, release passes; swift test -c release --filter ZTronLPLivenessTests passes (24 tests, 83 s). Note: 'swift build -c release --build-tests' cannot resolve the @testable imports; 'swift test -c release' builds fine (58 s).
- 2026-11-26 11:30 **RT-04.1** done (pin) Pin: a portfolio runs more strategies at once than it has threads — pin reproduces: 3 tests, 2 known issues (moreStrategiesThanThreads…, withOneThread…); control 2 s
- 2026-11-26 11:30 **RT-04.2** done (fix) The thread share of a portfolio as a function — PortfolioThreadsTests passes, 4 tests, 2 known issues
- 2026-11-26 11:30 **RT-04.3** done (fix) Run at most `threads` strategies at a time — PortfolioThreadsTests passes, 4 tests, no known issue (2.0 s); ZTronLPOptimizerTests passes (35)
- 2026-11-26 11:31 **RT-04.4** done (test) Tests: what a waiting strategy gets, and when it does not start — PortfolioThreadsTests passes, 8 tests, no known issue; MUTATE: afterAConclusionNoWaitingStrategyStarts and aWaitingStrategyRunsWhenTheOnesBeforeItDoNotConclude fail (only these); reverted, green
- 2026-11-26 11:31 **RT-04.5** done (test) Test: the interior point's own tasks stay within the budget of the solve — InteriorPointThreadsTests passes (2 tests = 7 cases); MUTATE: the cases with 2, 3, 4, 8 and 12 threads fail; reverted, green
- 2026-11-26 11:31 **RT-04.6** done (docs) Docs: what `threads` counts, and how a portfolio shares it — build passes; grep prints 1 for each file; PortfolioThreadsTests (8) and SolveTypesTests (23) pass
- 2026-11-26 11:32 **RT-05.1** done (pin) Pin: the first inconclusive result to arrive is returned, not the best — pin reproduces: 5 tests, 12 known issues (theBestIncumbent… 8, equalIncumbents… 2, anIncumbentWithoutAUsableObjective… 2)
- 2026-11-26 11:32 **RT-05.2** done (fix) Return the best of what came back — PortfolioRankingTests passes, 6 tests, no known issue (3.7 s); ZTronLPOptimizerTests passes (45)
- 2026-11-26 11:32 **RT-05.3** done (docs) Docs: what "the best of what came back" means — build passes; grep prints 1 for each file
- 2026-11-26 11:32 **RT-06.1** done (pin) Pin: a model that does not compile reports nothing — pin reproduces: 3 tests, 16 known issues (aModelThatDoesNotCompileStillFinishesOnce)
- 2026-11-26 11:32 **RT-06.2** done (fix) Report a compile error as an exit of the solve — ModelSolveEventsTests passes, 3 tests, no known issue; ZTronLPCoreTests passes (228)
- 2026-11-26 11:33 **RT-06.3** done (test) Test: every exit that throws finishes once, with every strategy — L10ThrowingExitTests passes (2); MUTATE: aModelThatDoesNotCompileFinishesOnceWithEveryStrategy fails for every strategy (66 issues, 3 per strategy); reverted, green; L10EventOrderTests passes (2)
- 2026-11-26 11:33 **RT-06.4** done (docs) Docs: the typed solve and its events — grep prints 1
- 2026-11-26 11:33 **RT-07.1** done (pin) Pin: two strategies of a portfolio call the listener at once — pin reproduces: 2 tests, 3 known issues (theListenerIsNeverCalledForTwoEventsAtOnce 2, everyListener…SameSequence 1)
- 2026-11-26 11:33 **RT-07.2** done (fix) The relay: one queue, one delivering task — PortfolioEventOrderTests passes, 4 tests, 3 known issues
- 2026-11-26 11:36 **RT-07.3** done (fix) Fix: the strategies of a portfolio report through the relay — PortfolioEventOrderTests passes, 4 tests, no known issue; ZTronLPOptimizerTests passes (49); ZTronLPLivenessTests passes (26)
- 2026-11-26 11:36 **RT-07.4** done (docs) Docs: the order of events, in a portfolio and in general — build passes; grep prints 1; PortfolioEventOrderTests passes (4)
- 2026-11-26 11:36 **RT-08.1** done (test) Test: a Metal device without working kernels fails — ZTronLPMetalTests passes (29); MUTATE: aMachineWithADeviceHasWorkingKernels fails ('shader compilation failed … expected unqualified-id') and BatchedActivityTests / ReducedCostScanTests are reported skipped; reverted, green
- 2026-11-26 11:37 **RT-08.2** done (test) Test: the kernel suites are skipped only on a machine without a device — ZTronLPMetalTests passes, 30 tests, none skipped; MUTATE: every test of BatchedActivityTests (8) and ReducedCostScanTests (9) fails, none skipped (plus aMachineWithADeviceHasWorkingKernels); reverted, passes again
- 2026-11-26 11:37 **RT-09.1** done (pin) Pin: a row bound beyond ±3e38 rejects a feasible point — pin reproduces: 2 tests, 4 known issues (aBoundBeyondSinglePrecisionNeverRejectsAFeasiblePoint)
- 2026-11-26 11:38 **RT-09.2** done (fix) Where the screen's verdict may be used — ScreenDomainTests passes (2); ScreenBeyondFloatRangeTests as after RT-09.1 (4 known issues)
- 2026-11-26 11:38 **RT-09.3** done (fix) Fix: a GPU flag rejects a point only inside the domain — ScreenBeyondFloatRangeTests passes, no known issue; ZTronLPMetalTests passes (34); grep prints 1
- 2026-11-26 11:42 **GATE RT**: build clean (-warnings-as-errors); lint clean; full debug suite green in 237 s, 13 targets, 810 tests (known issues: the 2 of the N-1 pin only)
- 2026-11-26 11:43 **PI-01.1** done (test) The slow MIPLIB cases are tests of their own, skipped visibly in a debug build — MIPLIBCorpusTests (debug, ZTRONLP_SLOW_TESTS unset) passes, 8 tests: the three *OnTheSlowInstances tests skipped with the reason, the originals with 6, 3 and 2 cases; MUTATE: theSplitIsTheOneTheHandbookStates fails; reverted, passes. Release run of MIPLIBCorpusTests: done with the release corpus suites after the last track.
- 2026-11-26 11:44 **PI-01.2** done (docs) The documents say which cases a debug run and the sanitizer skip — greps print 1 for HANDBOOK.md, ci.yml and README.md; ZTronLPIntegrationTests passes (22 tests; the 2 known issues of N-1)
- 2026-11-26 11:45 **PI-02.1** done (test) A generator of the Hilbert table in the test support target — HilbertTableTests passes (2), no known issue; MUTATE: aRowCountsEveryAnswerWithAWarning fails on warnedByEngine (and the totals derived from it); reverted, green
- 2026-11-26 11:45 **PI-02.2** done (pin) Pin: the README table is compared with the generator's — pin reproduces: 1 known issue (the README table differs from the generator's)
- 2026-11-26 11:45 **PI-02.3** done (docs) README §5 says in words what the last column counts and what the entries mean — grep 'whatever the warning says' 1, 'The warnings at orders 5 and 6' 0; ReadmeHilbertTableTests passes with 1 known issue
- 2026-11-26 11:46 **PI-03.1** done (script) `lint.sh` lints the tree it is given; a self-test of what it rejects today — self-test: 13 violations rejected, 12 look-alikes accepted; all cases pass; lint: all rules hold
- 2026-11-26 11:46 **PI-03.2** done (script) C2: a global `var` at file scope and a stored `static var`, in every spelling — stage 1 (self-test cases with the old lint.sh): exit 1, seven 'FAILED  not rejected' (the new C2 cases); stage 2: 20 violations rejected, 12 look-alikes accepted, all cases pass; lint: all rules hold
- 2026-11-26 11:46 **PI-03.3** done (script) C3: every `@unchecked`, with its invariant directly above, in `Tests/` too — stage 1: exit 1, four 'FAILED  not rejected' (C3 cases, one in Tests/); stage 2: 24 rejected, 12 accepted, all pass; lint lists the tree's one @unchecked (Sparse.swift:329, with its invariant) and prints 'lint: all rules hold'
- 2026-11-26 11:46 **PI-03.4** done (script) C6: every blocking spelling, in `Tests/` too; the header says what is checked — stage 1: exit 1, nine 'FAILED  not rejected' (C6 cases, two in Tests/); stage 2: 33 rejected, 12 accepted, all pass; lint: all rules hold (no line of the package reported)
- 2026-11-26 11:46 **PI-03.5** done (script) CI runs the lint self-test; HANDBOOK says what the lint covers — ci.yml: 'Lint self-test' step with 'run: bash Scripts/lint-selftest.sh' directly after the lint step; self-test and lint pass
- 2026-11-26 11:47 **PI-04.1** done (script) The script honours `ZTRONLP_CORPORA`; a self-test of where the corpus goes — self-test: four ok lines, all cases pass; MUTATE: 'FAILED  ZTRONLP_CORPORA: exit 97' (the stub curl was called), exit 1; reverted, passes. fetch-miplib.sh itself not run (it downloads).
- 2026-11-26 11:47 **PI-04.2** done (script) CI runs the fetch self-test — ci.yml: the step sits between 'Toolchain' and 'Build, warnings as errors'; self-test passes
- 2026-11-26 11:47 **PI-04.3** done (docs) `fetch-satlib.sh` says what the tests do without the corpus — grep 'are skipped' prints nothing; bash -n exits 0
- 2026-11-26 11:48 **PI-05.1** done (test) The row duals and the duality gap of every constructed instance are checked — FixtureTests passes (3); MUTATE: constructedInstancesAreFeasibleAndComplementary fails on the 'row above its lower bound' expectation (and the duality gap); the old test (pre-package file put back instead of git stash) passes under the same mutation; reverted; ZTronLPTestSupportTests passes (5)
- 2026-11-26 11:48 **PI-06.1** done (pin) Pin: the manifest and the `import` lines are held against each other — LayeringTests passes, 2 tests, 1 known issue; MUTATE (both blocks): aLayerImportsOnlyTheLayersBeneathIt fails with 'ZTronLPConditioning (layer 3) imports ZTronLPSimplex (layer 3)', the other test keeps its 1 known issue; reverted: Package.swift has no diff, ConditioningAnalyzer.swift is back to its pre-mutation content (its remaining diff vs HEAD is RT-02.3's)
- 2026-11-26 11:49 **PI-06.2** done (fix) CP-SAT is given only what it imports; the manifest says what `swift-collections` is for — build passes; LayeringTests passes, no known issue; ZTronLPCPSATTests passes (115)
- 2026-11-26 11:49 **PI-06.3** done (docs) HANDBOOK names the one import inside a layer — grep prints 1; LayeringTests passes
- 2026-11-26 11:49 **PI-06.4** done (docs) The specification's sentence points to the exception — default of §5.3 (apply); grep prints 1; ZTronLPTestSupportTests passes (7)
- 2026-11-26 11:50 **PI-07.1** done (test) The warning asked for is one that names the conditioning — IllConditionedTests passes (the 2 known issues of N-1); MUTATE: beyondDoublePrecisionNothingIsCalledInfeasible fails for the 8 labels with InteriorPoint() (orders 10/12 × 4 forms) and no Simplex label; the old test (pre-package file in place of git stash) passes under the same mutation; reverted, green
- 2026-11-26 11:52 **PI-08.1** done (test) The three node engines, each at three worker counts, must agree — mixedModelsAgreeAcrossStrategiesAndWorkerCounts passes (0.64 s); under the mutation 24 issues at BranchAndBoundTests.swift:220, all 'primal simplex'; pre-package test under the same mutation passes (0.19 s); mutation reverted; ZTronLPBranchAndBoundTests 63 tests/25 suites pass (14.2 s)
- 2026-11-26 11:52 **PI-09.1** done (docs) README: a full debug run of these sources was green — grep 'no single full debug run' = 0; grep 'was green: all 546 tests, in 250 s' = 1
- 2026-11-26 11:53 **PI-10.1** done (fix) The harness says which samples are latencies — LivenessHarnessTests 2 tests pass; ZTronLPTestSupportTests 9 tests/4 suites pass
- 2026-11-26 12:02 **PI-10.2** done (fix) The benchmark and the L1 tests take their quantiles over latencies only — build --build-tests -warnings-as-errors ok; L1CancellationLatencyTests 3 tests pass (100.6 s); debug 'swift run ZTronLPBenchmarks latency' prints column 'measured' and 'all engines: p99 4.92 ms, max 5.39 ms over 228 measured of 240 solves' (log logs/pi102-bench-latency.log, debug timings not recorded)
- 2026-11-26 12:02 **PI-10.3** done (docs) README and HANDBOOK say what a latency sample is — README grep = 1; HANDBOOK grep = 1
- 2026-11-26 12:03 **PI-11.1** done (script) The Thread Sanitizer job's comment says what it runs — grep 'threads = 8' ci.yml = 0; context.threads in IntegrationTests = 0; threads=8/[1,2,8] in BB/CPSAT/Liveness tests = 4 lines
- 2026-11-26 12:07 **GATE PI**: build clean (-warnings-as-errors); lint clean; full debug suite green in 238 s, 13 targets, 821 tests (known issues: the 2 of the N-1 pin, and the 1 of the PI-02.2 pin that PI-02.4 removes; skipped: the three *OnTheSlowInstances tests, as PI-01.1 designs)
- 2026-11-26 12:12 **RELEASE CORPUS SUITES** (`swift test -c release --filter 'ZTronLPIntegrationTests|ZTronLPLivenessTests'`, corpora present): rc 0 in 230 s (build 50 s). Liveness 26 tests/11 suites pass; integration 23 tests/7 suites pass with 4 known issues: mod008 in cpSatWithoutTheLPPropagatorOnTheSlowInstances (the documented 60 s limit without the LP propagator), the 2 of N-1, the 1 of the PI-02.2 pin. Nothing skipped: the slow MIPLIB cases ran (B&B 6+4, CP-SAT 3+4, without LP propagator 2+4). Log logs/release-corpora.log
- 2026-11-26 12:26 **THREAD SANITIZER JOB** (ci.yml thread-sanitizer: `ZTRONLP_LATENCY_SCALE=20 swift test --sanitize=thread --filter 'ZTronLPIntegrationTests|ZTronLPLivenessTests|ZTronLPBranchAndBoundTests|ZTronLPCPSATTests'`, corpora present): rc 0 in 770 s; 0 ThreadSanitizer reports. Liveness 26/11 suites, integration 23/7 (3 known issues: the 2 of N-1, the 1 of the PI-02.2 pin), CP-SAT 115/16, branch and bound 63/25, all pass; the three *OnTheSlowInstances tests reported skipped with their reason, as designed. Log logs/tsan.log
- 2026-11-26 12:56 **PI-12.1** done (gate) One full benchmark run of the final tree — Run 2026-11-26 12:47-12:53 (330 s), release, corpora present (.corpora; fetch scripts not run: they download). Log logs/bench-release.log (copy of $TMPDIR-style log in the scratchpad), six '(name: …)' lines, no 'not fetched'. uptime before 1.56 1.65 2.55, after 9.64 7.83 5.28. PLAN SLIP: 'the load average stayed below 2' cannot hold for this benchmark — its own workers keep ~8 cores busy (load up to 16.7 during CP-SAT); taken instead: load < 2 before the start, and other processes' CPU sampled every 15 s (logs/bench-release-load.txt) stayed <= 0.31 cores during the run. Also: '2>&1 | tee' captures three SwiftPM build lines before the benchmark's own first line.
- 2026-11-26 12:56 **PI-12.2** done (gate) Netlib and transport tables — No count differs (benchtables.py compare: every pivot, IPM iteration, crossover pivot and refactorization of the netlib and transport tables equals the log's), so no count to attribute to SX-03 or SX-08: none. Statuses all optimal; totals 0.106 / 0.088 / 0.037 s (<= 2 / 2 / 3 s), transport 0.591-2.776 s (<= 10 s). Seconds replaced; largest max rel. error 1.3e-11 (unchanged); README Summary rows 1-4 and HANDBOOK summary rows 1-4 updated. Not in the package and left: README's 'three times faster' (now 2.6x dual, 2.9x primal).
- 2026-11-26 12:56 **PI-12.3** skipped (gate) MIP table, the node-engine ratio and its doc comment — STOP (plan stop condition: more LP pivots per node than the README row; BB-10 predicts fewer). Nothing changed. Figures (LP it / nodes, README row -> this run): stein45 dual 343,009/54,744 = 6.27 -> 327,284/51,414 = 6.37; enigma primal 93,600/2,674 = 35.0 -> 22,611/410 = 55.1; enigma dual 157,026/5,001 = 31.4 -> 141,055/4,352 = 32.4; misc03 primal 35,409/667 = 53.1 -> 34,248/517 = 66.2; misc03 dual 34,441/1,214 = 28.4 -> 30,628/539 = 56.8. In all five the total LP pivots fell; the node count fell more. Every other condition holds: 20 runs optimal at the reference objective, slowest 16.74 s, no node count above twice its row (largest 1.12x). New it ratios would be 0.16 to 2.84.
- 2026-11-26 12:57 **PI-12.4** done (gate) CP-SAT, Metal and latency tables — CP-SAT statuses as the README rows (7/7 optimal; without the LP propagator 5 optimal, mod008 and p0201 stopped at 60 s): rows and README Summary rows 6-7 replaced (row 7 reads as before). Metal: first five columns and Summary row 8 replaced; 'Over eleven runs' kept; REPORT: the 3,000,000-column speed-up 2.36x lies outside its eleven-run range 1.17x to 2.30x (the other two inside). Latency: all-engines p99 4.42 ms <= 50 ms; six-column header, rows from the log, last row 'All 211 measured of 240', Summary row 9 quiet half p99 4.42 ms / worst 5.51 ms; the plan's EDIT applied. HANDBOOK (in the package's Files) summary rows 6-9 updated the same way. Done-when: grep 'rows below predate' = 0; six columns in every latency row. Left (outside the package): README §4 defect 1 still says mod008 stops at 329 (this run 327); HANDBOOK's full-output block is PI-12.5's.
- 2026-11-26 12:57 **PI-12.5** skipped (gate) Memory table, HANDBOOK's full output, and "How current the tables are" — Not applied: PI-12.3 ended with a stop (the package runs only if PI-12.2 to PI-12.4 all ended without one). Left as they are, for the owner: README memory table (this run: 21 / 123 / 934 / 934 / 1,411 MB), HANDBOOK's full-output block (old run), README 'How current the tables are' and HANDBOOK's paragraph on the old run.
- 2026-11-26 13:05 **PI-12.6** skipped (gate) One full debug run of the tests; README quotes its counts — STOP (plan stop condition: K > 0 with a known issue no section says it leaves). Run 13:01-13:05 on a quiet machine (load 1.47 at start): exit=0, D=240 s, T=13, N=821, S=3 (the three *OnTheSlowInstances tests), K=2 (not counting ReadmeHilbertTableTests): 'aGenericObjectiveGetsAFeasiblePointAndAWarning recorded a known issue with order -> 9 / order -> 10 at IllConditionedTests.swift:240: Expectation failed: falseRays.isEmpty' (N-1). README rows not changed; the figures the owner would write: '821 in 13 targets, debug build (3 skipped: the slow MIPLIB 3 cases).' and 'A full debug run of the final tree on 26 November 2026 was green: all 821 tests, in 240 s'. Log logs/pi126-full-debug.log.
- 2026-11-26 13:11 **PI-12.7** done (gate) The release run that the row "Tests" quotes — Release run of the eight targets (filter as in the package): exit 0 in 232 s, nothing skipped (slow MIPLIB cases ran). Known issues, not counting ReadmeHilbertTableTests: 3 — mod008 in cpSatWithoutTheLPPropagatorOnTheSlowInstances (defect 1) and the 2 of N-1 (orders 9, 10). README 'Tests' row now says 'three recorded known issues' and names each. Log logs/pi127-release8.log.
- 2026-11-26 13:13 **PI-02.4** done (docs) Regenerate the ten rows from the generator, after everything else, and remove the wrapper — Wrapper removed; step 2 failed as expected with mismatches only at orders 4 (0 -> 4 of 12) and 5 (3 -> 4 of 12) in the warning column; no 'every solve ends optimal' message; no nan/inf in the measured rows (caveat N-7: HilbertTable cannot show an engine NaN). Ten rows pasted verbatim from the test output by script; header, separator, sentences untouched. ReadmeHilbertTableTests passes twice in debug and once with -c release, no known issue; ZTronLPTestSupportTests|IllConditionedTests pass as before (2 known issues = N-1).
- 2026-11-26 13:17 **GATE FINAL** (after PI-02.4, the last package): lint clean; full debug suite green in 236 s, 13 targets, 821 tests; known issues: the 2 of N-1 only. Plan fully executed; stops open for the owner: PI-12.3, PI-12.5 (gated on it), PI-12.6.
