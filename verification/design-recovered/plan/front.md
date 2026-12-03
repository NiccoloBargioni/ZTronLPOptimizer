# ZTronLPOptimizer: fixes for the verification findings

**A fix, a proving test and a no-new-defects argument for every finding, as work packages of at most five minutes**

Nov 25, 2026 · answers [VERIFICATION-FINDINGS.md](VERIFICATION-FINDINGS.md) (interim snapshot of
Nov 18, 2026) · written against branch `claude/verification-findings` @ `3130157`, whose
`Sources/`, `Tests/`, `Scripts/`, manifest, CI workflow, README and HANDBOOK are those of `main`
@ `d9afebe`.

> **Status: design only, on paper.** Nothing in `Sources/`, `Tests/`, `Scripts/`, the manifest,
> the CI workflow or the documentation has been changed. **Nothing in this plan was compiled or
> run when it was written**, with the exception of six sections that an earlier, interrupted run
> had built in a scratch clone (section 2 names them). An agent executes the packages below when
> the owner decides to. Section 2 says what was checked and what was not.

1. [Purpose and scope](#1-purpose-and-scope)
2. [How the plan was made and what was checked](#2-how-the-plan-was-made-and-what-was-checked)
3. [Ground rules](#3-ground-rules)
4. [Order, parallel work, gates](#4-order-parallel-work-gates)
5. [Overview and decisions for the owner](#5-overview-and-decisions-for-the-owner)
6. [Core model](#6-core-model) · 7. [MPS and LP files](#7-mps-and-lp-files) ·
   8. [Simplex](#8-simplex) · 9. [Interior point](#9-interior-point) ·
   10. [Branch and bound](#10-branch-and-bound) · 11. [CP-SAT](#11-cp-sat) ·
   12. [Runtime](#12-runtime-limits-cancellation-threads-events-metal) ·
   13. [Package integrity](#13-package-integrity-tests-scripts-documentation)
14. [Package index and files touched](#14-package-index-and-files-touched)
15. [Traceability: every finding to its packages](#15-traceability-every-finding-to-its-packages)
16. [What this plan does not cover](#16-what-this-plan-does-not-cover)

## 1. Purpose and scope

The verification of Nov 18 reported 110 findings; counting the same defect once leaves 75
issues. This document gives, for each of the 75:

- **the root cause**, shown in the source;
- **the fix design**, with the alternatives that were rejected and why;
- **a test that proves the fix**: it is designed to fail on today's code for the reason the
  finding gives and to pass after the fix, with an oracle that does not depend on the code under
  test;
- **a proof that the fix introduces no new defects**: the exact set of inputs whose behaviour
  changes, why behaviour is unchanged outside it, every caller, every existing test that
  exercises the change, the numerical margins, the cost, and what was not validated;
- **work packages** of at most five minutes each that carry the exact edits.

{{N_ISSUES}} sections (the 75 issues and one closing section of measurement gates, PI-12),
{{N_PACKAGES}} packages ({{KIND_COUNTS}}), {{N_MINUTES}} minutes of tool time at the stated
upper bounds ({{N_HOURS}} hours), {{N_FILES}} files touched.

**Not in this plan:** new features (the sparse LU, cuts and presolve of
[SPECIFICATION-v0.2.md](SPECIFICATION-v0.2.md) are untouched), performance work, and the 105
skeptic checks the interrupted verification still owes. For a finding whose verification is
pending, the pin test of its issue does the skeptic's job when it is executed: it either
reproduces the defect inside the package's own test suite or it does not (§3.5).

## 2. How the plan was made and what was checked

The plan was written in two runs.

- **The run of Nov 22** gave each design agent a clone of the repository to build and test in.
  It was interrupted before any agent reported. Six finished sections were recovered from it:
  **CM-01, BB-12, BB-14, RT-04, RT-05 and RT-06**. Their "Reproduced here" rows and their
  "evidence from the scratch run" items describe what that run saw in its clones at `3130157`.
  The record of its final test output was lost with the run. The test files of BB-12 and BB-14
  were restored from that run's drafts.
- **The run of Nov 25** wrote the other 70 sections under the owner's rule that no fix cycle
  runs: design only. Its agents read the source and the findings and wrote the packages. They
  did not build, test or run the package or any script of it, and worked on no copy of the
  repository. One agent at a time, in the order of section 4, each seeing what the earlier
  ones had written.

**What was checked, for every section:**

- The design was argued from the source at `3130157`: the decisive lines are quoted with
  `file:line`, and each proof lists the callers and existing tests found with `grep`.
- A text-only checker (`verification/design-recovered/plan/plancheck.py`, run by `check.sh all`
  in the same folder) parsed every package and applied every `CREATE`, `EDIT`, `APPEND` and
  `MUTATE` to an in-memory copy of the files, in the order of this document. It reports an
  error when a `FIND` block does not occur exactly once in the file as the preceding packages
  leave it, when a package names a prerequisite that does not exist, or when the format is
  broken. Result for the plan as assembled: {{N_PACKAGES}} packages applied, 0 errors.

**What was not checked.** This matters for how the plan is executed:

- **No package was compiled.** Swift code in the packages was written by reading the
  surrounding source. Some of it will not compile as written. Each section's proof item 10
  ("What is not validated") names the constructs its author was least sure of.
- **No test was run.** That a pin fails on today's code, that a fix makes it pass, that a
  mutation is caught and that the existing suite stays green are arguments, not observations.
  Expected values in tests are hand computations or small `python3` enumerations.
- **No script was executed.** The shell and `awk` code of PI-03 and PI-04 was traced by hand.
- **No number that only a run can give was written.** Where the README quotes a measured
  figure that a fix moves, a `gate` package tells the executor to measure and write it (PI-02.4,
  PI-12, RT-01.10).
- **The minutes are estimates** of the time to apply a package that works as written.

So the first execution of each package is also its first test. §3.5 says what the executor does
when a package does not go as written: it stops and reports; it does not improvise.

**Sizes.** A section was meant to stay under 25 kB. Several are larger because the defect
needed more packages: RT-01 (50 kB), IP-01 (37 kB), IP-06 (33 kB), PI-03 (32 kB), CM-02
(31 kB), CP-01 (29 kB) and CM-04 (27 kB).

## 3. Ground rules

### 3.1 What a work package is

The unit is the one [SPECIFICATION-v0.2.md §2.4](SPECIFICATION-v0.2.md) defines, agentic coding
tool time, with a ceiling of **five minutes** instead of thirty, measured from reading the
package to its "done when" passing:

- one small edit set and one build-and-test cycle;
- as a rule at most two source files and one test file;
- self-contained: the package holds the exact text to find and the exact text to write, so
  it can be executed without reading the design above it;
- it leaves the package building and its tests green (a failure recorded through
  `withKnownIssue` counts as green: it is reported, and the run passes);
- a "done when" made of commands, not judgement.

A package that is not done after ten minutes is stopped, and what was found is reported; it is
not finished by improvising (§3.5).

Standing "done" conditions of every package, not repeated in each:

```bash
swift build --build-tests -Xswiftc -warnings-as-errors
```

```bash
Scripts/lint.sh
```

Filters in "done when" are for `swift test --filter`. Tests that read the MIPLIB or SATLIB
corpora need them fetched (`Scripts/fetch-miplib.sh`, `Scripts/fetch-satlib.sh`) or
`ZTRONLP_CORPORA` pointing at them.

### 3.2 Kinds of package, and how a defect is pinned before it is fixed

| Kind | What it does | State it leaves |
|---|---|---|
| `pin` | Adds the test that shows the defect, wrapped in `withKnownIssue("<finding>: …")`. Touches tests only. | Green, with one more known issue. If the defect does not occur, the wrapper itself fails ("Known issue was not recorded"): the finding is then not reproduced and its fix packages are not executed. |
| `fix` | Changes sources. Preparatory fix packages add helpers that nothing calls yet, with their own unit tests. The package that changes the behaviour also removes the wrapper from the pin. | Green; one known issue fewer when the wrapper goes. |
| `test` | Adds or strengthens tests that pass on today's code: for a test that could not fail, with a **mutation** that shows it now can. | Green. |
| `docs` | README, HANDBOOK, specification, doc comments. | Green. |
| `script` | Shell scripts and the CI workflow. | Green. |
| `gate` | Runs commands and records results. A gate that measures a published figure also writes that figure where the package says. | Unchanged, or one figure updated. |

So every defect is first made visible in the package's own test report and stays visible until
the package that fixes it removes the wrapper. Swift Testing reports the two states like this:

```text
━ Test aPointWithNaNIsNeverReportedAsFeasible() passed after 0.001 seconds with 1 known issue.
✘ Test aKnownIssueThatDoesNotOccur() recorded an issue at X.swift:14:23: Known issue was not recorded
```

### 3.3 How to read a package

```text
**BB-01.2 — title** · fix · 5 min · needs BB-01.1
- *Files:* the files the package touches.
- *Do:* what to do, in a sentence or two.
(directives)
- *Done when:* the command and the outcome that end the package.
```

`needs` lists the packages, or whole issues, that must be done first. The directives are
executed in the order written:

| Directive | Meaning |
|---|---|
| **CREATE** `path` | Create the file with exactly the content of the code block that follows. |
| **EDIT** `path` | For each **FIND** / **REPLACE** pair that follows: the FIND block is whole lines that occur exactly once in the file as it stands at this point of the plan; replace them with the REPLACE block. An empty REPLACE block deletes the lines. |
| **APPEND** `path` | Add the code block at the end of the file. |
| **DELETE** `path` | Delete the file. |
| **MUTATE** `path` | A temporary change, written like an EDIT, that proves a test can fail: apply it, run the command the package names, see the stated failure, then revert it. It is never left in the tree. |

Paths are relative to the package root. Line numbers appear only in quotations of today's
code (`file:line`, as of `3130157`); they are not instructions.

### 3.4 Rules that carry over

These bind every fix, and each proof says how its fix meets them:

- **A status is a claim.** `.optimal` claims a point that is feasible within the documented
  tolerances on the problem as given, not on its scaled or presolved copy, and a proof of
  optimality (within the gap, for a MILP). `.infeasible` claims a certificate where the engine
  returns one. A fix first makes the engine reach the right answer; where its safeguards cannot,
  it reports an honest weaker status that exists today, with a warning. No case is added to a
  public enum.
- **Root cause, whole family.** No special case for the reproduction, no tolerance loosened
  until a test passes. Each proving test carries a second member of the family and a control
  whose result must not change.
- **Smallest behaviour delta.** Outside a defect's trigger set the result is meant to be the one
  of today; where a fix changes behaviour on well-posed inputs, its section says so (§5.6 lists
  the larger ones).
- **Tolerances** come from `Tolerances` or are named constants with a comment
  (specification §2.2).
- **Concurrency, liveness, determinism, layering** (v0.1 §12; HANDBOOK): Swift 6 language mode
  with zero warnings; `Scripts/lint.sh` holds; no new `@unchecked Sendable`; every loop whose
  length depends on the problem reaches the caller's `WorkGate`; `deterministic: true` stays
  identical from run to run; a target imports only what `Package.swift` gives it.
- **Public API by addition only.** §5.5 lists the public declarations added.
- **Documentation is part of the fix.** A fix that removes a documented defect or changes
  documented behaviour carries the `docs` package that says so.

### 3.5 When a package does not go as written

The plan was checked as text against `3130157` and never compiled (section 2). If the tree has
moved, if a package depends on one that was skipped, or if the code in a package is wrong, an
instruction can fail. Then:

- **A FIND block does not occur exactly once.** Stop. Do not edit by resemblance. Report the
  package and the file; the design above the package says what the edit is for, which is what
  a corrected package must preserve.
- **The code of a package does not compile.** If the cause is local and plain (a label, a
  missing `try` or `await`, an import), correct it, and say so in the report of that package.
  If the correction needs a design choice, stop and report.
- **A pin's wrapper fails with "Known issue was not recorded".** The defect does not occur in
  this tree, or the pin does not reach it. Stop that issue: do not execute its fix packages.
  Report it.
- **A "done when" fails.** Stop. Revert the package's edits (`git checkout -- <files>`, and
  delete created files) so the tree is green again, and report the command's output.
- **A test outside the package fails that passed before.** That is a regression until shown
  otherwise: stop and report, with the test's output. Do not loosen the test.

One commit per package (or per issue) keeps every one of these reversible; when to commit is
the owner's call.

## 4. Order, parallel work, gates

**Order.** Execute the packages in the order of this document: sections 6 to 13, issues in
numeric order, packages in numeric order. Every `FIND` block was checked against the files as
the packages before it leave them, in exactly that order. `needs` names the minimum that must
be done first; it does not license a different order. The exceptions, all stated in the
packages concerned:

- **PI-02.4 is the last package of the whole plan.** It regenerates the ten rows of the README's
  ill-conditioned table from the engines as fixed.
- **PI-12 comes after everything except PI-02.4.** It re-measures the other README figures.
- Inside an issue, a package may say that it goes before a lower-numbered one of another issue
  (IO-02.3 before IO-02.4; BB-10.3 after BB-09; BB-13.1 after BB-05 and BB-06). The document
  order already satisfies these.

**Skipping an issue** (because the owner takes an alternative of §5.3, or because its pin does
not reproduce) can break later packages whose `FIND` text is an earlier package's `REPLACE`
text. Before skipping, move that issue's file out of its folder under
`verification/design-recovered/plan/` and run `./check.sh all` there: it lists the packages
that no longer apply.

**Parallel work** is not advised. The tracks meet in the files below, and the edits to them
were written one on top of the other.

{{MEETING_FILES}}

**Gates.** After each track (sections 6 to 13): the standing build with warnings as errors, the
lint, and the full debug suite (`swift test`), with the corpora present. A track's sections
name the release-mode or corpus filters that their changes touch. After the last track: the
release corpus suites, the Thread Sanitizer job of `ci.yml`, then PI-12 and PI-02.4.

## 5. Overview and decisions for the owner

### 5.1 Totals

{{TOTALS_TABLE}}

### 5.2 Every issue

"Reproduced" says whether the defect was seen running: **no** for the sections of the
design-only run (the source was read, nothing was run), **old run** for the six sections whose
defect the interrupted run of Nov 22 reproduced in a clone.

{{OVERVIEW_TABLE}}

### 5.3 Decisions for the owner

Each row is a choice that is the owner's and not the designer's. The plan carries the first
option; the section's "Fix design" gives the reasons and says which packages change under the
alternative. Sections not listed have no decision.

| Issue | Designed in the plan | Alternative |
|---|---|---|
| CM-01 | Integer bounds snap to an integer only within 1e-6 once the bound exceeds 1000 in magnitude (49999.99999 is read as 49999). | A looser window (1e-3), which leaves optimal points up to 1e-3 outside their bounds. |
| CM-04 | Contradictory one-variable constraints compile and solve to `.infeasible`; two `CompileTests` expectations are reversed. | Keep the throw and document it. |
| CM-05 | When two named constraints tie on one bound, the dual goes to the first by name. | Declaration order, which needs a public addition (`CompiledModel.loweredOrder`). |
| IO-03 | A file without `ENDATA` / `End` is refused. A row given twice in RHS or RANGES is refused (IO-03.6, separable); this also refuses MPS files with several RHS sets. | Accept and document that truncation is not detected; last value wins. |
| IO-04 | A range row is written anchored at its bound of smaller magnitude, and the README says that an exact round trip is impossible for some range rows. | Documentation only. |
| IO-06 | LP export keeps an empty column through a zero objective term. | Documentation only. |
| SX-01 | `LPFormat.read` keeps accepting crossed rows (the engines then answer `.infeasible`); an infinite bound on the wrong side counts as crossed. | The reader throws `inconsistentRowBounds`. |
| SX-02 | The Farkas check is public API. The second opinion of SX-02.6 is kept (IP-02 relies on it). Multipliers under 1e-9 relative read as zero. | `package` visibility; drop SX-02.6 (IP-02's family then ends `.numericalFailure`). |
| SX-03 | A dual stall test is added beside the existing one. | Repair the existing progress test in both methods (it is never true today). |
| SX-07 | The repair applies only when the refinement pass refactorized at entry; a stop inside the pass with a failed check ends `.numericalFailure`. | Report the stop instead. |
| SX-08 | The unscaled answer is checked with a relative threshold; when it fails, a second solve without scaling runs and its status stands. | An absolute threshold. |
| SX-10 | Correct the doc comment. | Implement the density rule it describes. |
| IP-01 | A verified interior point is still returned when crossover does not end optimal; the check is absolute 1e-7 plus a per-row rounding allowance. | Always the crossover's status; SX-08's relative reading. |
| IP-03 | With `.lite`, every non-converged run goes to the simplex. | Only the exit on small μ. |
| IP-03 / IP-04 | **The two sections disagree** (§5.4). The plan carries IP-04: `InteriorPoint(crossover: .none)` that does not converge answers `.numericalFailure`. | Keep `.infeasibleOrUnbounded` (IP-03's decision 4): skip IP-04.2, IP-05.3 and IP-05.4 and delete the two wrapped `.none` tests. |
| IP-04 | The size test of the stall gate is unchanged. | `max(1e12, 1e6·‖x₀‖)`, only after IP-06. |
| IP-06 | A `.none` answer that cannot be brought within 1e-7 on the model as given becomes `.numericalFailure`; no warning on an accepted `.optimal`. | `.optimal` with a warning that states the measured violation. |
| IP-09 | A limit that lands in crossover gives `.noSolution(stoppedBy:)`, as the README says; the vertex stays in `analysis.crossover`. | Keep `.feasible(stoppedBy:)` and rewrite the README sentence: drops IP-09.2, IP-09.3 and one sentence of IP-10.2. |
| IP-10 | An iteration limit with `.lite` is documented, not sent to the simplex. | Send it to the simplex. |
| BB-01, BB-03 | One incumbent rule, stricter than SX-08's reading of feasibility (which would admit A4-02's unit violations). | Two measures. |
| BB-02 | A node whose rounded point costs more than its LP value stays open while the LP value is below the cutoff. | Only store the point's true objective (leaves one case wrong). |
| BB-06 | After a stop in the root's expansion, `nodesProcessed` stays 1 and `nodesOpen` 0. | Re-queue the root as open (a new tree entry point; touches BB-10 and BB-13). |
| BB-09 | A deterministic search is the same at every thread count; it is today's search with two or more threads, so deterministic runs with `threads == 1` change. | A one-slot budget in deterministic mode; or narrow the promise to "for a fixed `threads`" (documentation only). |
| BB-10 | `lpIterations` counts the probes' real pivots (new public `countedProbe`). | Keep the estimate and rename the README column. |
| BB-11, RT-07 | RT-07.4 states the order of events as a README promise for all engines. | Drop that FIND/REPLACE pair; the order is kept but not promised. |
| BB-14 | No change of behaviour: an unbounded relaxation gives `.infeasibleOrUnbounded`. | Answer `.unbounded` when a rounded root point passes the incumbent rule. |
| CP-02 | A computed coefficient is forgiven 4 ulps while its scaled value is below 2³¹. Large decimals are read as decimals, so the finding's model M7b is accepted and solved, where the finding expected a rejection. | Exact decimals only; require an exact integer product above some magnitude. |
| CP-05 | CP-SAT stops on the relative gap alone. | Never stop on a gap; or documentation only. |
| CP-06 | Propagation pauses every 10,000 bound changes to look at the gate; such models still end at the limit. | Also refute creeping rows quickly (not designed). |
| CP-09 | The SATLIB tests record a known issue when the corpus is absent. | Keep the skip and correct the HANDBOOK sentence. |
| RT-01 | One stop check per 1e9 flops in a blocked Cholesky with 64-column blocks; a stop during set-up returns `.noSolution(stoppedBy:)`. | Raise `flopsPerCheck` if RT-01.10 measures the blocked factorization more than 1.3 times slower than `dpotrf`. |
| RT-02 | A stopped conditioning report holds nothing. | Keep the parts that finished. |
| RT-04 | Accelerate's own threads are documented as outside `threads`. With `threads = 1` a portfolio runs its strategies one after the other. | Run every strategy at once as today: drop RT-04.3 and RT-04.4 and reverse the documentation sentence. |
| RT-05 | An inconclusive portfolio reports the winner's own bound. | The tightest bound any strategy returned. |
| RT-06 | A typed solve that throws delivers `.started` (zero sizes) and `.finished`. | `.finished` alone. |
| RT-07 | A slow listener makes the event queue grow; no event is dropped. | A bounded queue that drops (not designed). |
| RT-08 | With a Metal device present, kernels that fail to load fail the suite. | Record a known issue instead. Read the first CI run: the runner's device may not build kernels. |
| PI-01 | The Thread Sanitizer job stays on the reduced corpus, now documented. | An extra release-mode sanitizer step of unmeasured duration. |
| PI-03 | The lint rejects locks (`NSLock`, `os_unfair_lock`, `pthread_mutex_`); the count of `@unchecked Sendable` is printed. | Delete one pattern line; fail the lint unless the count is 1. |
{{PI2_DECISIONS}}

### 5.4 Where sections disagree, supersede one another or leave a gap

- **IP-03 against IP-04.** IP-03's decision 4 leaves `InteriorPoint(crossover: .none)` answering
  `.infeasibleOrUnbounded` when it does not converge; IP-04, written next, changes that answer
  to `.numericalFailure`. The packages are consistent with IP-04 (IP-04.2 rewrites the test that
  IP-03 added to pin the old status). The owner chooses; the row above says what to skip.
- **BB-06 and BB-13.** BB-13 closes the tree inside the root's `catch`, before `begin`. Item 7 of
  BB-06's proof ("close after `begin`") describes the state before BB-13 and is superseded by it.
- **BB-14's doc comment of `.infeasibleOrUnbounded`** names the interior point as an engine that
  cannot tell the two apart. After IP-03 and IP-04 the interior point answers that status only
  with `crossover: .none`, when no column can move and a row is violated. The sentence stays
  true and has become narrow; IP-10.2 holds the README's account.
- **Three readings of "feasible on the problem as given".** SX-08 uses a threshold relative to
  the terms of a row, IP-01 and IP-06 use 1e-7 absolute plus a rounding allowance, and the
  incumbent rule of BB-01 is stricter than both. Each section argues its own; unifying them is
  the owner's call and is not designed.
- **SX-08's gap.** The check of the unscaled answer sits in `Simplex.solveReduced`. Engines made
  by `Simplex.makeEngine` (branch-and-bound nodes, the CP-SAT relaxation) and the interior
  point's crossover do not pass through it. The README says so after SX-08; BB-01's rule covers
  incumbents, not node verdicts.
- **README §5 figures.** Several sections move measured numbers (pivot and node counts,
  iteration counts, cancellation latency) and none could measure them. PI-12 collects them.
- **Two files named `Portfolio.swift`.** CP-05 edits `Sources/ZTronLPCPSAT/Portfolio.swift`;
  RT-04, RT-05 and RT-07 edit `Sources/ZTronLPOptimizer/Portfolio.swift`.

### 5.5 Public API added

Additions only. Each section's proof item 1 is the authority. The six sections of the
interrupted run add no public declaration.

| Issue | Declarations |
|---|---|
| CM-02 | `Presolve.expandBasis(_:duals:)` |
| SX-01 | `CrossedBound`, `CompiledLP.boundsCross`, `CompiledLP.firstCrossedBound` |
| SX-02 | `FarkasCheck`, `CompiledLP.farkasNegligible`, `CompiledLP.farkasCheck(_:matrix:lower:upper:)`, `CompiledLP.farkasCheck(_:)` |
| BB-10 | `ProbeResult`, `NodeLPStrategy.countedProbe` (with a default), `Simplex.countedProbe`, `InteriorPoint.countedProbe` |
| RT-01 | `WorkGate.pendingStop`, `DenseCholesky.flopsPerCheck`, `DenseCholesky.interruptible(lowerTriangleOf:gate:)`, `Presolve.run(_:tolerances:mode:stop:)`, `Scaler.factors(for:mode:stop:)`, `Scaler.scale(_:mode:stop:)`, the C function `ztlp_dtrsm` |
| RT-02 | `ConditioningReport.stoppedBy`, and a `stoppedBy:` parameter with a default on its initializer |
| PI-02 | In the test-support target only: `HilbertTable` |
| PI-10 | In the test-support target only: `LivenessHarness.cancellationLatencies(_:)`, `LivenessHarness.CancellationSample.init(latency:status:finishedFirst:)` |

The README API rows for `WorkGate`, `Presolve`, `Scaler` and `DenseCholesky` do not yet list the
members RT-01 adds (§16).

### 5.6 Behaviour that changes on well-posed inputs

The larger ones; each section's proof items 2 and 3 are exact.

- **Readers** refuse non-finite and out-of-range numbers, a missing end marker and a row given
  twice in RHS or RANGES (IO-01, IO-03).
- **Compile**: contradictory one-variable constraints no longer throw (CM-04). **Presolve**: the
  basis reported for some presolved optimal answers changes; values and objective do not (CM-02).
- **Simplex**: an `.infeasible` verdict whose ray does not certify becomes `.numericalFailure`
  with a warning (SX-02); `.unbounded` results carry no `objectiveValue` (SX-04); a solve
  stopped during presolve or scaling returns `.noSolution` (RT-01). Iteration counts can move
  (SX-03, SX-08).
- **Interior point**: the default engine returns the simplex's `.infeasible` or `.unbounded` on
  such models and never `.infeasibleOrUnbounded` (IP-03). With `crossover: .none` it may take up
  to ten more iterations, and an answer that cannot reach 1e-7 on the model as given becomes
  `.numericalFailure` (IP-06); the netlib test `convergesWithinFortyIterations` is at risk on
  `beaconfd` and `scagr7`, and the executor is told to stop there and not weaken it. Dense
  normal equations above 1,442 rows are factored by blocks, at a speed that was not measured
  (RT-01).
- **Branch and bound**: an `.optimal` answer on a model whose objective is not on a lattice
  reports its bound within the gap instead of `bound == objective` (BB-05); deterministic runs
  with one thread explore a different tree (BB-09); `lpIterations` gets smaller where probes ran
  (BB-10); an integral node point that violates a row and leaves nothing to branch on ends the
  search `.numericalFailure` (BB-01). Node counts can move.
- **CP-SAT**: more models are refused with `.unsupported` instead of being solved in a rounded
  form (CP-01, CP-02); the gap test is relative only (CP-05).
- **Portfolio**: with `threads = 1` strategies run one after the other (RT-04); the ranking of
  stopped results changes (RT-05).
- **Manifest**: `ZTronLPCPSAT` no longer declares three package dependencies it does not use
  (PI-06.2); nothing changes at run time.
- **Tests**: the cancellation-latency tests take their 99th percentile over the solves that were
  really interrupted, a stricter statistic that can fail under heavy load where it passed
  before (PI-10.2). Twelve slow MIPLIB cases show as skipped in debug and sanitizer runs instead of
  passed (PI-01); SATLIB tests record a known issue without the corpus (CP-09); the Metal suites
  fail when a device is present and the kernels do not load (RT-08).
