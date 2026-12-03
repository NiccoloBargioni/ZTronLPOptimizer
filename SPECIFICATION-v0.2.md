# ZTronLPOptimizer — Technical Specification v0.2

**To prove every provable problem of the MIPLIB 2017 sweep: a hyper-sparse simplex, checked answers, primal heuristics, presolve, cuts, a search that reasons — and a defense for every risk**

Revision 3, Nov 28, 2026 · replaces revision 2 of the same day and revision 1 (Nov 15, 2026;
kept unchanged in [SPECIFICATION-v0.2-rev1.md](SPECIFICATION-v0.2-rev1.md)) · extends *ZTronLPOptimizer —
Technical Specification v0.1* (Nov 6, 2026, @Nick).
References of the form "v0.1 §7.3" are to that document; "§5.2" is a section of this one.
The package as it stands is described in [README.md](README.md) (outside view, measured
numbers) and [HANDBOOK.md](HANDBOOK.md) (inside view, decisions). The measurements this
revision rests on are in [MIPLIB2017-SWEEP-REPORT.md](MIPLIB2017-SWEEP-REPORT.md), the
per-problem tables in `.corpora/miplib2017/sweep/MIPLIB2017-SWEEP.md`, and
[SEARCH-PERFORMANCE-ANALYSIS.md](SEARCH-PERFORMANCE-ANALYSIS.md).

**What revision 2 changes.**

- §2 is new: why the package fails on MIPLIB 2017, cause by cause, with profiles.
- §4, §5.8–§5.13, §7.7–§7.8, §8 and §9 are new design: numerical stability, the hyper-sparse
  simplex and its parallel variants, a MILP presolve that removes rows and columns, primal
  heuristics and propagation, the interior point's guards, the memory budget, input.
- A work package is now at most **5 minutes** (§3.4). Every package of revision 1 is kept as a
  *group* under its old id and split into steps; nothing of revision 1 had been built when
  this revision was written (`Sources/` holds no `SparseLU.swift`, no `Cuts/`, no
  `PresolveWorkspace.swift`).
- Sections moved: revision 1's §2 is §3, §3 is §5, §4 is §6, §5 is §7, §6 is §10, §7 is §11,
  §8 is §12, §9 is §13.

**What revision 3 changes**, on the author's review of revision 2.

- **The goal** is now that every provable problem of the sweep is proved by `Automatic()`:
  853 problems, of which the package proves 51 today (§11.3). The work after the release gate
  is a campaign over a ledger of those problems (§11.4).
- **Nothing is cut.** Revision 2's cut list is gone and its stretch list is designed and
  broken into steps: count buckets and a dense block in the factorization (§5.14), a crash
  (§5.15), MIR and clique cuts (§6.10, §6.11), probing (§7.9), propagation at the nodes, dual
  proofs, sub-MIP heuristics, restarts and symmetry (§8.8–§8.12). `Automatic` runs a portfolio
  on integer models and decides unbounded ones (§9.4, §9.5).
- **Every risk has a defense that is built**: §13, groups DEF-00 to DEF-16, gate G12.
- **Every step names its agent, its effort and its code review**: the last two cells of each
  row of §12.4, by the rule of §3.5.

1. [Purpose and scope](#1-purpose-and-scope)
2. [What the MIPLIB 2017 sweep shows](#2-what-the-miplib-2017-sweep-shows)
3. [Ground rules](#3-ground-rules)
4. [Numerical stability](#4-numerical-stability)
5. [Sparse LU factorization and the simplex around it](#5-sparse-lu-factorization-and-the-simplex-around-it)
6. [Cutting planes](#6-cutting-planes)
7. [A larger presolve](#7-a-larger-presolve)
8. [Primal heuristics and propagation](#8-primal-heuristics-and-propagation)
9. [Interior point, memory, input](#9-interior-point-memory-input)
10. [Test strategy](#10-test-strategy)
11. [Benchmarks and acceptance](#11-benchmarks-and-acceptance)
12. [Work packages](#12-work-packages)
13. [Risks and their defenses, open questions](#13-risks-and-their-defenses-open-questions)

Appendix A lists every public declaration this specification adds. Appendix B lists the
references and says which were read for this revision.

## 1. Purpose and scope

v0.1 left three things out on purpose (v0.1 §1 non-goals, v0.1 §5.3, v0.1 §9.5, v0.1 §15 backlog):

| Left out of v0.1 | What it costs (README §5, M3, release build) |
|---|---|
| A sparse LU of the basis | The simplex factors the basis densely up to 1,500 rows (⅔·m³ flops and 8·m² bytes per refactorization) and with Accelerate's sparse QR above. On the 2,000 × 20,000 transport LP the dual simplex takes 2.04 s on the dense basis and 0.64 s on sparse QR, while the interior point needs 0.14 s. |
| Cutting planes | Branch and bound closes `p0033` (16 × 33) in 915 nodes and `lseu` (28 × 89) in 31,697; `stein45` takes 55,254 nodes and 16–20 s. The LP bound at the root is all the bound there is. |
| A larger presolve | Presolve removes fixed columns, singleton rows, empty rows and columns. Branch and bound runs it in a mode that only tightens bounds. |

Revision 1 specified the three. The MIPLIB 2017 sweep of 26–28 November then measured what
they and four more gaps cost on 893 real models (§2): branch and bound proves 5.5% of them and
ends with no feasible point on 76%. Revision 2 keeps the three tracks, puts the sparse LU
first because the sweep says so, and adds what the sweep shows is missing. Revision 3 sets
the goal those additions serve, drops nothing, and guards each risk with a mechanism.

**The goal:** every problem of the sweep that can be proved — 853 of the collection's 1,065
have a proved status in the reference file — is proved by `Automatic()`. §11.3 defines the
terms, says where the package stands (51) and what the goal can and cannot promise.

**What serves it**, each with a number in §11:

1. **No answer the reference contradicts, no run past its limits.** Every claim checked on the
   problem as given (§4); an interior point that declines what it cannot finish and a memory
   budget that every engine charges (§9).
2. **A simplex whose cost follows the nonzeros.** A sparse LU in pure Swift behind
   `BasisFactorization`, hyper-sparse solves, the middle product-form and Forrest–Tomlin
   updates, a loop that does no work proportional to m per iteration, node LPs that start
   without a refactorization (§5).
3. **A feasible point on most models.** Feasibility Jump and fix-propagate-repair before and
   beside the root LP, dives with propagation (§8).
4. **A tighter problem and a tighter bound.** The presolve rules of revision 1, a MILP mode
   that removes rows and columns, doubleton equations (§7); Gomory and cover cuts at the
   root (§6).
5. **Parallel dual simplex** after Huangfu and Hall, behind an option (§5.12).
6. **A search that reasons, not only enumerates.** Propagation at every node, dual proofs,
   restarts, symmetry rows, MIR and clique cuts, probing, RENS and RINS (§6.10, §6.11, §7.9,
   §8.8–§8.12).
7. **`Automatic()` uses what the package has**: a portfolio with CP-SAT on integer models, a
   decision on unbounded ones (§9.4, §9.5).
8. **A defense for every risk**, built and tested by a planted fault (§13).

**Not specified yet:** cuts below the root; cut families beyond Gomory, cover, MIR and clique;
orbital fixing in the tree (symmetry is handled by rows at the root); conflict analysis beyond
dual proofs; continuous columns in CP-SAT (581 of the 655 models it refuses); a Linux build.
None of these is excluded: each returns as a group the moment the campaign of §11.4 finds a
problem that needs it.

## 2. What the MIPLIB 2017 sweep shows

The sweep ran every problem of the MIPLIB 2017 collection set under eight strategies with a
60 s limit, 2 threads and a 4 GB budget, four runners at a time, and stopped at 87.7% when
the machine ran out of memory. Numbers in this chapter are for the **current tree** on the
**893 problems the reader accepted** (the report's tables count the 931 that both trees
finished, 42 of them refused by the reader). The profiles and counters of §2.3 were taken for
this revision: release build of the current tree, idle machine, 2 threads, 20 s limit,
`sample` for the call trees.

### 2.1 The outcome

| Strategy | Solved (proved) | Stopped with a point | Nothing | Numerical failure | Killed |
|---|---|---|---|---|---|
| `Simplex(.primal)`, the relaxation | 544 (60.9%) | 88 | 254 | 7 | 0 |
| `Simplex(.dual)`, the relaxation | 533 (59.7%) | 1 | 352 | 7 | 0 |
| `InteriorPoint()`, the relaxation | 671 (75.1%) | 0 | 195 | 4 | 22 |
| `BranchAndBound()` (primal nodes) | 51 (5.7%) | 133 (14.9%) | 673 (75.4%) | 7 | 22 |
| `BranchAndBound(engine: Simplex(.dual))` | 49 (5.5%) | 122 (13.7%) | 682 (76.4%) | 12 | 22 |

Neither simplex method solves the root relaxation of 309 problems within the limit; no engine
at all solves it for 186. The dual simplex by size:

| Rows | Problems | Relaxation solved | Median seconds of those solved | Proved by B&B (dual) |
|---|---|---|---|---|
| under 300 | 99 | 97 (98%) | 0.01 | 29 |
| 300–1,000 | 114 | 109 (96%) | 0.17 | 10 |
| 1,000–1,500 | 39 | 36 (92%) | 2.3 | 1 |
| 1,500–3,000 | 110 | 89 (81%) | 3.1 | 2 |
| 3,000–10,000 | 182 | 131 (72%) | 8.7 | 3 |
| 10,000–30,000 | 138 | 54 (39%) | 20.0 | 1 |
| 30,000–100,000 | 126 | 12 (10%) | 25.4 | 1 |
| over 100,000 | 85 | 5 (6%) | 34.7 | 2 |

The sweep's seconds were measured with the machine fully loaded and are two to three times
the idle ones (`a1c1s1`: 7.3 s in the sweep, 2.3 s idle).

### 2.2 Where the 893 runs of branch and bound end

`BranchAndBound(engine: Simplex(.dual))`; the primal node engine differs by at most 15 in any
row.

| Class | Problems | Share | What stops the run |
|---|---|---|---|
| A. proved optimal or infeasible | 49 | 5.5% | — |
| B. a point, no proof (median gap to the reference 21%) | 122 | 13.7% | the bound: no cuts, no reductions, few nodes |
| C1. nothing: the root LP does not finish in 60 s | 326 | 36.5% | the linear algebra of the simplex |
| C2. nothing: the root LP takes 10–60 s | 115 | 12.9% | the same, then no time left to search |
| C3. nothing: the root LP takes 1–10 s | 136 | 15.2% | no heuristic that finds a point; slow nodes |
| C4. nothing: the root LP takes under 1 s | 105 | 11.8% | no heuristic that finds a point |
| D. numerical failure, or `infeasibleOrUnbounded` | 17 | 1.9% | §2.3, RC6 |
| E. killed inside the interior point | 22 | 2.5% | §2.3, RC7 |
| (one run left no record) | 1 | 0.1% | — |

Half of the failures (C1 + C2, 49%) are decided before the search starts, by the speed of one
LP. Two fifths (C3 + C4 and most of B) are the search itself.

### 2.3 Root causes

**RC1 — The basis is factored and solved densely, or by QR.** `Simplex.makeFactorization`
picks `DenseLUBasis` up to 1,500 rows and Accelerate's sparse QR above. A dual iteration makes
one BTRAN and two or three FTRANs (the entering column, the DSE vector, and the flipped
columns when there are any).

| Instance | Run | Speed | Where the samples are |
|---|---|---|---|
| `trento1`, 1,265 × 7,687 | dual simplex, not finished in 20 s | 657 iterations/s | dense triangular solves 75.7%; refactorization 6.8%; sorting ratio-test candidates 4.1%; the row product 3.3% |
| `30_70_45_05_100`, 12,050 × 10,772, 45,889 nonzeros | dual simplex, not finished in 20 s | 168 iterations/s | `SparseSolve` on the QR factors 97.5% (applying Q, `dormlq`, 79.3%); refactorization 1.1% |
| `a1c1s1`, 3,312 × 3,648 | dual simplex, optimal in 2.3 s | 775 iterations/s | — |

The second instance has 3.8 nonzeros per row. A dense solve costs m² operations whatever the
right-hand side holds; the QR solve applies an orthogonal factor that is far denser than L and
U would be. Nothing else in the loop matters yet: the row product already has a row-wise path
for a sparse ρ and takes 0.3–3.3%.

**RC2 — Every node LP starts with a refactorization, and probes multiply it.**

| Instance | Branch and bound, dual nodes, 20 s | Where the samples are |
|---|---|---|
| `aflow30a`, 479 × 842 | 277 nodes/s, 37 LP iterations per node, 0 incumbents in 5,548 nodes | dense solves 54.1%; `DenseLUBasis.refactor` 33.4%; strong-branching probes (inclusive) 42.6% |
| `10teams`, 230 × 2,025 | 9.3 nodes/s, 1,627 LP iterations per node, 0 incumbents | — |
| `air04`, 823 × 8,904 | 1.8 nodes/s, 1,119 LP iterations per node, 1 incumbent | — |

`.incremental(parent:changes:)` loads the parent's basis and refactors, for every node and
every probe, although a child has its parent's basis matrix. The DSE weights are reset with
it, which is part of the iteration counts.

**RC3 — Nothing looks for a feasible point except rounding and a one-column dive.** The
incumbent of `air04` is a node LP that came out integral; `aflow30a` and `10teams` get none.
Rounding the LP point cannot satisfy an equality row except by luck, and the dive fixes one
column per LP solve without propagating. No heuristic runs before the root LP ends, so the
326 problems of class C1 cannot have a point either.

**RC4 — The problem reaches the engines unreduced.** `Presolve.run` in its full mode removes
no row and no column from `trento1`, `a1c1s1`, `aflow30a` and `air04`, one column from
`30_70_45_05_100`, 15 rows and 225 columns from `10teams`. Branch and bound runs the
bounds-only mode, which removes nothing by design (HANDBOOK decision 7), and solves its root
without the full mode.

**RC5 — The bound is the root LP's.** No cuts; class B stops with a median gap of 21–24%.

**RC6 — Claims that are not checked, and safeguards that give up at a count.**

| Finding | Cause | Fix |
|---|---|---|
| `supportcase35`: dual simplex answers `unbounded`; the optimum is −76,800 (regression) | the scaled optimum misses the unscaled dual tolerance by 2.4e-7; the engine solves again without scaling and returns that run's `unbounded`, whose ray nobody checks | §4.1, §4.2 |
| `shiftreg5-1`: the interior point reports the bound 520.84 at the limit; the optimum is 520.256 | the bound is the objective of the stopped crossover simplex, taken as valid because the basis is dual feasible within the tolerance | §4.4 |
| `neos-585467`, `neos-3421095-cinca`, `bley_xs1`, `neos-3135526-osun`: returned points violate rows by 1.2e-5 to 1.1e2 | accepted by the relative rule; the absolute violation is neither reduced nor reported | §4.3 |
| 7 runs: "the clean-up after cost perturbation exceeded 500 iterations" | a fixed cap on the clean-up; the perturbation itself comes only after a 1,000-iteration stall | §4.6 |
| 10 runs: "primal feasibility could not be maintained" | 25 returns to phase 1, then failure | §4.7 |
| 17 runs of branch and bound: "the root LP did not finish within its iteration limit" | the two above, and RC1 | §4.6, §4.7, §5 |
| dual phase 1 boxes free and one-sided columns at ±1e6 | values of 1e6 in x_B; a clean-up solve afterwards | §4.5 |

**RC7 — The interior point cannot be stopped inside its Cholesky (N-9), and dense columns
make the normal equations dense.** All 22 killed runners were there. §9.1.

**RC8 — The memory budget is charged by nobody but the node pool.** Runner processes held 37
to 66 GB under a 4 GB budget; `SearchTree.checkMemory` and the portfolio split are the only
readers of the budget. §9.2.

**RC9 — 42 files are not read:** 39 for the section `INDICATORS`, 2 for `LAZYCONS`, 1 for a
`$` comment. §9.3.

**RC10 — `Automatic()` does not run what the package has.** Of the 853 provable problems the
sweep reached 773; some strategy proved 88 of them, `Automatic()` 51. CP-SAT alone proves 35
of the 37 it misses, and `Automatic` never starts CP-SAT. §9.4.

**RC11 — No strategy answers `unbounded` for an integer problem.** The reference lists 16
such problems; the sweep read 12 and branch and bound answered `infeasibleOrUnbounded` or
nothing. §9.5.

Not a cause: a regression between the two trees. Speeds are equal within noise, and the
differences in the search engines are run-to-run variation of a two-thread search
(SEARCH-PERFORMANCE-ANALYSIS.md). CP-SAT refusing 655 models is its model class, not a defect.

### 2.4 What answers each cause

| Cause | Answer | After | § |
|---|---|---|---|
| RC1 | sparse LU with Markowitz ordering; hyper-sparse solves; middle product-form and Forrest–Tomlin updates; a loop without per-iteration work in m | Huangfu and Hall 2015, 2018 | §5.1–§5.10 |
| RC2 | node hot start; probes that roll the factorization back | — | §5.11 |
| RC1, on many cores | single-iteration parallelism; parallelism across iterations | Huangfu and Hall 2018 | §5.12 |
| RC3 | Feasibility Jump; fix-propagate-repair; dives with propagation; a pump | Spoorendonk 2026 and the papers it implements | §8 |
| RC4 | the rules of revision 1; a MILP mode that removes; doubleton equations | Cederberg and Boyd 2026; Galabova 2023 | §7 |
| RC5 | Gomory mixed-integer and cover cuts at the root | revision 1 | §6 |
| RC6 | ray check; checked dual bounds; refinement to the rounding floor; boxed phase 1; perturbation from the start; bound shifting | Koberstein 2005; Neumaier and Shcherbina 2004 | §4 |
| RC7, RC8 | predicted factor size and time, refusal; dense columns by a Schur complement; a ledger | — | §9.1, §9.2 |
| RC9 | `$` comments; indicators as big-M rows; `LAZYCONS` rows | — | §9.3 |
| RC5, and the proof itself | MIR and clique cuts; probing; propagation at the nodes; dual proofs; restarts; symmetry rows; RENS and RINS | the literature of Appendix B, from memory | §6.10, §6.11, §7.9, §8.8–§8.12 |
| RC10, RC11 | a portfolio inside `Automatic`; a feasibility search behind an unbounded relaxation | — | §9.4, §9.5 |

### 2.5 What the sweep cannot tell

- The largest 131 problems (7 MB to 1.1 GB compressed) never ran.
- The records hold no counters: iterations, nodes and incumbent sources come from the probes
  of this chapter, on eight instances. BEN-02 puts them in every record.
- 60 s is short. The numbers rank causes; they do not place the package among solvers.

## 3. Ground rules

### 3.1 Where things go

The layering of v0.1 §3 stands: each layer imports only layers beneath it. The one import inside a layer, `ZTronLPInteriorPoint` → `ZTronLPSimplex` for crossover-lite, is HANDBOOK decision 1.

| Feature | Target | May import | Callers |
|---|---|---|---|
| Sparse LU, hyper-sparse solves, updates | `ZTronLPNumerics` (new file `SparseLU.swift`; `SparseLUBasis` in `BasisFactorization.swift`) | `ZTronLPCore`, `CLAPACKShim` | `ZTronLPSimplex` selects it; nothing else names it |
| Memory ledger | `ZTronLPNumerics` (new `MemoryLedger.swift`); its protocol `MemoryCharging` in `ZTronLPCore` (`Solve/Strategy.swift`) | `ZTronLPCore` | every engine, through `SolveContext` |
| The simplex loop, hot start, parallel variants | `ZTronLPSimplex` | as today | `Simplex`, node workers |
| Ray check, checked dual bound, violations | `ZTronLPCore` (new `Model/RayCheck.swift`, `Model/DualBound.swift`; `Solve/Analysis.swift`) | nothing | every engine |
| Row activities, propagator | `ZTronLPCore` (new `Model/RowActivity.swift`, `Model/Propagation.swift`) | nothing | presolve, heuristics, dives |
| Presolve | `ZTronLPCore` (`Model/Presolve.swift`, new `Model/PresolveWorkspace.swift`, `Model/PresolveRules+*.swift`) | nothing | `Simplex`, `InteriorPoint`, `BranchAndBound` |
| Row append | `ZTronLPCore` (`Model/CompiledLP.swift`) | nothing | the cut loop |
| Cutting planes | `ZTronLPBranchAndBound` (new files under `Cuts/`) | `ZTronLPCore`, `ZTronLPNumerics`, `ZTronLPSimplex` | `BranchAndBound.search` |
| Primal heuristics | `ZTronLPBranchAndBound` (new files under `Heuristics/`) | the same | `BranchAndBound.search`, `TreeSearch` |
| Probing, the clique table | `ZTronLPCore` (new `Model/PresolveRules+Probing.swift`, `Model/CliqueTable.swift`) | nothing | presolve, the clique separator |
| The search's reasoning: propagation at nodes, dual proofs, restarts, sub-MIPs, symmetry | `ZTronLPBranchAndBound` (new `DualProofPool.swift`, `Heuristics/SubMIP.swift`, `Symmetry/`) | as cutting planes | `BranchAndBound.search`, `TreeSearch` |
| Risk defenses | the target of the feature each one guards; `AuditOptions` and `DefenseEvent` in `ZTronLPCore` | as that target | every engine |
| The proof sweep, the ledger, the checker, the step journal | `Scripts/miplib/`, `Scripts/step.py`, `Scripts/spec-lint.py` | — | the author, the implementer, gates |
| Interior-point guards, dense columns | `ZTronLPInteriorPoint` | as today | `InteriorPoint` |
| Test oracles, generators | `ZTronLPTestSupport` | `ZTronLPCore`, `ZTronLPNumerics` | test targets, `ZTronLPBenchmarks` |
| The MIPLIB panel and the sweep driver | `Scripts/miplib/` (a package of its own and three Python scripts) | the package as a path dependency | gates, the implementer |

No new package dependency. No new use of Accelerate outside the existing wrappers: the new
features are plain Swift over `[Double]`, `[Int32]` and `[Int]`.

### 3.2 Rules that carry over

- **Concurrency (v0.1 §12.1).** Swift 6 language mode; no `nonisolated(unsafe)`, no global
  mutable state, **no new `@unchecked Sendable`** (the count stays at one); `Scripts/lint.sh`
  must hold after every group. `SparseLUBasis` is a struct of arrays and is `Sendable` by
  construction; `MemoryLedger` is a `final class` whose only mutable state is an atomic.
- **Liveness (v0.1 §12.2).** Every loop whose length depends on the problem calls the
  caller's `WorkGate` (the cut loop, once per round and inside separation over rows; a
  heuristic, once per move or fixing) or is bounded by a pass count (presolve: at most
  `Options.maxPasses` passes of O(z + m + n)) or by a work limit counted in nonzeros (the
  propagator). A stop inside the cut loop or a heuristic is not an error: the search goes on
  with what it has.
- **Determinism (rule C9).** Factorization, presolve, cut separation, propagation and every
  heuristic are functions of their input and a seed: no dependence on thread timing or on
  the clock. Budgets are counted in work units, not seconds.
  `BranchAndBound(deterministic: true)` stays byte-identical from run to run with every new
  feature on, and runs the simplex serially.
- **Numerics.** Double precision decides. Every tolerance comes from `Tolerances` or is a
  named constant with a comment saying what it protects (§4.9 lists the new ones). The engine
  conventions that today's code relies on stay as they are: minimization form inside,
  `y_i ≥ 0` on a row active at its lower bound and `y_i ≤ 0` at its upper bound, reduced cost
  of the logical of row i equal to `y_i`, logical form `[A −I]` (v0.1 §5.5).
- **What the simplex engine already does and these features must not undo:** the refinement
  pass at the end of an unlimited run and the second look below the pivot tolerance
  (HANDBOOK, decisions 16–18), the residual check of v0.1 §6.3 (its cadence changes, §5.10),
  the repair of a singular basis from `NumericalError.singular(positions:rows:)`, the
  certificate checks the current tree added (`farkasCheck`, the unscaled check, the
  incumbent rule).
- **Claims are checked (new, §4.1).** No engine returns `unbounded`, a bound or an incumbent
  that has not passed its check on the problem as given.
- **Memory is charged (new, §9.2).** A structure whose size grows with the problem charges
  the ledger before it is built.
- **Every feature has a limit and a defense (new in revision 3, §13).** A limit counted in
  work units, never in seconds (§13.6); a mechanism that catches the feature's failure and
  falls back; a test that plants the fault and sees the mechanism fire.

### 3.3 Public API policy

Additions only; Appendix A has them all. Defaults change only if their gate in §12.3 holds,
and otherwise stay as they are with the reason recorded in HANDBOOK:

| Default | Today | If the gate holds |
|---|---|---|
| `Simplex.Factorization.automatic` | dense LU up to 1,500 rows, sparse QR above | the faster of dense LU and sparse LU by row count, as measured; sparse QR only on request (G1, G7) |
| `SparseLUBasis.Update` | — | the fastest of the three kinds (G2) |
| `Simplex.Perturbation` | `.onStall` | `.automatic` (G6) |
| `Simplex(parallelism:)` | serial is all there is | `.serial` unless G8's rule holds |
| Presolve of `Simplex`, `InteriorPoint` with `presolve: true` | six rules | the rules of §7.2 as well (G3) |
| `BranchAndBound(presolve:)` | bounds only | `.reduce` (G4) |
| `BranchAndBound(cuts:)` | no cuts exist | `.default` (G5) |
| `Heuristics.feasibilityJump`, `.fixPropagateRepair` | do not exist | `true` (G9) |
| `Automatic` for integer models | primal node engine | the engine G7 measures better; a portfolio with CP-SAT on pure-integer models (G10) |
| `Cuts.mir`, `Cuts.clique` | do not exist | `true` (G11) |
| `Rules.probing` in the rules of `.reduceMILP` | does not exist | in (G11) |
| `SearchOptions.nodePropagation`, `.dualProofs`, `.restarts`, `.symmetry` | do not exist | `true`, each by its own measurement (G11) |
| `Heuristics.rens`, `.rins`, `.pump` | do not exist | `true`, each by its own measurement (G11; the pump at G9) |
| The primal simplex's start | the all-logical basis | the penalty crash, if G7's rule holds |

Additions that are source-breaking for a client that switches exhaustively over a public
enum: `Simplex.Factorization.sparseLU`, `Simplex.Perturbation.automatic`,
`Presolve.Mode.reduceMILP`. That is accepted while no release is tagged and is listed in the
README's API risk.

### 3.4 What a work package is

The unit of v0.1 §15 is *agentic coding tool time*. Revision 1 allowed 30 minutes per
package. Revision 2 allows **5**.

A **group** (`LU-04`, `STB-03`) is one deliverable with a design section, a list of files and
the groups it needs. Groups keep revision 1's ids and titles where they come from it.

A **step** (`LU-04.3`) is the work package. It is at most **5 minutes** of tool time from
reading its row to its check passing:

- one function, one type, or one mechanical edit across call sites: about 40 lines of code
  and 30 lines of tests, in at most one source file and one test file;
- a "done when" that one command decides: a named test under a `swift test --filter`, or one
  script line;
- the steps of a group run in order, each needing the one before; a step leaves the package
  building and the tests of its target green;
- to do a step, read §3, the group's design section, the group's header and the step's row.
  A row that cannot be done from those is a defect of this file: fix the row first.

**Nothing is cut, and nothing is skipped.** Every group is required. A session that ends —
its usage spent, a week's pause — changes nothing: `Scripts/step.py status` (DEF-12, the
first group to do) names the next step, and a step that was open is redone from its row.

A step that is not done after 8 minutes is stopped and split; the split is recorded here as
`LU-04.3a`, `LU-04.3b`. Counts and minutes in §12.1 are upper bounds, not targets.

**Machine time is not tool time.** A command that runs longer than two minutes (the full
panel, the release corpus, Thread Sanitizer) is started in the background; the step that
starts it ends when the command is running, and the next step reads its result. Only gates
and the few measurement steps named in §12 have such commands.

Standing "done" condition of every step, not repeated in the rows:

```bash
swift build --build-tests -Xswiftc -warnings-as-errors
```

and of the last step of every group:

```bash
Scripts/lint.sh
```

A debug build with tests takes about 20 s and a single test target a few seconds. The full
runs (debug suite ≈ 4 min, release corpus ≈ 3 min, Thread Sanitizer ≈ 10 min, the full panel
≤ 30 min) belong to the gates of §12.3.

### 3.5 Who does a step, and who reviews it

Every row of §12.4 ends with two cells: the agent that does the step, with its effort, and
the code review that runs when the step's check has passed (`no` when none does).

**Agents** are named by model: Fable 5.2 (`claude-fable-5-2`), Opus 5.5 (`claude-opus-5-5`),
Sonnet 5.5 (`claude-sonnet-5-5`), Haiku 5.5 (`claude-haiku-5-5`). **Efforts** are low, medium,
high and xhigh; nothing here asks for `max` or for the cloud review `ultra`.

**The rule** is set per group, by what a silent mistake in it costs; the group's profile is
in the overview of §12.1.

| Profile | Groups like | A step that writes code | A test-only step | The review that closes the group | Reviews inside the group |
|---|---|---|---|---|---|
| critical | a wrong sign or a stale value gives a wrong answer that passes a weak test: elimination and solves, updates, postsolve duals, certificates and bounds, cut formulas, propagation, dual proofs, symmetry, concurrency in the loop, the independent checker | Fable 5.2 · xhigh | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group | Opus 5.5 · high after every step that writes code |
| algorithmic | a mistake fails a test or costs speed: separators' plumbing, heuristics, rules with a primal postsolve, ledgers, most defenses | Fable 5.2 · high | Sonnet 5.5 · high | Opus 5.5 · high, the whole group | none |
| plumbing | options, summaries, selection, corpus tests, benchmark lines | Sonnet 5.5 · medium | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group | none |
| scripts | the panel, the sweep driver, the ledger, the journal | Sonnet 5.5 · medium | Sonnet 5.5 · medium | Sonnet 5.5 · medium, the whole group | none |
| record | README, HANDBOOK, the release gate, the second sweep | Sonnet 5.5 · medium | — | none | none |
| campaign | PRF-05: reading profiles and deciding what is missing | Fable 5.2 · high | — | none: the author checks findings and new groups (§11.4) | none |
| gate | §12.3 | Haiku 5.5 · low to start the run; Sonnet 5.5 · medium to record and to decide | — | Opus 5.5 · medium on the step that changes a default | none |

Two exceptions are applied row by row and are already in the cells. A step of a critical or
algorithmic group that only runs a measurement or writes a record (a panel run, a benchmark
line, a HANDBOOK entry) is done by Sonnet 5.5 · medium. And the reviewer inside a critical
group is a different model from the author on purpose, while the review that closes the group
goes back to the strongest model, in a session that has not seen the work.

The review after every code step of a critical group is the costly part of this rule (266 of
the reviews). The author confirmed it on Nov 28, 2026: it stays.

**How a review runs.**

- *When:* after the step's "done when" has passed and before the next step starts.
- *Who:* a fresh session on the named model. Never the session that wrote the code: its
  review would confirm what it already believes.
- *What:* `/code-review <effort>` on the diff `Scripts/step.py diff <id>` prints — this
  step's changes, or with `--group` everything since the group's first step — with the
  group's design section and its rows as the statement of what the code must do.
- *Then:* the findings go back to the step's own agent, which fixes them and reruns the
  step's check; `Scripts/step.py review <id> --by <model> --effort <e> --findings <n> --fixed <m>`
  records the outcome. A finding left open stays in the journal and is listed by the next gate.
- A review is not what makes a step done; its check is. The review is for what a check does
  not see: the sign a weak test lets through, a loop without its `WorkGate`, a limit that is
  not counted in work units, a tolerance written as a literal.
- A review is not part of the step's 5 minutes.

DEF-12 builds `step.py`; until its own steps are done, its reviews are run on `git diff` by
hand.

| Agent · effort | Steps it does | Reviews it runs |
|---|---|---|
| Fable 5.2 · xhigh | 308 | 49 |
| Fable 5.2 · high | 380 | 0 |
| Opus 5.5 · high | 0 | 350 |
| Opus 5.5 · medium | 0 | 36 |
| Sonnet 5.5 · high | 50 | 0 |
| Sonnet 5.5 · medium | 202 | 9 |
| Haiku 5.5 · low | 12 | 0 |
| **Total** | **952** | **444** (and 508 steps without a review) |

**Before the first step.** The current tree is uncommitted (`claude/verification-findings`,
on top of 3130157) and is the baseline of every number in §2 and §11. It is committed before
any step changes `Sources/`.

## 4. Numerical stability

The sweep's wrong answers and numerical failures (§2.3, RC6) have one thing in common: a claim
left the engine without being measured on the problem as given, or a safeguard gave up at a
fixed count. This chapter makes every claim carry a check, and replaces three mechanisms that
manufacture trouble: boxes of ±1e6, a perturbation that waits for a stall, and a clean-up that
fails after 500 iterations.

### 4.1 Every claim is checked on the problem as given

| Claim | Certificate | Check | When the check fails |
|---|---|---|---|
| `optimal` (LP) | x, y, basis | `Simplex.unscaledViolation`, `InteriorPoint+AnswerCheck` (both exist); §4.3 adds the absolute violation and the refinement | §4.2 |
| `infeasible` | Farkas ray | `CompiledLP.farkasCheck(_:)` (exists) | as today: the other method decides |
| `unbounded` | a feasible point and a ray r | **new:** `CompiledLP.rayCheck(_:)` | the claim is withdrawn (below) |
| any `bound` | row duals y | **new:** `CompiledLP.dualBound(y:)`, §4.4 | the bound is not reported |
| MILP incumbent | the point | `IncumbentRule.admits` (exists), on the original problem when the search ran on a presolved one (§7.7) | the point is dropped |

`rayCheck` works on the problem in minimization form, with r scaled to ‖r‖∞ = 1 and
τ = `Tolerances.dualFeasibility`: `r_j ≥ −τ` where `xl_j` is finite, `r_j ≤ τ` where `xu_j`
is finite, `(A·r)_i ≥ −τ·s_i` where `rl_i` is finite, `(A·r)_i ≤ τ·s_i` where `ru_i` is
finite, with s_i = max(1, Σ_j |a_ij·r_j|), and `cᵀr < −τ·max(1, Σ_j |c_j·r_j|)`. It returns the
worst excess, or `nil` when the ray holds.

An `unbounded` outcome whose ray fails the check is not returned. The engine refactors and
runs the same method once more from the same basis with `Tolerances.refined` (pivot tolerance
× 10); a second unverified ray ends the run as
`numericalFailure("an unbounded ray could not be verified")`. Branch and bound treats that as
it treats any failed node LP.

### 4.2 The unscaled re-solve may only improve an answer

`supportcase35` (6,334 × 12,941): the dual method ends optimal on the scaled problem; unscaled,
one reduced cost has the wrong sign by 2.4e-7; the engine solves again without scaling from
that basis, and that second run answers `unbounded`. The relaxation's optimum is −76,800. HEAD
has no second run and answers correctly.

Rule: the second run repairs an answer that was already optimal within the scaled tolerances,
so it can replace that answer only by a better one.

| The second run ends | The strategy returns |
|---|---|
| `optimal`, and its unscaled violation is `nil` | the second answer |
| `optimal` with a violation, a limit, a numerical failure | the first answer, with the warning the engine already uses for an ill-conditioned optimum, naming the violation that remains |
| `infeasible` or `unbounded` with a verified certificate (§4.1) | that answer |
| `infeasible` or `unbounded` without one | the first answer, with a warning naming the unverified claim |

### 4.3 Absolute violations, and refinement to the rounding floor

Four of the six contradictions of the current tree are points the engine accepts under its
relative rule (tolerance × the sum of the magnitudes of a row's terms) and the sweep's checker
refuses at 1e-5 absolute: `neos-585467` (rows 3.5e-4, condition estimate 6.7e7),
`neos-3421095-cinca` (1.1e2), `bley_xs1` (1.2e-5), `neos-3135526-osun` (5.4e-5). The relative
rule stays, because an absolute 1e-7 is below rounding for a row whose terms are 1e9. Two
things change.

**The record says what remains.** `SolveRecord` gains `violation: Violation?` — the largest
absolute excess over a column bound and over a row bound, from `CompiledLP.maxViolation(at:)`
on the problem as given — filled by every engine that returns a point. A point that passes
the relative rule with an absolute row violation above 1e-6 adds one warning naming the row,
the violation, and the rounding floor of that row.

**The basic solution is refined before it is measured.** The existing refinement pass
(`SimplexEngine.refine`) is extended by a residual correction on the problem the engine holds
(the violation the record reports is measured afterwards, on the problem as given):

1. r = b − B·x_B − N·x_N per row, accumulated in double-double: each product by an error-free
   transformation (p = a·b, e = `(-p).addingProduct(a, b)`, one fused multiply-add), each sum
   by two-sum. Cost O(nonzeros).
2. Solve B·δ = r with the current factorization; x_B ← x_B + δ.
3. Repeat while ‖r‖∞ falls by at least a factor of 4, at most 3 times.

The **rounding floor** of row i is `4·ulp(Σ_j |a_ij·x_j|)`. Refinement stops at the floor; the
acceptance of §11 for the four instances is "absolute row violation ≤ max(1e-6, the floor)".
The interior point applies the same correction to the vertex its crossover returns.

### 4.4 Checked dual bounds

`shiftreg5-1`: the interior point, stopped at 60 s inside its crossover, reports the bound
520.84; the optimum of the integer problem is 520.256. The bound is the stopped simplex's
objective, reported because the basis counted as dual feasible within the tolerance. A
reduced cost that is wrong by 1e-7 on a column with a range of 1e6 moves the true bound by 0.1.

Rule: a bound is computed from the duals, never read off an objective. For any y, with
d = c − Aᵀy, t⁺ = max(t, 0) and t⁻ = max(−t, 0),

```
dualBound(y) = Σ_i (y_i⁺·rl_i − y_i⁻·ru_i) + Σ_j (d_j⁺·xl_j − d_j⁻·xu_j) + c0
```

is a lower bound on the minimum, whatever y is (weak duality; Neumaier and Shcherbina 2004).
A term whose bound is infinite: if its multiplier is at most
`Tolerances.dualFeasibility·max(1, |c_j|)` in magnitude (for a row: `·max(1, |y_i|)`), the term
is dropped and its magnitude is added to `droppedMultipliers`; otherwise there is no bound and
the function returns `nil`. The sums are compensated (Neumaier summation). Cost O(z + m + n).

`CompiledLP.dualBound(y:tolerance:) -> (bound: Double, droppedMultipliers: Double)?` is used
by: `SimplexOutcome.dualBound` (replacing "the objective when the basis is dual feasible");
the interior point when it stops; the root bound of branch and bound; every node bound that
prunes (the reduced costs the node LP already returns give d, so the cost per node is
O(m + n)); the cut loop's bound events. A bound above the incumbent's objective by more than
the gap is a contradiction and is reported as a warning, not used. A bound computed on the
engine's scaled problem is a bound for the problem as given: scaling changes neither the
feasible set nor the objective value. A node whose LP yields no checked bound keeps its
parent's bound.

### 4.5 Dual phase 1 by a boxed subproblem

Today a start basis that is not dual feasible gets every free and one-sided nonbasic column
boxed at ±1e6 (`installArtificialBounds`), the dual method runs, the boxes are removed and the
primal method cleans up. Values of 1e6 enter x_B, where a rounding of 1e-16 relative is 1e-10
absolute per operation; a column resting on a box at the end says nothing about the problem;
and the clean-up is a second solve.

Replacement, the subproblem approach (Koberstein 2005, which Huangfu and Hall name as the
source of their ratio test; HiGHS uses the same construction): when flips alone leave a dual
infeasibility, solve the same LP with these bounds on every column and logical:

| True bounds | Phase-1 bounds |
|---|---|
| free | [−1000, 1000] (`phase1FreeBox`) |
| lower only | [0, 1] |
| upper only | [−1, 0] |
| boxed, fixed | [0, 0] |

Every column is boxed, so any basis is dual feasible after flips, and the dual method runs
on values of size 1 to 1,000. Its optimal objective is 0 exactly when the final basis is dual
feasible for the true bounds: restore them, recompute x_B, go on with phase 2 from that
basis. A negative optimum means the true problem is dual infeasible: the basis goes to the
primal method, which decides between unbounded and infeasible, with the checks of §4.1.
`phase1Iterations` counts the subproblem's iterations. The ±1e6 boxes stay as the fallback
when the subproblem hits its iteration limit, with a warning.

### 4.6 Cost perturbation from the start; a clean-up without a fixed cap

`Simplex.Perturbation.onStall` waits for 1,000 iterations without growth of the objective.
The relaxations of the panel are degenerate from the first pivot (share of basic variables at
a bound: `trento1` 0.57, `30_70_45_05_100` 0.59, `air04` 0.65, `aflow30a` 0.82), and seven
runs of the sweep ended as
`numericalFailure("the clean-up after cost perturbation exceeded 500 iterations")`.

- New case `Simplex.Perturbation.automatic`, the default: the dual method perturbs its costs
  before its first iteration when more than 30% of the nonbasic reduced costs of the start
  basis are zero within the dual tolerance, and otherwise behaves as `.onStall`. The
  perturbation is the existing one (`perturbCosts`, relative 1e-6, in the direction that keeps
  each reduced cost feasible).
- The clean-up after the perturbation is removed has no cap of its own. It is bounded by the
  run's iteration limit and by the gate, and it warns once when it passes max(500, m / 10)
  iterations. `SimplexEngine.cleanupIterationLimit` stays as a fault-injection hook for the
  liveness tests and is `nil` by default.
- Node LPs of branch and bound do not perturb at the start (their start basis is one bound
  change from optimal); `.onStall` remains their rule.

### 4.7 Bound shifting in the primal method

Ten runs ended as `numericalFailure("primal feasibility could not be maintained")`: in phase 2
a basic variable was found outside its bound 25 times, each time sending the method back to
phase 1 (`SimplexEngine+Primal.swift`, `phaseReturns`).

Replacement: a basic variable found outside a bound in phase 2 by at most
100 × `Tolerances.primalFeasibility` (relative to max(1, |bound|)) has its working bound
moved to its value, which is a bound perturbation (`boundsPerturbed = true`) and is removed
at the end like one: the true bounds come back and the dual method cleans up, without a cap
(§4.6). A larger excess still returns to phase 1, and the count that ends the run rises from
25 to 100 with the same message.

### 4.8 The factorization

The stability rules of the sparse LU stand as specified: threshold pivoting with u = 0.1 and
one retry at u = 0.5 when the growth exceeds 1e10 (§5.2, LU-09); refusal of an update whose
new pivot is small or disagrees with the engine's (§5.4 for Forrest–Tomlin, §5.9 for the
middle product form); the residual check of v0.1 §6.3 after every refactorization and after
any pivot below 1e-7.

### 4.9 Named constants this chapter adds

| Name | Value | Protects |
|---|---|---|
| `SimplexEngine.phase1FreeBox` | 1000 | the size of values in dual phase 1 |
| `SimplexEngine.startPerturbationShare` | 0.30 | when the dual method perturbs before iterating |
| `SimplexEngine.shiftLimitFactor` | 100 | the largest excess a bound shift absorbs, in tolerances |
| `SimplexEngine.phaseReturnLimit` | 100 | the returns to phase 1 before the run fails |
| `SimplexEngine.residualRefinementPasses` | 3 | the passes of §4.3 |
| `Violation.reportThreshold` | 1e-6 | the absolute row violation that earns a warning |

## 5. Sparse LU factorization and the simplex around it

§5.1–§5.7 are revision 1's design, unchanged except where a sentence points to a later
section. §5.8–§5.13 are new in revision 2 and are what §2.3 (RC1, RC2) asks for beyond the
factorization itself. §5.14 and §5.15 are new in revision 3.

### 5.1 The seam that exists

`BasisFactorization` (`Sources/ZTronLPNumerics/BasisFactorization.swift`) is the whole
contract: `refactor(basic:lp:)`, `ftran`, `btran`, `update(alpha:leaving:)`,
`updatesSinceRefactor`, `needsRefactor`, `conditionEstimate()`. The engine calls nothing else.
Three facts of the existing code shape the design:

- `EtaFile`, the product-form update file, is an internal type of the module that both
  existing strategies share. A third strategy can use it unchanged.
- A singular basis is reported as `NumericalError.singular(positions:rows:)`: basis
  positions that got no pivot, each paired with a row that no pivot covers. The engine
  replaces those columns by the logicals of those rows (`SimplexEngine.repairBasis`).
- `update(alpha:leaving:)` receives the entering column already transformed by `ftran`. A
  Forrest–Tomlin update needs the column *before* the U-solve (the "spike"); §5.9 adds two
  requirements with default implementations that record it, so no existing strategy changes.

### 5.2 The factorization

`SparseLU` factors the m × m basis matrix B (columns `basic` of `[A −I]`) as a sequence of
m pivots (i_t, j_t), t = 1…m, where i_t is a row and j_t a basis position, by Gaussian
elimination with **Markowitz ordering and threshold pivoting**:

- **Active matrix.** Rows are stored as lists of (position, value); for each position the
  list of rows that hold an entry in it (pattern only; an entry removed by elimination is
  dropped lazily). Counts `rowCount[i]`, `colCount[j]` over the active part.
- **Phase 1, singletons.** While a position has one active entry, pivot on it (no
  elimination, no fill: the row becomes a row of U). While a row has one active entry, pivot
  on it (its column becomes a column of L; nothing else changes). Both run from queues, in
  O(nonzeros). On LP bases this phase usually takes most pivots.
- **Phase 2, the nucleus.** Among the four active positions with the fewest entries (ties to
  the lower index), every entry (i, j) with `|a_ij| ≥ u·max_k |a_kj|`, u = 0.1, is a
  candidate; the one with the smallest Markowitz count (rowCount − 1)·(colCount − 1) wins,
  ties to the larger magnitude, then the lower row. Rows that become singletons re-enter
  phase 1's queue.
- **Elimination.** For the pivot (i, j): U gets row i as it stands (pivot value and the
  other active entries); L gets, for every other active row k with an entry in j, the
  multiplier `a_kj / a_ij`; row k ← row k − multiplier·row i, with fill-in appended and
  entries below `dropTolerance` (1e-14) dropped.
- **Singularity.** A position whose largest active entry is below
  `singularityTolerance·(largest entry of B)` (1e-11, as `DenseLUBasis`) cannot be pivoted.
  When only such positions remain, the factorization throws `.singular` with those
  positions and the rows still active, paired in order.

L is the pivot-ordered list of column etas (row i_t, multipliers); U is the pivot-ordered
list of rows (pivot value u_t, entries in positions pivoted later). `fillRatio` is
(nonzeros of L and U) / (nonzeros of B).

The pivot search scans the active positions for the four sparsest: O(active) per pivot,
O(nucleus²) in all. That is the simple choice and it is enough for the size envelope (§5.7);
count buckets replace the scan in LU-20 (§5.14).

### 5.3 Solves

With y indexed by row and x by basis position:

- `ftran` (B·x = b): for t = 1…m, `y[k] −= l_k·y[i_t]` over the eta of t; then for
  t = m…1, `x[j_t] = (y[i_t] − Σ v·x[j]) / u_t` over the entries (j, v) of U's row t.
- `btran` (Bᵀ·w = c): for t = 1…m, `v_t = c[j_t] / u_t`, then `c[j] −= v·v_t` over row t,
  and `w[i_t] = v_t`; then for t = m…1, `w[i_t] −= Σ l_k·w[k]`.

Both run over dense right-hand sides and skip a pivot whose value is zero. After LU-10 the
factors are flat arrays (`start`, `index`, `value`) and the loops run on unsafe buffers. §5.8
adds the kernels for sparse right-hand sides.

### 5.4 Updates

**Product form (required).** `SparseLUBasis.update` appends to its `EtaFile`, exactly as
the two existing strategies do; `ftran` applies the file after the base solve, `btran`
before it.

**Forrest–Tomlin (third stage; the second is the middle product form of §5.9).** Replacing the column at position p = j_s by the entering
column a_q changes U only in column p, which becomes the spike w = U·α (α is the `ftran`'d
column the engine passes; with §5.9 the spike is the recorded partial result). Then:

1. Move pivot s to the end of the pivot order. Every other row stays upper triangular; row s
   now has its old entries (positions pivoted after s) on the wrong side.
2. Eliminate them: with ρ the entries of row s, for t after s in the old order with
   ρ[j_t] ≠ 0: μ_t = ρ[j_t] / u_t; ρ ← ρ − μ_t·(row t); record (i_t, μ_t).
3. New pivot value `u_s' = w[i_s] − Σ μ_t·w[i_t]`; row s becomes that pivot alone.
4. Column p of U: remove the old entries from the rows before s (found through the column
   index), insert `w[i_t]` into every other row t where it is not zero.
5. Append the row eta (i_s; the pairs (i_t, μ_t)). `ftran` applies row etas between the
   L-solve and the U-solve (`y[i_s] −= Σ μ_t·y[i_t]`), `btran` in reverse, transposed.

The update is refused with `NumericalError.unstableUpdate` — the engine then refactors —
when `|u_s'| < 1e-9·max|w|` or when `u_s'` disagrees with `α[p]·u_s` by more than 1e-6
relative (the two are equal in exact arithmetic). Tombstones in the pivot order and dead
entries in the column index are tolerated until the next refactorization.

`SparseLUBasis.Update` selects `.productForm`, `.middleProductForm` (§5.9) or
`.forrestTomlin`; which is the default is decided by measurement (LU-16).

### 5.5 Refactorization, accuracy, condition

- `needsRefactor`: after `refactorInterval` updates (100); when the update storage exceeds
  three times the factor's nonzeros plus m; when an update's growth (largest |α_i / α_r|,
  or |μ|) exceeds 1e7.
- Accuracy is the engine's business as before: the residual check of v0.1 §6.3 runs on any
  factorization.
- `conditionEstimate()` returns `nil`. The engine estimates κ₁ itself, by Hager's method on
  `ftran`/`btran`, for a factorization that has no estimate of its own
  (`SimplexEngine.basisConditionEstimate`).

### 5.6 Selection

- `Simplex.Factorization` gains `.sparseLU`; `makeFactorization(rows:)` returns
  `SparseLUBasis` for it.
- `.automatic`: dense LU up to `Simplex.denseBasisLimit` rows and sparse LU above, with the
  limit set where the benchmark of LU-11 puts the crossover (expected well under 1,500;
  the netlib bases, 27 to 444 rows, decide the low end).
- Dependents that name a factorization and follow the change: `Automatic.Choice.sparseSimplex`
  (`Simplex(.dual, factorization: .sparseQR)` → `.sparseLU`), the size estimate of CP-SAT's
  LP worker (`Sources/ZTronLPCPSAT/LPRelaxation.swift`, `8·m·m` or `96·nonzeros` today), the
  transport section of `ZTronLPBenchmarks`, README §2.5 and README §2.7.
- `SparseQRBasis` stays, selectable, and is no longer chosen automatically.

### 5.7 Complexity and memory

| | Time | Space |
|---|---|---|
| `refactor` | O(nonzeros of B) for phase 1; O(nucleus² + fill work) for phase 2 | 12 bytes per nonzero of L and U, plus O(m); 24 with the transposed copies of §5.8 |
| `ftran`, `btran` | O(nonzeros of L and U + update storage) | in place |
| Product-form update | O(m) | up to 12·m bytes per update |
| Forrest–Tomlin update | O(m + entries touched) | one sparse row eta and the spike's nonzeros |

Design envelope: bases up to 50,000 rows whose nucleus stays under 5,000. Outside it the
factorization is still correct; the benchmark says where it stops being fast.

### 5.8 Hyper-sparse solves

Revision 1 left these out. The sweep puts them in: `30_70_45_05_100` has 3.8 nonzeros per
row, and a solve that walks all m pivots for a right-hand side with one nonzero is the dense
cost again in another form. Huangfu and Hall report that half of their 30 test problems are
hyper-sparse, and their solver's design assumes it.

**What a sparse right-hand side reaches.** For L stored as column etas (pivot row i_t,
multipliers into rows k), the nonzeros of L⁻¹b are the rows reachable from the nonzeros of b
along edges i_t → k; a depth-first search lists them in an order in which every eta is
applied after the etas that feed it (Gilbert and Peierls 1988). The numeric solve then
touches those etas only. The same holds for U, for Lᵀ and for Uᵀ, each on its own graph.

**Both orientations of both factors.** A solve can skip work only when it pushes a computed
value forward along a column; pulling along a row must visit the row. So after LU-10's flat
storage the factorization also builds the transposes:

| Solve | Needs |
|---|---|
| `ftran`, L part | L by columns (the etas, as stored) and `etaOfRow[i]` |
| `ftran`, U part | U by columns (new copy) |
| `btran`, Uᵀ part | U by rows (as stored) |
| `btran`, Lᵀ part | L by rows (new copy) |

Memory becomes 24 bytes per nonzero of L and U plus O(m).

**Three kernels per triangular solve**, chosen per call:

| Kernel | When | Cost |
|---|---|---|
| dense | the right-hand side has more than 30% nonzeros | O(nonzeros of the factor) |
| sparse | otherwise, unless the next row applies | O(m + nonzeros touched) — walks the pivot order, skips zero pivots |
| hyper-sparse | the right-hand side has at most `hyperSparseDensity` = 10% nonzeros **and** the running average density of this kind of solve's results is at most `hyperSparseHistory` = 5% | O(reach + nonzeros touched) |

The running average is kept per solve kind (entering column, pivot row, DSE, flips) as
0.95·old + 0.05·new, as HiGHS does to avoid a search whose result turns out dense. The
search uses an explicit stack and two work arrays of length m owned by the factorization's
scratch, so a solve allocates nothing. Under the Forrest–Tomlin update, which reorders the
pivots of U and changes its rows in place, the U parts use the sparse kernel over the order
array; the hyper-sparse U kernels serve the two product-form kinds.

**The seam.** `BasisFactorization` gains two requirements with default implementations, so
`DenseLUBasis` and `SparseQRBasis` need no change:

```swift
func ftran(_ rhs: inout IndexedVector, scratch: inout SolveScratch, kind: SolveKind)
func btran(_ rhs: inout IndexedVector, scratch: inout SolveScratch, kind: SolveKind)
```

The defaults call the `[Double]` forms and rebuild the index list. `IndexedVector`
(`Kernels.swift`) is the existing type: dense values, an index list, `isSparse`.
`SolveScratch` holds the stack, the marks and the density averages; the engine owns one per
worker, which keeps the factorization a value that concurrent readers can share (§5.12).

### 5.9 The middle product-form update

Huangfu and Hall (2015) measure their middle product form 40% more efficient than the better
of the product form and their alternate product form, and Forrest–Tomlin 34% more efficient
than the middle product form. It is a rank-one update like the product form, needs none of
the row surgery of §5.4, and is undone by truncation (§5.11). It becomes the second update
kind, ahead of Forrest–Tomlin.

With B = L·U and the entering column a_q replacing position p:

```
B̄ = L·(I + (ã_q − u_p)·ẽ_pᵀ)·U,   ã_q = L⁻¹a_q,   u_p = U·e_p,   ẽ_p = U⁻ᵀe_p
```

ã_q is the entering column after the L part of `ftran` (and after the earlier middle
updates); ẽ_p is e_p after the Uᵀ part of `btran` (and after the earlier updates, in
reverse). With w = ã_q − u_p and μ = 1 + ẽ_pᵀw = ẽ_pᵀã_q, which equals the pivot element α_p
the engine already has:

- `ftran`: L part; then for each update in order `x ← x − w·(ẽᵀx)/μ`; then U part.
- `btran`: Uᵀ part; then for each update in reverse `x ← x − ẽ·(wᵀx)/μ`; then Lᵀ part.

Each update stores w and ẽ as sparse vectors and μ. The update is refused with
`NumericalError.unstableUpdate` when `|μ| < 1e-9·max|w|` or when μ differs from the engine's
α_p by more than 1e-6 relative.

**The partial results.** The factorization must keep ã_q and ẽ_p from the two solves the
engine makes anyway. Two requirements with default implementations are added:

```swift
mutating func ftranEntering(_ rhs: inout IndexedVector, scratch: inout SolveScratch)
mutating func btranPivotRow(_ rhs: inout IndexedVector, scratch: inout SolveScratch)
```

The defaults call `ftran` and `btran`. `SparseLUBasis` records the intermediate vector in
each. `SimplexEngine.ftranColumn` and `computePivotRow` call these two; every other solve
uses the plain forms. Forrest–Tomlin (§5.4) takes its spike from the same record instead of
recomputing U·α.

`SparseLUBasis.Update` becomes `.productForm`, `.middleProductForm`, `.forrestTomlin`;
`needsRefactor` for the middle form is the rule of §5.5 with the stored nonzeros of w and ẽ
as the update storage.

### 5.10 The dual loop around the solves

Once a solve costs microseconds, what `runDual` does around it decides the speed. Table 1 of
Huangfu and Hall gives the shape to expect from a hyper-sparse dual simplex: FTRAN-DSE 26.4%,
the row product 18.4%, INVERT 13.3%, FTRAN 10.8%, BTRAN 8.7%, the first ratio-test pass 7.3%.
Today's loop has five costs that would stand above that:

| Today (`SimplexEngine+Dual.swift`) | Change |
|---|---|
| `candidates` and `flips` are new arrays every iteration; `rejectedRows` is cleared by a loop over m | engine-owned buffers, cleared by count; a list of rejected rows |
| `candidates.sort` orders every breakpoint (4.1% of `trento1` today) | a binary heap on (ratio, column): heapify, then pop only while the long step continues; the Harris two-pass scans the rest unordered |
| ρ, α, τ are dense arrays; the primal step, ‖ρ‖², the DSE update and the flip FTRAN loop over m | `IndexedVector`s from the solves of §5.8; each loop runs over the index list when the vector is sparse. The DSE update touches only positions where α_i ≠ 0 |
| row selection scans all m basic variables | an infeasibility list: positions whose violation exceeds the tolerance, with a flag array; updated at the positions the primal step and the flips changed. Above 25% of m the full scan is used |
| the residual check runs every 50 iterations (two matrix passes and a solve) | after every refactorization and after a pivot below 1e-7, as §4.8 |

Nothing in the pivoting rules changes: the same row, the same ratio test, the same ties
(lower column index). `SimplexEngine+Primal.swift` gets the first and third changes for its
own vectors; its pricing loop is not touched in this revision.

### 5.11 Node LPs without a refactorization

In branch and bound on `aflow30a`, 33.4% of the samples are in `DenseLUBasis.refactor` and
42.6% under `runProbes`. Every node LP and every strong-branching probe starts with
`loadBasis(parent)` and a refactorization, although a child differs from its parent by one
bound and has the same basis matrix.

**Hot start.** In `SimplexEngine.run`, for `.incremental(parent:changes:)`: when the engine
has a factorization and its basic set equals the parent's (`pos[j] ≥ 0` exactly where
`parent.status[j] == .basic`, one pass over n + m), the engine keeps `head`, the
factorization with its updates, and the DSE weights; it takes the nonbasic statuses from
`parent`, applies the bound changes, and recomputes x_B. Otherwise it loads the basis and
refactors as today. A worker that plunges from a node into its child always takes the hot
path.

**Probes.** `BasisFactorization` gains `mark() -> UpdateMark?` and `rollback(to:)`. The
product form (in every strategy that keeps an eta file, the dense and the QR ones included)
and the middle product form implement them by truncating their update storage;
Forrest–Tomlin returns `nil` (it changes U in place). `SimplexEngine.snapshot()` saves
`head`, `pos`, `status`, x, d, the DSE weights and the mark; `restore(_:)` puts them back.
`simplexProbe` takes a snapshot, runs, and restores, so the candidates of one node share one
factorization. When `mark()` is `nil`, or the probe refactored, the engine falls back to
loading the parent basis. Node workers therefore use the middle product form whatever the
default update of LP solves is.

### 5.12 Parallel dual simplex

Two schemes from Huangfu and Hall (2018), both behind `Simplex(parallelism:)`, default
`.serial`. Their Table 6 gives the gains over their serial solver on 30 LPs, as
geometric means with 8 cores: 1.15 times for single-iteration parallelism, which "typically
results in a slowdown" on hyper-sparse problems, and 1.51 times for parallelism across
iterations (whose one-core version runs at 0.64 of the serial speed). The order of magnitude
is in §5.8–§5.11, which is why this section comes late in the order of §12.2.

**Single-iteration parallelism, `.singleIteration`.** After the ratio test, the three solves
of one iteration — the entering column, the DSE vector τ, the flipped columns — run as three
tasks against the same factorization, each with its own `SolveScratch`, while the calling task
updates the duals. It is used only while the average nonzeros touched per solve exceeds
`sipMinimumWork` (set by PAR-04); below it the loop runs serially.

**Parallelism across iterations, `.acrossIterations(candidates: s)`,** s from 2 to 8, default
`min(threads, 8)` fixed when the solve starts so that the pivot sequence does not depend on
timing:

1. **Major selection.** The s rows with the largest `infeasibility² / weight`.
2. **s row solves in parallel**: ê_i = B⁻ᵀe_i for each candidate.
3. **Minor iterations**, at most s. Take the candidate with the largest current score;
   a candidate whose score has fallen below ψ = 0.95 of its score at selection, or that has
   become feasible, is dropped. Pivot row from ê_p (the row product, in parallel over column
   blocks as today); ratio test as in the serial loop; entering column q. Then, without any
   solve: the duals of all nonbasic columns; the values of the remaining candidates
   (`α_iq = ê_iᵀa_q`); the other ê_i for the basis change, `ê_i ← ê_i − (α_iq/α_pq)·ê_p`.
4. **Major update.** The t entering columns, the t DSE vectors and the flips are solved
   against the factorization as it was at step 1, in parallel; the result for pivot k is
   then corrected by the product-form etas of pivots 1…k−1 of this batch, in order. x_B and
   the DSE weights are updated once per pivot from those vectors. The factorization takes t
   updates of its kind, one after another, or refactors.

The collective Forrest–Tomlin update of Huangfu and Hall (2015) is not required: step 4
applies the updates singly, and an engine built for this scheme uses the product-form kind,
whose etas are what step 4 corrects by. Deterministic branch and bound always runs `.serial`.

### 5.13 What the automatic choices become

| Choice | Revision 1 | Revision 2, each behind its gate |
|---|---|---|
| `Simplex.Factorization.automatic` | dense LU below the measured limit, sparse LU above | the same; the limit is measured after §5.8, when sparse LU is expected to win far lower (G7) |
| `SparseLUBasis.Update` default | the faster of product form and Forrest–Tomlin | the fastest of the three on the panel (G2); node workers: middle product form (§5.11) |
| `Automatic` for a model with integer columns | `BranchAndBound(engine: Simplex(.primal))` | the node engine that proves more of the panel after G7; ties go to `.dual`, whose bound survives a cutoff |
| `Automatic.interiorPointRows` (4,000) | unchanged | measured again at G7: the row count where the interior point overtakes the dual simplex |

### 5.14 Count buckets and a dense block (revision 3)

Revision 2 left these two for later. They are the upper rungs of the fill ladder of §13.7.

**Count buckets (LU-20).** The pivot search of §5.2 scans every active position to find the
four sparsest: O(active) per pivot. Buckets remove the scan. Active positions are kept in
doubly linked lists by their count (`positionBucketHead[c]`, `next`, `previous`), active rows
likewise. The search walks the position buckets from count 1 upward and stops after
`searchLimit` positions (4; 16 on the second rung of §13.7); a count that changes moves its
position between two lists in O(1). The pivot chosen is the one §5.2 defines, ties included,
so the factors do not change.

**A dense block (LU-21).** When the active submatrix is at least 64 × 64 and more than half
full, elimination stops and the k × k active part is copied into a dense array and factored
by `DenseLU` (LAPACK, as `DenseLUBasis` does). The block becomes the last k pivots:

- `ftran`: the sparse etas of L; then the block's forward and backward solve on its k rows,
  which gives x at the block's positions; then the sparse rows of U for the earlier pivots.
- `btran`: the sparse part of Uᵀ; the block's transposed solve; the sparse part of Lᵀ.

The block is built only where the fill ladder of §13.7 asks for it (DEF-07 turns the trigger
on and charges the block's 8·k² bytes to the ledger).

A block that LAPACK finds singular reports its unpivoted positions and rows as §5.2 does.
The hyper-sparse kernels treat the block as one node that reaches all its positions. A
factorization that holds a dense block takes product-form or middle product-form updates
only; under `.forrestTomlin` it uses the middle product form until the next refactorization
(`SparseLUBasis.effectiveUpdate`, which every update path reads).

### 5.15 A penalty crash for the primal simplex (revision 3)

The reference list of this revision names Galabova's thesis for the crash that HiGHS runs
before its simplex (the Idiot crash, which HiGHS takes from Clp). The thesis was not read
(Appendix B). What follows is a crash of that kind, specified here from its general idea — a
few cheap sweeps that roughly minimize a penalty function — and judged by G7's measurement
alone.

With `r_i(x)` the amount by which `a_iᵀx` lies outside `[rl_i, ru_i]` (signed, 0 inside),
the crash roughly minimizes over the box of the column bounds

```
h(x) = cᵀx + Σ_i λ_i·r_i(x) + (1 / 2μ)·Σ_i r_i(x)²
```

- **Start.** Each column at its bound nearer to zero, or 0 when free; λ = 0;
  μ = max(1, ‖c‖∞).
- **A sweep** visits the columns in index order. For column j, with the rows of its column
  whose `r_i ≠ 0`: `g = c_j + Σ a_ij·(λ_i + r_i/μ)`, `H = (1/μ)·Σ a_ij²`. If H > 0 the column
  moves by `−g/H`, clipped to its bounds; if H = 0 it moves to the finite bound that the sign
  of c_j prefers, if there is one. Row activities are updated along the column. A move that
  would raise h is undone and tried once at half the step, then dropped, so that h never
  rises between two updates of λ.
- **Schedule.** 6 rounds of 5 sweeps. After each round `λ_i ← λ_i + r_i/μ` and μ ← μ/10.
  The work is about 30·nnz when no move is undone and 120·nnz at most; the gate is checked
  once per sweep.
- **Use.** The point goes to the engine as `WarmStart.primalPoint`, whose `crashFromPoint`
  exists. `CrashKind.penalty` selects it; `Simplex(.primal)` uses it only when asked. The
  sweeps run in `Simplex.solveReduced`, on the presolved problem before scaling, because
  `crashFromPoint` scales the point it is given.

G7 measures the primal simplex with and without the crash on the LP-speed class and on the
netlib set. It becomes the primal method's default start only if it is faster on at least 60%
of them and never more than 1.25 times slower.

## 6. Cutting planes

§6.1–§6.9 are revision 1's design, unchanged but for their section numbers and one sentence
of §6.8. §6.10 and §6.11 are new in revision 3: two more families, separated at the root like
the first two.

### 6.1 Scope: cut and branch

Cuts are separated **at the root only**, in rounds, before the tree is created. The search
then runs on the LP with the surviving cuts as ordinary rows. Nothing in `SearchTree`, in the
workers or in `NodeLPStrategy`'s requirements changes; no cut is added or removed below the
root. This is the v0.1 §9.5 entry "Gomory mixed-integer cuts at the root", widened by cover
cuts.

### 6.2 Data model

```swift
struct Cut: Sendable {
    var columns: [Int32]        // structural columns, ascending
    var coefficients: [Double]
    var lower: Double           // Σ a_j·x_j ≥ lower: every cut is stored in ≥ form
    var family: CutFamily       // .gomory, .knapsackCover
    var efficacy: Double        // (lower − a·x*) / ‖a‖₂ at the point it was separated from
}
```

A cut lives in the space of the n structural columns: logical variables are substituted out
before a cut is stored (§6.5). The **pool** of one round is an array of cuts; selection
(§6.7) reduces it to the cuts that become rows.

### 6.3 The loop

```
x*, basis ← root LP (solved by the node engine as today; its analysis stays the root analysis)
repeat up to cuts.maxRounds:
    gate.check()
    pool ← separators(lp, x*, basis)            // §6.5, §6.6
    chosen ← select(pool)                       // §6.7; stop if empty
    lp ← lp.appendingRows(chosen)               // §6.4
    x*, basis ← dual simplex on lp from basis extended by the new logicals
    stop if the LP is infeasible (the MILP is), if the bound moved by less than
        1e-4·max(1, |bound|) in each of the last three rounds, or on a stop signal
drop the cuts whose logical is basic at the last optimum (§6.4)
```

The loop re-solves with its own `Simplex(.dual, presolve: false)` whatever the node engine
is: after rows are appended the old basis with the new logicals basic is dual feasible, which
is the dual method's start. Each re-solve has the iteration budget of a node,
`max(1,000, 10·(m + n))`, times four; a re-solve that hits it ends the loop with the cuts of
the previous round.

### 6.4 The augmented LP

`CompiledLP.appendingRows(_:)` (Core) returns the problem with rows appended: same columns,
bounds, costs, integer columns and names, new row names `cut1…`, `scaling: nil`, the
transpose rebuilt. It is O(z + m + n + new entries).

**Extended basis.** For k appended rows the basis gains k logical columns, all basic:
statuses appended as `.basic`, positions appended to `basic`.

**Dropping slack cuts.** A cut whose logical is basic at the final optimum is not binding;
removing its row and its logical from the basis leaves an optimal basis of the smaller LP.
The LP handed to the tree therefore holds the binding cuts only, and the tree's root state
is that basis.

**Engines.** The tree's workers are made by the node engine on the augmented LP
(`engine.makeWorker(lp:context:)`). The root state they start from is the cut loop's final
basis when `Engine.State` is `Basis` (both shipped engines); for any other state type the
engine solves the augmented LP once more with `solveRoot`. A user-defined engine therefore
needs nothing new.

### 6.5 Gomory mixed-integer cuts

For a basic integer column whose value has a fraction in [0.01, 0.99]:

1. **The row.** ρ = B⁻ᵀ·e_r by `btran` on a factorization of the final basis
   (`Simplex.makeFactorization(rows:)`). The basis is factored from the scaled copy of the
   LP (`Scaler.scale`, the matrix an engine factors) and ρ is unscaled afterwards: taken
   unscaled, a well-conditioned basis whose pivots lie eleven orders of magnitude apart is
   refused as singular, and every Gomory cut of the round is lost. The row is the
   combination of the problem's rows with ρ: Σ_j α_j·x_j + Σ_i α_{n+i}·s_i = 0 with
   α_j = ρᵀ·a_j for **every** structural column, the basic ones included, α_{n+i} = −ρ_i
   for every logical, and s = A·x. It holds at every point and for any ρ: nothing below
   asks how close the computed ρ is to a row of B⁻¹. For an exact ρ the basic columns
   would have 1 at the row's own column and 0 elsewhere; for the computed one they have
   what the sums give (1 + 2e-17, 5.6e-17), and those numbers are terms of the row like
   any other. (The first design left the basic columns out and covered what it left out
   by an error of the row's equation, each basic column weighed by its bounds. A basic
   column without an upper bound has no such weight: with the rows
   `x0 + x1 + 0.25·x2 + c·x3 = 2.5` and `3·x1 − K·x3 = 0`, K = 2³², c = 1 − fl(1/3)·K,
   x0 integer and x1 ≥ 0 basic, the correctly rounded ρ = (1, −fl(1/3)) leaves 2⁻⁵⁴ on x1,
   and the cut was violated at a feasible integer point by 7.9e-8, by 2.0e-5 at K = 2⁴⁰.
   And where the bounds were large the weight, taken a priori, cost rows that are sound:
   none was handed out at bounds of 1e15.)
   Each structural entry is computed to second order, as (value, low, error): the exact
   ρᵀ·a_j is value + low + θ with |θ| ≤ error. The products are taken with their
   remainders (one fused multiply-add each), the high parts are summed without loss, the
   remainders are summed into the low part, and what that last sum loses is measured and
   added up in magnitude, upward, into error; a product below 2⁻⁹⁶⁸ in magnitude, whose
   remainder is not to be trusted, adds 2⁻¹⁰⁷⁴. In a 0/±1 model nearly every entry has
   low = error = 0. An entry is left out only when all three numbers are 0. A logical's
   entry is the number −ρ_i itself, with no rounding, and is left out when it is 0.
2. **Shift.** Every column of the row is measured from a bound that holds at every
   feasible point: t_j = x_j − l_j or t_j = u_j − x_j, so that t ≥ 0 there, and the row
   becomes Σ a′_j·t_j = β with a′_j = α_j or −α_j and β = −Σ α_j·bound_j. The bounds are
   the ones the caller gives (`bounds`: the problem's own by default, the root
   propagator's when there is one; any that hold at every feasible point). For a logical
   they are the row's sides, each replaced by the row's activity over the column bounds,
   rounded outward, where that is tighter: a basic logical of a `≤` row gets a range
   that way.
   - A nonbasic column is measured from the bound its status names, and from the other
     where that one is infinite. A fixed column has no t: its term goes into β.
   - A basic column is measured from its finite bound nearer to the point, the lower on
     a tie: its t* at the LP point is then as small as it can be.
   - An integer column that has no finite bound and whose entry is an exact integer
     (low = error = 0) takes no part: α_j·x_j is an integer at every integer point and
     moves neither the fraction nor the cut. It is the x_B of the textbook derivation,
     which needs no bound.
   - Any other column k without a finite bound is eliminated, exactly. With i a row in
     which k is the only column without a finite bound, and whose logical has one, and
     q = α_k / a_ik, the vector ρ − q·e_i gives a row in which the coefficient of x_k is
     0 by algebra, not by computation. q is known as a double with a measured error ε
     (the remainder of the division, the entry's low part and its error, over |a_ik|):
     every entry of row i moves by −q·a_ij and takes ε·|a_ij| into its error, and the
     logical of row i moves by +q and takes ε. Among the rows that qualify the one with
     the largest |a_ik| is taken, the lowest on a tie. Where none qualifies the row is
     refused (`unbounded`): a coefficient that is not known to be 0, on a column that can
     go either way without limit, is covered by no relaxation (its term is a V in x_k,
     and no line lies above a V).

   t_j counts as integer when its column is integer and the bound it is measured from is
   integral; a logical is integer when its row has integral coefficients on integer
   columns only (t = s − rl or ru − s is then an integer exactly when that bound is).
   β is summed to second order like an entry ((value + low)·bound, products and sums with
   their remainders), and δ, its error, is what that sum lost, plus Σ error_j·|bound_j|,
   plus the rounding of taking the fraction: all measured, all summed upward. f₀ is the
   fraction of β and must lie in [0.01, 0.99]. It is not the fraction of the point's
   coordinate: an engine accepts a row that misses its bound by a tolerance, a tableau
   entry multiplies the miss, and a cut derived from the coordinate is not valid. Nor is
   it the fraction of the textbook's x̄ where a basic column has a large bound: 5.6e-17
   on a column measured from −1e15 moves β by 0.056, and the cut on the moved fraction
   is the valid one.
   The cut is relaxed by δ, not refused for it: a feasible integer point has its own
   fraction within δ of f₀, every γ_j(f₀) is at least (1 − δ/min(f₀, 1 − f₀)) times the
   γ_j of that fraction, and t ≥ 0, so Σ γ_j·t_j ≥ 1 − δ/min(f₀, 1 − f₀) holds at every
   such point, whatever the size of δ.
3. **Formula.** With f_j = a′_j − ⌊a′_j⌋ for integer t_j:
   γ_j = f_j / f₀ if f_j ≤ f₀, else (1 − f_j) / (1 − f₀); for continuous t_j:
   γ_j = a′_j / f₀ if a′_j ≥ 0, else −a′_j / (1 − f₀); for every t_j of the row, those of
   the basic columns included. Each γ_j is computed on the entry's value and then raised
   by e′_j / min(f₀, 1 − f₀), with e′_j = |low_j| + error_j. γ is continuous in a′ (also
   across an integer) and never steeper than 1 / min(f₀, 1 − f₀), so the raised value is
   at least the γ of the exact entry; and t_j ≥ 0, so a larger coefficient only weakens
   the cut. This covers the rounding of every entry whatever the bounds of its column,
   and no threshold decides what is noise.
   **Small terms.** The terms of the basic columns are 1e-16 of the others, and a cut
   whose coefficients span more than 1e6 is not a row for an LP (§6.7). With γ_max the
   largest γ and floor = 2e-6·γ_max, a term below the floor is either *dropped* (left
   out, and γ_j·R_j comes off the right-hand side, R_j = u_j − l_j the range of its
   column: valid because t_j ≤ R_j) or *raised* to the floor (valid because t_j ≥ 0; it
   needs no second bound). Dropping costs γ_j·(R_j − t*_j) of the cut's violation at the
   LP point and raising costs (floor − γ_j)·t*_j; the cheaper is taken, the raise on a
   tie and wherever R_j is infinite. A nonbasic column has t* = 0 and is raised for
   nothing. A basic column with a range is dropped for γ_j·R_j: 2.2e-7 for 1.1e-16 on a
   range of 2e9, and 0.2 on a range of 2e15, which is what the row can truly be off by
   over such a range.
   The cut of the row is Σ γ_j·t_j ≥ 1 − δ/min(f₀, 1 − f₀) − Σ_dropped γ_j·R_j. A row is
   refused only where no cut can come of it, with its reason, and the reasons are counted
   (CUT-07.2): `fraction` (f₀ outside the range), `unbounded`, `notFinite` (an entry, a
   product with a bound or a γ is not finite), `trivial` (the right-hand side is 0 or
   less) and `noTerm` (no term is left: the row then says that an integer equals a
   fraction, which is infeasibility, not a cut, and not for a separator to conclude from
   doubles).
4. **Back-substitution.** Replace t_j by its definition, with the bound it was measured
   from (step 2), and each logical s_i by a_iᵀ·x; collect terms on structural columns;
   move constants to the right. The right-hand side is 1 less the relaxations of steps 2
   and 3. The products and
   sums of this step round, and their error multiplies x at every feasible point. Each
   coefficient keeps the bound E of its rounding (the remainders of its products and
   additions, exact, in magnitude) and is moved outward by it about a finite bound of its
   column, as γ in step 3: with x_j − l_j ≥ 0 the larger coefficient only weakens the cut,
   and costs 2·E·|l_j| of the right-hand side when l_j < 0, nothing otherwise (mirrored
   about u_j when only that is finite). The rounding of the constant comes off the
   right-hand side. A coefficient with rounding on a free column rejects the cut.

At most `maxCutsPerRound` rows are tried per round, most fractional first (distance of f₀
from 0.5, ties to the lower column).

### 6.6 Knapsack cover cuts

For each side of each row that can be written Σ a_j·x_j ≤ b over binary columns with
a_j > 0 — after complementing binaries with negative coefficients (x → 1 − x̄) and replacing
every other column by the bound that weakens the row, which must be finite:

1. **Cover.** Take columns in order of increasing (1 − x*_j) / a_j until Σ a_j > b; then
   drop columns, largest (1 − x*_j) first, while the sum stays above b (a minimal cover C).
2. **Extension.** Add every column with a_j ≥ max over C.
3. **Cut.** Σ_{j ∈ E(C)} x_j ≤ |C| − 1, mapped back through the complementation and stored
   in ≥ form. It is kept when violated by x* by more than 1e-6 and not rejected by §6.7,
   whose tests also give it its efficacy.

### 6.7 Selection and safeguards

A cut is **rejected** when its right-hand side or a coefficient is not finite. Its small
coefficients are then cleaned: with floor = 2e-6 times the largest coefficient in
magnitude, a coefficient below the floor is either *dropped* (its term moved to the
right-hand side at the bound that weakens the cut: the upper bound of its column for a
positive coefficient, the lower for a negative) or *raised* to the floor in magnitude,
about the other bound (for a positive coefficient a raised to a′ the right-hand side moves
by (a′ − a)·x_l, which is valid because x − x_l ≥ 0). Of the two the one that takes less
from the cut's violation at the point is used, dropping on a tie; where only one of the two
bounds is finite, the one it allows; a small coefficient on a column with neither bound
rejects the cut. (The first rule dropped below 1e-12 of the largest, rejected a dropped
term without a far bound, and rejected every cut with a coefficient between 1e-12 and 1e-6
of the largest: one small coefficient cost the cut.) After the cleaning the largest and
smallest coefficients differ by at most 5e5, and the cut is rejected when it has more than
max(100, n/2) terms or when its efficacy is below `cuts.minEfficacy` (1e-5). A Gomory
cut's right-hand side is then relaxed by 1e-9·(1 + |lower|), beside the relaxations of its
derivation (§6.5 steps 2 and 3), and the
efficacy is tested once more on the relaxed cut: a cut that the point no longer violates by
`cuts.minEfficacy` is rejected.

**Selection** of a round: by efficacy, highest first; a cut is skipped when its cosine with
a cut already chosen exceeds `cuts.maxParallelism` (0.9); at most `maxCutsPerRound` (100)
are chosen. Identical cuts (same columns, coefficients equal to 1e-9 relative) are one cut.

### 6.8 Integration

- **Bound and events.** The root bound the tree starts from is the LP value after the last
  round. Each round that raises it emits `.boundImproved`. No event case is added.
- **Analysis.** `BranchAndBoundAnalysis.cuts` is a `CutSummary`: rounds, cuts separated and
  applied per family, cuts kept for the search, root bound before and after, LP iterations
  and seconds of the loop. `root` remains the engine's analysis of the LP relaxation as
  given, without cuts.
- **Presolve.** The loop runs after the presolve of the search (bounds-only, or the
  reducing mode of §7.7) and before the tree, on the same column space, so incumbents,
  bound changes and reduced-cost fixing are unaffected.
- **Memory.** The augmented LP is one more copy of the problem plus the cut rows, shared by
  the workers; at most `maxRounds·maxCutsPerRound` rows are ever appended.
- **Liveness.** A cancellation or the deadline inside the loop ends the loop, not the
  solve's contract: the status comes from the search as in v0.1.

### 6.9 Options

```swift
public struct Cuts: Sendable, Hashable {
    public var gomory: Bool = true
    public var knapsackCover: Bool = true
    public var maxRounds: Int = 10
    public var maxCutsPerRound: Int = 100
    public var minEfficacy: Double = 1e-5
    public var maxParallelism: Double = 0.9
    public static let `default` = Cuts()
    public static let none = Cuts(gomory: false, knapsackCover: false)
}
```

`BranchAndBound(engine:branching:nodeSelection:heuristics:cuts:gap:nodeLimit:deterministic:seed:)`;
the parameter sits after `heuristics`, in both initializers.

### 6.10 Mixed-integer rounding cuts (revision 3)

After Marchand and Wolsey (2001). Gomory cuts read the tableau; these read the rows, and
through variable upper bounds they give the flow covers that fixed-charge models need
(`a1c1s1`, the `aflow` family).

**The base inequality** is `Σ a_j·x_j ≤ b`: one side of one row, or of an aggregation (below).

1. **Bound substitution.** A continuous column is replaced by its distance from a bound:
   `x_j = xl_j + t_j` or `x_j = xu_j − t_j`, whichever bound is nearer to x*; or, when a row
   `x_j ≤ u·y` with a binary y exists and is tight at x*, `x_j = u·y − t_j` (a variable upper
   bound; the coefficient of y changes by `a_j·u`). An integer column is complemented,
   `x_j = xu_j − x̄_j`, when x*_j is nearer to its upper bound, and shifted to a zero lower
   bound otherwise. A column with no finite bound on the side needed disqualifies the row.
2. **Relaxation.** Now `Σ_int a′_j·x̄_j + Σ_cont c′_j·t_j ≤ b′` with every variable ≥ 0.
   Continuous terms with `c′_j ≥ 0` are dropped. `s = Σ_{c′_j < 0} (−c′_j)·t_j`.
3. **The cut, for a divisor δ > 0.** With `β = b′/δ`, `f = β − ⌊β⌋`, `ā_j = a′_j/δ`,
   `f_j = ā_j − ⌊ā_j⌋`:

   ```
   Σ_int (⌊ā_j⌋ + max(0, f_j − f) / (1 − f))·x̄_j  −  s / (δ·(1 − f))  ≤  ⌊β⌋
   ```

   It is tried only for f in [0.05, 0.95].
4. **Which δ.** The distinct values `|a′_j|` of integer columns with x̄*_j strictly between
   its bounds, at most 6, largest x̄*_j first; then the best of them divided by 2, 4 and 8. The
   most efficacious cut wins. Then, one at a time, each integer column strictly between its
   bounds is complemented the other way, and the change is kept when the efficacy rises.
5. **Back.** Substitutions are undone, the cut is cleaned by §6.7 (its right-hand side
   relaxed as a Gomory cut's is) and stored with family `.mir`.

**Aggregation.** Starting from a row that is tight at x* and holds an integer column with a
fractional value: while the inequality holds a continuous column whose x* is strictly
between its bounds (the one farthest from them first), a row not yet used in which that
column appears and which is an equality or tight at x* is added with the multiplier that
cancels the column. At most `maxAggregation` = 4 rows are added. Steps 1–5 are tried after
each addition.

`Cuts.mir` (default decided by G11). Per round at most `maxCutsPerRound` starting rows are
tried, most fractional first. Validity is tested by `IntegerEnumeration.mixedOptimum`: for
every integer assignment of a small mixed model, the largest violation of the cut over the
continuous columns is not positive.

### 6.11 Clique cuts (revision 3)

From the clique table of §7.9. A literal is a binary column or its complement. For the LP
point x*, literals are taken in order of decreasing value; a clique is grown greedily from
each literal with value above 0.05 by adding the next literal that is adjacent to every
member; the cut `Σ_{literals in the clique} ≤ 1`, written on the columns, is kept when x*
violates it by more than 1e-6 and it is not a row of the problem. At most
`maxCutsPerRound` cliques per round. `Cuts.clique` (default decided by G11); family `.clique`.

## 7. A larger presolve

§7.1–§7.6 are revision 1's design. §7.7 and §7.8 are new in revision 2: a mode for
mixed-integer problems that removes rows and columns, and doubleton equations. §7.9, probing,
is new in revision 3.

### 7.1 Structure

`Presolve.run` is one function of 250 lines today. It becomes a driver over a
**workspace** (`PresolveWorkspace`, internal): working bounds, row bounds and costs, active
flags and counts for rows and columns, row activity bounds (§7.2, P1), the list of steps.
The matrix itself stays immutable — every rule of this specification removes rows and
columns or changes bounds, row bounds and costs, and none changes a coefficient — so the
reduced problem is still assembled by filtering the original entries.

- `Presolve.Options`: `rules` (an option set, `.all` by default), `maxPasses` (20).
- `Presolve.Statistics`: how many times each rule fired, rows and columns removed, bounds
  tightened. `Presolve.statistics` is public; the `.presolved` event is unchanged.
- `Presolve.run(_:tolerances:mode:options:)`; the three-argument form stays.
- Each rule is one file `PresolveRules+<Name>.swift` with its reduction and its postsolve.
  Postsolve walks the steps in reverse, as today.

### 7.2 Rules for linear programs (mode `.full`)

Notation: row i with bounds [rl, ru], minimum and maximum activity L_i, U_i over the
current column bounds (infinite contributions counted, not summed); d_j = c_j − a_jᵀ·y.
"MILP-safe" says whether the rule may also run when integer columns are present.

**P1 — Activity bounds.** Not a reduction: L_i and U_i for every active row, maintained
when a column bound changes by `RowActivity` (§8.2). `L_i > ru + τ` or `U_i < rl − τ` (τ the feasibility
tolerance scaled by the row's magnitude) is infeasibility. The test runs only when a rule
beyond `.v01` is requested, on rows with at least two active columns; rows with one or none
belong to the singleton-row rule and the empty-row check.

**P2 — Redundant rows** (MILP-safe). `L_i ≥ rl − τ` and `U_i ≤ ru + τ`: the row can never
bind beyond what every engine allows on it. τ here and in P3 is the feasibility tolerance ×
the smaller of 1 and the largest coefficient magnitude of the row over its active columns:
absolute, one value for both sides, never grown by the row's bounds. (A τ that grows with
the bounds lets the far side of `1 ≤ x + y ≤ 1e9` remove the near one, and the interior
point's own test of a row is absolute; the factor below 1 keeps a row of small coefficients,
which an engine scales up before it solves.) Remove it. A side that alone is redundant is
relaxed to ±∞ and recorded. *Postsolve:* y_i = 0, logical basic.

**P3 — Forcing rows** (MILP-safe). With d = L_i − ru (forcing at upper; symmetric at
lower with d = rl − U_i; upper wins when both hold) the row is forcing when |d| ≤ σ,
|d| + E ≤ ρ and `rl ≤ L_i + τ`: the row holds only with every column at the bound b_j that
attains L_i. Fix them there, remove the row. Both sides of the test allow rounding and
nothing else, and measure it twice. σ = 1e-12 × the largest of |ru| and Σ_j |a_ij·b_j|:
what a bound computed as a sum of the row's own terms carries. ρ = 1e-10 × the smallest of
|a_ij|·max(1, |b_j|) over the row's active columns with a_ij ≠ 0: the same distance as a
range of each column. Below the bound the row has slack, and fixing the columns cuts off
every point that uses it: a slack s is a range s/|a_ij| of column j, which a small
coefficient makes large (in `x + 1e-6·w ≤ 1000 + 9e-10` with x ≥ 1000 the slack is within
σ, and w may reach 9e-4). Above the bound the row is missed at its best point, and the dual
that postsolve gives it, d⁰_j/a_ij, puts |y_i|·d between the two objectives: at most
1e-10·|d⁰_j|·max(1, |b_j|) under ρ, without limit under a tolerance in the row's units. A
row further from its bound than that, which P1's wider verdict lets through, is neither
infeasible nor forcing and stays for the engine to judge. The test must also see what it
tests: L_i is taken with the low part of its double-double sum (a sum of exact products:
each product enters with its remainder), and E, the rounding that substitutions have left
in the row bound, is added to |d| before ρ judges it: the true distance is at most
|d| + E. What the double-double sum itself has lost counts in E as well (terms that span
more than its 106 bits: the error allowance `RowActivity` keeps for that side of the row):
in `2⁴⁹·x + 2⁻⁵·y − 2⁻⁶⁰·z − 2⁻⁵·w ≤ 2⁴⁹` with x ≥ 1, y ≥ 1, z ≤ 1 and w ≤ 1 the sum reads
2⁴⁹ and d = 0, the row has a slack of 2⁻⁶⁰, and z, which can be anything from 0 to 1, would
be fixed at 1. A sum that has lost less than ρ is still forcing: the allowance is added,
the row is not refused for it. The two measures are taken only for a row whose bound P1's τ does not tell from
its activity bound, which spares them on every other row; that first test can refuse a
row of very large terms that would pass both, and admits none. E is
accumulated as the substitutions happen, in the one place of the workspace where a fixed
column's product leaves a row bound: the remainder of the product (by FMA) and of the
subtraction (by an error-free sum), in magnitude. It is 0 for a row nothing was
substituted into and for data that is exact, so that a knapsack row of large integers
whose capacity is used up is still forcing; a worst-case bound (substitutions × ulp(1) ×
magnitude) refuses that row from a product of 2e5 on. The row bounds are written by
arithmetic in that one place only, which the workspace enforces (a rule that widens a
side calls it by name). The singleton-row rule, which divides a row bound by a
coefficient, widens the column bound it derives by E/|a_ij|, outward, when that is a range
of the column by P3's own measure (E > 1e-10·(|a_ij|·max(1, |quotient|)), the product in
brackets taken first: 1e-10·|a_ij| is subnormal for a coefficient below 2.2e-298 and would
round the gate up by as much as a factor of 2; where the
quotient is not finite the product |a_ij|·|quotient| is taken as the |bound| it stands
for, so that a side of 1/8 known to within 1/4 over a coefficient of 1e-320 is no bound
and not the bound +∞): in
`0.7·z + 1e-12·x ≥ fl(0.7·3)` with z fixed at 3 the bound left is 0 with E = 2.2e-16, and
x ≥ 0 would cut off every x down to −2.2e-4, which P3 then carries to other columns. Below
that measure the quotient is taken as it is, as P3 takes a distance of that size: widened
always, an equation's column is a range of four ulps instead of a fixed column (a tenth of
an ulp of rounding does that on two problems of the netlib set), and the rule stops
removing what it is there to remove.
τ is P2's, for the row's other side at the forced point. *Postsolve:* each column takes that bound, status at lower or at upper — not
"fixed", the original problem does not fix it. With d⁰_j the reduced cost before row i has a
dual, `y_i = min(0, min_j d⁰_j / a_ij)` (forcing at upper; `max(0, max_j …)` at lower): the
value nearest to 0 that leaves every d_j on the right side (with d_j = c_j − Σ_k a_kj·y_k
every value beyond it does too, but only this one leaves a forced column with d_j = 0 to
take the logical's place in the basis). If y_i ≠ 0 the column attaining
it (ties: the lowest index) becomes basic and the logical nonbasic at the forced bound,
fixed when the row is an equation of the original problem; otherwise the logical is basic.
A dual that is not a finite number (the ratio overflowed, or the data hold a NaN) is not
representable and makes no exchange: the logical stays basic.
On that column, and on every column whose ratio ties with it, the reduced cost is then 0,
and its computed value is rounding. A singleton row undone later in the walk takes its
dual from the reduced cost of its column, divided by its coefficient: it takes only a
reduced cost above the rounding of its own sum, (entries + 1) × ulp(1) ×
(|c_j| + Σ_k |a_kj·y_k|). Without that a small coefficient turns rounding into a dual of
visible size on a row that may have slack, for a tied column as for any column whose
reduced cost is 0 (a basic one).

**P4 — Dominated columns by dual fixing** (MILP-safe). c_j ≥ 0 and no row can be violated by
lowering x_j (for a_ij > 0: rl_i = −∞; for a_ij < 0: ru_i = +∞): fix x_j at its lower bound;
symmetric for c_j ≤ 0 and the upper bound. An infinite bound with c_j ≠ 0 is recorded like
today's empty column that improves forever (`unboundedColumn`); with c_j = 0 the rule does
not apply. *Postsolve:* value at the bound, status at lower or upper; d_j has the right sign
by the condition, nothing to repair.

**P5 — Slack column singletons** (continuous columns only). Column j in one row i, c_j = 0:
it is a slack. Remove the column and widen the row: with a = a_ij > 0,
`rl ← rl − a·xu_j`, `ru ← ru − a·xl_j` (reversed for a < 0; infinite bounds give infinite
row bounds, and a row left without bounds is removed by P2). *Postsolve:* with r the row's
activity without j — if the reduced row was active at a bound that came from a bound of
x_j, x_j is at that bound and nonbasic, the original logical nonbasic at the matching
original bound, y_i unchanged; if the reduced logical was basic, x_j goes to a bound that
keeps `rl ≤ r + a·x_j ≤ ru` when one does (logical stays basic) and otherwise becomes basic
at `(bound − r) / a` with the logical nonbasic at that bound.

**P6 — Free column singletons in equality rows** (continuous columns only). Column j in one
row i, rl = ru = b, and x_j free or with bounds that P1 shows the row implies ("implied
free"): the row defines x_j. Remove both; costs `c_k ← c_k − c_j·a_ik / a_ij` for the
other columns of the row; `c0 ← c0 + c_j·b / a_ij`. *Postsolve:*
`x_j = (b − Σ_{k≠j} a_ik·x_k) / a_ij`, basic; `y_i = c_j / a_ij`; logical nonbasic, fixed.

**P7 — Duplicate rows** (MILP-safe). Rows i and k with a_k = λ·a_i (same pattern, ratio
constant to 1e-10 relative; found by hashing each row's pattern and normalized values): the
second says `rl_k/λ ≤ a_iᵀx ≤ ru_k/λ` (ends swapped for λ < 0). Intersect into row i,
remove row k, remember for each end which row supplied it. Empty beyond τ is infeasibility.
*Postsolve:* if the active end of the merged row came from row k, `y_k = y / λ`, `y_i = 0`,
logical k nonbasic at the matching bound and logical i basic; otherwise `y_i = y`, `y_k = 0`
and logical k basic.

**P8 — Duplicate columns** (continuous columns only). Columns j and k with a_k = λ·a_j:
- costs proportional (c_k = λ·c_j): merge into z = x_j + λ·x_k with the bounds that sum
  implies, kept as column j. *Postsolve:* split z, putting x_k at a bound that leaves x_j in
  range, x_j basic if z was; d_k = λ·d_j.
- otherwise one of the two is always the cheaper way to make z; if the cheaper one is
  unbounded in the useful direction, fix the other at the bound it would be pushed to.
  *Postsolve:* as P4.

**Rules already in v0.1** (fixed columns, singleton rows, empty rows, empty columns, integer
bound rounding) move into the workspace unchanged and run in the same passes.

### 7.3 Rules for mixed-integer programs (mode `.boundsOnly`)

In this mode branch and bound keeps every row and column (HANDBOOK, decision 7; §7.7
specifies the mode that does not), and reports no duals,
so its presolve may tighten anything that keeps the shape and needs only a primal postsolve
— which is the identity:

**M1 — Bound tightening by activity.** From row i and column j: for a_ij > 0,
`x_j ≤ (ru − (L_i − a_ij·xl_j)) / a_ij` and `x_j ≥ (rl − (U_i − a_ij·xu_j)) / a_ij`
(mirrored for a_ij < 0), when the activities involved are finite. Integer columns round
inward. A bound is replaced only when it improves by more than 1e-3·max(1, range) or
becomes finite, to keep the passes finite.

**M2 — P2, P3 and P4 as bound changes.** A forcing row fixes its columns through their
bounds and stays; a redundant row has its bounds set to ±∞ and stays; a dominated column is
fixed through its bounds.

**M3 — Integer rows.** A row whose columns are all integer with coefficients that a power of
ten up to 10⁶ makes integral: divide by their greatest common divisor g and round the
bounds inward, `ru ← g·⌊ru/g⌋`, `rl ← g·⌈rl/g⌉`.

**M4 — Coefficient tightening.** For a row Σ a_j·x_j ≤ b and a
binary column with a_j > 0: if `U_i − a_j < b` the row is redundant whenever x_j = 0, and
with δ = b − (U_i − a_j) both a_j and b may be lowered by δ. This changes coefficients, so
the reduced problem gets a matrix with the same pattern and new values. Once the overlay of
§7.8 exists, the new values are written through it.

### 7.4 Order and limits

One pass: integer rounding and fixed columns; P1; P2 and P3; singleton rows; P4; P5 and P6;
empty rows and columns; P7; P8. In `.reduceMILP`, doubleton equations (§7.8) run after P6.
Passes repeat while something changed, at most
`Options.maxPasses` times. P7 and P8 hash every row or column and run at most twice per
solve. Each pass is O(z + m + n) expected.

### 7.5 Certificates

A reduced problem that turns out infeasible or unbounded has a ray in the reduced space.
The v0.1 rules map such rays back; for the rules of this specification that is not required.
When any of P2–P8 fired and the reduced problem is infeasible, unbounded, or neither can be
told, the engine solves the original problem without presolve and returns that answer and
its certificate — what `Simplex` already does when presolve itself proves infeasibility.

### 7.6 Warm starts

`reducePrimal` drops removed columns (a merged pair of P8 contributes x_j + λ·x_k).
`reduceBasis` keeps the statuses of kept rows and columns; it is a hint, and the engine
repairs it, as today.

### 7.7 A MILP presolve that removes rows and columns

§7.3 keeps the shape of the problem because HANDBOOK decision 7 wants node LPs, bases and the
root analysis in the original column space. On MIPLIB that leaves the search with every
redundant row at every node: the current presolve removes nothing from `a1c1s1`, `trento1`,
`aflow30a` and `air04`, and in the bounds-only mode nothing from any model. Cederberg and Boyd
(2026) measure that a presolver built from cheap rules alone — singleton rows, doubleton
equations, redundant rows, column singletons, variable locks — keeps about 90% of a
commercial presolver's reduction on LPs. Those are the rules of §7.2 plus §7.8.

**A third mode.** `Presolve.Mode.reduceMILP` removes rows and columns of a problem with integer
columns, with a **primal** postsolve only:

| Rule | In `.reduceMILP` |
|---|---|
| v0.1 rules, P2, P3, P4, P7, M1–M4 | as specified (all are MILP-safe) |
| P5, P6, P8 | on continuous columns only, as specified |
| doubleton equations (§7.8) | yes |

Integer columns leave the problem only fixed at an integral value, so `expandPrimal` of an
integral reduced point is integral.

**The search on the reduced problem.** `BranchAndBound(presolve:)` takes
`.boundsOnly` (today's behaviour) or `.reduce`; the default is decided by G4. With `.reduce`:

- node LPs, bases, bound changes, pseudocosts, cuts (§6) and heuristics (§8) live in the
  reduced column space;
- an incumbent is expanded with `expandPrimal` and admitted by `IncumbentRule.admits` on the
  **original** problem (§4.1) before the tree sees it; its objective is the original one;
- `BranchAndBoundAnalysis.root` is the engine's analysis of the reduced relaxation with its
  point expanded; its duals and reduced costs are `nil`, and one warning says the root
  analysis describes the presolved relaxation. `finalBasis` is the reduced basis through
  `expandBasis`;
- a presolve that proves infeasibility answers `.infeasible` as today; an unbounded column
  answers `.infeasibleOrUnbounded`.

HANDBOOK decision 7 is rewritten by X-03 to say which mode is the default and why.

### 7.8 Doubleton equations

Row i: `a_j·x_j + a_k·x_k = b` with two active columns. x_j is the column removed when it is
continuous; when both are integer the rule applies only if `a_k/a_j` and `b/a_j` are integral
to 1e-9, and then x_j is the one whose substitution keeps integrality.

- **Substitution.** `x_j = (b − a_k·x_k) / a_j`. The bounds of x_j become bounds on x_k
  (ends swapped when `a_k/a_j > 0`), intersected with its own.
- **Other rows.** For every other active row r with an entry in j:
  `a_rk ← a_rk − a_rj·a_k/a_j`, and both bounds of row r shift by `−a_rj·b/a_j`.
  `c_k ← c_k − c_j·a_k/a_j`, `c0 ← c0 + c_j·b/a_j`. Row i and column j are removed.
- **Limits.** Applied only when column j has at most `doubletonMaxColumn` = 4 other entries
  and no new coefficient differs from the old ones of its row by more than 1e8 in ratio.
- **The matrix changes.** §7.1 assembles the reduced problem by filtering the original
  entries. The workspace gains an *overlay*: for each modified column, its current entries
  as (row, value) pairs, consulted before the original column. `assemble()` writes overlaid
  columns from the overlay. No other rule writes the overlay; M4 (§7.3) moves onto it.
- **Postsolve (primal).** `x_j` from the formula.
- **Postsolve (duals and basis), needed only in `.full`.** `y_i = (c_j − Σ_{r≠i} a_rj·y_r) / a_j`
  with the original c_j and column j. If the bound of x_k that is active in the reduced
  optimum came from a bound of x_j, then x_j is nonbasic at that bound and x_k basic;
  otherwise x_j is basic. In the first case the formula above would leave a reduced cost on
  the basic x_k, so there `y_i = (c_k − Σ_{r≠i} a_rk·y_r) / a_k` with the original c_k and
  column k. The rule joins `.full` only when its group passes the zero-pivot oracle of §10;
  until then it runs in `.reduceMILP` alone, selected by the rule set `Rules.milp`.

### 7.9 Probing and the clique table (revision 3)

After Savelsbergh (1994). It runs in `.reduceMILP` after the pass loop of §7.4, as the rule
`Rules.probing`, and again after a restart (§8.11).

**Probing.** Binary columns are taken in order of decreasing column length. For each, on a
`LinearPropagator` (§8.2): mark; fix the column at 1; propagate; record the outcome and the
bounds it implies; undo; the same at 0.

| The two outcomes | What is concluded |
|---|---|
| both infeasible | the problem is infeasible |
| one infeasible | the column is fixed at the other value, and the propagator's bounds are updated |
| another column has bounds [l⁰, u⁰] in one branch and [l¹, u¹] in the other | its bounds become [min(l⁰, l¹), max(u⁰, u¹)] where that is tighter |
| in the branch x = 1 a binary y is fixed at 0 (or at 1) | the edge (x, y) (or (x, ȳ)) enters the clique table; the same from the branch x = 0 with x̄ |

The work limit is 50·nnz over the whole pass (§13.6). Everything probing concludes keeps
every feasible point (§13.5).

**The clique table** (`CliqueTable`, Core) holds cliques of literals: one per row that, after
complementing, reads `Σ literals ≤ 1` (set packing and partitioning rows, found by one scan),
plus the edges probing finds, kept as cliques of size 2 and merged greedily into larger ones
when every pair is adjacent. `adjacent(_:_:)` answers through per-literal sorted lists of the
cliques that hold it. The table is built once per presolve and handed to the search, where
the clique separator (§6.11) and the lock-based choices of §8.4 read it.

## 8. Primal heuristics and propagation

### 8.1 Why, and what runs when

On 356 of the 893 problems the node engine solves the root relaxation and the search still
ends with no feasible point; on 326 more the root LP does not finish, and since nothing runs
before it, there is nothing to return (§2.2). The search has two heuristics: rounding the LP
point to the nearest, lower and upper integers, and a dive that fixes one column and
re-solves. In 20 s neither finds a point on `aflow30a` (5,548 nodes) or `10teams`; `air04`'s
only incumbent is a node LP that happened to be integral.

Spoorendonk (2026) adds four LP-free heuristics to HiGHS at the presolve hook and reports
that, run alone for 30 s on the 233-instance `mipfeas` set, Feasibility Jump finds a feasible
point on 146 instances and fix-propagate-repair on 136 (figures taken from a summary of the
paper; Appendix B). Those two are specified here. They
need no LP, so they also answer the 326 problems whose root LP is too slow.

| When | Heuristic | Needs |
|---|---|---|
| before and beside the root LP | Feasibility Jump (§8.3), then fix-propagate-repair (§8.4) | the propagator (§8.2) |
| after every node LP | rounding (exists) | — |
| every `divingInterval` nodes | dives with propagation (§8.6), replacing today's dive | the propagator, the hot start (§5.11) |
| after the root LP, once | feasibility pump (§8.7) | objective changes on a warm engine |
| after the root's cuts, once | RENS (§8.10) | a sub-MIP |
| every 200 nodes, once an incumbent exists | RINS (§8.10) | a sub-MIP |

Every candidate point goes through `IncumbentRule.admits` (§4.1).

### 8.2 The propagator

**Row activities** (`ZTronLPCore/Model/RowActivity.swift`, shared with presolve rule P1): for
each row the finite part of the minimum and of the maximum activity over the current column
bounds, and the number of infinite contributions to each; `update(column:from:to:)` adjusts
the rows of one column in O(column length).

**`LinearPropagator`** (`ZTronLPCore/Model/Propagation.swift`) owns working column bounds, a
`RowActivity`, a FIFO queue of rows with a flag per row, and a trail.

- `tighten(row:)`: the bound rule M1 of §7.3 for every column of the row, integer columns
  rounded inward with `Tolerances.integrality`, a bound replaced when it improves by more
  than 1e-6·max(1, |bound|) for an integer column and 1e-3·max(1, range) for a continuous one
  (1e-3·max(1, |bound|) when the range is infinite). A bound that reaches or crosses the
  column's other bound is taken whatever the threshold.
  A changed bound queues the other rows of its column.
  One call is not always all a row has to give, and `tighten` closes both gaps itself: a
  side refused by a threshold is offered once more when the other side of the same column
  then moves (the threshold depends on the range), and the row is queued again when an
  integer bound was taken strictly inside its unrounded implied value (the rounding moved
  the activities the row's other columns are measured against).
  **What the propagator promises.** It never excludes a point that the incumbent rule
  admits (§9.5): every integer column integral, every continuous column within
  τ + r·|bound| of its bounds, every row within τ·u_i + r·Σ_j |a_ij·x_j| of its sides, with
  u_i = min(1, the row's largest |a_ij|) and r = 1e4 units in the last place
  (`LinearPropagator.roundoff`). A bound it sets holds at every such point, and
  `.infeasible` says there is none. So every implied bound and every test carries the
  **allowance** of its row: over the entries the activity in question sums, with b_j the
  bound it uses for column j,
  E = (1 + 3r)·τ·(u_i + Σ |a_ij| over the continuous columns) + 3r·Σ |a_ij·b_j|,
  summed upward: the row's own tolerance, what the continuous columns may be outside their
  bounds, and the rounding the rule allows on the row and on the columns. An implied upper
  bound of column k with a_ik > 0 is (ru + E − L′)/a_ik, L′ and E taken without k, the
  numerator widened by 2r of its magnitude for k's own term, everything rounded outward;
  the other three cases are its mirrors. Nothing is clamped and nothing is fixed for a
  crossing: a bound that passes the column's other bound is set as it is, and `propagate`
  judges the column. An integer column's working bounds are integers from the start (the
  initializer rounds them inward by rule 6 of §5.3).
  (The first rule set had exact implied bounds, an absolute τ in the row test, and two
  clamps for crossings by rounding, one in the column's units and one in the row's. Its
  verdict depended on the order of the rows: with `1e-3·x ≤ 3e-3 − 5e-8` and `x ≥ 3` it was
  `.infeasible` with the first row first and `.consistent` with the second first. It was
  `.infeasible` on `0.50000015 ≤ x ≤ 0.5`, where x = 0.500000075 is admitted, and on a
  column given as [0.3 + 5e-8, 0.3] with the row `1000·x ≤ 300`, where x = 0.3 is.)
- `propagate(workLimit:) -> .consistent | .infeasible(row:) | .limit`: processes the queue.
  Infeasibility is: a row whose minimum activity, rounded outward, is above ru + E, or whose
  maximum is below rl − E (E over all its entries; an infinite activity decides nothing);
  a row whose sides contradict each other (a side infinite the wrong way, or
  `rl − ru > 2·τ·u_i + 2r·(|rl| + |ru|)`: a point that meets both sides only through
  cancelling terms far larger than the sides is not protected); a column that is crossed:
  `lower − upper > (τ + r·|lower|) + (τ + r·|upper|)` for a continuous column, `lower > upper`
  for an integer one. A continuous column crossed by less is no finding and is used as it
  stands: the incumbent rule admits a value that far outside each bound. A row's own sides
  are judged first, before any bound moves: a row with `rl > ru` passes the activity test
  while its columns have room. A row taken from the queue is tested before it is
  tightened. Work is counted in nonzeros visited: the row's
  length for a `tighten`, and the column's length once for each entry of the row whose
  column's bounds changed (a column the row holds twice can count twice). The limit is per
  call. The row named by `.infeasible` is the row that fails or whose `tighten` crossed a
  column, and a later call names the same row; for a column crossed before any row was
  processed it is the first row of the lowest crossed column, `nil` when that column enters
  no row. Rows over half-infinite integer columns can creep by one unit a pass
  (`2x + 2y = −9` with x ≤ 4 and y ≥ −2 has no integer point and no finite fixed point): the
  work limit ends it, or, a million units out, the improvement threshold does (one unit is
  then no longer more than 1e-6·|bound|) and the call ends `.consistent`. Neither is a
  conclusion about the row.
- `setBounds(column:lower:upper:)` and `fix(column:value:)` intersect with the working
  bounds and queue the column's rows; bounds given to an integer column are rounded inward,
  and a continuous column whose bounds pass each other is left as given, for `propagate`
  to judge.
- **Trail.** Every bound change pushes (column, old lower, old upper). `mark()` returns the
  trail height; `undo(to:)` pops back to it, restoring bounds and activities.

**Locks.** `CompiledLP.lockCounts()` gives, for each column, the number of rows that raising
it can violate and the number that lowering it can violate. Fix-propagate-repair (§8.4) and
the dives (§8.6) choose by them.

It is a value type and deterministic: the same calls give the same bounds. It handles
continuous and integer columns alike; CP-SAT's propagation is separate and unchanged.

### 8.3 Feasibility Jump

After Luteberget and Sartor (2023), with the constants Spoorendonk (2026) reports for HiGHS.
No LP is solved.

- **State.** A value per column inside its bounds (integral for integer columns), the
  activity of every row, a weight per row (1 at the start), the set of violated rows, and an
  objective weight (0 at the start). The start point: each column at the bound nearer to
  zero, or 0 when it is free; a start point may also be given (§8.4).
- **Jump value.** For column j, the value v in its bounds that minimizes the weighted
  violation Σ_i w_i·viol_i as a function of x_j alone, plus the objective weight times c_j·v.
  Each row of the column gives an interval of v on which the row holds; the function is
  convex and piecewise linear with breakpoints at the interval ends, so the minimum is found
  by sorting the breakpoints and walking the slope. For an integer column each breakpoint is
  rounded to the integer on its feasible side.
- **Score.** The decrease of the weighted violation when x_j moves to its jump value.
- **Move.** Among up to 25 columns sampled from those with a positive score, the best score
  moves (with probability 0.001, a random sampled column moves instead). Activities and the
  violated set are updated along the column; jump values and scores are recomputed for the
  columns of the rows whose violation state or slack changed.
- **Local minimum** (no positive score). The weight of every violated row grows by the
  current increment, and the increment is multiplied by 1.01; weights above 1e20 are
  rescaled. If no row is violated the point is a candidate: it is offered, and the objective
  weight grows by the increment so that later minima are cheaper.
- **Effort.** Work is counted in nonzeros visited. A run ends after
  `effort × (1,000,000 + 200·nnz)` work units, on the deadline, or after a quarter of its
  budget without an improvement of the best weighted violation.
- **Determinism.** One generator per run, seeded from `BranchAndBound.seed` and the run's
  index; no dependence on time.

A candidate with continuous columns is finished by fixing the integer columns at their
values and solving the remaining LP (the shared routine of §8.4).

### 8.4 Fix, propagate, repair

After Salvagnin, Roberti and Fischetti (2024), reduced to the parts that need only §8.2 and
§8.3.

1. **Order.** Integer columns are fixed in an order and at a value chosen by a strategy:

   | Strategy | Order | Value |
   |---|---|---|
   | locks | fewest rows that the preferred direction can violate, first | the bound in that direction |
   | objective | largest |c_j| first | the bound the objective prefers |
   | domain | binaries, then smallest domain first | the bound nearer to zero |

2. **Dive.** Fix the next column, `propagate`. On infeasibility, undo to the mark, try the
   other bound of that column once; if that fails too, undo and go on in *repair mode*:
   the column is set without propagation.
3. **Repair.** If the dive ended in repair mode, the complete assignment is the start point
   of a Feasibility Jump run (§8.3) with a tenth of the usual effort.
4. **Continuous columns.** With every integer column fixed, the continuous columns are the
   solution of an LP: `Simplex(.dual, presolve: true)` on the problem with those bounds, with
   a limit of 10·(m + n) iterations. An optimal answer is the candidate.

At most 3 strategies × 2 attempts run (the second attempt of a strategy breaks ties with the
seeded generator), each with a propagation work limit of 100·nnz.

### 8.5 Before and beside the root LP

In `BranchAndBound.search`, after presolve and the creation of the tree:

- **Default mode.** The heuristics of §8.3 and §8.4 run as one child task while the root LP
  is solved, on one of the solve's threads. Each offers its candidates to the tree as they
  appear. When the root LP ends, the task is given until its effort budget ends, then joined.
- **Deterministic mode.** They run to their effort budget before the root LP.
- **A root LP that is stopped.** If the deadline or a cancellation ends the root LP and an
  incumbent exists, the answer is `.feasible(stoppedBy:)` with that point, not `.noSolution`.
- **What an early incumbent gives the search.** Reduced-cost fixing at the root, pruning from
  the first node, and an immediate end when the root bound is within the gap of it. The root
  solve itself takes no cutoff: that would change `NodeLPStrategy`.

`Heuristics` gains `feasibilityJump: Bool = true`, `fixPropagateRepair: Bool = true`,
`pump: Bool = false` and `effort: Double = 1`. Incumbent events carry the sources
`"feasibilityJump"`, `"fixPropagateRepair"`, `"pump"`. `BranchAndBoundAnalysis.heuristics` is
a `HeuristicSummary`: per heuristic, the runs, the work units, the candidates offered and
admitted, and the seconds.

### 8.6 Dives with propagation

`TreeSearch.dive` today fixes the column nearest to an integer and re-solves, one column per
LP. The replacement keeps its limits (`divingMaxDepth`, `divingIterationLimit`) and changes
each level:

1. fix the chosen column and `propagate` (work limit 10·nnz); every column the propagation
   fixes is fixed in the LP as well, so one LP solve can settle many columns;
2. if the propagation or the LP is infeasible, undo, fix the column at its other neighbour
   once, and stop the dive if that fails too;
3. the column is chosen by fractionality as today on even dives and by locks (fewest rows
   that rounding in the preferred direction can violate) on odd dives.

The LPs run through the hot start of §5.11.

### 8.7 Feasibility pump

After Fischetti, Glover and Lodi (2005) with the objective scaling of Achterberg and Berthold
(2007). From the root optimum x*: x̃ = x* rounded on the integer columns; then, at most 50
times: minimize `Σ_{binary j} |x_j − x̃_j| + α·(cᵀx)/‖c‖₂·√(binaries)` over the relaxation,
α starting at 1 and multiplied by 0.9 each round; if the optimum is integral on the integer
columns it is a candidate; otherwise round it, and when the rounding repeats the previous
one, flip the 10 binaries with the largest |x_j − x̃_j|. General integer columns are rounded
and not part of the distance. The candidate is finished as in §8.4 step 4.

The pump changes the objective of a solved LP, which keeps the basis primal feasible:
`SimplexEngine.setCosts(_:)` replaces the working costs and the primal method continues from
the current basis and factorization.

### 8.8 Propagation at the nodes (revision 3)

§8.2's propagator is used by the heuristics only. A proof needs it in the tree: a bound
change by branching implies others, and a node that propagation shows infeasible needs no LP.

Each worker owns one `LinearPropagator` over the search problem. **Global bounds** are kept
by the tree: the problem's bounds tightened by root propagation, by probing (§7.9) and by
reduced-cost fixing, and tightened again whenever the incumbent improves. At a node, before
its LP:

1. the propagator is reset to the global bounds, and the node's bound changes are applied;
2. the rows of the changed columns and every row of the dual-proof pool (§8.9) are queued,
   and `propagate(workLimit: 10·nnz)` runs;
3. `.infeasible` closes the node without an LP (subject to the confirmation of §13.16);
4. otherwise the tightened bounds of **integer** columns are added to the node's bound
   changes, so that its LP and its children have them; tightened bounds of continuous
   columns are given to this node's LP only.

`SearchOptions.nodePropagation`, default decided by G11.

### 8.9 Dual proofs (revision 3)

After the dual-proof analysis of Witzig, Berthold and Heinz. A node the LP closes holds a
reason that is valid outside the node; kept as a row for the propagator, it closes other
nodes before their LP.

**From an infeasible node LP.** The dual method ends with a Farkas ray y (positive entries
lean on lower row bounds, negative ones on upper row bounds; `farkasCheck` verifies it). With
`p = Aᵀy` and `ρ = Σ_i (y_i⁺·rl_i − y_i⁻·ru_i)`, the row `pᵀx ≥ ρ` holds at every point that
satisfies the rows, and no point within the node's bounds satisfies it. The node engine
reports the ray through `NodeLPStrategy.infeasibilityRay(_:)`, which returns `nil` by default.

**From a node above the cutoff.** With the node's duals y and reduced costs d = c − Aᵀy, every
point that satisfies the rows has `cᵀx ≥ ρ + dᵀx`. A solution better than the incumbent has
`cᵀx ≤ U`, the cutoff, so `dᵀx ≤ U − ρ` holds for every improving solution. The pool stores
(d, ρ) and reads U when it propagates: the row tightens by itself as the incumbent improves.

**The pool** (`DualProofPool`). A row enters after cleaning by the rule of §6.7 (small
coefficients moved to the right-hand side at the weakening global bound), if its support is at
most max(50, n/5) columns and its coefficients span at most 1e8; the right-hand side is
relaxed by 1e-9·(1 + |right-hand side|). The pool holds at most 1,000 rows, and a row that
has tightened no bound and closed no node in 500 nodes leaves (§13.6). The tree owns
it and workers read it; in deterministic mode rows are added in node order. At a node the
pool's rows tighten bounds once, before the regular rows are propagated. Rows of the pool are
never given to the LP. A node above the cutoff reports its duals through
`NodeLPStrategy.lastDuals(_:)`, which like the ray returns `nil` by default.

`SearchOptions.dualProofs`, default decided by G11. Validity is tested by enumeration: a row
from an infeasible LP holds at every feasible point of a small model, a cutoff row at every
feasible point better than the cutoff.

### 8.10 Sub-MIP heuristics: RENS and RINS (revision 3)

A proof needs the optimal point, not only a feasible one: until the incumbent is optimal,
the tree cannot close. Two heuristics search a neighbourhood by solving a smaller problem
with the package's own branch and bound.

**`SubMIP`.** Given tighter bounds and an optional cutoff, it builds the restricted problem
(`CompiledLP.withColumnBounds`; the cutoff is handed to the inner search as its starting cutoff),
and solves it with `BranchAndBound(engine: Simplex(.dual), presolve: .reduce)`, deterministic,
one thread, Feasibility Jump on, no cuts beyond the root's, no sub-MIP heuristic inside, a
node limit, and a context that shares the deadline and the ledger. Its best point is offered
to the main tree.

| | When | Neighbourhood | Runs if | Node limit |
|---|---|---|---|---|
| RENS (Berthold) | once, after the root's cuts | integer columns whose LP value is integral are fixed; the others get the bounds ⌊x*⌋ and ⌈x*⌉ | at least half of the integer columns are fixed | 5,000 |
| RINS (Danna, Rothberg, Le Pape) | every 200 nodes, at a node with an LP optimum, once an incumbent exists | integer columns on which the node's LP point and the incumbent agree are fixed, the others keep the problem's bounds; the cutoff is the incumbent's; not at the root | at least half are fixed | 1,000 |

The LP iterations all sub-MIPs may spend are bounded by §13.6. `Heuristics.rens`,
`Heuristics.rins`, defaults decided by G11; sources `"rens"`, `"rins"`.

### 8.11 Restarts (revision 3)

Reductions found after presolve — by cuts, reduced-cost fixing, propagation, probing — are
worth another presolve when there are many of them.

- **At the root.** After the cut loop and root fixing: if at least 20% of the integer columns
  that the search started with are now fixed, the search problem with its current global
  bounds goes through `.reduceMILP` again, and the root is solved again on the result: cuts
  are separated afresh, the incumbent is carried over (reduced to the new columns), the
  dual-proof pool starts empty. At most 2 restarts.
- **In the tree.** Once, when fewer than 10,000 nodes have been processed and fixings by a new
  incumbent bring the share fixed since the last presolve to 30%.

The reductions of both presolves are composed for the primal postsolve; every incumbent is
still admitted on the original problem (§4.1). `SearchOptions.restarts`, default decided by
G11.

### 8.12 Symmetry (revision 3)

A model with interchangeable columns — identical machines, bins, colours — has many optimal
points that differ by a permutation, and a tree that visits them all. The defence here is
static: rows `x_i ≥ x_j` that keep one representative, from the Schreier–Sims table (Liberti
and Ostrowski 2014; Salvagnin 2018).

**What a symmetry is.** A permutation of the columns and of the rows that maps the problem
onto itself: types, bounds and costs of columns, bounds of rows, and every coefficient.

**Colour refinement.** Columns start with one colour per distinct (integer or not, lower,
upper, cost), rows per distinct (lower, upper). A round gives each column the colour of the
pair (its colour, the sorted list of (coefficient, row colour) over its entries), and each row
likewise from its columns; colours are numbered by sorting those keys, so equal structures
get equal numbers. Rounds repeat until the number of colours stops growing.

**Generators.** `SymmetryDetector` works in rounds. In round k, from the current partition P_k:

1. take the largest column cell with more than one member (lowest colour on a tie); its
   lowest column is the **leader** i_k;
2. for each other column w of the cell, in index order, at most 64: individualize i_k in one
   copy of P_k and w in another (give it a new colour and refine); while a copy is not
   discrete, individualize in both the lowest member of the lowest-coloured cell that is not
   a singleton; stop if the two copies' cell sizes differ, or after 32 individualizations;
3. two discrete partitions define a candidate σ: the vertex of colour c in the first goes to
   the vertex of colour c in the second. σ is **verified exactly**: every column's type,
   bounds and cost, every row's bounds, and every coefficient `a_ij = a_σ(i)σ(j)`. Only a
   verified σ is kept, in S_k;
4. P_{k+1} is P_k with i_k individualized and refined.

Rounds end when the partition is discrete on columns, or after 200·nnz of work. A collision
of the hashes used for colour keys, or a candidate the search misses, loses symmetries and
never validity, because of step 3.

**The rows.** Every generator of S_k fixes the leaders i_1 … i_{k−1}, which were
individualized before it was found. Let K_k be the group generated by S_k ∪ S_{k+1} ∪ …, and
O_k the orbit of i_k under K_k (union–find over those generators, built from the last round
backwards). The rows `x_{i_k} ≥ x_j` for every j in O_k other than i_k, for every k, keep at
least one optimal solution: K_1 ⊇ K_2 ⊇ …, each K_k fixes the earlier leaders and maps every
earlier orbit onto itself, so a solution can be permuted level by level until each leader
holds the largest value of its orbit. Any subset of these rows is valid as well; the largest
orbits come first when the cap of max(100, n/10) rows applies.

**Where they go.** The rows are appended to the search problem after presolve and before the
root LP, as *symmetry rows*: the heuristics see them, D2 exempts them, D16 confirms the
prunes they cause. They remove feasible points on purpose, so they are never applied to the
problem `IncumbentRule.admits` checks. `SearchOptions.symmetry`, default decided by G11.

## 9. Interior point, memory, input

### 9.1 An interior point that can say no

Finding N-9: `InteriorPoint()` ignores the time limit on large models, because the numeric
Cholesky of Accelerate cannot be interrupted. All 22 runners the sweep killed on the current
tree were inside it, on models of 107,000 to 399,000 rows. Dense columns are counted and
warned about, and then the normal equations are formed dense anyway.

**Predict, then refuse.** The symbolic factorization is computed first, as today. Accelerate
reports the storage it will need (`factorSize_Double` and `workspaceSize_Double` of
`SparseOpaqueSymbolicFactorization`; IPM-01's first step checks both fields against a pattern
with a known factor). Two tests follow, before any numeric work:

| Test | Refuses when | Answer |
|---|---|---|
| memory | factor bytes + workspace bytes exceed what the ledger of §9.2 has left | `.noSolution(stoppedBy: .memoryBudget)`, with the bytes in a warning |
| time, certain | `nnz(L)² / m` flops — a lower estimate of the factorization's cost — divided by `choleskyFlopRate` exceeds the time left | `.noSolution(stoppedBy: .timeLimit)`, at once |
| time, measured | from the second factorization on: the time left is less than the last factorization took | `.noSolution(stoppedBy: .timeLimit)` |

`choleskyFlopRate` is measured once per process on a 600 × 600 dense Cholesky. The first test
of time is one-sided on purpose: it refuses only what cannot fit. `Automatic` routes an LP
the interior point refuses to `Simplex(.dual)` and says so in a warning.

**Dense columns outside the factor.** A column with more than `denseColumnFraction` of the
rows (0.3, as today) and at most 100 such columns are split off: M_s = A_s·Θ_s·A_sᵀ + δ·I is
factored sparse, and with A_d the k dense columns,

```
M⁻¹r = M_s⁻¹r − M_s⁻¹A_d·(Θ_d⁻¹ + A_dᵀM_s⁻¹A_d)⁻¹·A_dᵀM_s⁻¹r
```

which costs k solves per factorization (the columns of M_s⁻¹A_d), one k × k dense Cholesky
(`DenseCholesky` exists), and two solves per right-hand side. Every solve of the normal
equations is followed by one step of refinement with the full M, applied through
`applyNormalMatrix`, because the Schur complement loses accuracy as Θ grows. More than 100
dense columns keep today's behaviour and its warning.

### 9.2 A memory budget that is charged

The sweep ended when runner processes reached 37 to 66 GB under a budget of 4 GB. The budget
is consulted in two places: the open-node pool of branch and bound
(`SearchTree.checkMemory`) and the split between portfolio members. No factorization asks.

**`MemoryLedger`** (`ZTronLPNumerics`): a `final class`, `Sendable` through an atomic counter.
`SolveContext` lives in Core, which cannot import Numerics, so Core declares the protocol
`MemoryCharging` and the error `MemoryBudgetExceeded`, and `SolveContext.ledger` is
`(any MemoryCharging)?` — the pattern `SolveAccelerator` already uses for the Metal tier. A
facade strategy creates the ledger from `MemoryBudget.resolve(context)`; an engine called
directly makes its own through `MemoryBudget.ledger(for:)`; nested contexts share it. An
engine that cannot go on ends as `.noSolution(stoppedBy: .memoryBudget)` by throwing the new
`StopSignal.memoryBudget`.

```swift
func charge(_ bytes: Int, for what: String) throws(MemoryBudgetExceeded)
func release(_ bytes: Int)
var remaining: Int { get }
```

| Who | Charges | When refused |
|---|---|---|
| `DenseLUBasis` | 8·m² | `Simplex.Factorization.automatic` takes sparse LU |
| `SparseLUBasis` | 24 bytes per nonzero of L and U, after factoring; 12·nnz(B) before | `.noSolution(stoppedBy: .memoryBudget)` |
| `SparseQRBasis` | the symbolic factorization's `factorSize_Double` | sparse LU instead |
| interior point | §9.1 | §9.1 |
| each branch-and-bound worker | its engine's charges; the open pool as today | the search runs with fewer workers, at least one |

A charge is released when its owner is replaced or deinitialized. The ledger adds; it does
not measure. Copies of the problem — the cut loop's augmented LP, the reduced problem of
§7.7 — are not charged in this revision: each is at most one more copy of a problem that is
already in memory. The panel records the peak resident size of every run, and G10 requires
it to stay within the budget plus 1 GB.

### 9.3 Input

- **`$` comments.** `neos-5044663-wairoa` is refused at line 319,610,
  `C0063540  LB_full  0   $ empty column`. In MPS a `$` as the first character of field 3 or
  field 5 starts a comment that runs to the end of the line. `MPSFormat` drops those fields
  in every data section.
- **Indicator constraints** (39 files). The section `INDICATORS` gives lines
  `IF row column value`: the row must hold when the binary column has that value. With
  finite activity bounds (§7.2, P1) the row `aᵀx ≤ b` becomes `aᵀx ≤ b + M·(1 − z)`,
  M = U_i − b (for value 0: `+ M·z`); a `≥` row uses L_i; an equality becomes both. A row
  whose needed activity bound is infinite stays unsupported, and the error names it. M4
  (§7.3) tightens the M afterwards.
- **`LAZYCONS`** (2 files). The section declares rows in the format of `ROWS`, and their
  coefficients come in `COLUMNS` like any other row's. A lazy constraint is a constraint, so
  the reader takes these rows as ordinary rows. IO-03's first step confirms that format on
  the two files before the reader changes.
- **Not read:** every other section the reader refuses today (quadratic terms, SOS, general
  constraints). A provable problem that needs one shows up in the ledger as `not-read`.

### 9.4 `Automatic` runs a portfolio on integer models (revision 3)

In the first sweep, 88 of the provable problems were proved by at least one strategy and 51
by `Automatic()`. Of the 37 it missed, 35 were proved by CP-SAT (`acc-tight2` in 0.0 s, the
`chromaticindex`, `lectsched` and `bnatt` families, `mzzv11`), which `Automatic` never runs.

`Automatic.choice(for:)` gains `.integerPortfolio`: for a model whose columns are all integer
and which CP-SAT accepts (finite bounds, data that scales to integers, by CP-SAT's own test),
`Automatic` runs `Portfolio([BranchAndBound(engine:), CPSAT()])` with the node engine G7
chooses. Any other model with integer columns runs branch and bound alone, as today.
`Portfolio` already splits threads and memory between its members and picks its answer
without regard to which finished first. With fewer than two threads a portfolio would run
its members one after the other and the first would use the whole limit, so `Automatic` then
keeps branch and bound alone and says so in a warning.

### 9.5 Unbounded integer problems are decided (revision 3)

The solu file lists 16 problems as unbounded; the sweep read 12 of them and no strategy
answered `unbounded`. Branch and bound answers `infeasibleOrUnbounded` as soon as its root
relaxation is unbounded.

For a problem with rational data, an unbounded relaxation and one feasible integer point
make the integer problem unbounded. So when the root relaxation is unbounded and its ray
passes `rayCheck` (§4.1), the search goes on with the objective set to zero and stops at its
first incumbent:

| The feasibility search ends | Answer |
|---|---|
| with a point | `unbounded`, with that point and the ray |
| `infeasible` | `infeasible` |
| at a limit | `infeasibleOrUnbounded`, as today |

The heuristics of §8 run in the feasibility search as in any other.

## 10. Test strategy

The oracles of v0.1 §14.1 stay: constructed optima, published optima, cross-engine
agreement, certificates. This specification adds:

| Oracle | For | Where |
|---|---|---|
| Dense reference | every `SparseLU` solve, in every kernel, against `denseSolve` on the same basis; every factorization reconstructs B | `ZTronLPNumericsTests` |
| Update against refactorization | after k updates, solves equal those of a fresh factorization of the same basis, for the three update kinds | `ZTronLPNumericsTests` |
| Same pivots | a change to the loop that must not change the algorithm: the sequence of entering and leaving columns on the netlib set is identical before and after | `ZTronLPSimplexTests` |
| Hot equals cold | a node LP started on the hot path equals the same node started from a loaded basis: status, objective to 1e-9 | `ZTronLPSimplexTests`, `ZTronLPBranchAndBoundTests` |
| Recomputation | row activities, the propagator's bounds after undo, Feasibility Jump's incremental state, the infeasibility list: equal to a direct recomputation after random sequences of changes | `ZTronLPCoreTests`, `ZTronLPBranchAndBoundTests`, `ZTronLPSimplexTests` |
| Weak duality | `dualBound(y)` never exceeds the optimum, for the optimal y and for 100 random y per LP | `ZTronLPCoreTests` |
| Withdrawn claims | an LP built so that an unverified ray or a failing second run appears (through the engine's fault hooks) returns the first answer or a numerical failure, never the false claim | `ZTronLPSimplexTests` |
| Enumeration | every cut holds at every integer point of small pure-integer models; a MILP presolve, in either mode, keeps the optimum; propagation removes no feasible point | `IntegerEnumeration` in `ZTronLPTestSupport` |
| Known solution | on mixed models, every cut holds at an optimal solution found with cuts off, and the optimum does not change | `ZTronLPBranchAndBoundTests`, corpus |
| Admitted points | every point a heuristic offers passes `IncumbentRule.admits` on the problem as given | `ZTronLPBranchAndBoundTests` |
| Presolve on and off | same objective to 1e-9, expanded primal feasible, expanded duals feasible and complementary | `ZTronLPCoreTests`, `ZTronLPSimplexTests` |
| Zero-pivot basis | the postsolved basis, given to a solve without presolve, is optimal in 0 iterations | `ZTronLPSimplexTests` |
| Planted structure | instances built from a constructed optimum by adding exactly the structure a rule removes; the rule must find it and the optimum must not move | `InstanceGenerator.planted` |
| Mixed enumeration | every MIR cut on small mixed models: for each integer assignment, the largest violation over the continuous columns is not positive | `IntegerEnumeration.mixedOptimum` |
| Verified automorphisms | every symmetry generator, by an independent dense comparison of the permuted problem with the problem | `ZTronLPBranchAndBoundTests` |
| Planted faults | each defense of §13 fires on a fault put there by a package-level hook, gives the response §13 names, and stays silent on a clean run | the test target of the guarded feature |
| The independent checker | every point the panel or a sweep returns, in exact arithmetic, by a parser the package does not share | `Scripts/miplib/check_solution.py` |
| Named MIPLIB instances | the stability findings of §2.3, each with the answer it must give; release only; skipped when the corpus is absent | `ZTronLPIntegrationTests` (STB-08) |

Debug builds run reduced sizes; the corpora and the 1,000-instance families run in release,
as in v0.1. Thread Sanitizer covers the simplex, branch-and-bound, integration and liveness
targets at every gate. A test that needs `.corpora/miplib2017/collection.zip` skips with a
message when the file is absent, so the suite stays green on a machine without the corpus.

## 11. Benchmarks and acceptance

### 11.1 `ZTronLPBenchmarks`

`ZTronLPBenchmarks` gains the lines below. "Baseline" is v0.1 on the development machine
(Apple M3, release build; README §5), re-measured by X-01 for the workloads that are new.

| Workload | Metric | Baseline | Acceptance for v0.2 |
|---|---|---|---|
| Netlib set, dual simplex, `.sparseLU` forced | total seconds | 0.087 s (dense) | ≤ 1.5× the dense total |
| Transport 2,000 × 20,000, dual simplex | seconds, `SparseLUBasis` | 0.64 s (sparse QR), 2.04 s (dense) | ≤ half the sparse QR time |
| Transport 10,000 × 100,000 (or the size X-01 fixes), dual simplex | seconds, `SparseLUBasis` vs `SparseQRBasis` | X-01 | ≥ 3× faster than sparse QR |
| Same two transport LPs and the netlib total, three update kinds | seconds, refactorizations | — | the fastest becomes the default update |
| Factorization kernels on the final bases of `degen2` and the 2,000 × 20,000 transport LP | refactor ms, fill ratio, µs per `ftran` by kernel (dense, sparse, hyper-sparse) and by right-hand side (unit, entering column) | — | the hyper-sparse kernel is the fastest on a unit right-hand side of the transport basis |
| Netlib set and both transport LPs | fill ratio of the final basis | — | reported |
| MIPLIB 3 set, B&B with cuts on and off, both node engines | nodes, seconds, root gap closed | nodes and seconds of README §5 | every instance optimal; nodes at most half on at least 5 of 10 instances; no instance more than 1.25× slower; total seconds not higher. Otherwise the default is `.none` |
| MIPLIB 3 set, B&B with hot starts | nodes per second, refactorizations per node | X-01 | refactorizations per node below 0.2; no instance slower |
| Netlib set, presolve of §7.2 on and off | rows and columns removed, pivots, seconds | 0.087 s dual, 0.112 s primal | every optimum unchanged; totals not more than 1.1× the baseline; at least 6 of 13 instances lose a row or a column |
| MIPLIB 3 set, presolve of §7.3 and of §7.7 on and off | bounds tightened, rows and columns removed, nodes, seconds | README §5 | every instance optimal; total nodes not higher |
| Planted family, 300 instances | planted reductions found | — | all of them |
| Cancellation latency with cuts and heuristics on | p99 ms | 3.6 ms | ≤ 50 ms (rule L1) |

Peak resident memory is printed after each section, as today.

### 11.2 The MIPLIB 2017 panel

The sweep took two days and ended in a crash. Gates need the same evidence in minutes, so
34 instances of the collection stand for the classes of §2.2. The panel is fixed here and is not edited to make a gate pass.

| Class | Instances |
|---|---|
| LP speed (10) | `30_70_45_05_100`, `trento1`, `a1c1s1`, `supportcase30`, `air04`, `aflow40b`, `academictimetablesmall`, `app1-2`, `allcolor10`, `neos-1396125` |
| no incumbent (5) | `10teams`, `aflow30a`, `30n20b8`, `acc-tight2`, `dsbmip` |
| incumbent, no proof (5) | `50v-10`, `a2c1s1`, `air05`, `ab71-20-100`, `queens-30` |
| guards, proved today (6) | `gt2`, `22433`, `23588`, `air03`, `app2-2`, `app3` |
| stability (8) | `supportcase35`, `neos-585467`, `neos-3421095-cinca`, `bley_xs1`, `neos-3135526-osun`, `ab67-40-100`, `control20-5-10-5`, `neos-3083784-nive` |

The **quick** panel is `gt2`, `22433`, `aflow30a`, `10teams`, `trento1`, `a1c1s1` with 10 s
for the dual simplex and 15 s for branch and bound: under 3 minutes, usable inside a step. The
**full** panel runs `Simplex(.dual)`, `BranchAndBound(engine: Simplex(.dual))` and
`Automatic()` with 30 s each, 2 threads, a 4 GB budget, two runners at a time: at most 30
minutes of machine time, used by gates and by the measurement steps that §12 names.

```bash
python3 -I Scripts/miplib/run-panel.py quick --label <name>
```

```bash
python3 -I Scripts/miplib/run-panel.py full --label <name>
```

```bash
python3 -I Scripts/miplib/compare.py baseline <name>
```

Each record holds the status, the value, the bound, the seconds, the verdict against
`miplib2017-v37.solu` by the rules of the sweep's tables, the violations of the returned
point, and from BEN-02 the iterations, refactorizations, nodes, LP iterations, incumbents by
source, rows and columns removed by presolve, and the peak resident size. Every runner is
watched: one that exceeds the budget by 2 GB is killed and recorded (BEN-03).

The runner reads three switches from the environment — `ZTRONLP_CUTS`, `ZTRONLP_HEURISTICS`
(`on` or `off`) and `ZTRONLP_MILP_PRESOLVE` (`reduce` or `boundsOnly`) — each added by the
group that first needs it (CUT-18, HEU-03, MPR-05), so that a feature can be measured on and
off whatever its default is. Without them the runner uses the package's defaults.

Acceptance on the panel. "G0" as a baseline means the number G0 records on an idle machine;
the sweep's value, measured at 60 s under load, is given where it exists.

| Gate | Measure | Baseline | Acceptance |
|---|---|---|---|
| G6 | verdicts ✗ on the panel and on `shiftreg5-1` (interior point, 60 s) | 6 in the sweep | none: `supportcase35` dual gives −76,800; `shiftreg5-1` reports no bound above 520.2562; the four points of §4.3 have an absolute row violation ≤ max(1e-6, the rounding floor) |
| G6 | runs of the stability class ending in a numerical failure | 3 in the sweep: `ab67-40-100` (dual simplex), `control20-5-10-5` and `bley_xs1` (branch and bound) | none |
| G1 | the three sparse-LU rows of §11.1 | — | as §11.1 |
| G7 | dual simplex iterations per second | `trento1` 657, `30_70_45_05_100` 168, `a1c1s1` 775 | `trento1` ≥ 3× (solves and refactorization are 82.5% of its samples: the ceiling is 5.7×); `30_70_45_05_100` ≥ 20× (98.6%: the ceiling is 71×); `a1c1s1` ≥ 3× |
| G7 | LP-speed class: relaxations solved by the dual simplex in 30 s | G0 (7 of 10 in the sweep) | ≥ 9 of 10 |
| G7 | nodes per second, dual nodes | `aflow30a` 277, `10teams` 9.3, `air04` 1.8 | each ≥ 5× |
| G7 | guards | G0 | all six proved; none more than 1.25× slower |
| G9 | instances holding a feasible point at the limit, dual nodes | G0 (12 of 34 in the sweep) | ≥ 22 of 34; the no-incumbent class ≥ 4 of 5; the guards still proved |
| G4 | rows and columns removed; proved; nodes | G0 | at least 17 of 34 instances lose a row or a column; proved not fewer; the MIPLIB 3 rows of §11.1 |
| G5 | median gap of the class "incumbent, no proof"; proved | G0 | gap not larger; proved not fewer; the MIPLIB 3 row of §11.1 |
| G2 | seconds of the LP-speed class by update kind | G7's run | the fastest kind becomes the default; node workers keep the middle product form |
| G8 | quick panel and both transport LPs, `.acrossIterations` and `.singleIteration` against `.serial` | G7's run | a parallel default only if faster on at least 4 of 6 and never more than 1.1× slower |
| G10 | `opm2-z10-s4`, `ns1904248`, `sorrell3` under `InteriorPoint()` with 60 s, through the watched driver | killed after 1,620 s in the sweep | each returns a status within 65 s; peak resident size ≤ budget + 1 GB |
| G10 | `neos-5044663-wairoa` | not read | read |
| G10 | the 88 provable problems that some strategy proved in the first sweep, under `Automatic()` at 60 s (milestone M0 of §11.3) | 51 | 88 |
| G11 | proved, and seconds of the guards, on the panel and the holdout with each new feature on and off: MIR, clique cuts, probing, node propagation, dual proofs, restarts, symmetry, RENS, RINS | G9's run | a feature becomes a default when the proved count does not fall on either panel and the guards' summed seconds rise by at most 10% |
| G12 | defense events on the panel and the holdout with `ZTRONLP_AUDIT=all` | — | none of D1–D5 or D16; every planted-fault test green; the overhead of the audits and of the runtime defenses recorded, the latter at most 5% on the guards |
| every gate | peak resident size of every panel run | G0 | ≤ budget + 1 GB once MEM-02 is in; recorded before |
| every gate from G4 on | the same measures on the holdout panel (§13.13) | G0 | reported; a measure that improves on the panel and worsens on the holdout by more than 10% is "held on the panel only" and decides no default |

### 11.3 The goal: every provable problem proved

**The goal of this specification is that every problem of the sweep that can be proved is
proved by `Automatic()`.** The panel and the gates are how the work is steered; this section
is how it is judged.

**Provable** means the reference file `miplib2017-v37.solu` gives a proved status. **Proved**
means `Automatic()` answers `optimal` with a value within the gap (1e-4 relative, 1e-6
absolute) of the reference, or `infeasible`, or `unbounded`, as the reference says, and the
independent checker of §13.4 accepts the returned point.

| | Problems |
|---|---|
| The collection | 1,065 |
| Provable: 792 with a proved optimum, 45 infeasible, 16 unbounded | 853 |
| … of which the first sweep reached | 773 |
| … of which the reader accepted | 737 |
| … of which some strategy proved (76 optima, 12 infeasible, no unbounded) | 88 |
| … of which `Automatic()` proved | 51 |
| Provable and never run (the largest files) | 80 |
| Provable and refused by the reader | 36 |

So the starting point is 51 of 853, and 88 with no new algorithm at all, once `Automatic`
runs what the package already has (§9.4).

**What the goal asks, said plainly.** MIPLIB sorts its solved instances into *easy* — "solved
within less than one hour and with at most 16 threads" by an out-of-the-box solver — and
*hard* — "solved in longer runs possibly using nonstandard hardware and/or algorithms". The
853 hold both kinds. No plan can promise the second kind on an 8-core, 24 GB machine. This
one therefore fixes no number below 853 as "done", and does not pretend that §12 reaches it.
It builds the known machinery (§4–§9), and then goes problem by problem (§11.4) until each
one is proved or carries a measured reason why this machine cannot prove it.

**The proof sweep** (`Scripts/miplib/sweep.py --proof`, PRF-03) runs `Automatic()` on every
provable problem, in rounds:

| Round | Limit per problem | Runs | Threads, budget |
|---|---|---|---|
| 1 | 60 s | every provable problem | 2 runners × 4 threads, 8 GB each |
| 2 | 600 s | those not proved in round 1 | 1 runner × 8 threads, 16 GB |
| 3 | 3,600 s | those not proved in round 2 | the same |

Every runner is watched (BEN-03), every returned point goes through the checker, and a round
resumes where it stopped. A round is started by the author: round 1 takes about 7 hours of
machine time, the later ones days. **One hour is the top limit** (decided by the author on
Nov 28, 2026): it is the limit in MIPLIB's own definition of an easy instance, "solved within
less than one hour and with at most 16 threads", on a machine with half those threads. A
problem that is not proved in round 3 is not run longer; it gets a finding (§11.4).

**The ledger** (`MIPLIB2017-PROOF-LEDGER.md`, generated by PRF-02, tracked): one row per
provable problem — reference, MIPLIB's status (easy or hard, downloaded once by PRF-01),
size, the result of each round, which strategies prove it, the blocker (§11.4), the group
that owns the blocker, and a note. Its head counts proved problems by round, by MIPLIB status
and by blocker.

**Milestones.** They order the work; none of them is the goal.

| | When | The ledger must show |
|---|---|---|
| M0 | after AUT-01, UNB-01, IO-01, IO-02 | no ✗; every problem that some strategy proved in the first sweep is proved by `Automatic()` at 60 s: at least 88 |
| M1 | after X-04 | round 1 run on all 853; no ✗; no runner killed; no problem without a blocker |
| M2 | after rounds 2 and 3 | every problem MIPLIB calls easy is proved, or has a finding (§11.4) |
| The goal | when the campaign ends | 853 proved, or each remaining row holds a finding that names what this machine lacks, with the measurement |

### 11.4 The campaign

After the release gate the work is no longer a list fixed in advance. It is a loop over the
ledger (PRF-05), and every turn of it ends in steps written under the rules of §3.4.

**Blockers.** `Scripts/miplib/ledger.py` assigns one to every unproved problem from the
counters of its last run (PRF-04):

| Blocker | The record shows | Owner |
|---|---|---|
| `wrong` | a verdict ✗, or a defense of §13 fired | STB, DEF — first, always |
| `not-read` | the reader refused the file | IO |
| `not-run` | no record: the problem was never run | PRF |
| `killed` | the watchdog or a limit of the driver ended the run | MEM, IPM |
| `lp` | the root relaxation did not finish | LU, SPX, PAR, CRA |
| `no-point` | the root finished; no incumbent at the end | FJ, FPR, HEU, PMP, SUB |
| `point-not-optimal` | an incumbent worse than the reference by more than the gap | SUB, HEU, SYM |
| `bound` | the incumbent equals the reference; the bound does not reach it | CUT, PRB, TRE, MPR, SYM |
| `numerical` | a numerical failure | STB |
| `unbounded` | the reference says unbounded; the answer is not | UNB |

The first rule that matches decides, in this order: `wrong`, `not-read`, `not-run`, `killed`,
`unbounded`, `numerical`, `lp`, `no-point`, `bound`, `point-not-optimal`. A problem whose
reference is infeasible and whose search ran nodes is `bound`.

**A round of the campaign** (PRF-05, repeated):

1. run the next round of the proof sweep on what is unproved, and regenerate the ledger;
2. take the largest blocker class; for its five smallest problems, run the panel runner with
   counters and `sample`, and write into the ledger's note what the time went to;
3. if the finding is a defect, or a limit of §13.6 set too tight, fix it as a step of the
   owning group; if it needs something this file does not have, add a group here — a design
   paragraph in the chapter it belongs to, an id `CMP-nn`, steps under §3.4 — and run
   `Scripts/spec-lint.py`;
4. do the new steps; run the quick panel, the holdout panel and the tests; go to 1.

A problem leaves the loop when it is proved, or when its note is a **finding**: a statement of
what this machine lacks, with the number that shows it — the footprint that exceeds 24 GB,
the gap that closed by less than 1% of itself over the last half of an hour-long run with
every feature on, the file that does not fit. A finding is checked by the author, not
accepted by the implementer.

### 11.5 The second sweep

The first sweep ran eight strategies on every problem. Running it again after the release
gate, on the same 934 problems with the same limits, shows what changed for each strategy,
which the proof sweep (one strategy, provable problems only) does not. It takes about two
days of machine time and is started by the author (X-05).

| Measure, 893 readable problems, 60 s | First sweep | Second sweep |
|---|---|---|
| Verdicts ✗, all strategies | 6 | |
| Runners killed at the process timeout | 22 | |
| Largest resident size of a runner | 37–66 GB | |
| Relaxations solved by `Simplex(.dual)` | 533 | |
| Branch and bound, dual nodes: a feasible point at the end (proved or not) | 171 (19%) | |
| Branch and bound, dual nodes: proved | 49 (5.5%) | |
| `Automatic()`: proved | 51 | |
| Files read | 893 of 935 | |

## 12. Work packages

### 12.1 Overview

952 work packages of at most 5 minutes — the steps of 160 groups and 13 gates — and 79 h 20 min of tool time at the upper bounds. Revision 1 had 63 packages of up to 30 minutes and 5 gates; every one of them is a group here, under its old id. Revision 2 had 648 steps; revision 3 adds the groups of its stretch list, the defenses and the proof campaign. Each step names its agent and its code review (§3.5): 444 reviews in all.

A row is a group; its steps are the work packages (§3.4), 5 minutes each at most. "Needs"
names groups and gates that must be done first. Every row is required (§13).

| ID | Group | Steps | Min | Needs | Profile |
|---|---|---|---|---|---|
| **X — shared** | | | | | |
| X-01 | Baseline numbers and a larger LP in the benchmark | 5 | 25 | — | plumbing |
| X-02 | Enumeration oracle in the test support | 5 | 25 | — | algorithmic |
| X-06 | Row activity bounds | 4 | 20 | — | algorithmic |
| **BEN — measurement on MIPLIB 2017** | | | | | |
| BEN-01 | Panel runner in the repository | 7 | 35 | — | scripts |
| BEN-02 | Counters in the runner's records | 4 | 20 | BEN-01 | scripts |
| BEN-03 | Memory watchdog and a sweep driver that cannot take the machine down | 4 | 20 | BEN-01 | scripts |
| G0 | Gate: baseline panel | 2 | 10 | BEN-02, BEN-03, DEF-04, DEF-13 | gate |
| **PRF — the proof sweep and the ledger** | | | | | |
| PRF-01 | The provable set and MIPLIB's statuses | 4 | 20 | BEN-01 | scripts |
| PRF-02 | The ledger | 6 | 30 | PRF-01, BEN-02, DEF-04 | scripts |
| PRF-03 | The proof sweep | 5 | 25 | PRF-02, BEN-03 | scripts |
| PRF-04 | Blockers | 5 | 25 | PRF-02 | scripts |
| **STB — numerical stability** | | | | | |
| STB-01 | Ray check for unbounded claims | 5 | 25 | — | critical |
| STB-02 | The unscaled re-solve may only improve | 4 | 20 | STB-01 | algorithmic |
| STB-03 | Checked dual bounds | 6 | 30 | — | critical |
| STB-04 | Absolute violations and refinement to the rounding floor | 8 | 40 | — | critical |
| STB-05 | Dual phase 1 by the boxed subproblem | 7 | 35 | — | critical |
| STB-06 | Cost perturbation from the start; clean-up without a fixed cap | 5 | 25 | — | algorithmic |
| STB-07 | Bound shifting in the primal method | 5 | 25 | — | algorithmic |
| STB-08 | Stability corpus tests | 4 | 20 | STB-02, STB-03, STB-04, BEN-01 | plumbing |
| G6 | Gate: stability | 3 | 15 | STB-05, STB-06, STB-07, STB-08, G0, DEF-14 | gate |
| **LU — sparse LU** | | | | | |
| LU-01 | Active matrix from a basis | 5 | 25 | — | algorithmic |
| LU-02 | Singleton pivots | 6 | 30 | LU-01 | algorithmic |
| LU-03 | Pivot search with a threshold | 5 | 25 | LU-01 | algorithmic |
| LU-04 | Elimination and fill | 6 | 30 | LU-02, LU-03 | critical |
| LU-05 | Factors in solve order, `ftran`, `btran` | 6 | 30 | LU-04 | critical |
| LU-06 | Singular bases | 5 | 25 | LU-05 | algorithmic |
| LU-07 | `SparseLUBasis` with product-form updates | 5 | 25 | LU-06 | algorithmic |
| LU-08 | Selection in `Simplex`, corpus tests | 6 | 30 | LU-07 | plumbing |
| LU-09 | Refactorization triggers and growth | 5 | 25 | LU-07 | algorithmic |
| LU-10 | Flat storage, unsafe loops | 6 | 30 | LU-08 | critical |
| LU-11 | Benchmark lines, automatic rule, dependents | 6 | 30 | LU-10, X-01 | plumbing |
| G1 | Gate: sparse LU with product-form updates | 3 | 15 | LU-09, LU-11, G0 | gate |
| LU-17 | Transposed factors and the sparse kernels | 6 | 30 | LU-10 | critical |
| LU-18 | Hyper-sparse kernels and the solve seam | 8 | 40 | LU-17 | critical |
| LU-19 | Middle product-form update | 9 | 45 | LU-18 | critical |
| LU-20 | Count buckets for the pivot search | 6 | 30 | LU-06 | algorithmic |
| LU-21 | A dense block for a full nucleus | 8 | 40 | LU-19 | critical |
| LU-12 | Pivot order and column index for updates | 5 | 25 | G1 | algorithmic |
| LU-13 | Spike and row elimination | 6 | 30 | LU-12, LU-19 | critical |
| LU-14 | Applying the update; row etas in the solves | 6 | 30 | LU-13 | critical |
| LU-15 | Stability test, refusal, policy | 5 | 25 | LU-14 | algorithmic |
| LU-16 | Update kinds measured; the default | 4 | 20 | LU-15, LU-19 | plumbing |
| G2 | Gate: update kinds | 3 | 15 | LU-16, G7 | gate |
| **SPX — the simplex loop and node LPs** | | | | | |
| SPX-01 | A dual loop without allocation or sorting | 7 | 35 | STB-05, STB-06 | critical |
| SPX-02 | Loops over nonzeros only | 6 | 30 | LU-18, SPX-01 | critical |
| SPX-03 | Infeasibility list for row selection | 4 | 20 | SPX-01 | algorithmic |
| SPX-04 | Node hot start | 5 | 25 | — | critical |
| SPX-05 | Marks, snapshots and probes on a hot factorization | 6 | 30 | SPX-04, LU-19 | critical |
| SPX-06 | Loop counters and benchmark lines | 3 | 15 | BEN-02 | plumbing |
| CRA-01 | Penalty crash: the sweeps | 7 | 35 | — | algorithmic |
| CRA-02 | Penalty crash: the start basis and its measurement | 5 | 25 | CRA-01, BEN-02 | plumbing |
| G7 | Gate: LP speed | 3 | 15 | G1, LU-19, SPX-02, SPX-03, SPX-05, SPX-06, LU-21, CRA-02 | gate |
| **PAR — parallel dual simplex** | | | | | |
| PAR-01 | Single-iteration parallelism | 6 | 30 | G7 | critical |
| PAR-02 | Dual suboptimization, serial | 9 | 45 | G7 | critical |
| PAR-03 | Parallel row solves, row products and major solves | 6 | 30 | PAR-02 | critical |
| PAR-04 | Candidate cut-off, measurement, the default | 4 | 20 | PAR-01, PAR-03 | plumbing |
| G8 | Gate: parallel simplex | 3 | 15 | PAR-04 | gate |
| **PRE — presolve** | | | | | |
| PRE-01 | Workspace; the v0.1 rules moved | 6 | 30 | — | algorithmic |
| PRE-02 | Steps, options, statistics | 5 | 25 | PRE-01 | plumbing |
| PRE-03 | Planted rows in the generator | 5 | 25 | — | algorithmic |
| PRE-04 | Planted columns in the generator | 6 | 30 | — | algorithmic |
| PRE-05 | Activity bounds (P1) | 5 | 25 | PRE-02, X-06 | algorithmic |
| PRE-06 | Redundant rows (P2) | 5 | 25 | PRE-05, PRE-03 | algorithmic |
| PRE-07 | Forcing rows: reduction and primal values (P3) | 5 | 25 | PRE-06 | algorithmic |
| PRE-08 | Forcing rows: duals and basis | 6 | 30 | PRE-07 | critical |
| PRE-09 | Dominated columns (P4) | 6 | 30 | PRE-02, PRE-04 | algorithmic |
| PRE-10 | Slack column singletons (P5) | 6 | 30 | PRE-02, PRE-04 | critical |
| PRE-11 | Free column singletons (P6) | 6 | 30 | PRE-10 | critical |
| PRE-12 | Implied free columns | 4 | 20 | PRE-11, PRE-05 | algorithmic |
| PRE-13 | Duplicate rows: detection (P7) | 5 | 25 | PRE-02, PRE-03 | algorithmic |
| PRE-14 | Duplicate rows: merge and postsolve | 6 | 30 | PRE-13 | critical |
| PRE-15 | Duplicate columns: detection and domination (P8) | 6 | 30 | PRE-09, PRE-13 | algorithmic |
| PRE-16 | Duplicate columns: merge and postsolve | 6 | 30 | PRE-15 | critical |
| PRE-17 | Order, passes, limits | 4 | 20 | PRE-08, PRE-12, PRE-14, PRE-16 | algorithmic |
| PRE-18 | Certificates: the solve without presolve | 5 | 25 | PRE-17 | algorithmic |
| PRE-19 | Simplex round trips and the zero-pivot basis | 6 | 30 | PRE-18 | plumbing |
| PRE-20 | Interior-point round trips | 4 | 20 | PRE-18 | plumbing |
| G3 | Gate: LP presolve | 3 | 15 | PRE-19, PRE-20, G0 | gate |
| PRE-21 | MILP: bound tightening by activity (M1) | 6 | 30 | PRE-05, X-02 | algorithmic |
| PRE-22 | MILP: fixing, forcing and freed rows as bounds (M2) | 5 | 25 | PRE-21, PRE-08, PRE-09 | algorithmic |
| PRE-23 | MILP: integer rows (M3) | 5 | 25 | PRE-21 | algorithmic |
| PRE-24 | MILP: coefficient tightening (M4) | 6 | 30 | PRE-22 | algorithmic |
| PRE-25 | Corpus and benchmark lines | 6 | 30 | PRE-23, X-01 | plumbing |
| **MPR — a MILP presolve that removes; probing** | | | | | |
| MPR-01 | Mode `.reduceMILP` and its primal postsolve | 6 | 30 | PRE-17, PRE-22 | algorithmic |
| MPR-02 | Branch and bound on the reduced problem | 8 | 40 | MPR-01 | critical |
| MPR-03 | Doubleton equations: overlay and reduction | 7 | 35 | PRE-17 | critical |
| MPR-04 | Doubleton equations: postsolve | 5 | 25 | MPR-03 | critical |
| MPR-05 | Panel numbers and the default mode | 3 | 15 | MPR-02, BEN-02 | plumbing |
| G4 | Gate: MILP presolve | 3 | 15 | PRE-25, MPR-05, G0 | gate |
| PRB-01 | Probing | 7 | 35 | PRP-02, MPR-01 | algorithmic |
| PRB-02 | The clique table | 6 | 30 | PRB-01 | algorithmic |
| **CUT — cutting planes** | | | | | |
| CUT-01 | `CompiledLP.appendingRows` | 5 | 25 | — | algorithmic |
| CUT-02 | Options and summary | 4 | 20 | — | plumbing |
| CUT-03 | `Cut`: form, cleaning, measures | 6 | 30 | CUT-02 | algorithmic |
| CUT-04 | Tableau rows from a basis | 5 | 25 | — | algorithmic |
| CUT-05 | Gomory: the shifted row and the formula | 16 | 80 | CUT-04 | critical |
| CUT-06 | Gomory: back to structural columns | 5 | 25 | CUT-05, CUT-03 | critical |
| CUT-07 | Gomory separator, validity by enumeration | 5 | 25 | CUT-06, X-02 | algorithmic |
| CUT-08 | Knapsack rows | 5 | 25 | CUT-03 | algorithmic |
| CUT-09 | Cover cuts | 6 | 30 | CUT-08, X-02 | critical |
| CUT-10 | Selection | 5 | 25 | CUT-03 | algorithmic |
| CUT-11 | Re-solving with appended rows | 6 | 30 | CUT-01 | algorithmic |
| CUT-12 | The loop | 6 | 30 | CUT-07, CUT-09, CUT-10, CUT-11, PRP-01 | algorithmic |
| CUT-13 | Dropping slack cuts | 4 | 20 | CUT-12 | algorithmic |
| CUT-14 | Wiring into the search | 6 | 30 | CUT-13 | algorithmic |
| CUT-15 | Engines with another state type | 4 | 20 | CUT-14 | plumbing |
| CUT-16 | Liveness and determinism | 5 | 25 | CUT-14 | plumbing |
| CUT-17 | Corpus tests | 4 | 20 | CUT-14 | plumbing |
| CUT-18 | Benchmark lines and the default | 6 | 30 | CUT-17, X-01, BEN-02 | plumbing |
| G5 | Gate: cuts | 3 | 15 | CUT-15, CUT-16, CUT-18, G0 | gate |
| CUT-19 | MIR: the base inequality and bound substitution | 6 | 30 | CUT-03, X-02 | critical |
| CUT-20 | MIR: the formula, the divisor, complementation | 6 | 30 | CUT-19 | critical |
| CUT-21 | MIR: aggregation | 6 | 30 | CUT-20 | critical |
| CUT-22 | MIR in the loop | 5 | 25 | CUT-21, CUT-12, BEN-02 | algorithmic |
| CUT-23 | Clique cuts | 6 | 30 | PRB-02, CUT-12, CUT-14, MPR-02 | algorithmic |
| **HEU — propagation and primal heuristics** | | | | | |
| PRP-01 | The propagator | 8 | 40 | X-06 | critical |
| PRP-02 | Trail and undo | 4 | 20 | PRP-01 | algorithmic |
| FJ-01 | Feasibility Jump: state and incremental activities | 5 | 25 | — | algorithmic |
| FJ-02 | Feasibility Jump: jump values | 6 | 30 | FJ-01 | algorithmic |
| FJ-03 | Feasibility Jump: scores, moves and weights | 6 | 30 | FJ-02 | algorithmic |
| FJ-04 | Feasibility Jump: effort, restarts, acceptance | 5 | 25 | FJ-03 | algorithmic |
| FPR-01 | Fix and propagate: orders and the dive | 6 | 30 | PRP-02 | algorithmic |
| FPR-02 | Repair and the LP for continuous columns | 5 | 25 | FPR-01, FJ-04 | algorithmic |
| HEU-01 | Heuristics before and beside the root LP | 8 | 40 | FJ-04, FPR-02 | critical |
| HEU-02 | Dives with propagation | 5 | 25 | PRP-02, SPX-04 | algorithmic |
| HEU-03 | Summary, events, panel numbers | 5 | 25 | HEU-01, BEN-02 | plumbing |
| PMP-01 | Objective changes on a warm engine | 4 | 20 | SPX-04 | algorithmic |
| PMP-02 | The feasibility pump | 6 | 30 | PMP-01, HEU-01 | algorithmic |
| G9 | Gate: heuristics | 3 | 15 | HEU-02, HEU-03, G0 | gate |
| **TRE — the search: propagation, dual proofs, restarts, sub-MIPs, symmetry** | | | | | |
| TRE-01 | Propagation at the nodes | 7 | 35 | PRP-02 | critical |
| TRE-02 | Dual proofs from infeasible nodes | 8 | 40 | TRE-01, CUT-03 | critical |
| TRE-03 | Dual proofs from the cutoff; the pool | 6 | 30 | TRE-02 | critical |
| TRE-04 | Restarts | 6 | 30 | MPR-02, CUT-14, TRE-01 | critical |
| SUB-01 | Sub-MIPs | 7 | 35 | MPR-02, HEU-01 | algorithmic |
| SUB-02 | RENS | 4 | 20 | SUB-01, CUT-14 | algorithmic |
| SUB-03 | RINS | 5 | 25 | SUB-01 | algorithmic |
| SYM-01 | Symmetry: colour refinement | 7 | 35 | — | algorithmic |
| SYM-02 | Symmetry: generators | 8 | 40 | SYM-01 | critical |
| SYM-03 | Symmetry: orbits and rows | 7 | 35 | SYM-02 | critical |
| SYM-04 | Symmetry in the search | 7 | 35 | SYM-03, MPR-02, HEU-01, BEN-02, CUT-01 | algorithmic |
| G11 | Gate: proof machinery | 3 | 15 | CUT-22, CUT-23, TRE-03, TRE-04, SUB-02, SUB-03, SYM-04, DEF-06, DEF-16, G4, G5, G9 | gate |
| **SYS — interior point, memory, input, routing** | | | | | |
| MEM-01 | The memory ledger | 5 | 25 | — | algorithmic |
| MEM-02 | Engines charge the ledger | 6 | 30 | MEM-01, LU-07 | algorithmic |
| IPM-01 | Predicted factor size and time; refusal | 8 | 40 | MEM-01 | algorithmic |
| IPM-02 | Dense columns outside the factor | 7 | 35 | IPM-01 | critical |
| IO-01 | `$` comments in MPS | 2 | 10 | — | plumbing |
| IO-02 | Indicator constraints as big-M rows | 7 | 35 | X-06 | algorithmic |
| IO-03 | `LAZYCONS` rows | 3 | 15 | — | plumbing |
| AUT-01 | `Automatic` as a portfolio on integer models | 5 | 25 | — | algorithmic |
| UNB-01 | Unbounded integer problems are decided | 5 | 25 | STB-01 | critical |
| G10 | Gate: interior point, memory, input | 3 | 15 | IPM-02, MEM-02, IO-01, G0, AUT-01, UNB-01, IO-02, DEF-10, DEF-11, IO-03 | gate |
| **DEF — risk defenses** | | | | | |
| DEF-00 | The audit switch and the defense record | 6 | 30 | — | plumbing |
| DEF-01 | D1: certified postsolve | 8 | 40 | DEF-00, PRE-18 | critical |
| DEF-02 | D2: cuts tested at known points | 7 | 35 | DEF-00, CUT-14, HEU-01 | algorithmic |
| DEF-03 | D3: sampled cold re-solves and weight sanity | 6 | 30 | DEF-00, SPX-04 | algorithmic |
| DEF-04 | D4: the independent checker and the solution store | 10 | 50 | BEN-01, DEF-00 | critical |
| DEF-05 | D5: the optimum through presolve; the escape check | 7 | 35 | DEF-00, DEF-04, MPR-02, FJ-04, CUT-01 | critical |
| DEF-06 | D6: the governor | 9 | 45 | DEF-00, CUT-12, PRB-01, SUB-01, TRE-03, TRE-04 | algorithmic |
| DEF-07 | D7: the fill monitor and its ladder | 6 | 30 | DEF-00, LU-20, LU-21, MEM-02 | algorithmic |
| DEF-08 | D8: the kernel work meter | 5 | 25 | LU-18 | algorithmic |
| DEF-09 | D9: the update sentinel and the demotion ladder | 5 | 25 | DEF-00, LU-19, LU-15 | algorithmic |
| DEF-10 | D10: refusals recorded and replayed | 4 | 20 | IPM-01, BEN-03 | plumbing |
| DEF-11 | D11: the ledger reconciled with the footprint | 5 | 25 | MEM-02 | algorithmic |
| DEF-12 | D12: a lint for this file and a step journal | 9 | 45 | — | scripts |
| DEF-13 | D13: the holdout panel and the checksums | 5 | 25 | BEN-01 | scripts |
| DEF-14 | D14: the constant registry, the literal lint, the sensitivity run | 7 | 35 | BEN-01 | plumbing |
| DEF-15 | D15: the warm-start report and the presolve skip | 4 | 20 | PRE-17 | algorithmic |
| DEF-16 | D16: prune confirmation and the proof contradiction check | 8 | 40 | DEF-00, DEF-04, TRE-03, SYM-04 | critical |
| G12 | Gate: defenses | 3 | 15 | DEF-01, DEF-02, DEF-03, DEF-05, DEF-07, DEF-08, DEF-09, DEF-10, DEF-11, DEF-12, DEF-13, DEF-14, DEF-15, G10, G11 | gate |
| **Closing, and the campaign** | | | | | |
| X-03 | README and HANDBOOK | 6 | 30 | G2, G4, G5, G6, G7, G8, G9, G10, G11, G12 | record |
| X-04 | Release gate | 3 | 15 | X-03 | record |
| X-05 | The second sweep | 3 | 15 | X-04 | record |
| PRF-05 | A round of the campaign | 4 | 20 | PRF-03, PRF-04, X-04 | campaign |

Per track, gates included: X 1 h 10 min; BEN 1 h 25 min; PRF 1 h 40 min; STB 3 h 55 min; LU 10 h 50 min; SPX 3 h 50 min; PAR 2 h 20 min; PRE 11 h 30 min; MPR 3 h 45 min; CUT 10 h 25 min; HEU 6 h 20 min; TRE 6 h 15 min; SYS 4 h 15 min; DEF 9 h 30 min; Closing, and the campaign 1 h 20 min.

### 12.2 Order and parallel work

The order for one session, by what §2.2 and §11.3 say each stage is worth:

1. **The journal, then measurement:** DEF-12; BEN-01 to BEN-03; DEF-00, DEF-04, DEF-13;
   PRF-01; G0.
   Nothing is judged without the panel, the checker and the record of steps.
2. **Stop the wrong answers:** STB-01 to STB-08, DEF-14, G6.
3. **What the package already has:** AUT-01, UNB-01, IO-01, IO-02, IO-03; PRF-02 to PRF-04.
   Milestone M0 of §11.3: 88 proved where 51 are today, with no new algorithm.
4. **The simplex:** X-01, LU-01 to LU-11, G1; LU-17 to LU-21; DEF-08; SPX-01 to SPX-06;
   DEF-03; CRA-01, CRA-02; G7. Classes C1 and C2 (49% of the runs) wait for this stage.
5. **Feasible points:** X-06, PRP-01, PRP-02, FJ-01 to FJ-04, FPR-01, FPR-02, HEU-01 to HEU-03,
   PMP-01, PMP-02, G9.
6. **Presolve:** X-02, PRE-01 to PRE-20, DEF-01, DEF-15, G3; PRE-21 to PRE-25, MPR-01 to
   MPR-05, CUT-01, DEF-05, G4; PRB-01, PRB-02.
7. **Cuts:** CUT-02 to CUT-18, DEF-02, G5; CUT-19 to CUT-23.
8. **The search:** TRE-01 to TRE-04, SUB-01 to SUB-03, SYM-01 to SYM-04, DEF-06, DEF-16, G11.
9. **Limits:** MEM-01, MEM-02, IPM-01, IPM-02, DEF-07, DEF-10, DEF-11, G10.
10. **Updates and parallelism:** LU-12 to LU-16, DEF-09, G2; PAR-01 to PAR-04, G8.
11. **The defenses, together:** G12.
12. **Closing:** X-03, X-04, X-05.
13. **The campaign:** PRF-05, repeated until the ledger of §11.3 is closed.

Stages 5 to 8 touch different files from stage 4 except where the table below says, and can
run in separate sessions once G0 is done. Where tracks meet in a file, the later group
rebases on the earlier one:

| File | Groups, in order |
|---|---|
| `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift` | STB-05, STB-06, SPX-01, SPX-02, SPX-03, DEF-03, PAR-01, PAR-02, PAR-03 |
| `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift` | STB-04, STB-06, SPX-04, SPX-05, PMP-01 |
| `Sources/ZTronLPSimplex/Simplex.swift` | STB-02, STB-06, LU-08, LU-11, PRE-18, DEF-01, DEF-15, PAR-01 |
| `Sources/ZTronLPNumerics/BasisFactorization.swift` | LU-07, LU-09, LU-18, LU-19, SPX-05, LU-14, MEM-02, DEF-09 |
| `Sources/ZTronLPNumerics/SparseLU.swift` | LU-01 … LU-10, LU-17, LU-18, LU-20, LU-21, DEF-07, DEF-08 |
| `Sources/ZTronLPBranchAndBound/BranchAndBound.swift` | CUT-02, MPR-02, HEU-01, CUT-14, UNB-01, TRE-01, TRE-04, SYM-04, DEF-04, DEF-06 |
| `Sources/ZTronLPBranchAndBound/TreeSearch.swift` | STB-03 (node bounds), HEU-02, TRE-01, TRE-03, SUB-03, DEF-02, DEF-03, DEF-16 |
| `Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift` | SPX-05, TRE-02 |
| `Sources/ZTronLPCore/Model/Presolve.swift`, `PresolveWorkspace.swift` | PRE-01 … PRE-24 in order, MPR-01, MPR-03, PRB-01, DEF-05, DEF-15 |
| `Sources/ZTronLPCore/Solve/Strategy.swift`, `Solve/Analysis.swift` | STB-04, MEM-01, DEF-00, CRA-02 |
| `Sources/ZTronLPOptimizer/Automatic.swift` | LU-11, IPM-01, AUT-01 |
| `Sources/ZTronLPBenchmarks/main.swift` | X-01, LU-10, LU-11, LU-16, SPX-06, LU-20, CRA-02, PRE-25, CUT-18 |
| `Sources/ZTronLPTestSupport/Generators.swift` | PRE-03, PRE-04, MPR-03, SYM-01 |
| `Scripts/miplib/` | BEN-01, BEN-02, BEN-03, DEF-04, DEF-13, PRF-01 … PRF-04, SPX-06, HEU-03, DEF-10, DEF-14 |
| `Scripts/lint.sh` | DEF-12, DEF-14 |
| `README.md` | X-03 only |
| `HANDBOOK.md` | X-03 for decisions; gates and measurement steps append to the section "Gates of v0.2" and touch nothing else |
| `SPECIFICATION-v0.2.md` | split records (§3.4); PRF-05's new groups; nothing else |

### 12.3 Gates

A gate is a group of three steps: it runs the commands, records the numbers, and decides a
default.

```bash
swift test
```

```bash
swift test -c release --filter 'ZTronLPIntegrationTests|ZTronLPLivenessTests|ZTronLPSimplexTests|ZTronLPBranchAndBoundTests'
```

```bash
ZTRONLP_LATENCY_SCALE=20 swift test --sanitize=thread --filter 'ZTronLPSimplexTests|ZTronLPBranchAndBoundTests|ZTronLPIntegrationTests|ZTronLPLivenessTests'
```

```bash
swift run -c release ZTronLPBenchmarks
```

```bash
python3 -I Scripts/miplib/run-panel.py full --label <gate>
```

```bash
python3 -I Scripts/miplib/run-panel.py holdout --label <gate>-holdout
```

```bash
ZTRONLP_AUDIT=all python3 -I Scripts/miplib/run-panel.py full --label <gate>-audit
```

`Scripts/gate.sh <label>` runs the seven in that order, each into
`.build/gates/<label>/<n>.log`, and prints one line per command with its exit code and
seconds. It is written by G0.1. It skips, and says so, a command whose tool does not exist
yet: the holdout panel before DEF-13, the audit run before DEF-00.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| G0.1 | Write `Scripts/gate.sh` as described above (zsh, `set -u`, no `set -e`: a failing command does not stop the rest; the label is its one argument). Start `Scripts/gate.sh baseline` in the background. | `Scripts/lint.sh` passes; `.build/gates/baseline/1.log` exists and the script is running. | Sonnet 5.5 · medium | no |
| G0.2 | When it has ended: paste the summary lines, the benchmark output, both panels' summary tables and the sha256 of the three panel files into HANDBOOK under a new section "Gates of v0.2", subsection "G0 baseline". Copy the panel records to `.corpora/miplib2017/panel/baseline.jsonl` and `baseline-holdout.jsonl`. | HANDBOOK has the subsection with a row per instance of both panels; `python3 -I Scripts/miplib/compare.py baseline baseline` prints no difference. | Sonnet 5.5 · medium | no |
| G*n*.1 (every other gate) | Start `Scripts/gate.sh g<n>` in the background. | The script is running. | Haiku 5.5 · low | no |
| G*n*.2 | When it has ended: read the logs; run `python3 -I Scripts/miplib/compare.py baseline g<n>`, which prints the panel and the holdout side by side and every defense event; write this gate's rows of §11.1 and §11.2, with baseline and measured values, into HANDBOOK under "Gates of v0.2". A red test or a wrong-answer defense event is named there and the gate is not passed. | HANDBOOK has the subsection; each acceptance of the gate is marked held, held on the panel only, or missed, with its number. | Sonnet 5.5 · medium | no |
| G*n*.3 | Apply the decision in the table below: set the default it names, in code and in the tests that pin it, when its acceptance held on both panels; otherwise leave the default, keep the feature selectable, and write the reason beside the number in HANDBOOK. | `swift test --filter` of the target that owns the default is green. | Sonnet 5.5 · medium | Opus 5.5 · medium, the change of default |

| Gate | Passes when | Decides |
|---|---|---|
| G0 | the commands end; both panel tables have 34 rows with counters, checker verdicts and peak resident sizes | nothing; it is the baseline every later gate compares with |
| G1 | green; the three sparse-LU rows of §11.1 hold | the automatic factorization rule and `Simplex.denseBasisLimit` |
| G2 | green; the update comparison of §11.1 and G2's row of §11.2 are recorded | the default `SparseLUBasis.Update` |
| G3 | green; the netlib presolve row and the planted row hold | whether P2–P8 are in `.all` |
| G4 | green; the MIPLIB 3 presolve row and G4's row of §11.2 hold | whether M1–M4 run by default, and whether `BranchAndBound(presolve:)` defaults to `.reduce` |
| G5 | green; the cut row, the latency row and G5's row of §11.2 hold | whether `BranchAndBound(cuts:)` defaults to `.default` (Gomory and cover) |
| G6 | green; both G6 rows of §11.2 hold; the sensitivity run of §13.14 holds | whether `Simplex.Perturbation` defaults to `.automatic`; nothing else in §4 is optional |
| G7 | green; the four G7 rows of §11.2 hold | `Simplex.denseBasisLimit` again; the node engine of `Automatic`; `Automatic.interiorPointRows`; whether the primal method starts from the penalty crash |
| G8 | green, Thread Sanitizer included; G8's row is recorded | the default of `Simplex(parallelism:)` |
| G9 | green; G9's row of §11.2 holds | whether `Heuristics.feasibilityJump`, `.fixPropagateRepair` and `.pump` default to `true` |
| G10 | green; the G10 rows and the resident-size row of §11.2 hold; no false refusal (§13.10) | whether `Automatic` runs the integer portfolio; the guards of §9 are not optional |
| G11 | green; G11's row of §11.2 is recorded for each feature | the defaults of `Cuts.mir`, `Cuts.clique`, `Rules.probing`, the four fields of `SearchOptions`, `Heuristics.rens` and `.rins`, each on its own measurement |
| G12 | green; G12's row of §11.2 holds | nothing: every runtime defense is on; a defense whose overhead on the guards exceeds 5% is fixed, not switched off |

A gate that fails on a number, not on a test, does not block: the default stays as it is,
the feature stays selectable, and HANDBOOK records the measurement. G6, G10 and G12 are the
exception: a ✗, a run past its limit, a resident size over the budget or a wrong-answer
defense event is a defect, and the work that follows waits for it.

### 12.4 The steps

Paths are relative to the package root. "Done when" names the test or the command that must
pass; test names are for `swift test --filter`. Each group's header gives its files, its
design section and the groups it needs. Each row's last two cells say who does the step and
who reviews it (§3.5).

#### X — shared

##### X-01 — Baseline numbers and a larger LP in the benchmark
*Files:* `Sources/ZTronLPBenchmarks/main.swift`, `HANDBOOK.md`, `SPECIFICATION-v0.2.md` (the size, in §11.1). · *Design:* §11.1 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| X-01.1 | Add the workload `("transport-large", transportLarge)`: `transportLarge()` builds `sparseTransport(sources: 5_000, sinks: 5_000, arcs: 100_000, seed: 3)` and prints `heading("Random transport LP, large", …)` and the dimensions. | `swift run -c release ZTronLPBenchmarks transport-large` prints the heading and `10000 x 100000`. | Sonnet 5.5 · medium | no |
| X-01.2 | In `transportLarge`, solve with `InteriorPoint()` and print one row (engine, status, objective, seconds) in the format of `transport()`. | The same command prints the interior-point row (labelled `(interior point)`, as `transport()` labels it) with status `optimal`. | Sonnet 5.5 · medium | no |
| X-01.3 | Add the row for `Simplex(.dual, factorization: .sparseQR)` with `context.timeLimit = 180`: status, objective, seconds, iterations. | The command prints the sparse-QR row; the row says whether it ended `optimal` inside 180 s. | Sonnet 5.5 · medium | no |
| X-01.4 | If the sparse-QR row hit the limit, halve `sources`, `sinks` and `arcs` and rerun until it ends `optimal` under 180 s. Write the size chosen into the heading and into the transport row of §11.1 of this file. | The sparse-QR row is `optimal` under 180 s; `grep -n "Transport" SPECIFICATION-v0.2.md` shows the same size as the heading. | Sonnet 5.5 · medium | no |
| X-01.5 | Run `swift run -c release ZTronLPBenchmarks` once, in the background, and paste its full output into `HANDBOOK.md` under a new heading "Baseline for v0.2". | `grep -n "Baseline for v0.2" HANDBOOK.md` finds the heading; the pasted text contains "Random transport LP, large". | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### X-02 — Enumeration oracle in the test support
*Files:* `Sources/ZTronLPTestSupport/Enumeration.swift` (new), `Tests/ZTronLPTestSupportTests/EnumerationTests.swift` (new). · *Design:* §10 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| X-02.1 | `enum IntegerEnumeration` with `boxSize(of: CompiledLP) -> Int?`: the product over the columns of the number of integers in `[xl_j − 1e-9, xu_j + 1e-9]` (`xu_j − xl_j + 1` for integral bounds); `nil` when a column is continuous, a bound is infinite or beyond 2⁵³ in magnitude, or the product overflows `Int`. | `boxSizeCountsPoints`: bounds [0,1], [0,2], [−1,1] give 18; a continuous column gives `nil`; an infinite bound gives `nil`. Filter: `EnumerationTests`. | Fable 5.2 · high | no |
| X-02.2 | `feasiblePoints(of:limit:) -> [[Double]]?`, default limit 200,000: `nil` when `boxSize` is `nil` or above the limit; else an odometer over the box keeping the points that violate no bound by more than 1e-9 and no row by more than 1e-9·max(1, Σ_j abs(a_ij·x_j), abs(the row's bound)). | `knapsackPointsAreListed`: binaries with `2x + 3y + 4z ≤ 5` give exactly (0,0,0), (1,0,0), (0,1,0), (0,0,1), (1,1,0). | Fable 5.2 · high | no |
| X-02.3 | `optimum(of:limit:) -> (objective: Double, point: [Double])?`, the limit being that of `feasiblePoints` with the same default: the best objective in the model's own sense over `feasiblePoints`, ties to the first point listed; `nil` when there is no point or no list. | `knapsackOptimumIsHandComputed`: maximizing `3x + 4y + 5z` on the knapsack of X-02.2 gives 7 at (1,1,0). | Fable 5.2 · high | no |
| X-02.4 | Tests for the two refusals: binaries with the row `x + y ≥ 3`; a model of 20 columns in [0, 9]; the knapsack with `limit: 4`. | `anInfeasibleModelHasNoPoints` (empty list, `optimum` is `nil`) and `aModelOverTheLimitIsRefused` (`nil` twice) pass. | Sonnet 5.5 · high | no |
| X-02.5 | Test against the search: 50 `InstanceGenerator.randomMILP` instances, pure integer, bounded, at most 8 columns. Add `ZTronLPBranchAndBound` to the test target's dependencies in `Package.swift` if it is missing. | `enumerationAgreesWithBranchAndBound`: `optimum(of:)` equals the objective of `BranchAndBound().solve` to 1e-9, or both find nothing, on all 50. `swift test --filter EnumerationTests`. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### X-06 — Row activity bounds
*Files:* `Sources/ZTronLPCore/Model/RowActivity.swift` (new), `Tests/ZTronLPCoreTests/RowActivityTests.swift` (new). · *Design:* §8.2 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| X-06.1 | `public struct RowActivity: Sendable`: the matrix, `minFinite`, `maxFinite`, `minInfinite`, `maxInfinite`. `init(lp:lower:upper:)`: `a > 0` adds `a·l` to min and `a·u` to max (reversed for `a < 0`); an infinite bound raises a count instead. | `initMatchesDirectComputation`: 30 random LPs (m ≤ 12, n ≤ 15, a quarter of the bounds infinite): finite parts equal a row-by-row recomputation to 1e-12, counts exactly. Filter: `RowActivityTests`. | Fable 5.2 · high | no |
| X-06.2 | `minActivity(_ row: Int) -> Double`: `-.infinity` when `minInfinite[row] > 0`, else `minFinite[row]`; `maxActivity(_:)` symmetric with `+.infinity`. | `anInfiniteBoundMakesOneSideInfinite`: a row with one upper bound infinite on a positive coefficient has `maxActivity == .infinity` and a finite `minActivity`. | Fable 5.2 · high | no |
| X-06.3 | `mutating func update(column:from:to:)`, both `(lower: Double, upper: Double)`: per entry of the column take the old contribution out and put the new one in, moving between finite part and count when a bound turns finite or infinite. | `updatesMatchRecomputation`: after each of 200 random bound changes on 20 LPs the struct equals a fresh `init` on the current bounds, finite parts to 1e-9 relative, counts exactly. | Fable 5.2 · high | no |
| X-06.4 | Edge cases: a bound that goes finite, infinite, finite again; an update whose bounds do not change; a column with no entries. No infinity is ever added to a finite part. | `boundsBecomingFiniteOrInfinite`: the finite parts return to their start values to 1e-12 and stay finite throughout; the two no-op cases leave the struct equal. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

#### BEN — measurement on MIPLIB 2017

##### BEN-01 — Panel runner in the repository
*Files:* `Scripts/miplib/Package.swift`, `Scripts/miplib/Sources/Runner/main.swift`, `Scripts/miplib/panel-quick.txt`, `Scripts/miplib/panel-full.txt`, `Scripts/miplib/run-panel.py`, `Scripts/miplib/compare.py` (all new), `Scripts/miplib/Package.resolved` (written by the build; tracked, like the main package's), `.gitignore`. · *Design:* §11.2 · *Needs:* nothing
*Note:* Python runs as `python3 -I`; the corpus stays in `.corpora/miplib2017/` (gitignored); each instance is extracted into its own new temp directory, apart from the scripts.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| BEN-01.1 | `Package.swift` (tools 6.0, executable `Runner`, `.package(path: "../..")`, Swift 5 mode) and `Sources/Runner/main.swift` copied from `.corpora/miplib2017/sweep/Runner.swift`. Add `Scripts/miplib/.build` to `.gitignore`. | `swift build -c release --package-path Scripts/miplib` succeeds; `git status --short Scripts/miplib` lists no `.build`; `Scripts/lint.sh` passes. | Sonnet 5.5 · medium | no |
| BEN-01.2 | `panel-quick.txt` (6 lines) and `panel-full.txt` (34 lines), each line `instance<TAB>class`, classes `lp-speed`, `no-incumbent`, `no-proof`, `guard`, `stability`, the lists of §11.2. | `wc -l` gives 6 and 34; one `python3 -I -c` line confirms every name is a member `<name>.mps.gz` of `.corpora/miplib2017/collection.zip`. | Sonnet 5.5 · medium | no |
| BEN-01.3 | `run-panel.py`: arguments (`quick` or `full`, `--only`, `--strategy`, `--limit`, `--label`, `--dry-run`), the panel file, and `extract(name)` into a new `tempfile.mkdtemp()` directory. Limits: 30 s; quick: dual 10 s, bbdual 15 s. | `python3 -I Scripts/miplib/run-panel.py quick --dry-run` lists 6 instances × 2 strategies with limits 10 and 15 and starts no process. | Sonnet 5.5 · medium | no |
| BEN-01.4 | Run one `Runner` per (instance, strategy): 2 threads, 4096 MB, two at a time, killed at limit + 60 s; the short names (`dual`, `ipm`, `bbdual`, …) map to the runner's. Append records to `.corpora/miplib2017/panel/<label>.jsonl` (a label matches `[A-Za-z0-9._-]+`). An instance that cannot be extracted or a runner that cannot start is a record with `error` per strategy, never a missing instance, and the run goes on. SIGINT, SIGTERM and SIGHUP (each only where it was not ignored when the script started) kill the live runners, start no further one and remove the temp directories; the handler only notes the signal, and the main thread, which polls, does the rest. One run at a time: the script holds a lock file for its whole run and a second run refuses, naming the first; under the lock it also refuses while a `Runner` of this build is alive (the orphan of a killed run), naming its pid. Records go to `<label>.jsonl.partial`, renamed to `<label>.jsonl` when the run ends by itself, so that an interrupted rerun keeps the earlier results of its label. | `python3 -I Scripts/miplib/run-panel.py --only gt2 --strategy bbdual --limit 15 --label smoke` writes one record whose `status` starts with `optimal` and whose objective is 21166. | Sonnet 5.5 · medium | no |
| BEN-01.5 | The markdown summary printed at the end: one row per instance (class, rows × columns, and per strategy status, seconds, objective or bound), then per class the counts solved, bound, stopped with a point, nothing, wrong. A ✗ counts as wrong and as nothing else; `optimal` from an LP engine on a model with integer columns is a relaxation and counts as bound, not as solved. | `python3 -I Scripts/miplib/run-panel.py quick --label base-quick` ends inside 3 minutes and prints a table of 6 rows and the class counts. | Sonnet 5.5 · medium | no |
| BEN-01.6 | Verdicts in the summary against `.corpora/miplib2017/miplib2017-v37.solu`, with the rules of the sweep's `tables.py` (✓ within 1e-4 relative or 1e-6 absolute of a proven optimum, ✗ a contradiction, ⏱, —). | In the `base-quick` summary `gt2` and `22433` under `bbdual` are ✓ (21166 and 21477) and no cell is ✗. | Sonnet 5.5 · medium | no |
| BEN-01.7 | `compare.py <labelA> <labelB>`: per (instance, strategy) both statuses, both times and their ratio; then "regressions": solved (or bound) in A and not in B, a ✗ in B (listed once), or over 1.5× slower with both above 1 s, on the times of two runs that both ended with an answer (a run stopped by its limit or killed has no time to compare). Exit code 1 when that list is not empty. | `python3 -I Scripts/miplib/compare.py base-quick base-quick` prints the table and an empty regression list, exit code 0. | Sonnet 5.5 · medium | Sonnet 5.5 · medium, the whole group |

##### BEN-02 — Counters in the runner's records
*Files:* `Scripts/miplib/Sources/Runner/main.swift`, `Scripts/miplib/run-panel.py`, `Scripts/miplib/compare.py`. · *Design:* §11.2 · *Needs:* BEN-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| BEN-02.1 | After an LP-engine run emit `iterations`, `phase1Iterations`, `refactorizations` (cast the analysis to `SimplexAnalysis`; for `InteriorPointAnalysis` its own `iterations` and its `crossover`'s) and `iterationsPerSecond`. | `run-panel.py --only a1c1s1 --strategy dual --limit 10 --label c1`: the record has `iterations` ≥ 1,000 and `iterationsPerSecond` > 0. | Sonnet 5.5 · medium | no |
| BEN-02.2 | After a search run (cast to `BranchAndBoundAnalysis<SimplexAnalysis>`) emit `nodes`, `nodesOpen`, `lpIterations`, `incumbentsBySource` (counts from `incumbentHistory`) and `nodesPerSecond`. | `run-panel.py --only aflow30a --strategy bbdual --limit 15 --label c2`: the record has `nodes` > 100 and an `incumbentsBySource` object. | Sonnet 5.5 · medium | no |
| BEN-02.3 | A record `phase: "presolve"` with `presolveRowsRemoved` and `presolveColumnsRemoved` from `Presolve.run(lp)` in its default mode (the LP engines' presolve; a search presolves in its own mode), written after the strategy's record so that it can neither delay nor lose the read record or a result, and stopped at the time limit where the API offers a stop; the script keeps the first one per instance. In every strategy record emit `peakRSSBytes` from `getrusage(RUSAGE_SELF)`, read before that presolve. An analysis that arrives wrapped (`AnySolutionAnalysis`, what `Automatic` returns) is unwrapped before the casts of steps 1 and 2. | `run-panel.py --only 10teams --strategy dual --limit 10 --label c3`: the presolve record says 15 rows and 225 columns removed; `peakRSSBytes` > 0; with `--strategy auto` the record has `iterations` or `nodes`. | Sonnet 5.5 · medium | no |
| BEN-02.4 | The summary of `run-panel.py` gains the columns iterations/s, nodes/s, incumbents by source, peak RSS in MB; `compare.py` prints both labels' rates side by side. | `run-panel.py quick --label base-quick` prints the new columns; `trento1` has a dual rate (about 650 iterations/s in the sweep; 738 measured on 2026-12-03 with two builds running beside it). | Sonnet 5.5 · medium | Sonnet 5.5 · medium, the whole group |

##### BEN-03 — Memory watchdog and a sweep driver that cannot take the machine down
*Files:* `Scripts/miplib/watchdog.py`, `Scripts/miplib/test_watchdog.py`, `Scripts/miplib/sweep.py` (all new; `sweep.py` from `.corpora/miplib2017/sweep/drive.py`), `Scripts/miplib/run-panel.py`. · *Design:* §11.2 · *Needs:* BEN-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| BEN-03.1 | `watchdog.py`: `watch(proc, limit_bytes, on_kill)` starts a thread that reads `ps -o rss= -p <pid>` every 2 s (kilobytes to bytes), and above the limit calls `proc.kill()` and `on_kill(rss)`; it returns a function that stops the thread. | `python3 -I Scripts/miplib/test_watchdog.py`: a stand-in script growing by 50 MB steps to 300 MB under a 150 MB limit is killed within 10 s; a 20 MB stand-in runs to its end. | Sonnet 5.5 · medium | no |
| BEN-03.2 | `sweep.py`: `drive.py` for one tree, runner `Scripts/miplib/.build/release/Runner`, results in `.corpora/miplib2017/sweep2/`, every runner under the watchdog at budget + 2 GB; a kill records `"killed": "memory"` for what was not reported. | `python3 -I Scripts/miplib/sweep.py --only gt2 --limit 5` writes gt2's strategy records and its `job` line to `sweep2/results.jsonl`. | Sonnet 5.5 · medium | no |
| BEN-03.3 | `--dry-run`: print the jobs in order (smallest first; files above `BIG_BYTES` last and alone) with each job's process timeout, and start nothing. | `python3 -I Scripts/miplib/sweep.py --dry-run` ends with the largest files marked `alone`; `pgrep Runner` prints nothing afterwards. | Sonnet 5.5 · medium | no |
| BEN-03.4 | Cap `--parallel` in `sweep.py` and `run-panel.py` so that parallel × (budget + 2 GB) is at most 75% of `sysctl -n hw.memsize`; print the capped value. `run-panel.py` runs its processes under the same watchdog. | `sweep.py --dry-run --parallel 8 --budget 4096` prints a cap of 3 on a 24 GB machine; `test_watchdog.py` still passes; `run-panel.py quick --label wd` still ends inside 3 minutes. | Sonnet 5.5 · medium | Sonnet 5.5 · medium, the whole group |

##### G0 — Gate: baseline panel
*Steps:* G0.1 to G0.2, with their agents and reviews, in §12.3 · *Needs:* BEN-02, BEN-03, DEF-04, DEF-13

#### PRF — the proof sweep and the ledger

##### PRF-01 — The provable set and MIPLIB's statuses
*Files:* `Scripts/miplib/provable.py` (new), `Scripts/miplib/provable.tsv` (new, generated), `Scripts/miplib/status.py` (new), `Scripts/miplib/status.tsv` (new, downloaded), `Scripts/miplib/fixtures/status.html` (new). · *Design:* §11.3 · *Needs:* BEN-01
*Note:* PRF-01.4 is a download and is done only with the author's go-ahead; every script works without `status.tsv`, with the status column empty.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRF-01.1 | `provable.py`: read `.corpora/miplib2017/miplib2017-v37.solu` (`=opt= name value`, `=inf= name`, `=unbd= name`, `=best=`, `=unkn=`) and `collection-v1.test` (instance = basename without `.mps.gz`); `--count` prints the totals per kind. | `python3 -I Scripts/miplib/provable.py --count` prints `1065 collection, 853 provable: 792 opt, 45 inf, 16 unbd`. | Sonnet 5.5 · medium | no |
| PRF-01.2 | Without `--count`, write `Scripts/miplib/provable.tsv`: a header line, then one line per provable instance `instance<TAB>kind<TAB>value` (kind `opt`, `inf` or `unbd`; value only for `opt`), sorted by instance. | `wc -l Scripts/miplib/provable.tsv` gives 854; 792 of its lines have the kind `opt`; a second run leaves the file byte-identical. | Sonnet 5.5 · medium | no |
| PRF-01.3 | `status.py --parse <file.html>`: read the instance and Status columns of the collection table and print `instance<TAB>status` (`easy`, `hard` or `open`). `provable.py --count --by-status` adds a count per status, `unknown` without the file. | On the 5-row fixture `status.py --parse` prints 5 lines; without `status.tsv`, `provable.py --count --by-status` ends with `status unknown: 853`. | Sonnet 5.5 · medium | no |
| PRF-01.4 | With the author's go-ahead: `status.py --fetch` gets https://miplib.zib.de/tag_collection.html once (generic User-Agent, nothing personal) and writes `status.tsv`: first line `# fetched <date>`, then the parsed lines. | `wc -l Scripts/miplib/status.tsv` gives 1066; `provable.py --count --by-status` prints counts for `easy`, `hard`, `open` that sum to 853. | Sonnet 5.5 · medium | Sonnet 5.5 · medium, the whole group |

##### PRF-02 — The ledger
*Files:* `Scripts/miplib/ledger.py` (new), `Scripts/miplib/test_ledger.py` (new), `Scripts/miplib/fixtures/ledger/` (new), `MIPLIB2017-PROOF-LEDGER.md` (new, generated). · *Design:* §11.3 · *Needs:* PRF-01, BEN-02, DEF-04
*Note:* the checker's verdict is the field DEF-04 adds to a record; a first-sweep record has none and is judged by `proved` alone.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRF-02.1 | `ledger.py`: `load_provable()`, `load_status()` (empty when the file is missing), `load_records(path)` for a results `.jsonl` (`read` records, one record per instance and strategy). `--count` prints what the first sweep covers. | `python3 -I Scripts/miplib/ledger.py --count` prints `853 provable; first sweep: 773 reached, 737 read, 36 refused by the reader, 80 never run`. | Sonnet 5.5 · medium | no |
| PRF-02.2 | `proved(record, reference)`: status `optimal` with `abs(objective − value) ≤ max(1e-6, 1e-4·max(1, abs(value)))`, or `infeasible` or `unbounded` as the kind says; an LP engine's record on a model with integer columns never counts. | `--count` also prints `88 proved by some strategy (76 opt, 12 inf, 0 unbd); 51 by Automatic()`. | Sonnet 5.5 · medium | no |
| PRF-02.3 | `test_ledger.py` and a fixture of 6 provable problems: proved by `Automatic()`, proved by CP-SAT only, read and unproved, refused by the reader, never run, proved infeasible by `Automatic()`. | `python3 -I Scripts/miplib/test_ledger.py` passes: 6 provable, 5 reached, 4 read, 3 proved by some strategy, 2 by `Automatic()`. | Sonnet 5.5 · medium | no |
| PRF-02.4 | `--rows`: one markdown row per provable problem: instance, reference, MIPLIB status, rows × columns, the first sweep's `Automatic()` result, a cell per proof round, proved by, blocker, owner, note (the last three empty for now). | `python3 -I Scripts/miplib/ledger.py --rows` prints 853 rows; the row of `acc-tight2` lists `CPSAT()` under proved by and no `Automatic()`. | Sonnet 5.5 · medium | no |
| PRF-02.5 | Proof rounds: read `.corpora/miplib2017/proof/round<n>.jsonl` when present; a round's cell is status, seconds and the checker's verdict; a problem is proved when a round's `Automatic()` record is `proved` and its verdict is ✓. | `test_ledger.py`: with a fixture `round1.jsonl` that proves the unproved problem, the head says 3 by `Automatic()` and that row's round-1 cell reads `optimal`, its seconds and ✓. | Sonnet 5.5 · medium | no |
| PRF-02.6 | The head: the table of §11.3, then proved problems by round and by MIPLIB status. With no option the script prints head and rows; the ledger is `python3 -I Scripts/miplib/ledger.py > MIPLIB2017-PROOF-LEDGER.md`. | The head of `MIPLIB2017-PROOF-LEDGER.md` shows 1,065, 853, 773, 737, 88, 51, 80 and 36 in the rows of §11.3's table; `Scripts/lint.sh` passes. | Sonnet 5.5 · medium | Sonnet 5.5 · medium, the whole group |

##### PRF-03 — The proof sweep
*Files:* `Scripts/miplib/sweep.py`, `Scripts/miplib/test_sweep_proof.py` (new), `HANDBOOK.md`. · *Design:* §11.3 · *Needs:* PRF-02, BEN-03
*Note:* a round is started by the author and no step starts one: round 1 is about 7 hours of machine time, rounds 2 and 3 are days. Steps use `--dry-run` or `--only gt2`.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRF-03.1 | `sweep.py --proof --round 1`: the jobs are the instances of `provable.tsv`, the only strategy is `Automatic()`, records go to `.corpora/miplib2017/proof/round1.jsonl`. | `python3 -I Scripts/miplib/sweep.py --proof --round 1 --dry-run` lists 853 jobs, each with the one strategy, and starts no process. | Sonnet 5.5 · medium | no |
| PRF-03.2 | Round n > 1: the jobs are the problems that round n − 1 did not prove, by `ledger.proved` and the checker's verdict; a missing or unfinished round n − 1 is an error that names it. | `python3 -I Scripts/miplib/test_sweep_proof.py`: with a fixture round 1 that proves 2 of 5 problems, round 2 lists the other 3; without the fixture it exits 1 naming round 1. | Sonnet 5.5 · medium | no |
| PRF-03.3 | The settings of §11.3 as a table in the script: round 1: 60 s, 2 runners × 4 threads, 8 GB each; rounds 2 and 3: 600 s and 3,600 s, 1 runner × 8 threads, 16 GB. `--limit`, `--threads`, `--budget`, `--parallel` are refused with `--proof`. | The dry runs of rounds 1 to 3 (2 and 3 on the fixture) print those settings; `--proof --round 1 --limit 5 --dry-run` exits 2 with a message. | Sonnet 5.5 · medium | no |
| PRF-03.4 | Watched and resumable: each runner under `watchdog.watch` at budget + 2 GB; an instance with a `job` line in the round's file is skipped; `--only <instance>` narrows the list; the returned point goes through `check_solution.py`. | `python3 -I Scripts/miplib/sweep.py --proof --round 1 --only gt2`, run twice, leaves one `Automatic()` record with verdict ✓ and one `job` line; the second run says nothing is left. | Sonnet 5.5 · medium | no |
| PRF-03.5 | `--dry-run` also prints the round's machine-time bound (jobs × limit / runners, in hours). HANDBOOK section "The proof sweep": the three commands, their bounds, where records go, that the author starts them, how to rebuild the ledger. | The dry run of round 1 ends with `at most 7.1 h`; `grep -n "The proof sweep" HANDBOOK.md` finds the section and its round-1 command, with `--dry-run` added, lists 853 jobs. | Sonnet 5.5 · medium | Sonnet 5.5 · medium, the whole group |

##### PRF-04 — Blockers
*Files:* `Scripts/miplib/ledger.py`, `Scripts/miplib/test_ledger.py`, `Scripts/miplib/ledger-notes.tsv` (new). · *Design:* §11.4 · *Needs:* PRF-02
*Note:* the first rule that matches wins, in the order of the steps below; a provable problem with no record at all gets `not-run` (owner PRF), a class §11.4's table does not list.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRF-04.1 | `blocker(record, reference) -> str`, first the rules without counters, in order: `wrong` (a verdict ✗ or a non-empty `defenses`), `not-read` (the `read` record has an error), `not-run` (no record), `killed` (a `killed` field or no status). | `test_ledger.py`: one fixture record per rule gives its name; a record with a ✗ and a `killed` field gives `wrong`. | Sonnet 5.5 · medium | no |
| PRF-04.2 | Then: `unbounded` (reference `unbd`), `numerical`, `lp` (`nodes` 0, no objective), `no-point` (nodes, no objective, reference `opt`), `bound` (reference `inf` with nodes, or an objective within the gap), else `point-not-optimal`. | `test_ledger.py`: a fixture record per rule; an `inf` reference with `nodes` 500 gives `bound`; an objective 5% above an `opt` reference gives `point-not-optimal`. | Sonnet 5.5 · medium | no |
| PRF-04.3 | The owner map of §11.4's table as a dictionary, plus `not-run`: PRF. The blocker and owner cells of a row come from the problem's latest record: the last proof round run, else the first sweep's `Automatic()`. | `python3 -I Scripts/miplib/ledger.py --rows`: no unproved row has an empty blocker or owner, every proved row has both empty; 36 rows say `not-read` and 80 say `not-run`. | Sonnet 5.5 · medium | no |
| PRF-04.4 | `ledger-notes.tsv`: a header line, then `instance<TAB>finding yes or no<TAB>note`; merged into the note column, a finding shown as `finding:` before its text; an instance that is not provable is an error. | `test_ledger.py`: a notes fixture with one finding and one plain note shows in those two rows; a line for an unknown instance exits 1 naming it. | Sonnet 5.5 · medium | no |
| PRF-04.5 | The head gains unproved problems by blocker, largest first, each with its owner, and the number of findings. | `python3 -I Scripts/miplib/ledger.py > MIPLIB2017-PROOF-LEDGER.md`: from the first sweep alone the blocker counts sum to 802 (853 − 51), and the head says `findings: 0`. | Sonnet 5.5 · medium | Sonnet 5.5 · medium, the whole group |

#### STB — numerical stability

##### STB-01 — Ray check for unbounded claims
*Files:* `Sources/ZTronLPCore/Model/RayCheck.swift` (new), `Tests/ZTronLPCoreTests/RayCheckTests.swift` (new), `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, `Tests/ZTronLPSimplexTests/UnboundedClaimTests.swift` (new). · *Design:* §4.1 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| STB-01.1 | `CompiledLP.rayCheck(_:tolerance:) -> Double?` (§4.1), part 1: scale r to `‖r‖∞ = 1` (zero or non-finite: return `.infinity`); the column tests on r; the objective test `cᵀr < −τ·max(1, Σ abs(c_j·r_j))`. Returns the worst excess, or `nil`. | `aRayAlongAnImprovingColumnHolds`: for min −x, x ≥ 0, r = (1) gives `nil`, r = (−1) gives an excess of 1, and for cost 0 the result is not `nil`. Filter: `RayCheckTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-01.2 | Second half: one pass over the matrix for `A·r` and `s_i = max(1, Σ_j abs(a_ij·r_j))`; `(A·r)_i ≥ −τ·s_i` where `rl_i` is finite, `(A·r)_i ≤ τ·s_i` where `ru_i` is finite. | `rowsBoundTheRay`: min −x − y with `x − y ≤ 1`, x, y ≥ 0: r = (1,1) gives `nil`, r = (1,0) an excess of 1; with the row an equality only multiples of (1,1) pass. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-01.3 | `SimplexEngine.given: CompiledLP?`, the problem before scaling, set in `makeEngine` and `solveReduced`. `unboundedIsVerified(_:) -> Bool`: `rayCheck` of `outcome.primalRay` on `given`, else on `lp`. Hook `faults.rejectedRays`. | `aTrueRayIsVerified`: 20 generated unbounded LPs: the outcome's ray passes; with `faults.rejectedRays = 1` the first check answers false. Filter: `UnboundedClaimTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-01.4 | In `SimplexEngine.run`, an `.unbounded` outcome that fails the check is retried once from the same basis: `refactorize()`, pivot tolerance × 10, same method. A second failure is `.numericalFailure("an unbounded ray could not be verified")`. | `anUnverifiedRayIsRetriedOnce`: with `rejectedRays = 1` the 20 LPs still end `.unbounded`; with `rejectedRays = 2` they end with that numerical failure and no ray. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-01.5 | Caller tests: `Simplex(.dual)` and `Simplex(.primal)` on the unbounded family return rays that pass `rayCheck` on the problem as given, presolve on and off; a node LP ending in the new failure is `.limit` in `nodeResult`. | `publicUnboundedAnswersCarryACheckedRay` passes for both methods; `swift test --filter ZTronLPSimplexTests` and `swift test --filter ZTronLPBranchAndBoundTests` pass. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### STB-02 — The unscaled re-solve may only improve
*Files:* `Sources/ZTronLPSimplex/Simplex.swift` (`solveReduced`, the block that follows `unscaledWarning`), `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift` (new). · *Design:* §4.2 · *Needs:* STB-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| STB-02.1 | `package static func resolved(first:second:secondViolation:certified:) -> (outcome: SimplexOutcome, warning: String?)`: the table of §4.2 as a pure function; the outcome returned carries the summed iteration counts of both runs. | `theTableOfOutcomes`: hand-made outcomes for each row of §4.2 (clean optimal; optimal with a violation; limit; numerical failure; certified and uncertified infeasible and unbounded) give the outcome and warning the table names. | Fable 5.2 · high | no |
| STB-02.2 | Move the second run out of `solveReduced` into `package func secondRun(first:on:context:sink:gate:faults:) async throws -> SimplexOutcome`, behaviour unchanged; `faults` is applied to the second engine before it runs. | `theSecondRunIsStillReached`: `mixedRowLP` (of `ScalingOptimalityTests`) warns "without scaling" and reaches its optimum to 1e-9, both methods; `ScalingOptimalityTests` passes unchanged. | Fable 5.2 · high | no |
| STB-02.3 | Inside `secondRun`, measure the second outcome with `unscaledViolation`, set `certified` from `farkasCheck` (infeasible) or `rayCheck` (unbounded, STB-01), and return `resolved(…)`; append its warning. | `aFailedSecondRunKeepsTheFirstAnswer`: with `faults.failingResidualChecks = 3` on `mixedRowLP` the answer is `.optimal`, its objective the optimum to 1e-6, with a warning that names the violation left. | Fable 5.2 · high | no |
| STB-02.4 | Test the public path and the bookkeeping: counters are the sums of both runs; warnings keep their order (first run's, then the second's); nothing changes when the second run ends clean. | `countersAndWarningsSurviveTheChoice` passes; `swift test --filter ZTronLPSimplexTests` passes. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### STB-03 — Checked dual bounds
*Files:* `Sources/ZTronLPCore/Model/DualBound.swift` (new), `Tests/ZTronLPCoreTests/DualBoundTests.swift` (new), `Sources/ZTronLPSimplex/SimplexEngine.swift` (`makeOutcome`), `Sources/ZTronLPInteriorPoint/InteriorPoint.swift`, `Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift`, `Sources/ZTronLPBranchAndBound/SearchTree.swift`. · *Design:* §4.4 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| STB-03.1 | `CompiledLP.dualBound(y:tolerance:) -> (bound: Double, droppedMultipliers: Double)?` (§4.4, minimization form): d = c − Aᵀy, the row and column terms, plus c0, by Neumaier summation. In this step a needed infinite bound returns `nil`. | `weakDualityHolds`: 50 constructed LPs with finite bounds: for 20 random y the bound is at most the optimum + 1e-9·(1 + abs(optimum)); at the optimal y it equals the optimum to 1e-9. Filter: `DualBoundTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-03.2 | Infinite bounds: a multiplier of magnitude at most `tolerance·max(1, abs(c_j))` (rows: `·max(1, abs(y_i))`) is dropped and its magnitude added to `droppedMultipliers`; a larger one returns `nil`. | `anInfiniteBoundNeedsAZeroMultiplier`: a free column with d = 1e-12 gives a bound and `droppedMultipliers == 1e-12`; d = 1e-3 gives `nil`; a `≥` row with y < −1e-3 gives `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-03.3 | `SimplexEngine.makeOutcome`: `dualBound = lp.dualBound(y:tolerance:)?.bound` with the true costs and bounds, whatever perturbation or artificial bounds are in place; the test `dualFeasible && !costsPerturbed && !artificialBounds` goes. | `aStoppedDualRunReportsACheckedBound` (`ZTronLPSimplexTests`): 30 generated LPs stopped at 5, 20 and 50 iterations: every non-nil `dualBound` is at most the optimum + 1e-7·(1 + abs(optimum)). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-03.4 | Interior point: where a run stops or answers through a stopped crossover, `bound` is the checked bound of the duals it holds (the crossover's y, else the interior iterate's), not the simplex's objective. | `aStoppedInteriorPointBoundIsValid` (`Tests/ZTronLPInteriorPointTests/CheckedBoundTests.swift`, new): 20 LPs at `maxIterations` 3, 6, 10: `bound` is `nil` or at most the optimum + 1e-7·(1 + abs(optimum)). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-03.5 | Branch and bound: an optimal node's bound is `min(objective, dualBound)`; with no checked bound the node keeps its parent's bound. The root bound follows the same rule. `nodeResult` carries the checked bound to `TreeSearch`. | `boundEventsNeverPassTheOptimum` (`Tests/ZTronLPBranchAndBoundTests/CheckedNodeBoundTests.swift`, new): on 50 `randomMILP` instances every `.boundImproved` value is at most the final optimum + 1e-6; `BranchAndBoundTests` passes. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-03.6 | `SearchTree`: `func acceptedBound(_ bound: Double, incumbent: Double) -> Double?`: a bound above the incumbent's objective by more than the gap's slack is not used; one warning names both numbers. Call it where the proven bound is raised. | `aBoundAboveTheIncumbentIsRefused`: bound 10.5 against incumbent 10 with the default gap returns `nil` and adds one warning; bound 9.9 is returned. `swift test --filter ZTronLPBranchAndBoundTests` passes. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### STB-04 — Absolute violations and refinement to the rounding floor
*Files:* `Sources/ZTronLPCore/Solve/Analysis.swift`, `Sources/ZTronLPCore/Model/Violation.swift` (new), `Sources/ZTronLPNumerics/DoubleDouble.swift` (new), `Sources/ZTronLPSimplex/Simplex.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift` (`refine`), `Tests/ZTronLPCoreTests/ViolationTests.swift` (new), `Tests/ZTronLPSimplexTests/RefinementTests.swift`. · *Design:* §4.3 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| STB-04.1 | `struct Violation: Sendable, Hashable` (`bounds`, `rows`, `reportThreshold = 1e-6`). `SolveRecord.violation: Violation?`, last init parameter, default `nil`. `SolutionAnalysis.violation` defaults to `nil`; `AnalysisDecorator` forwards it. | `theRecordCarriesAViolation`: default `nil`; a value set on a record is read back through a decorator. Existing call sites compile unchanged. Filter: `ViolationTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-04.2 | `Simplex`: where the public record is built (`postsolved`), set `violation` from `original.maxViolation(at: x)` whenever a point is returned. | `simplexAnswersCarryTheirViolation` (`ZTronLPSimplexTests`): on 10 constructed LPs `violation` is not `nil` and `rows ≤ 1e-7`; an infeasible LP has `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-04.3 | The same in `InteriorPoint`, `BranchAndBound` (the incumbent on the original problem) and `CPSAT`. | `everyEngineReportsItsViolation` (`Tests/ZTronLPOptimizerTests/ViolationRecordTests.swift`, new): the four strategies' answers on a small feasible model all have a non-nil `violation`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-04.4 | `CompiledLP.roundingFloors(at:) -> [Double]`: per row `4·ulp(Σ_j abs(a_ij·x_j))`. In `Simplex`, a point inside the relative rule whose absolute row violation exceeds 1e-6 adds one warning: the row's name, the violation, the row's floor. | `aLargeTermRowEarnsTheWarning`: a row with terms of 1e12 and a violation of 1e-3 gives a warning containing the row name and "rounding floor"; a well-scaled LP gives none. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-04.5 | `DoubleDouble.swift`: `twoSum(_:_:) -> (sum, error)`, `twoProduct(_:_:) -> (product, error)` with `error = (-p).addingProduct(a, b)`, and `struct CompensatedSum` with `add(_:)`, `addProduct(_:_:)` and `value`. | `errorFreeSums` (`Tests/ZTronLPNumericsTests/DoubleDoubleTests.swift`, new): 1e16 + 1 − 1e16 is exactly 1; (1e8, 1, −1e8)·(1e8, 1, 1e8) is exactly 1, where a plain loop gives 0. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-04.6 | `SimplexEngine.residualCorrection() -> Double`: r = B·x_B + N·x_N in the logical form `[A −I]`, per row with `CompensatedSum`; solve `B·δ = −r` with `factor.ftran`; `x_B ← x_B + δ`; return `‖r‖∞` as it was before the correction. | `oneCorrectionReducesTheResidual`: on the Hilbert family (orders 6 to 10) solved with `faults.skipRefinement`, one call lowers `‖r‖∞` by a factor of 4 or more, or it was already under `4·ulp` of the row's terms. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-04.7 | In `refine`: constant `residualRefinementPasses = 3`; call `residualCorrection` while `‖r‖∞` falls by a factor of at least 4, at most 3 times, before the answer is measured; skipped under `faults.skipRefinement`. | `theResidualIsRefinedToTheFloor`: on the Hilbert family `violation.rows ≤ max(1e-6, the largest rounding floor)` and never above the value under `skipRefinement`; `RefinementTests` passes. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-04.8 | Interior point: the vertex its crossover returns goes through the same correction (call the engine's pass if the crossover path leaves it out) before `InteriorPoint+AnswerCheck` measures it. | `theCrossoverVertexIsRefined` (`ZTronLPInteriorPointTests`): `InteriorPoint()` on the Hilbert family has `violation.rows ≤ max(1e-6, the largest rounding floor)`; `InteriorIllConditionedTests` passes. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### STB-05 — Dual phase 1 by the boxed subproblem
*Files:* `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift` (`runDualFromAnyStart`), `Sources/ZTronLPSimplex/SimplexEngine.swift` (fault hooks), `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift` (new). · *Design:* §4.5 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| STB-05.1 | `phase1FreeBox = 1000`; `installPhaseOneBounds()`: working bounds of every column and logical by the table of §4.5; a nonbasic is `.fixed` on a [0, 0] box, else `.atLower` if `d ≥ 0`, else `.atUpper`; `placeNonbasic`; flag `phaseOneBounds`. | `phaseOneBoxesFollowTheTable`: an LP with one free, one lower-only, one upper-only, one boxed and one fixed column gets the five boxes of the table, and `restoreDualFeasibilityByFlipping().remaining == 0`. Filter: `DualPhaseOneTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-05.2 | `removePhaseOneBounds()`: true bounds back; a nonbasic that sat at 0 takes its true bound's status (lower-only `.atLower`, upper-only `.atUpper`, boxed by the sign of d, free `.free`), others `nonbasicStatus(_:preferred:)`; recompute x_B. | `removingRestoresTheTrueBounds`: after install and remove every working bound equals the true one for the five kinds, and nonbasics that sat at 0 have the status named. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-05.3 | `runDualPhaseOne(iterationLimit:gate:) -> PhaseOneResult` (`.dualFeasible`, `.dualInfeasible`, `.iterationLimit`): install, `runDual` with no perturbation or cutoff, remove, recompute duals; `.dualFeasible` if flips leave no infeasibility. | `aFiniteLPGetsADualFeasibleBasis`: 20 generated LPs with free and one-sided columns, a dual-infeasible slack basis and a finite optimum end `.dualFeasible`, with `phase1Iterations > 0` and no value above 1,000 in magnitude during the run. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-05.4 | The `.dualInfeasible` result on a primal-unbounded LP; nothing is wired yet. | `anUnboundedLPIsDualInfeasible`: for min −x with `x − y ≤ 1`, x, y ≥ 0, `runDualPhaseOne` returns `.dualInfeasible` and the working bounds are the true ones again. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-05.5 | In `runDualFromAnyStart`, where `installArtificialBounds()` is called today: call `runDualPhaseOne`; `.dualFeasible` goes on with `runDual`, `.dualInfeasible` hands the basis to the primal method. Package counter `artificialBoundInstalls`. | `phaseOneReplacesTheBigBoxes`: on the family of STB-05.3 `Simplex(.dual)` reaches each optimum to 1e-9 with `artificialBoundInstalls == 0`; the LP of STB-05.4 answers `.unbounded`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-05.6 | Fallback: `.iterationLimit` installs the ±1e6 boxes as today, with the warning "dual phase 1 hit its iteration limit; continuing with artificial bounds". Fault hook `SimplexFaultInjection.phaseOneIterationLimit: Int?`. | `theFallbackStillSolves`: with `phaseOneIterationLimit = 0` the family reaches its optima, each run carries the warning, and `artificialBoundInstalls == 1`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| STB-05.7 | Corpus check, no code unless something fails: the netlib set with the dual method, the bases of branch and bound (an `.incremental` start never enters phase 1). | `swift test -c release --filter NetlibSimplexTests`, `swift test --filter ZTronLPSimplexTests` and `swift test --filter ZTronLPBranchAndBoundTests` pass. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### STB-06 — Cost perturbation from the start; clean-up without a fixed cap
*Files:* `Sources/ZTronLPSimplex/Simplex.swift` (`Perturbation`), `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, `Sources/ZTronLPSimplex/SimplexEngine.swift` (`SimplexFaultInjection`), `Tests/ZTronLPSimplexTests/StartPerturbationTests.swift` (new). · *Design:* §4.6 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| STB-06.1 | `Simplex.Perturbation.automatic`, documented as in §4.6, and `SimplexEngine.startPerturbationShare = 0.30`. Every switch over the enum treats the new case as `.onStall`; the default of `Simplex.init` does not change in this step. | The package builds with warnings as errors; `swift test --filter SimplexTests` passes. | Fable 5.2 · high | no |
| STB-06.2 | `zeroReducedCostShare()`: the share of nonbasic columns with `abs(d_j) ≤ tol.dualFeasibility`. In `runDual` after the first duals and flips, under `.automatic`: above 0.30, costs neither perturbed nor suppressed, call `perturbCosts()`. | `aDegenerateStartIsPerturbedAtOnce`: an assignment LP with equal costs has the package counter `startPerturbations == 1` before its first pivot; an LP with random costs has 0. Filter: `StartPerturbationTests`. | Fable 5.2 · high | no |
| STB-06.3 | A run that starts from `.incremental(parent:changes:)` does not perturb at the start: it follows `.onStall`. | `nodeStartsAreNotPerturbed`: the assignment LP re-solved from its own optimal basis with one bound change has `startPerturbations == 0`. | Fable 5.2 · high | no |
| STB-06.4 | `SimplexFaultInjection.cleanupIterationLimit: Int? = nil`. In `drive`, with `nil` both clean-ups run to the run's own iteration limit and gate and warn once past `max(500, m / 10)` iterations; with a value the old failure and message stay. | `aLongCleanUpIsNotAFailure`: an LP whose clean-up needs more than 20 iterations ends `.optimal` with the limit `nil` and fails with the old message at 20; the existing tests that set the limit pass. | Fable 5.2 · high | no |
| STB-06.5 | The default of `Simplex.init(perturbation:)` becomes `.automatic`. | `swift test --filter ZTronLPSimplexTests`, `swift test --filter ZTronLPBranchAndBoundTests` and `swift test -c release --filter NetlibSimplexTests` pass (same optima). | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### STB-07 — Bound shifting in the primal method
*Files:* `Sources/ZTronLPSimplex/SimplexEngine+Primal.swift` (the `phaseReturns` block), `Sources/ZTronLPSimplex/SimplexEngine.swift` (constants, fault hook), `Tests/ZTronLPSimplexTests/BoundShiftTests.swift` (new). · *Design:* §4.7 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| STB-07.1 | `shiftLimitFactor = 100`, `phaseReturnLimit = 100`. `shiftBoundsToValues() -> (shifted: Int, unabsorbed: Double)`: an excess up to `100·tol.primalFeasibility·max(1, abs(bound))` moves the working bound to the value; sets `boundsPerturbed`. | `smallExcessesAreAbsorbed`: with x set by hand, an excess of 5e-6 on a bound of 1 moves the bound and returns `unabsorbed == 0`; an excess of 1e-3 moves nothing and is returned. Filter: `BoundShiftTests`. | Fable 5.2 · high | no |
| STB-07.2 | Fault hook `SimplexFaultInjection.phaseTwoDrift: (every: Int, amount: Double)?`: in primal phase 2, every that-many iterations one basic variable at a bound is pushed past it by the amount. | `theDriftHookMovesABasicVariable`: with `(every: 5, amount: 5e-6)` a run records at least one injected excess in a package counter and, before STB-07.3, still ends (by returning to phase 1). | Fable 5.2 · high | no |
| STB-07.3 | In the block `phase == 2 && infeasibility.max > 0`: call `shiftBoundsToValues()`; with nothing unabsorbed stay in phase 2 and count no return; otherwise return to phase 1 as today, the limit being `phaseReturnLimit`, not 25. | `smallDriftStaysInPhaseTwo`: under `(every: 5, amount: 5e-6)` 20 generated LPs end `.optimal` at their optima to 1e-6 with zero returns to phase 1. | Fable 5.2 · high | no |
| STB-07.4 | The end of the run: shifted bounds are removed like any bound perturbation (`removeBoundPerturbation`, then the dual clean-up); nothing new, only the test. | `shiftsAreRemovedAtTheEnd`: after the runs of STB-07.3 every working bound equals the true bound and `Simplex.unscaledViolation` is `nil`. | Fable 5.2 · high | no |
| STB-07.5 | Large drift keeps today's path and message. | `largeDriftStillFails`: with `(every: 1, amount: 1e-3)` the run ends `numericalFailure("primal feasibility could not be maintained")` after 100 returns; `swift test --filter ZTronLPSimplexTests` passes. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### STB-08 — Stability corpus tests
*Files:* `Tests/ZTronLPIntegrationTests/MIPLIB2017Corpus.swift` (new), `Tests/ZTronLPIntegrationTests/MIPLIB2017StabilityTests.swift` (new). · *Design:* §10 · *Needs:* STB-02, STB-03, STB-04, BEN-01
*Note:* release builds only (`#if !DEBUG`); every test is disabled when `.corpora/miplib2017/collection.zip` is absent.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| STB-08.1 | `MIPLIB2017Corpus.instance(_:) throws -> CompiledLP?`: `nil` without the zip (found from `#filePath`); else `unzip -p` of the member with basename `<name>.mps.gz`, `gunzip`, into a new temp directory, read by `MPSFormat.read(contentsOf:)`. | `theHelperReadsGt2`: 29 rows × 188 columns. `swift test -c release --filter MIPLIB2017StabilityTests`. | Sonnet 5.5 · medium | no |
| STB-08.2 | Two dual-simplex tests with a 120 s limit: `supportcase35` and `ab67-40-100`. | `supportcase35IsBounded`: `.optimal`, objective −76,800 to 1e-6 relative. `ab67IsNotANumericalFailure`: the status is not `.numericalFailure`. | Sonnet 5.5 · medium | no |
| STB-08.3 | Violation tests, 60 s each: `neos-585467` with `Simplex(.dual)`; `bley_xs1`, `neos-3135526-osun` and `neos-3421095-cinca` with `InteriorPoint()`. | `acceptedPointsAreAtTheFloor`: each returned point has `violation.rows ≤ max(1e-6, its row's rounding floor)`, or the record carries the warning of §4.3 naming that row. | Sonnet 5.5 · medium | no |
| STB-08.4 | `shiftreg5-1` with `InteriorPoint()` and `timeLimit = 60`. | `aStoppedRunClaimsNoBoundAboveTheOptimum`: `bound` is `nil` or at most 520.2562364680399 + 1e-6. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### G6 — Gate: stability
*Steps:* G6.1 to G6.3, with their agents and reviews, in §12.3 · *Needs:* STB-05, STB-06, STB-07, STB-08, G0, DEF-14

#### LU — sparse LU

##### LU-01 — Active matrix from a basis
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift` (new), `Tests/ZTronLPNumericsTests/SparseLUTests.swift` (new). · *Design:* §5.2 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-01.1 | Create the file: `struct SparseLU: Sendable` (stored `m: Int` for now) and internal `struct Workspace` with `struct Entry { var position: Int32; var value: Double }`, `rows: [[Entry]]`, `positionRows: [[Int32]]`, `m`, `init(m:)`. | `aFreshWorkspaceIsEmpty`: `Workspace(m: 4)` has 4 empty rows and 4 empty position lists. Filter `SparseLUTests`. | Fable 5.2 · high | no |
| LU-01.2 | `Workspace.init(basic: [Int32], lp: CompiledLP)`: for each position p whose column `basic[p]` is structural, append `Entry(p, value)` to `rows[i]` and `i` to `positionRows[p]` for every entry of that column of `lp.a`. | `structuralColumnsFillTheWorkspace`: for an all-structural basis of `matrixLP` the rows reproduce `basisMatrix` entry for entry. | Fable 5.2 · high | no |
| LU-01.3 | Logical columns: column `n + i` in position p is the single entry (row i, position p, value −1). | `logicalColumnsAreMinusUnit`: the all-logical basis gives m rows of one entry −1; every basis of `mixedBasis` on `matrixLP` reproduces `basisMatrix` entry for entry. | Fable 5.2 · high | no |
| LU-01.4 | `rowCount: [Int]`, `colCount: [Int]` (active entries per row and per position) and `largest: Double` (largest magnitude of B), filled by the initializer. | `countsMatchTheBasisMatrix`: on the `mixedBasis` cases the counts equal the nonzeros per row and column of `basisMatrix` and `largest` its largest magnitude. | Fable 5.2 · high | no |
| LU-01.5 | `Workspace.denseMatrix() -> [[Double]]` (rows by positions, used by later tests) and the case m = 0. | `anEmptyBasisBuildsAnEmptyWorkspace` (m = 0: no rows, `largest == 0`) and `denseMatrixEqualsBasisMatrix` (exact, on the `mixedBasis` cases). | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### LU-02 — Singleton pivots
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Tests/ZTronLPNumericsTests/SparseLUTests.swift`. · *Design:* §5.2 · *Needs:* LU-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-02.1 | Add to `Workspace`: `struct Pivot { row, position: Int32; value: Double }`, `pivots`, `rowActive`, `positionActive` (all true), `struct Eta { pivotRow: Int32; rows: [Int32]; multipliers: [Double] }`, `lEtas: [Eta]`, `uRows: [[Entry]]`. | `aFreshWorkspaceHasEverythingActive`: every flag true and no pivot, on a `mixedBasis` case. | Fable 5.2 · high | no |
| LU-02.2 | `positionQueue`, `rowQueue: [Int32]` and `seedSingletonQueues()`: every active position with `colCount == 1` and every active row with `rowCount == 1`, ascending. | `theQueuesHoldExactlyTheSingletons` on a hand-built 4 × 4 lower-triangular pattern; the expected lists are written in the test. | Fable 5.2 · high | no |
| LU-02.3 | `pivotPositionSingleton(_ p:)`: its one active row i goes to `uRows` as it stands; record the pivot and an empty eta; deactivate i and p; decrement `colCount` along row i and queue positions that reach 1. | `anUpperTriangularMatrixPivotsByPositions`: 4 × 4 upper triangular, 4 pivots, each U row equals the matrix row over the positions still active. | Fable 5.2 · high | no |
| LU-02.4 | `pivotRowSingleton(_ i:)`: its one active entry (p, v) is the pivot; the eta gets `a_kp / v` for every other active row k with an entry in p; those rows lose the entry and rows reaching count 1 are queued; the U row is the pivot alone. | `aLowerTriangularMatrixPivotsByRows`: 4 × 4 lower triangular, 4 pivots, each eta holds the column below the pivot divided by it. | Fable 5.2 · high | no |
| LU-02.5 | `runSingletons() -> Int`: drain both queues (positions first, lower index first, stale entries skipped) until both are empty; return the pivots taken. | `aPermutedTriangularMatrixIsAllSingletons`: order 200, 200 pivots, nonzeros of etas and U rows equal those of B (fill ratio 1); `theAllLogicalBasisTakesMPivots`. | Fable 5.2 · high | no |
| LU-02.6 | Test only: a triangular matrix bordering a 3 × 3 dense block; fix what it finds in steps 3 to 5. | `aDenseBlockStopsTheSingletonPhase`: `runSingletons()` returns m − 3; exactly 3 rows and 3 positions stay active, each with count 3. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### LU-03 — Pivot search with a threshold
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Tests/ZTronLPNumericsTests/SparseLUTests.swift`. · *Design:* §5.2 · *Needs:* LU-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-03.1 | `Workspace.sparsestPositions(limit: 4) -> [Int32]`: the active positions with the fewest active entries, ties to the lower index, in one scan. | `theFourSparsestPositionsAreFound` on a 6 × 6 pattern with column counts 1 to 6 and one tie. | Fable 5.2 · high | no |
| LU-03.2 | `Workspace.columnMax(_ p:) -> Double`: largest magnitude among the active entries of position p, skipping lazily dropped ones; `entry(row:position:) -> Double?`. | `columnMaxIgnoresInactiveRowsAndDroppedEntries` on a 4 × 4 example after one row is deactivated. | Fable 5.2 · high | no |
| LU-03.3 | `choosePivot(pivotThreshold: Double = 0.1, singularityTolerance: Double) -> (row: Int32, position: Int32)?`: over the four positions, entries with magnitude ≥ u·`columnMax`; the smallest `(rowCount − 1)·(colCount − 1)` wins. | `theSmallestMarkowitzCountWins` (4 × 4); `anEntryBelowATenthOfItsColumnIsNeverChosen` (6 × 6, the sparsest candidate is 0.09 of its column's largest). | Fable 5.2 · high | no |
| LU-03.4 | The tie rules of §5.2: equal Markowitz counts go to the larger magnitude, then to the lower row. | `tiesGoToTheLargerMagnitudeThenTheLowerRow`: two 6 × 6 patterns, one per rule. | Fable 5.2 · high | no |
| LU-03.5 | A position whose `columnMax` is below `singularityTolerance·largest` is not a candidate; return `nil` when none is left. | `noUsablePositionGivesNil`; `theChoiceDoesNotDependOnInsertionOrder`: 20 shuffles of the entries of the 6 × 6 patterns give the same pivot. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### LU-04 — Elimination and fill
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Tests/ZTronLPNumericsTests/SparseLUTests.swift`. · *Design:* §5.2 · *Needs:* LU-02, LU-03

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-04.1 | Scatter arrays in `Workspace`: `scatter: [Double]`, `scatterMark: [Bool]` by position; `loadPivotRow(_ i:)`; `clearPivotRow()` walking the row, not m. | `theScatterRoundTrips`: load then clear leaves both arrays zero and false, on a `mixedBasis` case. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-04.2 | `eliminate(row:position:)`, first half: record the pivot; push row i to `uRows`; push the eta `a_kj / a_ij` for every other active row k with an entry in j; remove those entries; deactivate i and j; update the counts. | `eliminationOnASingletonRowEqualsTheSingletonPivot`: same pivot, eta and U row as `pivotRowSingleton` on the 4 × 4 lower-triangular case. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-04.3 | Second half: `row k ← row k − multiplier·row i` through the scatter; existing entries change in place; fill-in is appended to row k and to `positionRows`; counts follow. | `oneEliminationLeavesTheSchurComplement`: on a dense 3 × 3 matrix the active 2 × 2 block equals the Schur complement to 1e-14. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-04.4 | An entry whose magnitude falls below `dropTolerance` (1e-14) is removed with its counts; rows and positions that reach count 1 go to the singleton queues. | `aCancelledEntryIsDroppedAndQueuesASingleton`: a 3 × 3 example built so that one update cancels exactly. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-04.5 | `factorize(pivotThreshold:dropTolerance:singularityTolerance:) -> Int`: alternate `runSingletons()` with `choosePivot` and `eliminate` until m pivots or `nil`; `fillRatio` = nonzeros of etas and U rows over nonzeros of B. | `smallMatricesFactorCompletely`: the dense 3 × 3 and the 4 × 4 and 6 × 6 patterns of LU-03 end with m pivots. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-04.6 | Test helper `denseProduct()` (etas and U rows expanded and multiplied) and the random family of the suite. | `theFactorsReconstructTheBasis`: 40 random sparse matrices, m from 4 to 160, densities as in `randomBasesMatchDenseSolve`; product equals B to 1e-10 relative; `fillRatio` ≥ 1 and finite. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### LU-05 — Factors in solve order, `ftran`, `btran`
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Tests/ZTronLPNumericsTests/SparseLUTests.swift`. · *Design:* §5.3 · *Needs:* LU-04

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-05.1 | `init(basic:lp:pivotThreshold:dropTolerance:singularityTolerance:) throws(NumericalError)`, defaults 0.1, 1e-14, 1e-11: keeps the pivots, `etas`, `uRows`, `fillRatio` in pivot order; short of m pivots, an empty `.singular` until LU-06.2. | `theInitializerKeepsMPivots` on the LU-04 matrices: m pivots; rows and positions are each a permutation. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-05.2 | The L part of `ftran` as a private function: for t = 1…m, `y[k] −= l_k·y[i_t]` over eta t (§5.3). | `theLPartInvertsL`: on a 4 × 4 hand example, the dense L times the result gives the right-hand side back to 1e-14. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-05.3 | `ftran(_ rhs: inout [Double])`: the L part, then for t = m…1 `x[j_t] = (y[i_t] − Σ v·x[j]) / u_t` over U row t; a zero pivot value is skipped; the result is indexed by basis position. | `ftranMatchesDenseSolve`: 1e-8 relative against `denseSolve` on the basis matrix, for the matrices of LU-04. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-05.4 | The Uᵀ part of `btran`, private: for t = 1…m, `v_t = c[j_t] / u_t`, `c[j] −= v·v_t` over row t, `w[i_t] = v_t`. | `theUTransposePartInvertsUTranspose` on the 4 × 4 hand example, to 1e-14. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-05.5 | `btran(_ rhs: inout [Double])`: the Uᵀ part, then for t = m…1 `w[i_t] −= Σ l_k·w[k]` over eta t; the result is indexed by row. | `btranMatchesDenseSolveOnTheTranspose`: 1e-8 relative for the matrices of LU-04. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-05.6 | Tests only: the all-logical basis and m = 0, for both solves. | `theAllLogicalBasisSolvesExactly` (each solve returns the negated right-hand side, permuted); `anEmptyBasisSolvesNothing`. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### LU-06 — Singular bases
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Tests/ZTronLPNumericsTests/SparseLUTests.swift`. · *Design:* §5.2 · *Needs:* LU-05

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-06.1 | `Workspace.unpivoted() -> (positions: [Int32], rows: [Int32])`: positions without a pivot and rows still active, each ascending, paired in order. | `aZeroColumnIsReportedWithAnActiveRow`: a 3 × 3 matrix with one zero column gives one position and one row. | Fable 5.2 · high | no |
| LU-06.2 | The initializer throws `.singular(positions:rows:)` with `unpivoted()` when `factorize` ends short of m (replaces the placeholder of LU-05.1). | `aRepeatedColumnIsReportedBySparseLU`: with the case data of `aRepeatedColumnIsReportedAndRepaired`, the reported position is one of the two repeats. | Fable 5.2 · high | no |
| LU-06.3 | Test: replacing the reported positions by the logicals of the reported rows gives a basis that factors. | `aRepeatedColumnIsReportedAndRepairedBySparseLU` passes. | Sonnet 5.5 · high | no |
| LU-06.4 | The same check on the two other singular cases of `BasisFactorizationTests`, run on `SparseLU`. | `linearlyDependentColumnsAreReportedAndRepairedBySparseLU`; `aNearlySingularBasisIsTreatedAsSingularBySparseLU` (1e-11 times the largest entry of B). | Fable 5.2 · high | no |
| LU-06.5 | Test only: no false alarm. | `aWellConditionedBasisNeverThrows`: the 40 matrices of LU-04 and 20 diagonally dominant ones (m = 50) factor without throwing. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### LU-07 — `SparseLUBasis` with product-form updates
*Files:* `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Tests/ZTronLPNumericsTests/BasisFactorizationTests.swift`. · *Design:* §5.4 · *Needs:* LU-06

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-07.1 | `public struct SparseLUBasis: BasisFactorization`: a `SparseLU?`, an `EtaFile`, public `refactorInterval` (100), `pivotThreshold`, `dropTolerance`, `singularityTolerance`; requirements as in `DenseLUBasis`; `needsRefactor` on the interval. | `sparseLUBasisSolvesAfterRefactorAndAfterOneUpdate`: both solves match `denseSolve` to 1e-8 on a `mixedBasis` case. | Fable 5.2 · high | no |
| LU-07.2 | `needsRefactor` also when the eta file's growth exceeds 1e7 or its nonzeros exceed `3·(factor nonzeros) + m`; `SparseLU.factorNonzeros`. `conditionEstimate()` returns `nil`. | `factorNonzerosCountsLAndU` (equals etas plus U rows plus m pivots on a 4 × 4 example); the suite `Basis factorization` passes. | Fable 5.2 · high | no |
| LU-07.3 | `public var fillRatio: Double?`, `nil` before the first `refactor`. | `fillRatioIsReportedAfterRefactor`: `nil`, then a finite value ≥ 1. | Fable 5.2 · high | no |
| LU-07.4 | Add `SparseLUBasis()` to `strategies()` in the test file. | Every parameterized test of the suite `Basis factorization` passes with three strategies. | Fable 5.2 · high | no |
| LU-07.5 | Add `SparseLUBasis` to `etaUpdatesMatchRefactorization`. | That test passes for the three strategies. Filter `BasisFactorizationTests`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### LU-08 — Selection in `Simplex`, corpus tests
*Files:* `Sources/ZTronLPSimplex/Simplex.swift`, `Tests/ZTronLPSimplexTests/NetlibSimplexTests.swift`, `Tests/ZTronLPSimplexTests/SimplexTests.swift`, `Tests/ZTronLPSimplexTests/RefinementTests.swift`. · *Design:* §5.6 · *Needs:* LU-07

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-08.1 | `Simplex.Factorization.sparseLU`; `makeFactorization(rows:)` returns `SparseLUBasis(dropTolerance: tolerances.dropZero)` for it; every switch over the enum gets the case. `.automatic` is not touched. | `sparseLUIsSelectable`: `Simplex(.dual, factorization: .sparseLU)` solves a 3-row LP to its known optimum. Filter `ZTronLPSimplexTests`. | Sonnet 5.5 · medium | no |
| LU-08.2 | A parameterized test over the 13 netlib instances and both methods with `factorization: .sparseLU`. | `netlibWithSparseLU`: every instance reaches its reference optimum with `.primal` and with `.dual`. | Sonnet 5.5 · medium | no |
| LU-08.3 | Add `.sparseLU` to the configurations of `everyConfigurationAgreesOnConstructedOptima` in `SimplexTests.swift`. | That test passes. | Sonnet 5.5 · medium | no |
| LU-08.4 | Add `.sparseLU` to `badlyScaledInstances` in `SimplexTests.swift`. | That test passes. | Sonnet 5.5 · medium | no |
| LU-08.5 | Add `.sparseLU` to `theConditionEstimateDoesNotNeedADenseBasis` in `RefinementTests`. | `RefinementTests` passes. | Sonnet 5.5 · medium | no |
| LU-08.6 | The Hilbert family (`InstanceGenerator.hilbert`) through `Simplex(method, factorization: .sparseLU)`, as §13 asks. | `hilbertInstancesWithSparseLU`: the orders the existing Hilbert test uses agree with dense LU within that test's tolerance. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### LU-09 — Refactorization triggers and growth
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Tests/ZTronLPNumericsTests/BasisFactorizationTests.swift`. · *Design:* §5.5 · *Needs:* LU-07

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-09.1 | `SparseLU.growth`: the largest magnitude of a multiplier recorded by `eliminate` and the singleton pivots. | `growthIsTheLargestMultiplier` on a 2 × 2 matrix with a known multiplier of 50. | Fable 5.2 · high | no |
| LU-09.2 | In `SparseLUBasis.refactor`: a factorization with `growth > 1e10` (`growthRetryLimit`) is redone once with `pivotThreshold` 0.5 and the second one is kept. | `aGrowthOf1e12IsRetriedAtThreshold0_5`: a matrix built for growth 1e12 at u = 0.1 ends with growth under 1e6 and solves to 1e-8. | Fable 5.2 · high | no |
| LU-09.3 | Test of the interval trigger, in the style of `needsRefactorTripsAtTheDocumentedCounts`. | `sparseLUNeedsRefactorAtTheInterval`: false after 99 updates, true after 100. | Sonnet 5.5 · high | no |
| LU-09.4 | Test of the storage trigger. | `sparseLUNeedsRefactorOnUpdateStorage`: true once the eta nonzeros pass `3·(factor nonzeros) + m`, with a short interval ruled out by `refactorInterval: 10_000`. | Sonnet 5.5 · high | no |
| LU-09.5 | Test of the growth trigger. | `sparseLUNeedsRefactorOnUpdateGrowth`: one update whose `abs(α_i / α_r)` reaches 1e8 sets `needsRefactor`. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### LU-10 — Flat storage, unsafe loops
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Sources/ZTronLPBenchmarks/main.swift`. · *Design:* §5.3 · *Needs:* LU-08

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-10.1 | Flat L built at the end of the initializer: `lStart: [Int]`, `lIndex: [Int32]`, `lValue: [Double]` (eta t occupies `lStart[t]..<lStart[t+1]`). The nested arrays stay for now. | `flatLEqualsTheEtas`: entry for entry on the LU-04 matrices. Filter `SparseLUTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-10.2 | Flat U likewise: `uStart`, `uIndex`, `uValue` (row t without its pivot, which is `pivotValue[t]`). | `flatUEqualsTheRows` on the LU-04 matrices. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-10.3 | `ftran` on the flat arrays inside `withUnsafeBufferPointer`, as `EtaFile.applyForward` does. No behaviour change. | `SparseLUTests` passes unchanged. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-10.4 | `btran` likewise; remove the nested `etas` and `uRows` from the stored factors. | `SparseLUTests` and the suite `Basis factorization` pass unchanged. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-10.5 | Benchmark section "factorization kernels": a helper printing refactor milliseconds, fill ratio and microseconds per `ftran` (median of 200) for a basis and a strategy; call it for the final basis of `degen2`, three strategies. | `swift run -c release ZTronLPBenchmarks` prints three "factorization kernels" lines for `degen2`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-10.6 | The same lines for the final basis of the 2,000 × 20,000 transport LP. | The benchmark prints six lines in the section. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### LU-11 — Benchmark lines, automatic rule, dependents
*Files:* `Sources/ZTronLPBenchmarks/main.swift`, `Sources/ZTronLPSimplex/Simplex.swift`, `Sources/ZTronLPOptimizer/Automatic.swift`, `Sources/ZTronLPCPSAT/LPRelaxation.swift`. · *Design:* §5.6 · *Needs:* LU-10, X-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-11.1 | `SparseLUBasis` rows in both transport sections of the benchmark (dual simplex, seconds, iterations, refactorizations). | The benchmark prints the rows beside the dense and sparse-QR rows. | Sonnet 5.5 · medium | no |
| LU-11.2 | A netlib total with `.sparseLU` forced, for both methods, beside the dense totals. | The benchmark prints the two totals. | Sonnet 5.5 · medium | no |
| LU-11.3 | A section "dense against sparse LU by rows": dual seconds for both on `sparseTransport` LPs of 100, 200, 400, 800 and 1,500 rows. Run it; set `Simplex.denseBasisLimit` to the crossover, the numbers in a comment. | The section prints; the constant matches the first size at which sparse LU is not slower. | Sonnet 5.5 · medium | no |
| LU-11.4 | `.automatic` in `makeFactorization(rows:)`: dense LU up to the limit, `SparseLUBasis` above; `SparseQRBasis` only for `.sparseQR`. | `automaticPicksSparseLUAboveTheLimit` in `ZTronLPSimplexTests` checks the type returned at limit and at limit + 1; the target passes. | Sonnet 5.5 · medium | no |
| LU-11.5 | `Automatic.Choice.sparseSimplex` runs `Simplex(.dual, factorization: .sparseLU)`; its comments follow. | `swift test --filter ZTronLPOptimizerTests` passes. | Sonnet 5.5 · medium | no |
| LU-11.6 | The size estimate of CP-SAT's LP worker: `24·nonzeros + 64·m` bytes above the limit, `8·m·m` at or below it. | `swift test --filter ZTronLPCPSATTests` passes, `aBudgetTooSmallForTheEngineRunsWithoutIt` adjusted if its numbers used the old estimate. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### G1 — Gate: sparse LU with product-form updates
*Steps:* G1.1 to G1.3, with their agents and reviews, in §12.3 · *Needs:* LU-09, LU-11, G0

##### LU-17 — Transposed factors and the sparse kernels
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Tests/ZTronLPNumericsTests/SparseLUTests.swift`. · *Design:* §5.8 · *Needs:* LU-10

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-17.1 | `pivotOfRow: [Int32]` (the `etaOfRow` of §5.8) and `pivotOfPosition: [Int32]`, built in the initializer. | `thePivotMapsInvertThePivotOrder`: `pivotOfRow[pivotRow[t]] == t` and the same for positions, on the LU-04 matrices. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-17.2 | L by rows: `lRowStart`, `lRowIndex` (the pivot row `i_t` of the eta holding the entry), `lRowValue`: for row k, every eta entry that sits in row k. | `lByRowsIsTheTransposeOfLByColumns`: expanding both densely gives transposed matrices, exactly. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-17.3 | U by columns: `uColStart`, `uColIndex` (the pivot row `i_s` of the U row holding the entry), `uColValue`: for position j, every U entry in j. `factorNonzeros` unchanged; `factorBytes` = 24 per nonzero plus 40·m. | `uByColumnsIsTheTransposeOfUByRows`, exactly, on the LU-04 matrices. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-17.4 | Sparse kernel of `ftran`: the L part skips eta t when `y[i_t] == 0`; the U part runs t = m…1, sets `x[j_t] = y[i_t] / u_t` and, when nonzero, subtracts `v·x[j_t]` from `y[i_s]` along U column `j_t`. | `theSparseFtranEqualsTheDenseKernel`: 1e-12 relative on the LU-04 matrices for unit and full right-hand sides; 1e-8 against `denseSolve`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-17.5 | Sparse kernel of `btran`: the Uᵀ part skips row t when `v_t == 0`; the Lᵀ part runs t = m…1 and, when `w[i_t]` is nonzero, subtracts `l·w[i_t]` from the targets listed in L row `i_t`. | `theSparseBtranEqualsTheDenseKernel`: same tolerances, on the transpose. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-17.6 | Choice in the `[Double]` solves: count the nonzeros of the right-hand side; above `denseRightHandSide` = 0.30 of m the dense kernel, else the sparse one; `lastKernel` (package) says which ran. | `everyKernelMatchesDenseSolve`: 1e-8 on the LU-04 matrices at 1 nonzero and at 10%, 50%, 100% density; `lastKernel` is sparse for the first two and dense for the others. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### LU-18 — Hyper-sparse kernels and the solve seam
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Tests/ZTronLPNumericsTests/HyperSparseSolveTests.swift` (new). · *Design:* §5.8 · *Needs:* LU-17

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-18.1 | `public enum SolveKind: Sendable { case enteringColumn, pivotRow, dse, flips, other }`; `public struct SolveScratch: Sendable`: `stack`, `order`, `mark`, `density` per kind, `init(rows:)`, `note(_:density:)` = 0.95·old + 0.05·new. | `theDensityAverageFollowsTheFormula`: after noting 1.0 twice for one kind its value is 0.0975 to 1e-12 and the other kinds stay 0. Filter `HyperSparseSolveTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-18.2 | `reachL(from:scratch:)`: depth-first search with the explicit stack over the edges `i_t → k` of L by columns, from the rows in the index list; leaves in `scratch.order` an order in which each eta follows the etas that feed it. | `theReachOfLIsTheNonzeroSetOfTheDenseResult`: unit and 3-nonzero right-hand sides, a permuted triangular matrix of order 200 and 20 random sparse bases. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-18.3 | `reachU(from:scratch:)` for the U part of `ftran`, over the edges from `j_t` to the rows of U column `j_t`. | `theReachOfUIsTheNonzeroSetOfTheDenseResult`, same family. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-18.4 | `reachUTranspose` and `reachLTranspose` for the two parts of `btran`, over U by rows and L by rows. | `theTransposeReachesAreTheNonzeroSetsOfTheDenseResults`, same family. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-18.5 | Hyper-sparse `ftran`: both parts over their reach lists only; the result is an `IndexedVector` whose index list is the reach of the U part as positions, `isSparse` true. | `theHyperSparseFtranEqualsTheDenseKernel`: values to 1e-12 relative, index list equal to the nonzero set, on unit and 3-nonzero right-hand sides. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-18.6 | Hyper-sparse `btran` likewise, the index list in rows. | `theHyperSparseBtranEqualsTheDenseKernel`, same checks. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-18.7 | `BasisFactorization` gains `ftran(_ rhs: inout IndexedVector, scratch: inout SolveScratch, kind: SolveKind)` and `btran` alike; the defaults call the `[Double]` forms and rebuild the index list below `IndexedVector.sparseDensity`. | `theDefaultSeamAgreesWithTheDenseForms` for `DenseLUBasis` and `SparseQRBasis` on a `mixedBasis` case, exactly. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-18.8 | `SparseLUBasis` implements both: hyper-sparse when the right-hand side has at most `hyperSparseDensity` = 0.10 of m nonzeros and `scratch.density[kind]` ≤ `hyperSparseHistory` = 0.05, else LU-17.6's rule; `scratch.note` after each solve. | `theSwitchFollowsDensityAndHistory`; `aSolveAllocatesNothing`: one scratch and one vector over 1,000 solves keep the capacities they had after the first. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### LU-19 — Middle product-form update
*Files:* `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Sources/ZTronLPNumerics/SparseLU.swift`, `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Sources/ZTronLPSimplex/Simplex.swift`, `Tests/ZTronLPNumericsTests/BasisFactorizationTests.swift`, `Tests/ZTronLPSimplexTests/NetlibSimplexTests.swift`. · *Design:* §5.9 · *Needs:* LU-18
*Note:* until SPX-02 the engine copies between its dense `alpha`, `rho` and the two `IndexedVector`s this group adds; SPX-02 removes the copies.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-19.1 | Two requirements on `BasisFactorization`: `mutating func ftranEntering(_ rhs: inout IndexedVector, scratch: inout SolveScratch)` and `btranPivotRow` alike; defaults call `ftran(kind: .enteringColumn)` and `btran(kind: .pivotRow)`. | `theEnteringAndPivotRowSolvesDefaultToThePlainOnes`: equal results for the three strategies on a `mixedBasis` case. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-19.2 | `SparseLUBasis` overrides both and records the intermediate vector: `enteringPartial` (ã_q, after the L part and the middle updates) and `pivotRowPartial` (ẽ_p, after the Uᵀ part and the updates in reverse), both in row space. | `thePartialsAreTheHalfSolves`: with no update, L·ã_q = a_q and Uᵀ·ẽ_p = e_p to 1e-10 on the LU-04 matrices (dense expansions of the factors). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-19.3 | `SparseLUBasis.Update { case productForm, middleProductForm }`, `init(update:…)` defaulting to the first; a flat file of `MiddleUpdate` (sparse w, sparse ẽ, μ); `append`: w = ã_q − u_p (U column p with its pivot, row space), μ = ẽ_pᵀã_q. | `muEqualsThePivotElement`: for 50 random (basis, entering column, leaving position) triples μ equals `alpha[p]` of the full `ftran` to 1e-10 relative. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-19.4 | `ftran` in the middle form: after the L part, for each update in order `x ← x − w·(ẽᵀx)/μ`, then the U part; the index list of an `IndexedVector` gains the indices of w that became nonzero. | `ftranAfterOneMiddleUpdateMatchesTheUpdatedBasis`: 1e-8 against `denseSolve` on the basis with its column replaced, 30 random cases. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-19.5 | `btran` in the middle form: after the Uᵀ part, for each update in reverse `x ← x − ẽ·(wᵀx)/μ`, then the Lᵀ part. | `btranAfterOneMiddleUpdateMatchesTheUpdatedBasis`: 1e-8 on the transpose, the same 30 cases. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-19.6 | `update(alpha:leaving:)` in the middle form appends from the recorded partials; it throws `NumericalError.unstableUpdate` (add the case if missing) when `abs(μ) < 1e-9·max abs(w)` or μ differs from `alpha[r]` by more than 1e-6 relative. | `aZeroOrNonFinitePivotIsRefused` covers the kind; `aMiddleUpdateThatDisagreesWithThePivotIsRefused` (μ perturbed by 1e-4 relative throws). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-19.7 | `needsRefactor` in the middle form: the interval, growth above 1e7, stored nonzeros of w and ẽ above `3·(factor nonzeros) + m`. Add the kind to `etaUpdatesMatchRefactorization`. | `etaUpdatesMatchRefactorization` passes for `.middleProductForm` (140 and 260 successive pivots). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-19.8 | `SimplexEngine` gains `alphaVector`, `rhoVector: IndexedVector` and `solveScratch`; `ftranColumn` calls `ftranEntering` and `computePivotRow` calls `btranPivotRow`, copying to and from the dense `alpha` and `rho`. | `ZTronLPSimplexTests` passes; `theEngineRecordsBothPartials`: after one dual iteration on `.sparseLU` the factorization holds ã_q and ẽ_p for that pivot. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-19.9 | `Simplex` gains `package var sparseLUUpdate: SparseLUBasis.Update = .productForm`, which `makeFactorization(rows:)` passes to `SparseLUBasis(update:)`. | `netlibWithSparseLU` passes for both methods with `sparseLUUpdate = .middleProductForm`. Filter `ZTronLPSimplexTests`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### LU-20 — Count buckets for the pivot search
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Tests/ZTronLPNumericsTests/SparseLUTests.swift`, `Sources/ZTronLPBenchmarks/main.swift`. · *Design:* §5.14 · *Needs:* LU-06
*Note:* works on `Workspace` only (LU-01 to LU-06) and changes no pivot; DEF-07 raises `searchLimit` to 16 on the second rung of §13.7.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-20.1 | `Workspace` gains `positionBucketHead: [Int32]` (index = count, 0…m), `positionNext`, `positionPrevious` (−1 = none) and `buildPositionBuckets()`: every active position linked into the list of its `colCount`. | `everyActivePositionIsInTheBucketOfItsCount` (filter `SparseLUTests`): on the LU-03 patterns and 10 random matrices, walking the lists meets each active position once, in the list of its count. | Fable 5.2 · high | no |
| LU-20.2 | The same for rows: `rowBucketHead`, `rowNext`, `rowPrevious`, `buildRowBuckets()` by `rowCount`; `bucketsAreConsistent() -> Bool` checks both families against the counts and the active flags. | `everyActiveRowIsInTheBucketOfItsCount`, same matrices; `bucketsAreConsistent()` is true after both builds. | Fable 5.2 · high | no |
| LU-20.3 | `movePosition(_:from:to:)`, `moveRow(_:from:to:)`, `unlinkPosition`, `unlinkRow`, each O(1); call them wherever the singleton pivots, `eliminate` and the drop of LU-04.4 change a count or deactivate. | `theBucketsFollowEveryCountChange`: `bucketsAreConsistent()` holds after every pivot of a full factorization of the 40 LU-04 matrices. | Fable 5.2 · high | no |
| LU-20.4 | `sparsestPositionsFromBuckets(limit:) -> [Int32]`: buckets from count 1 upward; a bucket that would pass the limit is walked whole and its lowest indices are taken, so ties go to the lower index as in LU-03.1. | `bothSearchesGiveTheSamePositions`: at every pivot of the 40 LU-04 matrices and of the LU-03 patterns the result equals `sparsestPositions(limit:)`, for limits 4 and 16. | Fable 5.2 · high | no |
| LU-20.5 | Benchmark workload `("lu-nucleus", luNucleus)`: a seeded 10,000 × 10,000 basis with 8,000 singleton pivots around a 2,000 × 2,000 block of 5 entries per column; print refactor milliseconds (median of 5) and the fill ratio. | `swift run -c release ZTronLPBenchmarks lu-nucleus` prints one line "nucleus 2,000" with both numbers (this is the scan's time). | Fable 5.2 · high | no |
| LU-20.6 | `choosePivot` reads `sparsestPositionsFromBuckets(limit: searchLimit)`, `var searchLimit = 4`; the scan `sparsestPositions(limit:)` moves into the test file as a `@testable` extension, the reference of LU-20.4. | `SparseLUTests` passes unchanged; the benchmark line is printed again and both times stand in a comment beside `searchLimit`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### LU-21 — A dense block for a full nucleus
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Tests/ZTronLPNumericsTests/SparseLUDenseBlockTests.swift` (new). · *Design:* §5.14 · *Needs:* LU-19
*Note:* the block is off behind the package flag `SparseLU.denseBlockEnabled`; DEF-07 turns it on as the first rung of §13.7 and charges its 8·k² bytes. Tests set the flag. `bordered(k:)` is a test helper: 200 singleton pivots around a dense k × k block.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-21.1 | `Workspace.shouldFactorDensely() -> Bool`: the active part has k ≥ `denseBlockMinimumOrder` = 64 rows and positions and more than `0.5·k²` active entries (§5.14). | `theTriggerNeedsSizeAndDensity` (filter `SparseLUDenseBlockTests`): false for a full 63 × 63 and a 100 × 100 at 40%; true for a full 64 × 64 and a 100 × 100 at 60%. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-21.2 | `Workspace.gatherActiveBlock() -> (values: [Double], rows: [Int32], positions: [Int32])`: the active part, column-major k × k, with its row and position maps ascending. | `theGatheredBlockEqualsTheActiveSubmatrix`: on `bordered(k: 80)` after `runSingletons()` the block equals the planted one entry for entry. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-21.3 | `struct DenseBlock: Sendable` (`lu: DenseLU`, `rows`, `positions`, `firstPivot`). In `factorize`, with the flag on and `shouldFactorDensely()`: gather, factor as `DenseLUBasis.refactor` does, record the k pivots last, stop eliminating. | `aBorderedDenseMatrixFactorsWithABlock`: `denseBlock != nil` and m pivots for k = 64, 150, 300 (debug: 64, 100); `fillRatio` counts k² for the block. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-21.4 | `ftran` with a block, dense and sparse kernels: the sparse etas of L; `lu.solve` on y gathered at the block's rows, scattered to x at its positions; then the U part of the earlier pivots, whose columns reach the block's positions. | `ftranWithABlockMatchesDenseSolve`: 1e-8 relative against `denseSolve` on the bordered family, for unit and full right-hand sides. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-21.5 | `btran` with a block: the Uᵀ part over the earlier pivots, `lu.solve(_:transpose: true)` on the block, then the Lᵀ part. | `btranWithABlockMatchesDenseSolve`: 1e-8 on the transposed systems, same family. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-21.6 | Hyper-sparse kernels (LU-18): the block is one node of the reach that brings in all its positions; the numeric pass calls the block solve once. `SolveScratch` gains `blockReached`. | `theHyperSparseKernelsHandleTheBlock`: for unit right-hand sides inside and outside the block, values equal the dense kernel's to 1e-12 and the index list is the nonzero set. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-21.7 | A singular block: positions `DenseLU` leaves without a usable pivot and as many unpivoted block rows are thrown as `.singular(positions:rows:)`, paired ascending, in the basis's own numbering (§5.2). | `aSingularBlockIsReportedAndRepaired`: a block with two equal columns reports one of them; replacing it by the logical of the reported row gives a basis that factors. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-21.8 | `SparseLUBasis.effectiveUpdate`: `.productForm` stays; any other kind is `.middleProductForm` while `denseBlock != nil`. `update`, `ftran` and `btran` switch on it, so a block never meets a kind that rewrites U. | `etaUpdatesMatchRefactorization` passes on `bordered(k: 100)` for both kinds (140 pivots); `aBlockForcesAProductFormKind` holds for every case of `Update`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### LU-12 — Pivot order and column index for updates
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Tests/ZTronLPNumericsTests/SparseLUTests.swift`. · *Design:* §5.4 · *Needs:* G1
*Note:* under `.forrestTomlin` the U parts of the solves walk the order array with the sparse kernel of LU-17; the hyper-sparse U kernels serve the other two update kinds. LU-16 measures what that costs.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-12.1 | Updatable U, built only for `.forrestTomlin`: `uRowsLive: [[Entry]]` (one growable array per pivot) copied from flat U. | `theLiveRowsEqualFlatU`: entry for entry on the LU-04 matrices. | Fable 5.2 · high | no |
| LU-12.2 | Pivot order `order: [Int32]` (pivot indices, −1 for a tombstone) and `slotOfPivot`; with live rows the U parts of `ftran` and `btran` walk `order` and read `uRowsLive`. | `SparseLUTests` passes with the live structures forced on by a package flag `forceLiveU`. | Fable 5.2 · high | no |
| LU-12.3 | Position → rows index for the live rows: `uColumnRowsLive: [[Int32]]`, dead entries tolerated; `liveRows(withEntryIn:)` filters them against the rows. | `theColumnIndexFindsEveryRowWithAnEntry`: equals a scan of all live rows, after 20 entries are deleted from rows without touching the index. | Fable 5.2 · high | no |
| LU-12.4 | `movePivotToEnd(_ s:)`: tombstone its slot, append it, update `slotOfPivot`; compact `order` when tombstones exceed m. | `movingPivotsToTheEndStillSolvesThePermutedSystem`: random pivots moved without changing values; both solves match `denseSolve` on the correspondingly permuted system to 1e-8. | Fable 5.2 · high | no |
| LU-12.5 | `SparseLUBasis.Update.forrestTomlin`: builds the live structures; its `update` falls back to the product form until LU-14.5 removes that stub. Add the kind to `strategies()`. | `SparseLUTests` and the suite `Basis factorization` pass with four strategies. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### LU-13 — Spike and row elimination
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Tests/ZTronLPNumericsTests/SparseLUTests.swift`. · *Design:* §5.4 · *Needs:* LU-12, LU-19

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-13.1 | `SparseLU.multiplyU(_ alpha: [Double]) -> [Double]`: w = U·α in row space, over the live rows and the order. Used by tests and as the fallback when no partial is recorded. | `multiplyUMatchesTheDenseProduct`: 1e-12 relative on the LU-04 matrices. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-13.2 | The spike is the partial result recorded by `ftranEntering` (§5.9): `SparseLUBasis` hands `enteringPartial` to the step below, or `multiplyU(alpha)` when none is recorded. | `theRecordedPartialIsTheSpike`: equals U·α to 1e-10 relative on 200 random (basis, entering column, leaving position) triples (40 in debug). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-13.3 | `forrestTomlinStep(spike:leaving:)`, steps 1 and 2 of §5.4: ρ = the entries of row s; for each t after s in the order with `ρ[j_t] ≠ 0`: `μ_t = ρ[j_t] / u_t`, `ρ ← ρ − μ_t·(row t)`, record `(i_t, μ_t)`. | `theMultipliersEliminateRowS`: on a 4 × 4 hand example the recorded pairs equal the hand-computed ones to 1e-14. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-13.4 | Step 3: `u_s' = w[i_s] − Σ μ_t·w[i_t]`; return `struct ForrestTomlinStep { spike, multipliers, newPivot }`. | `theNewPivotIsAlphaTimesTheOldPivot`: `newPivot` equals `α[p]·u_s` to 1e-9 relative on the 200 triples (40 in debug). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-13.5 | Test: apply the multipliers to a dense copy of U whose column p is replaced by the spike. | `theRowEtaLeavesRowSWithOneEntry`: row s has one entry above 1e-10 times the largest of U, on the same triples. | Fable 5.2 · high | no |
| LU-13.6 | Test: the step is a pure function of the factors. | `theStepDoesNotModifyTheFactors`: `ftran` and `btran` of a fixed vector are bitwise equal before and after 200 steps. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### LU-14 — Applying the update; row etas in the solves
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Tests/ZTronLPNumericsTests/BasisFactorizationTests.swift`, `Tests/ZTronLPSimplexTests/NetlibSimplexTests.swift`. · *Design:* §5.4 · *Needs:* LU-13
*Note:* when LU-21 is in place, the update path reads `SparseLUBasis.effectiveUpdate`: a factorization that holds a dense block takes the middle product form, not this update (§5.14).

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-14.1 | `RowEtaFile` (flat): for each update the pivot row `i_s` and the pairs `(i_t, μ_t)`; `applyForward` does `y[i_s] −= Σ μ_t·y[i_t]` in order; `applyBackward` is its transpose in reverse. | `rowEtasMatchTheirDenseMatrices`: 1e-14 against explicit dense matrices on 3 hand-built etas. Filter `SparseLUTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-14.2 | Step 4 of §5.4: remove the old entries of column p from the rows before s (found through the column index); insert `w[i_t]` into every other live row t where it is not zero; keep the column index current. | `columnPOfUIsTheSpike`: a dense expansion of U after the change has the spike in column p outside row s and is unchanged elsewhere, 50 random cases. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-14.3 | `applyForrestTomlin(_ step:)`: step 4, then row s becomes the new pivot alone, `movePivotToEnd(s)`, and the row eta is appended (step 5). | `uStaysUpperTriangularInTheNewOrder`: no live entry sits at a position pivoted earlier in `order`, after 30 successive updates. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-14.4 | `ftran` applies the row etas between the L part and the U part. | `ftranAfterForrestTomlinMatchesTheUpdatedBasis`: 1e-8 against `denseSolve` on the updated basis, 30 random cases. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-14.5 | `btran` applies them transposed, in reverse, between the Uᵀ part and the Lᵀ part; `update` of `.forrestTomlin` routes here (the stub of LU-12.5 goes). | `btranAfterForrestTomlinMatchesTheUpdatedBasis`: 1e-8 on the transpose; `etaUpdatesMatchRefactorization` passes for `.forrestTomlin` (140 and 260 successive pivots). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| LU-14.6 | The netlib test of LU-08 with `sparseLUUpdate = .forrestTomlin`. | `netlibWithSparseLU` passes for both methods with the kind. Filter `ZTronLPSimplexTests`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### LU-15 — Stability test, refusal, policy
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Tests/ZTronLPNumericsTests/BasisFactorizationTests.swift`, `Tests/ZTronLPSimplexTests/SimplexTests.swift`. · *Design:* §5.4 · *Needs:* LU-14

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-15.1 | First refusal of §5.4: `update` throws `.unstableUpdate` when `abs(u_s') < 1e-9·max abs(w)`, before anything is changed. | `aTinyNewPivotIsRefused`: a spike built so that `u_s'` is 1e-12 of its largest entry throws, and the solves afterwards equal those before, bitwise. | Fable 5.2 · high | no |
| LU-15.2 | Second refusal: `u_s'` differs from `α[p]·u_s` by more than 1e-6 relative. | `aNewPivotThatDisagreesWithAlphaIsRefused`: a spike perturbed by 1e-4 relative in row `i_s` throws. | Fable 5.2 · high | no |
| LU-15.3 | `needsRefactor` for `.forrestTomlin`: the interval; row-eta nonzeros plus spike nonzeros above `3·(factor nonzeros) + m`; a multiplier with `abs(μ) > 1e7`. | `forrestTomlinNeedsRefactorAtTheDocumentedCounts`: one case per trigger. | Fable 5.2 · high | no |
| LU-15.4 | `aZeroOrNonFinitePivotIsRefused` covers `.forrestTomlin`. | That test passes for every strategy of `strategies()`. | Fable 5.2 · high | no |
| LU-15.5 | Engine test: a problem built so that one pivot of the dual method is refused by the update. | `anUnstableUpdateIsRefactoredAndTheSolveEndsOptimal`: status `.optimal`, the constructed objective to 1e-9, with `sparseLUUpdate = .forrestTomlin`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### LU-16 — Update kinds measured; the default
*Files:* `Sources/ZTronLPBenchmarks/main.swift`, `Sources/ZTronLPNumerics/BasisFactorization.swift`. · *Design:* §5.4 · *Needs:* LU-15, LU-19

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| LU-16.1 | Benchmark rows for the three update kinds on the two transport LPs: dual seconds, iterations, refactorizations. | `swift run -c release ZTronLPBenchmarks` prints six rows under "update kinds". | Sonnet 5.5 · medium | no |
| LU-16.2 | The netlib total, both methods, for the three kinds. | The benchmark prints the three totals under "update kinds". | Sonnet 5.5 · medium | no |
| LU-16.3 | For each kind in turn: make it the default of `SparseLUBasis(update:)`, rebuild the runner, run `python3 -I Scripts/miplib/run-panel.py quick --label update-pf` (then `update-mpf`, `update-ft`), in the background. | Three record files exist; `python3 -I Scripts/miplib/compare.py update-pf update-mpf` and `… update-pf update-ft` print their tables. | Sonnet 5.5 · medium | no |
| LU-16.4 | Set the default to the kind with the lowest dual seconds summed over the two transport LPs, the netlib total and the quick panel; write the nine numbers in a comment beside it. | The default equals the measured winner; `swift test --filter BasisFactorizationTests` passes. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### G2 — Gate: update kinds
*Steps:* G2.1 to G2.3, with their agents and reviews, in §12.3 · *Needs:* LU-16, G7

#### SPX — the simplex loop and node LPs

##### SPX-01 — A dual loop without allocation or sorting
*Files:* `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Primal.swift`, `Tests/ZTronLPSimplexTests/DualLoopTests.swift` (new). · *Design:* §5.10 · *Needs:* STB-05, STB-06
*Note:* the pinned test fixes the perturbation rule and the factorization, so the defaults that G1, G6 and G7 decide cannot move it; STB-05 and STB-06 change pivots on purpose and are done first (see Needs); a mismatch after SPX-01 to SPX-03 is a defect.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SPX-01.1 | Make today's order explicit: `candidates.sort` compares (ratio, column); the Harris pass breaks ties by larger magnitude, then smaller ratio, then lower column. Add `pivotTraceHash: UInt64` (package), folded with (q, p) in `exchange`. | `theTraceHashChangesWithThePivots`: two different LPs give different hashes and one LP solved twice gives the same. Filter `DualLoopTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-01.2 | Capture: a test that drives `makeEngine(for:context:)` and `run` with `perturbation: .onStall` and `factorization: .denseLU` on the 13 netlib instances, for `.dual` and for `.primal`, and compares `pivotTraceHash` with 26 literals pasted from its first run. | `thePivotSequenceOnNetlibIsPinned` passes twice in a row. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-01.3 | Engine-owned buffers: `struct DualCandidate` at file scope, `candidateBuffer`, `flipBuffer` cleared with `removeAll(keepingCapacity: true)`; `rejectedRows` becomes a flag array plus `rejectedList`, cleared by walking the list. | `thePivotSequenceOnNetlibIsPinned` passes; `theCandidateBufferIsReused`: its capacity does not change between iteration 100 and the end on the largest netlib instance. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-01.4 | A binary heap over `candidateBuffer` ordered by (ratio, column): `heapifyCandidates()`, `popMinCandidate() -> DualCandidate`. Not yet used by the loop. | `theHeapPopsInRatioThenColumnOrder`: 1,000 random candidates with repeated ratios come out in the order the sort of SPX-01.1 gives. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-01.5 | The long step pops from the heap while its flip condition holds and more than one candidate remains; the Harris two-pass scans what is left unordered with the tie rule of SPX-01.1. `candidates.sort` goes. | `thePivotSequenceOnNetlibIsPinned` passes; `ZTronLPSimplexTests` passes. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-01.6 | Residual check as §5.10: delete the branch on `iterationsSinceResidualCheck >= 50` in `runDual`; a pivot below 1e-7 sets `residualCheckDue`, served at the top of the next iteration; the check after `refactorize()` stays. | `ZTronLPSimplexTests` and `thePivotSequenceOnNetlibIsPinned` pass; `aSmallPivotStillTriggersTheResidualCheck` counts one check after a 1e-8 pivot. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-01.7 | `SimplexEngine+Primal.swift`: every array created inside the iteration loop of the primal method becomes an engine-owned buffer cleared by count; the same residual-check rule. No pricing or ratio-test change. | `thePivotSequenceOnNetlibIsPinned` passes for `.primal`; `ZTronLPSimplexTests` passes. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### SPX-02 — Loops over nonzeros only
*Files:* `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Primal.swift`, `Tests/ZTronLPSimplexTests/DualLoopTests.swift`. · *Design:* §5.10 · *Needs:* LU-18, SPX-01
*Note:* `alphaVector`, `rhoVector` and `solveScratch` are added by LU-19.8 when that step ran first; SPX-02.1 adds them otherwise.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SPX-02.1 | `computePivotRow` solves into `rhoVector` with `btranPivotRow`; `computeRowProduct` takes its sparse path from `rhoVector.isSparse` and walks the index list instead of scanning m. The array `rho` goes; readers use `rhoVector.values`. | `thePivotSequenceOnNetlibIsPinned` and `ZTronLPSimplexTests` pass. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-02.2 | `ftranColumn` solves into `alphaVector` with `ftranEntering`; the dense array `alpha` is removed and every reader in the engine files uses `alphaVector.values` (mechanical edit, no loop changes yet). | The package builds; `thePivotSequenceOnNetlibIsPinned` and `ZTronLPSimplexTests` pass. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-02.3 | In `runDual`: the primal step `x[head[i]] −= θ·α_i` and the sum `‖ρ‖²` run over the index lists when the vectors are sparse, over m otherwise. | `thePivotSequenceOnNetlibIsPinned` passes. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-02.4 | `tauVector`: a copy of `rhoVector` solved with `ftran(kind: .dse)`. `updateDSEWeights(pivotPosition:alphaR:exactWeight:)`: `w_i ← max(w_i − 2κ_iτ_i + κ_i²·w_r, 1e-4)` only where α_i ≠ 0 when sparse, the vDSP path otherwise. | `theSparseWeightUpdateEqualsTheDenseFormula`: 1e-12 relative on 100 random (α, τ, w) triples at 2% and 60% density; the pinned test passes. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-02.5 | `flipVector`: the flipped columns accumulated sparsely (marks, index list), solved with `ftran(kind: .flips)`; the update of x_B walks its index list. The dense `work` loop over m goes. | `thePivotSequenceOnNetlibIsPinned` passes; `flipsUpdateTheBasicValues`: x_B after a long step equals `computePrimals()` to 1e-9 on a boxed LP. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-02.6 | `SimplexEngine+Primal.swift`: its primal step and its weight updates walk `alphaVector`'s index list when sparse. Pricing is not touched. | `thePivotSequenceOnNetlibIsPinned` passes for `.primal`; `ZTronLPSimplexTests` passes. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### SPX-03 — Infeasibility list for row selection
*Files:* `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `Tests/ZTronLPSimplexTests/DualLoopTests.swift`. · *Design:* §5.10 · *Needs:* SPX-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SPX-03.1 | `infeasibleList: [Int32]`, `infeasibleFlag: [Bool]` and `rebuildInfeasibilityList()`: the basis positions whose violation exceeds `tol.primalFeasibility`, by a full scan; called after every `computePrimals()`. | `theRebuiltListEqualsTheFullScan` on 20 random engine states of a boxed LP. | Fable 5.2 · high | no |
| SPX-03.2 | `noteValueChanged(position:)` adds or removes one position; `runDual` calls it wherever the primal step or the flips changed a value, and at r. Package flag `auditInfeasibilityList`: a full-scan comparison each iteration that traps. | `theListSurvivesAnAuditedSolve`: a 30-row boxed LP solves with the flag on. | Fable 5.2 · high | no |
| SPX-03.3 | Row selection scans the list: same score, ties to the lower position, Bland mode as today; `infeasibilitySum` is summed over the list. Above `infeasibilityListLimit` = 0.25 of m the full scan of today runs. | `thePivotSequenceOnNetlibIsPinned` passes; with the limit forced to 0 the hashes are the same. | Fable 5.2 · high | no |
| SPX-03.4 | Audit on the corpus: `auditInfeasibilityList` on for the three smallest netlib instances in debug and all 13 in release. | `theInfeasibilityListMatchesTheFullScanOnNetlib` passes; `ZTronLPSimplexTests` passes. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### SPX-04 — Node hot start
*Files:* `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Tests/ZTronLPSimplexTests/HotStartTests.swift` (new). · *Design:* §5.11 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SPX-04.1 | `SimplexEngine.holdsBasicSet(of parent: Basis) -> Bool`: `hasFactor`, and `pos[j] >= 0` exactly where `parent.status[j] == .basic`, in one pass over n + m. | `theBasicSetTestIsExact`: true for the basis the engine just returned; false after two statuses are swapped; false on an engine without a factorization. Filter `HotStartTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-04.2 | Package counters `hotStarts`, `coldStarts`, incremented in the `.incremental` case of the start preparation; the path itself is unchanged. | `everyIncrementalStartIsCountedCold`: 5 incremental runs give `coldStarts == 5`, `hotStarts == 0`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-04.3 | Hot path of §5.11: when `holdsBasicSet(of: parent)`, keep `head`, the factorization with its updates and the DSE weights; `resetBoundsToProblem()`; nonbasic statuses from `parent` (`basisHash` kept right); `applyBoundChanges`. | `aChildSolvedHotEqualsTheChildSolvedCold`: 30 random MILP nodes (root, then one bound change on a fractional column): same status, objective to 1e-9, with `.dual`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-04.4 | The same for a `.primal` node engine: the composite phase 1 starts from the kept basis. Check the limit and cutoff paths. | `aChildSolvedHotEqualsTheChildSolvedCold` passes with `.primal`; `L5LimitRetryTests` passes unchanged. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-04.5 | Test of a plunge: 10 successive children, each from the previous outcome's basis. | `aPlungeOfDepth10RefactorsNothingAtNodeStarts`: `hotStarts == 10`, `coldStarts == 0`, refactorizations ≤ 1 + iterations / interval; `ZTronLPBranchAndBoundTests` passes, its determinism tests included. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### SPX-05 — Marks, snapshots and probes on a hot factorization
*Files:* `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift`, `Tests/ZTronLPNumericsTests/BasisFactorizationTests.swift`, `Tests/ZTronLPBranchAndBoundTests/HotProbeTests.swift` (new). · *Design:* §5.11 · *Needs:* SPX-04, LU-19

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SPX-05.1 | `public struct UpdateMark: Sendable, Equatable` (update count, storage length, refactorization generation); `BasisFactorization` gains `func mark() -> UpdateMark?` (default `nil`) and `mutating func rollback(to:) -> Bool` (default `false`). | `marksDefaultToNil` for a stub conforming type; the suite `Basis factorization` passes. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-05.2 | `EtaFile.truncate(toCount:)`; `mark` and `rollback` for the product-form holders (`DenseLUBasis`, `SparseQRBasis`, `SparseLUBasis` in `.productForm`); a `refactor` raises the generation, and a mark of an older generation is refused. | `rollbackRestoresTheSolves`: after k updates, a mark, 5 more updates and a rollback, `ftran` and `btran` are bitwise equal to those at the mark; a mark from before a `refactor` returns `false`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-05.3 | The same for `.middleProductForm` (truncate the middle file); `.forrestTomlin` keeps `nil`. | `rollbackRestoresTheSolves` passes for the middle form; `forrestTomlinHasNoMark`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-05.4 | `SimplexEngine.snapshot() -> EngineSnapshot` (`head`, `pos`, `status`, working bounds, x, d, DSE weights, `basisHash`, the mark) and `restore(_:) -> Bool` (`false` when the mark is `nil` or refused). | `restoreIsByteIdentical`: after 20 dual iterations on a changed bound, every saved array and `ftran` of a fixed vector are bitwise as before. Filter `HotStartTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-05.5 | `simplexProbe`: snapshot, run from `.incremental(parent:changes:)` (hot), restore; when `restore` returns `false` the next start is cold, as today. Package flag `disableHotProbes` for tests. | `probesLeaveTheEngineAsTheyFoundIt` (state bitwise equal after the probes of one node); `strongBranchingPicksTheSameVariableHotAndCold` on 20 small MILPs. Filter `HotProbeTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SPX-05.6 | `Simplex.makeWorker(lp:context:)` builds node workers with `sparseLUUpdate = .middleProductForm` (§5.11); LP solves keep the default. | `nodeWorkersUseTheMiddleProductForm`; the determinism tests (20 identical deterministic runs) and `ZTronLPBranchAndBoundTests` pass. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### SPX-06 — Loop counters and benchmark lines
*Files:* `Sources/ZTronLPSimplex/Simplex.swift`, `Sources/ZTronLPBenchmarks/main.swift`, `Scripts/miplib/Sources/Runner/main.swift`, `Tests/ZTronLPSimplexTests/SimplexTests.swift`. · *Design:* §11.1 · *Needs:* BEN-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SPX-06.1 | `public struct SimplexDiagnostics: Sendable, Hashable`: `iterationsPerSecond`, `hotStarts`, `coldStarts`, per `SolveKind` the solves by kernel and the mean density; `SimplexAnalysis.diagnostics`, a defaulted initializer parameter. | `aSolveReportsItsDiagnostics`: on a netlib instance `iterationsPerSecond` equals iterations over seconds to 1e-9 and the kernel counts add up to the solves made. | Sonnet 5.5 · medium | no |
| SPX-06.2 | Benchmark section "simplex loop": for `degen2` and the two transport LPs, iterations per second, the share of each kernel per solve kind, the mean density per kind. | `swift run -c release ZTronLPBenchmarks` prints the section, three lines per LP. | Sonnet 5.5 · medium | no |
| SPX-06.3 | The panel runner writes `iterationsPerSecond`, `hotStarts`, `coldStarts` and the densities into its record; the summary of `run-panel.py` gains an iterations-per-second column. | `python3 -I Scripts/miplib/run-panel.py --only trento1 --strategy dual --limit 10` prints a record with `iterationsPerSecond` (657 before §5.8). | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### CRA-01 — Penalty crash: the sweeps
*Files:* `Sources/ZTronLPSimplex/PenaltyCrash.swift` (new), `Tests/ZTronLPSimplexTests/PenaltyCrashTests.swift` (new). · *Design:* §5.15 · *Needs:* nothing
*Note:* a move that would raise h is halved once and otherwise dropped, so h never rises between multiplier updates; that makes the checks below exact. Work is counted in column entries visited.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CRA-01.1 | `struct PenaltyCrash` (internal), `init(lp:)`: costs in minimization form; `x` = each column at its bound nearer zero, 0 when free; `activity = lp.rowActivity(x)`; `lambda` = 0; `mu = max(1, ‖c‖∞)`; `work = 0` (§5.15). | `theStartPointIsInsideTheBox` (filter `PenaltyCrashTests`): on 20 random LPs every value is within its bounds, `activity` equals `rowActivity(x)` exactly, `mu ≥ 1`. | Fable 5.2 · high | no |
| CRA-01.2 | `residual(_ i:) -> Double`: `activity − ru` above the range, `activity − rl` below, 0 inside. `value() -> Double`: `cᵀx + Σ λ_i·r_i + (1/2μ)·Σ r_i²` with compensated sums. | `theResidualIsTheSignedDistance`: range [1, 3] gives −1, 0, 0, 2 at activities 0, 1, 3, 5; `value()` equals a hand computation on a 2 × 2 LP to 1e-12. | Fable 5.2 · high | no |
| CRA-01.3 | `proposedStep(_ j:) -> Double`: over the column's rows with `r_i ≠ 0`, `g = c_j + Σ a_ij·(λ_i + r_i/μ)`, `H = (1/μ)·Σ a_ij²`; H > 0: `−g/H` clipped to the bounds; H = 0: to the finite bound the sign of `c_j` prefers, else 0. | `theStepIsTheClippedNewtonStep`: one violated row gives `−g/H` to 1e-12; a step past a bound stops at it; H = 0 with `c_j > 0` goes to a finite lower bound; a free column with H = 0 stays. | Fable 5.2 · high | no |
| CRA-01.4 | `mutating moveColumn(_ j:)`: apply the step along the column, updating `activity` and summing the change of h; if h rose by more than `1e-12·(1 + abs(h))`, undo and try half the step once; if that rises too, undo. `work` counts entries. | `aMoveNeverRaisesH`: over 2,000 random moves on 20 random LPs `value()` never grows by more than 1e-9 relative, and `activity` equals `rowActivity(x)` to 1e-9. | Fable 5.2 · high | no |
| CRA-01.5 | `mutating sweep(gate: inout WorkGate) async throws(StopSignal)`: `gate.check()` once, then `moveColumn` for every column in index order. | `aSweepVisitsEveryColumnOnce`: `value()` is not higher after a sweep; `work` grows by at least nnz and at most 4·nnz; a gate whose stop flag is set throws before any move. | Fable 5.2 · high | no |
| CRA-01.6 | `mutating run(gate:) async throws(StopSignal) -> [Double]`: `rounds` = 6 of `sweepsPerRound` = 5; after each round `λ_i += r_i/μ`, then `μ /= 10`. Returns `x`. | `theScheduleIsSixRoundsOfFiveSweeps`: the final `mu` is the first times 1e-6; `work ≤ 120·nnz`; within each round `value()` does not rise from sweep to sweep. | Fable 5.2 · high | no |
| CRA-01.7 | Test only: determinism and quality on `InstanceGenerator.constructedSuite(count: 50, seed: 7)` (debug: 10). | `theCrashIsDeterministic`: two runs give identical `x`, bit for bit. `theCrashApproachesFeasibility`: on at least 45 of 50 (debug 9 of 10) the largest row violation is ≤ 1e-2·(1 + largest finite row bound magnitude); the count is printed. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### CRA-02 — Penalty crash: the start basis and its measurement
*Files:* `Sources/ZTronLPCore/Solve/Strategy.swift`, `Sources/ZTronLPSimplex/Simplex.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, `Tests/ZTronLPSimplexTests/PenaltyCrashTests.swift`, `Sources/ZTronLPBenchmarks/main.swift`, `Scripts/miplib/Sources/Runner/main.swift`, `HANDBOOK.md`. · *Design:* §5.15 · *Needs:* CRA-01, BEN-02
*Note:* the crash runs in `Simplex.solveReduced` on the presolved, unscaled problem, because `crashFromPoint` scales the point it is given; whether it becomes the primal method's default start is G7's decision.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CRA-02.1 | `CrashKind.penalty`. Where `Simplex.solveReduced` maps the warm start, `.crash(.penalty)` runs `PenaltyCrash` on `pre.reduced` under the solve's gate and becomes `.primalPoint(point)`; the engine's own switch treats the case as `.slack`. | `thePenaltyCrashStartsFromItsPoint`: `Simplex(.primal)` with `context.warmStart = .crash(.penalty)` reaches the constructed objective to 1e-7 on 20 `constructedSuite` LPs, presolve on and off. | Sonnet 5.5 · medium | no |
| CRA-02.2 | Test only: the netlib set with the crash, both presolve settings, as `NetlibSimplexTests` solves it. | `thePenaltyCrashKeepsTheNetlibOptima`: the 13 instances reach their reference optima with `Simplex(.primal)` and `.crash(.penalty)` (`swift test --filter PenaltyCrashTests`). | Sonnet 5.5 · medium | no |
| CRA-02.3 | Benchmark workload `("crash", crashBenchmark)`: per netlib instance the iterations and seconds of `Simplex(.primal)` with `.none` and with `.crash(.penalty)`, then both totals. | `swift run -c release ZTronLPBenchmarks crash` prints 13 lines and the two totals. | Sonnet 5.5 · medium | no |
| CRA-02.4 | Runner: `ZTRONLP_CRASH=penalty` sets `context.warmStart = .crash(.penalty)` for LP strategies; field `crash`. In the background: `run-panel.py full --strategy primal --label crash-off`, then with the variable `--label crash-on`. | Both `.corpora/miplib2017/panel/crash-off.jsonl` and `crash-on.jsonl` hold 34 instances; the records of the second carry `"crash": "penalty"`. | Sonnet 5.5 · medium | no |
| CRA-02.5 | Paste `python3 -I Scripts/miplib/compare.py crash-off crash-on` and the benchmark's totals into HANDBOOK under "Penalty crash": per LP-speed instance and per netlib instance, faster or slower and by how much; the largest slowdown. | HANDBOOK has the section with a line for each of the 10 LP-speed instances and the netlib totals, and states the share that is faster. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### G7 — Gate: LP speed
*Steps:* G7.1 to G7.3, with their agents and reviews, in §12.3 · *Needs:* G1, LU-19, SPX-02, SPX-03, SPX-05, SPX-06, LU-21, CRA-02

#### PAR — parallel dual simplex

##### PAR-01 — Single-iteration parallelism
*Files:* `Sources/ZTronLPSimplex/Simplex.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Tests/ZTronLPSimplexTests/ParallelSimplexTests.swift` (new). · *Design:* §5.12 · *Needs:* G7

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PAR-01.1 | `Simplex.Parallelism: Sendable, Hashable { case serial, singleIteration, acrossIterations(candidates: Int) }`; `parallelism:` initializer parameter after `perturbation:`, default `.serial`; stored `public let parallelism`. | `parallelismDefaultsToSerial`; every existing call site compiles unchanged. Filter `ParallelSimplexTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-01.2 | Reorder the serial iteration of `runDual`: build the three right-hand sides (entering column, τ, the flipped columns, without changing a status yet), make the three solves one after another, then the pivot check and the updates. | `thePivotSequenceOnNetlibIsPinned` passes; `ZTronLPSimplexTests` passes. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-01.3 | `BasisFactorization`: `func ftranEnteringDetached(_:scratch:) -> IndexedVector` (non-mutating, returns ã_q) and `mutating func adoptEnteringPartial(_:)`; defaults: the plain `ftran`, an empty vector, no-op. `SparseLUBasis` implements both. | `detachedThenAdoptEqualsFtranEntering`: the next middle-form update is bitwise the same either way, 30 random cases. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-01.4 | Engine fields: `dseScratch`, `flipScratch` (two more `SolveScratch`), `sipIterations` (package counter) and `solveWorkAverage`, the running average (0.95, 0.05) of nonzeros touched per solve, read from the scratches. | `theWorkAverageTracksTheSolves`: after 100 iterations on a transport LP it lies between the smallest and the largest solve work recorded. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-01.5 | `.singleIteration`: the three solves as three child tasks through the helpers of `Concurrency.swift`, each on a copy of the factorization value with its own scratch and vector; the calling task runs `updateDuals`, then adopts the partial. | `singleIterationParallelismKeepsThePivotSequence`: the 13 netlib hashes equal the serial ones and objectives agree to 1e-9, at 2 and 8 threads. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-01.6 | The switch: the parallel path runs only while `solveWorkAverage > sipMinimumWork` (package static, 20,000 until PAR-04) and the thread budget grants two more threads; otherwise the serial order of PAR-01.2. | `theSwitchDecidesTheParallelPath`: `sipIterations == 0` with the constant at `.max`; equal to `iterations` at 0 with 4 threads; 0 with 1 thread. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### PAR-02 — Dual suboptimization, serial
*Files:* `Sources/ZTronLPSimplex/SimplexEngine+Suboptimization.swift` (new), `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `Tests/ZTronLPSimplexTests/ParallelSimplexTests.swift`. · *Design:* §5.12 · *Needs:* G7
*Note:* an engine built for `.acrossIterations` uses the product-form update kind: step 4 of §5.12 corrects by product-form etas, and those are the updates the factorization then takes.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PAR-02.1 | `struct MinorCandidate` (position, score at selection, ê as `IndexedVector`, current value of its basic variable) and `selectMajorCandidates(_ s: Int)`: the s positions with the largest `infeasibility² / weight`, ties to the lower position. | `theMajorSelectionTakesTheSLargestScores` on an engine state with 6 known violations and s = 4. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-02.2 | `solveCandidateRows()`: ê_i = B⁻ᵀe_i for each candidate with `btran(kind: .pivotRow)`, one after another. | `candidateRowsEqualThePivotRow`: each ê_i equals what `computePivotRow(i)` leaves in `rhoVector`, bitwise, on 10 states. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-02.3 | `nextMinorCandidate() -> Int?`: recompute each score from the current value; drop a candidate that is feasible or whose score fell below `minorCutoff` = 0.95 of its score at selection; return the largest, ties to the lower position. | `aCandidateBelowTheCutoffIsDropped`: scores at 0.94 and 0.96 of their start; only the second is returned. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-02.4 | Extract the ratio test of `runDual` (candidates, long step, Harris pass) into `dualRatioTest(row:below:gap:) -> (entering: Int, flips: Range<Int>)?`; `runDual` calls it. `computeRowProduct` takes the vector to multiply. | `thePivotSequenceOnNetlibIsPinned` passes; `ZTronLPSimplexTests` passes. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-02.5 | `minorUpdate(pivot:entering:)`, no solve: the duals from the pivot row; for each other candidate `α_iq = ê_iᵀa_q`, its value moved by the primal step and by the flips (`ê_iᵀ(a_F·Δx_F)`); `ê_i ← ê_i − (α_iq/α_pq)·ê_p`; the pivot is recorded. | `afterAMinorIterationTheCandidatesAreCurrent`: each ê_i and each candidate value equal a fresh `btran` and `computePrimals()` on the basis after that pivot, to 1e-9, 30 random cases. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-02.6 | `majorSolves()`: for the t recorded pivots, the entering column, the DSE vector and the flips solved against the factorization as at selection; then pivot k's vectors corrected by the etas of pivots 1 to k−1, in a batch-local `EtaFile`. | `majorSolvesEqualStepByStepSolves`: each corrected vector equals the solve on the factorization updated pivot by pivot, to 1e-9, t from 1 to 4. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-02.7 | `majorUpdate()`: per pivot, x_B and the DSE weights from those vectors (`updateDSEWeights`), the statuses and `exchange`, one product-form update of the factorization; a refused update forces a refactorization. | `aBatchEqualsTheSamePivotsDoneSerially`: after the major update `head` is equal and x, d and the weights agree to 1e-9 with the serial engine given the same t pivots. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-02.8 | `runDualSuboptimized(iterationLimit:cutoff:gate:)`: selection, up to s minor iterations (`gate.tick()` each), major update, `runDual`'s refactor checks; a case `runDual` treats specially closes the batch and hands over. `drive` routes here. | `suboptimizationSolvesASmallLP`: a 30-row boxed LP ends `.optimal` with the serial objective to 1e-9 at `candidates: 4`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-02.9 | Corpus tests, still with every solve serial. | `suboptimizationReachesTheSerialOptimumOnNetlib` (13 instances, status equal, objective 1e-9, `candidates: 4`); `thePivotSequenceDoesNotDependOnTheThreadCount` (hashes equal at 1, 2 and 8 threads). | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### PAR-03 — Parallel row solves, row products and major solves
*Files:* `Sources/ZTronLPSimplex/SimplexEngine+Suboptimization.swift`, `Sources/ZTronLPSimplex/Simplex.swift`, `Tests/ZTronLPSimplexTests/ParallelSimplexTests.swift`, `Tests/ZTronLPLivenessTests/L1CancellationTests.swift`. · *Design:* §5.12 · *Needs:* PAR-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PAR-03.1 | The candidate count is fixed when the engine is made: `candidates` clamped to 2…8; 0 means `min(max(threads, 2), 8)`; the engine owns eight `SolveScratch`. With one thread every step below runs serially. | `theCandidateCountIsFixedAtTheStart`: 0 with 8 threads gives 8, 12 gives 8, 1 gives 2; the hashes of PAR-02.9 do not change. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-03.2 | `solveCandidateRows()` in parallel: one task per candidate through the helpers of `Concurrency.swift`, each with its own scratch, on a copy of the factorization value. | `parallelCandidateRowsEqualTheSerialOnes`: bitwise, at 2 and 8 threads, 10 states. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-03.3 | The minor row product for ê_p uses the parallel path of `computeRowProduct` (column blocks, the existing `parallelColumns` and `parallelNonzeros` thresholds). | `theMinorRowProductIsTheSameAtEveryThreadCount`: bitwise at 1, 2 and 8 threads on a 2,000-column LP with the thresholds forced to 0. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-03.4 | `majorSolves()` in three parallel groups: the t entering columns, the t DSE vectors, the flips, capped by the thread budget; the eta corrections stay on the calling task, in order. | `parallelMajorSolvesEqualTheSerialOnes`: bitwise, t from 1 to 8, at 2 and 8 threads. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-03.5 | Liveness: a stop that arrives inside a batch ends it at the next minor iteration, without a major update of unsolved pivots. | The cancellation test of `L1CancellationTests` run with `.acrossIterations(candidates: 0)` stays inside `LatencyBounds`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PAR-03.6 | Corpus test with the parallel paths on. | `acrossIterationsGivesTheSameAnswerAtEveryThreadCount`: netlib, hashes equal and objectives to 1e-9 at 1, 2 and 8 threads; in release also the 2,000 × 20,000 transport LP. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### PAR-04 — Candidate cut-off, measurement, the default
*Files:* `Sources/ZTronLPBenchmarks/main.swift`, `Scripts/miplib/Sources/Runner/main.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `Sources/ZTronLPSimplex/Simplex.swift`. · *Design:* §5.12 · *Needs:* PAR-01, PAR-03

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PAR-04.1 | Benchmark section "parallel dual simplex", on the two transport LPs: `.serial`, `.singleIteration`, `.acrossIterations` with 4 and 8 candidates; seconds, iterations, candidates dropped; the last kind also at `minorCutoff` 0.90 and 0.99. | `swift run -c release ZTronLPBenchmarks` prints the section. | Sonnet 5.5 · medium | no |
| PAR-04.2 | The runner and `run-panel.py` accept `--parallelism serial` or `sip` or `pami`; run the quick panel three times in the background with labels `par-serial`, `par-sip`, `par-pami`. | Three record files exist; `python3 -I Scripts/miplib/compare.py par-serial par-sip` and `… par-serial par-pami` print their tables. | Sonnet 5.5 · medium | no |
| PAR-04.3 | Set `sipMinimumWork` to the smallest `solveWorkAverage` at which `.singleIteration` was not slower than `.serial` in those runs, and `minorCutoff` to the best of 0.90, 0.95, 0.99 on the transport rows; the numbers in comments beside both. | `theSwitchDecidesTheParallelPath` and `aCandidateBelowTheCutoffIsDropped` pass with the new constants. | Sonnet 5.5 · medium | no |
| PAR-04.4 | The default of `parallelism:` stays `.serial` unless one kind is faster on at least 4 of the 6 quick-panel instances and never more than 1.1 times slower; write the decision and the numbers in a comment beside the default. | The default matches the rule applied to the `compare.py` tables; `swift test --filter ParallelSimplexTests` passes. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### G8 — Gate: parallel simplex
*Steps:* G8.1 to G8.3, with their agents and reviews, in §12.3 · *Needs:* PAR-04

#### PRE — presolve

##### PRE-01 — Workspace; the v0.1 rules moved
*Files:* `Sources/ZTronLPCore/Model/PresolveWorkspace.swift` (new), `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.1 · *Needs:* nothing
*Note:* no behaviour change in this group; the 22 existing tests of `PresolveTests` stay unmodified.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-01.1 | Before moving anything, add `theReducedProblemOfTheNetlibSetIsPinned`: for the 13 netlib instances, literal rows, columns and nonzeros of `Presolve.run(lp).reduced` and the lengths of `columnOrigin` and `rowOrigin`, from today's code. | The test passes on the untouched `Presolve.swift`; filter `PresolveTests`. | Fable 5.2 · high | no |
| PRE-01.2 | Internal `struct PresolveWorkspace`: working `xl`, `xu`, `rl`, `ru`, `c`, active flags and counts of rows and columns, `rowShift`, `steps`, `removedValue`, the unbounded-column record; `init(_:tolerances:mode:)`. `run` does not use it yet. | `aWorkspaceStartsFromTheProblem`: on a 3 × 4 model the copies equal the problem's arrays and the counts equal the row and column lengths. | Fable 5.2 · high | no |
| PRE-01.3 | Move integer bound rounding and fixed columns (`integerSnap`, `normalizeBounds`, the substitution into `rowShift`) into workspace methods; `run` creates a workspace and calls them. | The 22 tests and the pinned test pass; filter `PresolveTests`. | Fable 5.2 · high | no |
| PRE-01.4 | Move singleton rows and empty rows into the workspace methods `singletonRows()` and `emptyRows()`. | The same 23 tests pass. | Fable 5.2 · high | no |
| PRE-01.5 | Move empty columns, with the record of a column that improves forever, into `emptyColumns()`. | The same 23 tests pass. | Fable 5.2 · high | no |
| PRE-01.6 | `runPasses()` (the pass loop over the v0.1 rule methods) and `assemble()` (reduced problem, `columnOrigin`, `rowOrigin`) on the workspace; `Presolve.run` becomes init, `runPasses()`, `assemble()`; the moved locals are deleted. | The 23 tests and `PresolveBasisTests` pass unmodified; `Presolve.run` holds no rule logic. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-02 — Steps, options, statistics
*Files:* `Sources/ZTronLPCore/Model/Presolve.swift`, `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.1 · *Needs:* PRE-01
*Note:* the members of `Rules` are `.fixedColumns`, `.singletonRows`, `.emptyRows`, `.emptyColumns`, `.integerRounding` (these five are `.v01`), `.redundantRows`, `.forcingRows`, `.dominatedColumns`, `.slackColumns`, `.freeColumnSingletons`, `.duplicateRows`, `.duplicateColumns`, `.boundTightening`, `.integerRows`, `.coefficientTightening`, `.doubletonEquations`. A member joins `.all` only in the last step of its rule's group, once its postsolve is complete; earlier steps test it with explicit `rules`. A v0.1 mechanics test that a new rule pre-empts is given `rules: .v01` in the step that adds the rule to `.all`.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-02.1 | `Presolve.Options.Rules: OptionSet` with the sixteen members of the note, and the sets `.v01` (the five v0.1 rules) and `.all` (equal to `.v01` for now). | `theRuleSetsAreConsistent`: every member is a distinct bit, `.all` contains `.v01`, `.v01` has 5 members. | Sonnet 5.5 · medium | no |
| PRE-02.2 | `Presolve.Options` (`rules = .all`, `maxPasses = 20`) and `run(_:tolerances:mode:options:)`; the three-argument form forwards `Options()`. It checks `rules` before each rule and stops after `maxPasses`. The two pinned tests use `.v01` (with `maxPasses: 10`, v0.1's limit, if a literal would move otherwise); the chain of `aChainLongerThanThePassLimitLeavesAConsistentRemainder` grows from 16 to 26 links, longer than the new limit. | `runWithDefaultOptionsEqualsRun`: `run(lp)` and `run(lp, options: .init())` give equal dimensions, `columnOrigin` and `rowOrigin` on 20 random problems. | Sonnet 5.5 · medium | no |
| PRE-02.3 | `Presolve.Statistics` (`fired(_ rule:)`, `rowsRemoved`, `columnsRemoved`, `boundsTightened`) and the public `Presolve.statistics`; the workspace counts through one method `record(_ step:rule:boundsTightened:)`, the only place that touches the steps and the statistics (the step is `nil` for a firing without one: integer rounding, and every firing in `.boundsOnly`, which records no step). The `.presolved` event is unchanged. | `statisticsCountTheV01Rules`: exact counts on three hand-built problems (a fixed column; a singleton row; an empty row and an empty column). | Sonnet 5.5 · medium | no |
| PRE-02.4 | `usedRulesBeyondV01: Bool` on `Presolve`, set by `record` when the rule is not in `.v01` (§7.5). | `noNewRuleMeansNoFlag`: false on the three problems of PRE-02.3 and on the 13 netlib instances. | Sonnet 5.5 · medium | no |
| PRE-02.5 | Tests of the two options: `rules = []` and `maxPasses = 1`. No source change expected beyond fixes. | `anEmptyRuleSetIsTheIdentity` (`isIdentityMapping` in mode `.full`) and `onePassLeavesAConsistentRemainder` (the chain model of `aChainLongerThanThePassLimitLeavesAConsistentRemainder`) pass. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### PRE-03 — Planted rows in the generator
*Files:* `Sources/ZTronLPTestSupport/Generators.swift`, `Tests/ZTronLPTestSupportTests/FixtureTests.swift`, `Package.swift`. · *Design:* §10 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-03.1 | Types `PlantedRowKind { duplicate, redundant, forcing }`, `PlantedRow` (index, kind and, for a duplicate, its source row and factor) and `PlantedInstance`; `InstanceGenerator.planted(_:rows:seed:kinds:)` (`kinds` defaults to all, so `planted(_:rows:seed:)` is the call; a single-kind test names its kind) with the first kind: rows copied with a factor 2, 0.5, 3 or −7, bounds scaled, looser or equal (ends swapped for −7). | `plantedDuplicateRowsKeepTheKnownPoint`: for 100 seeds the known primal point has `maxViolation` ≤ 1e-9 and every planted row is listed as `.duplicate`. | Fable 5.2 · high | no |
| PRE-03.2 | Kind `.redundant`: a random sparse row over columns with finite bounds, its bounds set to the minimum activity minus δ and the maximum activity plus δ, δ ≥ 0 random (0 for one row in four). | `plantedRedundantRowsKeepTheKnownPoint`: 100 seeds, violation ≤ 1e-9, and each row's bounds enclose its activity range. | Fable 5.2 · high | no |
| PRE-03.3 | Kind `.forcing`: a row over columns that sit at a bound in the known solution, signs chosen so that those bounds attain the minimum activity, and upper bound equal to that minimum (mirrored for a row forcing at its lower bound, one in two). | `plantedForcingRowsKeepTheKnownPoint`: 100 seeds, violation ≤ 1e-9, and the forcing side equals the activity bound to 1e-12. | Fable 5.2 · high | no |
| PRE-03.4 | `planted(_:rows:seed:)` mixes the three kinds by the seed (a kind the base cannot carry is left out; each kind that it can carry occurs once when `rows` allows), appends them in a seeded order and returns each planted row's index with its kind. | `plantedRowsAreListedByKind`: for 100 seeds the list has `rows` entries, the indices are the appended rows, and all three kinds occur across the seeds. | Fable 5.2 · high | no |
| PRE-03.5 | Test only: the planted problem has the optimum of the instance it was built from. The test target `ZTronLPTestSupportTests` gains the dependency `ZTronLPSimplex` in `Package.swift`. | `plantedRowsDoNotMoveTheOptimum`: for 100 seeds `Simplex(presolve: false)` returns the known objective to 1e-9; filter `FixtureTests`. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### PRE-04 — Planted columns in the generator
*Files:* `Sources/ZTronLPTestSupport/Generators.swift`, `Tests/ZTronLPTestSupportTests/FixtureTests.swift`. · *Design:* §10 · *Needs:* nothing
*Note:* every planted column comes with its value in the extended known point; the objective as a function of the old columns must not change.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-04.1 | `enum PlantedColumnKind { slack, freeSingleton, dominated, duplicateProportional, duplicateDominated }`; `PlantedColumn` (index, kind, the row of a slack or free singleton, the source and factor of a duplicate); `planted(_:columns:seed:kinds:)` on a constructed or a planted instance (rows are planted first, then columns; `kinds` defaults to all) with kind `.slack`: a row `rl ≤ aᵀx ≤ ru` with `rl < ru` becomes `aᵀx − s = 0`, s a new cost-free column in `[rl, ru]`. | `plantedSlacksKeepTheKnownPoint`: 100 seeds, some rows with one bound infinite and some with both finite; the extended point has violation ≤ 1e-9 and the objective is unchanged. | Fable 5.2 · high | no |
| PRE-04.2 | Kind `.freeSingleton`: a new equality row `wᵀx + a·t = b` over existing columns with a new free column t of cost γ; costs compensated (`c_k += γ·w_k/a`, constant `−= γ·b/a`) so the objective does not change. | `plantedFreeSingletonsKeepTheKnownPoint`: 100 seeds, violation ≤ 1e-9, objective at the extended point equal to the known one to 1e-9. | Fable 5.2 · high | no |
| PRE-04.3 | Kind `.dominated`: a new column with cost ≥ 0, lower bound 0, positive entries only in rows without a lower bound and negative entries only in rows without an upper bound; value 0. | `plantedDominatedColumnsKeepTheKnownPoint`: 100 seeds, violation ≤ 1e-9, objective unchanged. | Fable 5.2 · high | no |
| PRE-04.4 | Kind `.duplicateProportional`: a copy of column j scaled by λ with cost `λ·c_j` and bounds `[0, δ]`; column j's upper bound lowered by `λ·δ` (λ > 0) so that `x_j + λ·x_k` keeps its range; values split to stay in bounds. | `plantedProportionalDuplicatesKeepTheKnownPoint`: 100 seeds, violation ≤ 1e-9, objective unchanged. | Fable 5.2 · high | no |
| PRE-04.5 | Kind `.duplicateDominated`: a copy of a column j that has no upper bound, scaled by λ > 0, with cost `λ·c_j + γ`, γ > 0, bounds `[0, δ]`; value 0. | `plantedDominatedDuplicatesKeepTheKnownPoint`: 100 seeds, violation ≤ 1e-9, objective unchanged. | Fable 5.2 · high | no |
| PRE-04.6 | `planted(_:columns:seed:)` mixes the five kinds by the seed and lists each planted column with its kind. Test: the extended known point is optimal. | `plantedColumnsDoNotMoveTheOptimum`: for 100 seeds `Simplex(presolve: false)` returns the known objective to 1e-9; filter `FixtureTests`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-05 — Activity bounds (P1)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+Activity.swift` (new), `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`, `Tests/ZTronLPCoreTests/PresolveActivityTests.swift` (new). · *Design:* §7.2 · *Needs:* PRE-02, X-06
*Note:* the arithmetic of L_i and U_i is `RowActivity` (X-06); this group only keeps one current inside the workspace.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-05.1 | The workspace owns `var activity: RowActivity` over its working bounds; every change of a working column bound goes through one method `setBounds(column:lower:upper:)`, which calls `activity.update(column:from:to:)`. | `theWorkspaceActivityMatchesARecomputation`: after 200 random bound changes, some to and from infinity, minimum and maximum of every row equal a direct recomputation to 1e-9. | Fable 5.2 · high | no |
| PRE-05.2 | A removed column leaves the activity: after its value has gone to `rowShift`, its contribution is updated to the bounds `[0, 0]`; a removed row is skipped by every reader of the activity. | `removedColumnsLeaveTheActivity`: after fixing 10 random columns, the activity of the active rows equals a recomputation over the active columns to 1e-9. | Fable 5.2 · high | no |
| PRE-05.3 | `impliedBounds(column:row:)`: the bounds row i implies on x_j, by the formulas of M1 (§7.3) from the row's activity without j; `nil` for an end whose activity is infinite. | `impliedBoundsMatchHandComputation` on three rows (positive coefficient, negative coefficient, one infinite contribution elsewhere). | Fable 5.2 · high | no |
| PRE-05.4 | P1's test: an active row with at least two active columns and `L_i > ru + τ` or `U_i < rl − τ` ends `runPasses()` as `.infeasible`, naming the row. Two tolerances. `removalTolerance(row:)` is the tolerance of the rules that remove or fix (P2, P3): the feasibility tolerance × the smaller of 1 and the largest `abs(a_ij)` over the row's active columns (§7.2 P2), one value for both sides. `rowMagnitudeTolerance(row:)` is the feasibility tolerance × the largest of 1 and the finite magnitudes of the row's bounds, as the model gives them and as shifted; only P1 uses it. The verdict's τ is the largest of that, feasibility × `rowShift[i]` and feasibility × the sum of the magnitudes `abs(a_ij·bound_j)` of the summed contributions on the side tested (walked only when the test with `rowMagnitudeTolerance` trips): the working bounds carry rounding, and a large coefficient brings it into a row with small bounds. The test runs after integer rounding and fixed columns in each pass (§7.4), and only when `rules` holds a member outside `.v01`: under `.v01` the presolve stays v0.1's on infeasible problems too. | `aRowThatCannotHoldIsInfeasibleByActivity`: with `rules` = `.v01` plus `.doubletonEquations` (a member beyond `.v01` whose rule does nothing in the modes `.full` and `.boundsOnly`, so only the gate opens), `x + y ≥ 3` with x, y in [0, 1] gives `.infeasible` and the same row with `≥ 2 + 1e-12` does not; with `rules: .v01` the first model is `.reduced`. | Fable 5.2 · high | no |
| PRE-05.5 | Test of the whole group: the activity stays current through the passes, in both modes (every bound change of the v0.1 rules goes through `setBounds`, every removed column through `deactivate(column:)`, since PRE-05.1 and PRE-05.2). No source change expected beyond fixes. | `activitiesStayCurrentThroughThePasses`: on 50 random problems the workspace's activity after `runPasses()` equals a recomputation to 1e-9; filter `PresolveActivityTests`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-06 — Redundant rows (P2)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+RedundantRows.swift` (new), `Sources/ZTronLPCore/Model/Presolve.swift`, `Sources/ZTronLPCore/Model/PresolveWorkspace.swift` (the call in `runPasses`), `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-05, PRE-03

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-06.1 | `redundantRows()`: an active row with `L_i ≥ rl − τ` and `U_i ≤ ru + τ` is deactivated; step case `.redundantRow(row:)`; gated by `.redundantRows`. | `everyPlantedRedundantRowIsRemoved`: on 100 planted instances with `rules: .v01` plus `.redundantRows`, every row of kind `.redundant` is absent from `rowOrigin`. | Fable 5.2 · high | no |
| PRE-06.2 | One-sided relaxation: a side that alone is redundant is set to ±∞ and recorded as `.relaxedRowSide(row:upper:)`; a row left with no finite side is removed by PRE-06.1's rule in the same pass. | `aRedundantSideIsRelaxed`: `1 ≤ x + y ≤ 5` with x, y in [0, 1] keeps its lower side and loses its upper side. | Fable 5.2 · high | no |
| PRE-06.3 | Dual postsolve in `expandDual`: `y_i = 0` for a removed row; a relaxed side needs nothing. | `redundantRowsGetAZeroDual`: on 100 planted instances the expanded duals are feasible and complementary (the helper of `postsolvedDualsAreOptimalOnConstructedProblems`). | Fable 5.2 · high | no |
| PRE-06.4 | Basis postsolve in `expandedBasis`: the logical of a removed row is basic. | `redundantRowsComeBackBasic`: on 100 planted instances the expanded basis has m basic columns and the row's logical is `.basic`. | Fable 5.2 · high | no |
| PRE-06.5 | `.redundantRows` joins `.all`. `aDualRayIsHandedBackToTheRowThatCreatedTheBound` is given `rules: .v01`: with a rule beyond `.v01` requested, P1 calls its model infeasible before the ray can be mapped. `statisticsCountTheV01Rules` and the helper of `IntegerBoundRoundingTests` (`Tests/ZTronLPCoreTests/IntegerBoundRoundingTests.swift`) get `rules: .v01` too: P2 takes the rows they count and the free row that keeps their columns. In `postsolvedDualsAreOptimalOnConstructedProblems` a known dual that sits on a side P2 relaxed is set to 0 before the reduced problem is checked (the columns of such a row are on the bounds that attain its activity bound and take the dual with the right signs); the test asserts that this happens on at least one seed. | `postsolveInvariantsHoldOnRandomProblems` and `postsolvedDualsAreOptimalOnConstructedProblems` pass with the rule on; filter `PresolveTests`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-07 — Forcing rows: reduction and primal values (P3)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+ForcingRows.swift` (new), `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-06

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-07.1 | `forcingSide(row:)`: `.upper` when `abs(L_i − ru) ≤ σ`, `abs(L_i − ru) + E ≤ ρ` and `rl ≤ L_i + τ`; `.lower` when `abs(rl − U_i) ≤ σ`, `abs(rl − U_i) + E ≤ ρ` and `ru ≥ U_i − τ` (σ, ρ and E of §7.2 P3: rounding in the row's units, the same as a range of each column, and what substitution has left in the row bound; upper wins when both hold), else `nil`; a row P1 calls infeasible is never forcing. | `forcingSidesAreRecognised` on four hand-built rows: forcing at upper, forcing at lower, slack by 1e-3, infeasible. | Fable 5.2 · high | no |
| PRE-07.2 | The reduction: each active column of the row is fixed at the bound attaining the activity bound (forcing at upper: `xl_j` if `a_ij > 0`, else `xu_j`; mirrored at lower) and the row is removed; step `.forcingRow(row:atUpper:columns:)`. | `everyPlantedForcingRowIsFound`: 100 planted instances, `rules: .v01` plus `.forcingRows`; every row of kind `.forcing` is removed with its columns. | Fable 5.2 · high | no |
| PRE-07.3 | `expandPrimal`: each forced column takes its recorded bound. | `forcedColumnsExpandToTheirBounds`: on the 100 instances the expanded point has `maxViolation` ≤ 1e-9 on the original and reproduces the objective to 1e-9. | Fable 5.2 · high | no |
| PRE-07.4 | Statuses in `expandedBasis`: a forced column is `.atLower` or `.atUpper` by the bound it took, never `.fixed`; the row's logical is basic for now (PRE-08 refines it). | `forcedColumnsAreAtABoundNotFixed`: on the 100 instances no forced column is `.fixed` and the basis has m basic columns. | Fable 5.2 · high | no |
| PRE-07.5 | `reducePrimal` and `reduceBasis` drop the forced columns and the row (§7.6). | `aPointReducesAndExpandsBackThroughAForcingRow`: reduce then expand the known point of 100 instances; it returns to 1e-12, except on a column of cost 0 that an `.emptyColumn` step placed (once its rows are gone the rule puts it on a bound: another optimal point), which stays within its bounds; at least 90 points return whole. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-08 — Forcing rows: duals and basis
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+ForcingRows.swift`, `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-07

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-08.1 | `reducedCostWithoutRow(column:row:y:)`: d⁰_j = `c_j − Σ_{k≠i} a_kj·y_k` on the original column, with the duals expanded so far (postsolve walks the steps in reverse). | `theReducedCostBeforeTheRowHasADual`: hand-computed on a 2-row, 3-column model. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-08.2 | The dual of §7.2 P3 in `expandDual`: forcing at upper `y_i = min(0, min_j d⁰_j / a_ij)`, at lower `y_i = max(0, max_j d⁰_j / a_ij)`, j over the forced columns. A singleton row undone later claims only a reduced cost above the rounding of its own sum (§7.2 P3), in `expandDual` and in the basis with duals alike. | `theForcingDualLeavesEveryReducedCostOnItsSide`: on a hand-built row with three forced columns, each `d_j` is ≥ −1e-9 at lower and ≤ 1e-9 at upper, and `y_i` equals the hand value; `aColumnThatTiesAForcingDualGivesASingletonRowNothing`: with two forced columns of equal ratio the singleton row that bounded the second gets 0; `aSingletonRowClaimsNoRoundingOfAReducedCost`: with c = 0.3, an entry 0.1 under a dual 3 and a singleton coefficient 1e-10 the row gets 0, not −5.55e-7. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-08.3 | The basis exchange in `expandBasis(_:duals:)`: when `y_i ≠ 0` the column attaining the minimum (ties: lowest index) becomes `.basic` and the logical is nonbasic at the forced bound; when `y_i = 0` the logical is basic. | `aNonzeroForcingDualExchangesTheBasis`: on the hand-built row the named column is basic, the logical is `.atUpper`, and the basis has m basic columns. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-08.4 | `expandBasis(_:)` without duals keeps the logical basic and the forced columns at their bounds: a hint the engine repairs (§7.6). One exception, which is the singleton row's own postsolve and not this rule's: a forced column on a bound that a singleton row removed earlier had made is basic, and that row's logical nonbasic on the side it names (the count stays m). | `withoutDualsTheForcingLogicalIsBasic`: m basic columns on 100 planted instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-08.5 | Test only, on the planted family. | `forcingRowsPostsolveToAnOptimalPair`: on 100 planted instances the expanded duals are feasible and complementary (the helper of `postsolvedDualsAreOptimalOnConstructedProblems`), the dual objective equals c·x to 1e-9 × (1 + abs(c·x)) (the helper measures the smaller of a gap and a dual, not their product) and the basis has m basic columns. | Fable 5.2 · high | no |
| PRE-08.6 | First P3's test counts what the activity sum itself has lost (§7.2): `forcingBoundRounding(row:atMinimum:)` adds the row's error allowance of the tested side (`RowActivity.minFiniteError` at upper, `maxFiniteError` at lower) to E, the sum rounded up. Then `.forcingRows` joins `.all`. | `theSumsOwnRoundingCountsInTheForcingTest`: in `2⁴⁹·x + 2⁻⁵·y − 2⁻⁶⁰·z − 2⁻⁵·w ≤ 2⁴⁹` with x and y in [1, 2], z in [−5, 1] and w in [0, 1] (the sum reads 2⁴⁹ and d = 0, the allowance is 2⁻⁶⁰ to two units in its last place, ρ is 8.7e-29) no column is fixed and the row stays: z = 0 with x = y = w = 1 satisfies the row; in `2⁴⁹·x + 2⁻¹⁰(1 + 2⁻⁵²)·y + 2⁻⁵(1 + 2⁻⁵²)·z − (2⁻⁵ + 2⁻¹⁰)·w ≤ 2⁴⁹` with x, y and z in [1, 2] and w in [0, 1] (the sum reads 2⁴⁹, it has lost 7.2e-18 and ρ is 9.8e-14) the row is forcing, the four columns are fixed and the row is removed: a sum is not refused for having rounded. `postsolveInvariantsHoldOnRandomProblems` and `postsolvedDualsAreOptimalOnConstructedProblems` pass with the rule on; filter `PresolveTests`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### PRE-09 — Dominated columns (P4)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+DominatedColumns.swift` (new), `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`, `Tests/ZTronLPSimplexTests/UnboundedObjectiveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-02, PRE-04

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-09.1 | Locks from the row bounds: `downLocks(column:)` counts active rows that lowering x_j can violate (positive coefficient and finite `rl`, or negative coefficient and finite `ru`); `upLocks(column:)` mirrored. | `locksMatchHandCounts` on a 4 × 3 hand-built matrix with every sign and bound combination. | Fable 5.2 · high | no |
| PRE-09.2 | The rule with a finite bound: `c_j ≥ 0`, no down-lock, finite `xl_j`: fix at `xl_j`; `c_j ≤ 0`, no up-lock, finite `xu_j`: fix at `xu_j`. Step `.dominatedColumn(column:value:atUpper:)`; gated by `.dominatedColumns`. | `plantedDominatedColumnsAreFixed`: on 100 planted instances with explicit `rules`, every column of kind `.dominated` is removed at value 0. | Fable 5.2 · high | no |
| PRE-09.3 | The infinite bound: with `c_j ≠ 0` and the bound it would be pushed to infinite, record the column through the existing `unboundedColumn` and `unboundedDirection`; with `c_j = 0` do nothing. | `aDominatedColumnThatImprovesForeverIsRecorded` (`unboundedColumn` set, column not removed) and `aCostlessUnboundedColumnIsLeftAlone`. | Fable 5.2 · high | no |
| PRE-09.4 | Postsolve: `expandPrimal` gives the bound; `expandedBasis` gives `.atLower` or `.atUpper`; nothing is added to the duals. | `dominatedColumnsNeedNoDualRepair`: on 100 planted instances `reducedCosts(forDuals:)` has the right sign at each fixed column to 1e-9 and the basis has m basic columns. | Fable 5.2 · high | no |
| PRE-09.5 | Engine tests of the unbounded case, in `UnboundedObjectiveTests`. | `aColumnThatImprovesForeverIsUnboundedWithAValidRay` (`isImprovingRay` holds) and `…InAnInfeasibleModelIsInfeasible` (same column, plus two contradicting rows: `.infeasible`); filter `UnboundedObjectiveTests`. | Fable 5.2 · high | no |
| PRE-09.6 | `.dominatedColumns` joins `.all`; integer columns are fixed at their (rounded) bound like any other. | The two invariant suites of `PresolveTests` pass with the rule on; `aDominatedIntegerColumnIsFixedAtAnInteger` passes. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-10 — Slack column singletons (P5)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+SlackColumns.swift` (new), `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-02, PRE-04

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-10.1 | `isSlackSingleton(column:)`: continuous, one active entry, `c_j = 0`. | `slackSingletonsAreRecognised`: true for a planted slack; false for an integer column, a column with cost, a column in two rows. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-10.2 | The reduction: remove the column and widen its row, for a = `a_ij` > 0 `rl ← rl − a·xu_j`, `ru ← ru − a·xl_j`, reversed for a < 0, infinite bounds giving infinite row bounds; step `.slackColumn` with the column's and the row's old bounds. | `plantedSlacksAreRemoved`: on 100 planted instances (explicit `rules`) every `.slack` column is removed, including those with one or both bounds infinite. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-10.3 | `expandPrimal`, with r the row's activity without j: if the reduced row sits at a bound that came from a bound of x_j, x_j takes that bound; otherwise a bound of x_j that keeps `rl ≤ r + a·x_j ≤ ru`, and failing that `(bound − r) / a`. | `slacksExpandToAFeasiblePoint`: on the 100 instances the expanded point has `maxViolation` ≤ 1e-9 and the objective is reproduced to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-10.4 | Dual postsolve: `y_i` is unchanged; no other dual moves. | `slackColumnsKeepTheRowDual`: on the 100 instances the expanded duals are feasible and complementary, and `d_j = −a·y_i` has the sign of x_j's status to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-10.5 | Basis postsolve, the cases of §7.2 P5: x_j nonbasic at the supplying bound with the logical nonbasic at the matching original bound; or the logical basic and x_j at a bound; or x_j basic with the logical nonbasic. | `slackColumnsPostsolveTheBasis`: m basic columns and statuses consistent with the values on the 100 instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-10.6 | `.slackColumns` joins `.all`; a row left without bounds by the widening is removed by P2. | The two invariant suites pass with the rule on; `aRowFreedByItsSlackIsRemoved` passes. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### PRE-11 — Free column singletons (P6)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift` (new), `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-10

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-11.1 | `isFreeSingleton(column:)`: continuous, one active entry, both bounds infinite, in a row with `rl = ru`. | `freeSingletonsAreRecognised`: true for a planted one; false for a singleton in an inequality row, for a bounded column, for an integer column. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-11.2 | Remove row i and column j; `c_k ← c_k − c_j·a_ik / a_ij` on the other active columns of the row; the constant grows by `c_j·b / a_ij` with b the row's shifted bound; step `.freeColumnSingleton(column:row:coefficient:cost:rhs:)`. | `plantedFreeSingletonsAreRemovedWithTheirRow`: 100 planted instances, explicit `rules`; the reduced objective at the reduced known point equals the known objective to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-11.3 | `expandPrimal`: `x_j = (b − Σ_{k≠j} a_ik·x_k) / a_ij`. | `freeSingletonsExpandToSatisfyTheirRow`: `maxViolation` ≤ 1e-9 and the objective reproduced to 1e-9 on the 100 instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-11.4 | Dual postsolve: `y_i = c_j / a_ij` with the original cost. | `theFreeSingletonDualZeroesItsReducedCost`: `d_j` is 0 to 1e-9 and the expanded duals are feasible and complementary on the 100 instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-11.5 | Basis postsolve: x_j basic, the logical of row i nonbasic and `.fixed`. | `freeSingletonsComeBackBasic`: m basic columns on the 100 instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-11.6 | `.freeColumnSingletons` joins `.all`; `reducePrimal` and `reduceBasis` drop the column and the row. | The two invariant suites pass with the rule on; `aSingletonInAnInequalityRowIsLeftAlone` passes. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### PRE-12 — Implied free columns
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift`, `Sources/ZTronLPTestSupport/Generators.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-11, PRE-05

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-12.1 | First `impliedBounds(column:row:coefficient:)` (PRE-05.3) reads the residuals rounded outward, `RowActivity.minActivityBelow(_:withoutEntry:lower:upper:)` and `maxActivityAbove(_:withoutEntry:lower:upper:)` (PRP-01.2), in place of the nearest ones, so that a bound it gives never claims more than the data; where the sums are exact and the residual is a double (integer data of moderate size) the result is the same double. Then `isImpliedFree(column:row:)`: each finite bound of x_j lies at or beyond the bound `impliedBounds(column:row:)` gives, within τ; an end the row does not bound makes it false when x_j has a finite bound there. | `impliedBoundsNeverClaimMoreThanTheData` (filter `PresolveActivityTests`): in `0.05x + y + z ≤ 1e15 + 0.125` with y fixed at 1e15, z in [0.0749999, 1] and x in [0, 1] the upper bound implied on x is 2.5 (the nearest residual gives 0 and cuts off x = 1, which satisfies the row at z = 0.0749999); the mirror image with every sign turned gives the lower bound −2.5; `impliedBoundsMatchHandComputation` passes as it stands (its residuals are doubles). `impliedFreeIsDecidedByTheRow`: true when the row's activity keeps x_j inside its bounds; false when a bound cuts into the implied range by 1e-3. | Fable 5.2 · high | no |
| PRE-12.2 | Generator: planted kind `.impliedFreeSingleton`, a `.freeSingleton` whose column gets bounds equal to its implied range widened by a random margin ≥ 0; and a variant whose bound cuts the range, listed as `.boundedSingleton`. | `plantedImpliedFreeSingletonsKeepTheKnownPoint`: 100 seeds, violation ≤ 1e-9; filter `FixtureTests`. | Fable 5.2 · high | no |
| PRE-12.3 | `isFreeSingleton` accepts a column that `isImpliedFree`; reduction and postsolve are those of PRE-11. | `impliedFreeSingletonsAreRemoved`: on 100 planted instances every `.impliedFreeSingleton` is removed and every `.boundedSingleton` is kept. | Fable 5.2 · high | no |
| PRE-12.4 | Test only: the invariants on the implied-free family. | `impliedFreeSingletonsPostsolveInsideTheirBounds`: expanded x_j within its bounds to 1e-9, duals feasible and complementary, m basic columns, on the 100 instances. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### PRE-13 — Duplicate rows: detection (P7)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift` (new), `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-02, PRE-03

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-13.1 | `normalizedRow(row:)`: the active entries sorted by column, values divided by the first one; returns columns, normalized values and the divisor. | `normalizationIgnoresEntryOrderAndScale`: a row, a permutation of its entries and its multiples by 2, 3 and −7 normalize to the same columns and to values equal to 1e-12. | Fable 5.2 · high | no |
| PRE-13.2 | `rowKey(row:)`: a 64-bit hash of the column indices and of each normalized value rounded to 30 significant bits. | `proportionalRowsShareAKey`: equal keys for the four rows of PRE-13.1; different keys for two rows with different patterns. | Fable 5.2 · high | no |
| PRE-13.3 | `rowsAreProportional(_:_:)`: same pattern and a ratio constant to 1e-10 relative across the entries; returns λ with `a_k = λ·a_i`. | `theRatioIsReturned`: λ = 3 and λ = −7 on built pairs; `nil` for rows that differ in one coefficient by 1e-6. | Fable 5.2 · high | no |
| PRE-13.4 | `duplicateRowPairs()`: bucket the active rows by key in ascending row order, compare inside a bucket, return `(kept, removed, ratio)` with the lower index kept. | `everyPlantedDuplicateRowIsFound`: on 100 planted instances each `.duplicate` row is paired with its source, with the planted factor to 1e-10. | Fable 5.2 · high | no |
| PRE-13.5 | Test only: what must not pair. | `nearDuplicatesAndFixedColumnsDoNotPair`: no pair for rows differing by 1e-6 in one coefficient; rows that differ only in a removed column do pair; the result does not depend on entry order. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### PRE-14 — Duplicate rows: merge and postsolve
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+DuplicateRows.swift`, `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-13

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-14.1 | The intersection: row k says `rl_k/λ ≤ a_iᵀx ≤ ru_k/λ` (ends swapped for λ < 0, bounds shifted by `rowShift`); row i takes the tighter end on each side and remembers which row supplied it. | `theMergedRangeIsTheIntersection` on three hand-built pairs: λ = 2, λ = −1, and a pair where each row supplies one end. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-14.2 | The reduction: row k is removed; step `.duplicateRow(kept:removed:ratio:lowerFromRemoved:upperFromRemoved:)`; gated by `.duplicateRows`; an intersection empty beyond τ is `.infeasible`. | `duplicateRowsWithDisjointRangesAreInfeasible`; `plantedDuplicateRowsAreMerged` on 100 planted instances with explicit `rules`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-14.3 | Dual postsolve: with y the merged row's dual, if the active end (lower for y > 0, upper for y < 0) came from row k then `y_k = y/λ` and `y_i = 0`; otherwise `y_i = y` and `y_k = 0`. | `theDualGoesToTheRowThatSuppliedTheBound`: hand-built pair for each case; duals feasible and complementary on the 100 instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-14.4 | Basis postsolve: if the active end came from row k, logical k is nonbasic at the matching bound of row k (the other side when λ < 0) and logical i is basic; otherwise logical k is basic. | `duplicateRowsPostsolveTheBasis`: m basic columns and statuses consistent with the row activities on the 100 instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-14.5 | Several duplicates of one row merge into it one after another in ascending order; statistics count each. | `threeCopiesOfARowLeaveOne`: a row with two planted duplicates ends as one row whose range is the triple intersection. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-14.6 | `.duplicateRows` joins `.all`. | The two invariant suites pass with the rule on; filter `PresolveTests`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### PRE-15 — Duplicate columns: detection and domination (P8)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift` (new), `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-09, PRE-13

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-15.1 | `columnKey(column:)` and `columnsAreProportional(_:_:)`: the hashing and the comparison of PRE-13 on the active entries of a column; continuous columns only. | `proportionalColumnsShareAKey`: a column and its multiples by 2 and −7 share a key and return the factor to 1e-10; an integer column has no key. | Fable 5.2 · high | no |
| PRE-15.2 | `duplicateColumnPairs()`: buckets in ascending column order, `(kept, removed, ratio)` with the lower index kept. | `everyPlantedDuplicateColumnIsFound`: on 100 planted instances both duplicate kinds are paired with their source. | Fable 5.2 · high | no |
| PRE-15.3 | `classify(pair:)`: `.proportional` when `c_k = λ·c_j` to 1e-10 relative; otherwise `.dominated(cheaper:)`, the column with the lower cost per unit of `z = x_j + λ·x_k` (`c_j` against `c_k/λ`). | `duplicatePairsAreClassified` on four hand-built pairs: proportional, j cheaper, k cheaper, and a negative λ. | Fable 5.2 · high | no |
| PRE-15.4 | Domination: if the cheaper column is unbounded in the direction that grows its share of z, the other is fixed at the bound it is pushed to, if finite; step `.dominatedColumn` (PRE-09's). `.proportional` pairs wait for PRE-16. | `plantedDominatedDuplicatesAreFixed`: on 100 planted instances, explicit `rules`, every `.duplicateDominated` column is removed at 0. | Fable 5.2 · high | no |
| PRE-15.5 | Test only: the postsolve is PRE-09's. | `dominatedDuplicatesPostsolve`: on the 100 instances the reduced cost of each fixed column has the right sign to 1e-9, duals are feasible and complementary, and the basis has m basic columns. | Sonnet 5.5 · high | no |
| PRE-15.6 | Test only: what must be left alone. | `aCheaperColumnWithABoundDoesNotDominate` (both columns stay) and `integerDuplicatesAreLeftAlone`. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### PRE-16 — Duplicate columns: merge and postsolve
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift`, `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.2 · *Needs:* PRE-15

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-16.1 | `mergedBounds(_:_:ratio:)`: the range of `z = x_j + λ·x_k`, `[xl_j + λ·xl_k, xu_j + λ·xu_k]` for λ > 0 and with x_k's ends swapped for λ < 0; an infinite end stays infinite. | `mergedBoundsMatchHandComputation` on four pairs: λ > 0, λ < 0, one infinite bound, both columns free. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-16.2 | The reduction for `.proportional` pairs: column j stays as z with the merged bounds (through `setBounds`), column k is removed; step `.mergedColumn(kept:removed:ratio:…)` with both columns' old bounds. | `plantedProportionalDuplicatesAreMerged`: 100 planted instances, explicit `rules`; every `.duplicateProportional` column is removed. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-16.3 | `expandPrimal`: x_k at its finite bound nearest zero (0 when free), `x_j = z − λ·x_k`; if x_j leaves its bounds, x_j takes the violated bound and `x_k = (z − x_j)/λ`. | `aMergedColumnSplitsInsideBothBounds`: on the 100 instances both values are within bounds to 1e-9 and `x_j + λ·x_k = z` to 1e-12. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-16.4 | `reducePrimal`: the merged column's value is `x_j + λ·x_k` (§7.6). | `aPointOfTheOriginalMapsToTheMergedColumn`: reduce then expand the known point on the 100 instances; objective and `maxViolation` unchanged to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-16.5 | Statuses and reduced costs: `d_k = λ·d_j`; x_j is basic if z was and x_k is nonbasic at the bound it was put at; if z was nonbasic both are nonbasic at the bounds that compose it. | `mergedColumnsPostsolveTheBasis`: duals feasible and complementary and m basic columns on the 100 instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRE-16.6 | `.duplicateColumns` joins `.all`. | The two invariant suites pass with the rule on; filter `PresolveTests`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### PRE-17 — Order, passes, limits
*Files:* `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`. · *Design:* §7.4 · *Needs:* PRE-08, PRE-12, PRE-14, PRE-16

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-17.1 | `runPasses()` in the order of §7.4: integer rounding and fixed columns; P1; P2 and P3; singleton rows; P4; P5 and P6; empty rows and columns; P7; P8; repeat while something changed, at most `maxPasses` times. | `theRulesRunToAFixedPoint` and `aChainLongerThanThePassLimitLeavesAConsistentRemainder` pass with all rules on. | Fable 5.2 · high | no |
| PRE-17.2 | The hashing rules P7 and P8 run in at most two passes of a solve: a counter on the workspace. | `hashingRulesRunAtMostTwice`: on a model built to offer a new duplicate in each of four passes, the counter is 2 and the remainder is consistent (expanded point feasible). | Fable 5.2 · high | no |
| PRE-17.3 | Test only: every plant at once. | `everyPlantAtOnceReachesAFixedPoint`: 50 instances with every row and column kind reach a fixed point within 20 passes, and the expanded optimum of the reduced problem has the known objective to 1e-9. | Sonnet 5.5 · high | no |
| PRE-17.4 | `Presolve.Statistics` is complete for P2 to P8 (`fired` per rule, rows and columns removed, bounds tightened). | `statisticsCountThePlants`: on the 50 instances the rows and columns removed are at least the planted counts and `fired` is positive for every planted kind's rule. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-18 — Certificates: the solve without presolve
*Files:* `Sources/ZTronLPSimplex/Simplex.swift`, `Sources/ZTronLPInteriorPoint/InteriorPoint.swift`, `Sources/ZTronLPTestSupport/Generators.swift`, `Tests/ZTronLPSimplexTests/PresolveCertificateTests.swift` (new), `Tests/ZTronLPInteriorPointTests/PresolveCertificateTests.swift` (new). · *Design:* §7.5 · *Needs:* PRE-17

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-18.1 | Generator: `plantedInfeasible(_:seed:)` adds `x_a + x_b ≥ 3` and `x_a + 2·x_b ≤ 1` on two new columns ≥ 0; `plantedUnbounded(_:seed:)` adds columns u, v ≥ 0, cost −1 on u, and the row `u − v ≤ 5`. Neither is decided by presolve. | `plantedCertificateInstancesSurvivePresolve`: for 50 seeds `Presolve.run` ends `.reduced` with `usedRulesBeyondV01` true; filter `FixtureTests`. | Fable 5.2 · high | no |
| PRE-18.2 | §7.5 in `Simplex.solve`: when `usedRulesBeyondV01` and the reduced problem ends infeasible, the original is solved without presolve under the same deadline and that answer is returned with a warning naming the second solve. | `anInfeasibleReducedProblemIsCertifiedOnTheOriginal`: for 50 seeds, both methods, `.infeasible` with a `dualRay` that passes `farkasGap`, and the warning. | Fable 5.2 · high | no |
| PRE-18.3 | The same for a reduced problem that ends unbounded, or where neither can be told. | `anUnboundedReducedProblemIsCertifiedOnTheOriginal`: for 50 seeds, both methods, `.unbounded` with a `primalRay` that passes `isImprovingRay`, and the warning. | Fable 5.2 · high | no |
| PRE-18.4 | §7.5 in `InteriorPoint.solve`, both cases. | `theInteriorPointCertifiesOnTheOriginal`: for 20 seeds of each kind the status is right, the certificate passes its check, and the warning is present; filter `ZTronLPInteriorPointTests`. | Fable 5.2 · high | no |
| PRE-18.5 | Test only: no second solve when only v0.1 rules fired; their rays are still mapped back. | `v01RaysAreStillMappedBack`: with `rules: .v01` there is no second-solve warning and `aDualRayIsHandedBackToTheRowThatCreatedTheBound` passes; `SimplexStopTests` stays green. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### PRE-19 — Simplex round trips and the zero-pivot basis
*Files:* `Tests/ZTronLPSimplexTests/PresolveRoundTripTests.swift` (new). · *Design:* §10 · *Needs:* PRE-18
*Note:* tests only; a failure here is fixed in the rule's own file and recorded as a split of that rule's group.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-19.1 | The suite and its family: `plantedFamily(count:)` builds instances with every planted row and column kind; 60 in debug, 300 in release. | `theFamilyIsPlanted`: every instance lists at least one plant of each kind. | Sonnet 5.5 · medium | no |
| PRE-19.2 | Presolve on and off, dual method. | `presolveKeepsTheObjectiveDual`: `Simplex(.dual)` with and without presolve agree to 1e-9·max(1, abs(objective)) on the family. | Sonnet 5.5 · medium | no |
| PRE-19.3 | Presolve on and off, primal method. | `presolveKeepsTheObjectivePrimal`: the same for `Simplex(.primal)`. | Sonnet 5.5 · medium | no |
| PRE-19.4 | The zero-pivot oracle (§10): the basis of the presolved solve, given as `WarmStart.basis` to `Simplex(method, presolve: false)`. | `thePostsolvedBasisIsOptimalInZeroIterations`: status `.optimal` and `iterations == 0` for both methods on the family. | Sonnet 5.5 · medium | no |
| PRE-19.5 | The 13 netlib instances, both methods. | `netlibRoundTrips`: objective agreement to 1e-9 relative with presolve on and off, and the zero-pivot oracle holds. | Sonnet 5.5 · medium | no |
| PRE-19.6 | The Hilbert family (`InstanceGenerator.hilbert`, orders 3 to 6, every `HilbertForm`). | `hilbertRoundTrips`: presolve on and off agree to 1e-6 relative for both methods; filter `PresolveRoundTripTests`. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### PRE-20 — Interior-point round trips
*Files:* `Tests/ZTronLPInteriorPointTests/PresolveRoundTripTests.swift` (new). · *Design:* §10 · *Needs:* PRE-18
*Note:* tests only, on the family of PRE-19.1 (its builder is copied into this target's `Support` if the two targets share none).

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-20.1 | The family (60 in debug, 300 in release) solved by `InteriorPoint()` with presolve on. | `theInteriorPointSolvesThePlantedFamily`: every status is `.optimal`. | Sonnet 5.5 · medium | no |
| PRE-20.2 | Agreement with the simplex on the objective. | `interiorPointAndSimplexAgreeOnTheObjective`: to 1e-7·max(1, abs(objective)) against `Simplex(.dual)` on the family. | Sonnet 5.5 · medium | no |
| PRE-20.3 | Agreement on the primal values where the optimum is unique (instances built strictly complementary through `ConstructedOptions`). | `interiorPointAndSimplexAgreeOnUniqueOptima`: values agree to 1e-6 on those instances. | Sonnet 5.5 · medium | no |
| PRE-20.4 | Presolve on and off for the interior point. | `presolveKeepsTheInteriorPointAnswer`: objectives agree to 1e-7 relative and the expanded point has `maxViolation` ≤ 1e-6 on the original; filter `ZTronLPInteriorPointTests`. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### G3 — Gate: LP presolve
*Steps:* G3.1 to G3.3, with their agents and reviews, in §12.3 · *Needs:* PRE-19, PRE-20, G0

##### PRE-21 — MILP: bound tightening by activity (M1)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift` (new), `Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (new). · *Design:* §7.3 · *Needs:* PRE-05, X-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-21.1 | `tighten(row:column:)`: the two bounds of M1 (§7.3) from `impliedBounds(column:row:)`, applied through `setBounds` only when the activities involved are finite; gated by `.boundTightening`. | `aRowTightensAColumnBound`: `x + y ≤ 4` with y ≥ 1 and x in [0, 10] gives x ≤ 3; a row with an unbounded second column tightens nothing. | Fable 5.2 · high | no |
| PRE-21.2 | Integer columns round inward: upper `floor(v + 1e-9)`, lower `ceil(v − 1e-9)`. | `integerBoundsRoundInward`: `2x ≤ 7` over an integer x gives x ≤ 3; a value of 3 − 1e-12 stays 3. | Fable 5.2 · high | no |
| PRE-21.3 | The improvement threshold: a bound is replaced only when it improves by more than `1e-3·max(1, range)` or becomes finite. | `tighteningStopsOnSmallImprovements`: on `x ≤ y/2`, `y ≤ x/2 + 1` the passes end before `maxPasses` and the bounds are valid for the feasible set. | Fable 5.2 · high | no |
| PRE-21.4 | `boundTightening()`: every active row and each of its columns, once per pass, in mode `.boundsOnly`; counts `boundsTightened`; crossed bounds beyond τ end as `.infeasible`. | `boundsOnlyKeepsEveryRowAndColumn` still passes; `tighteningThatCrossesBoundsIsInfeasible` passes. | Fable 5.2 · high | no |
| PRE-21.5 | Test only: validity by enumeration. | `tighteningKeepsEveryIntegerPoint`: on 200 small `randomMILP` instances (40 in debug) `IntegerEnumeration.feasiblePoints` is unchanged. | Sonnet 5.5 · high | no |
| PRE-21.6 | `.boundTightening` joins `.all`. | `tighteningFindsSomethingOnMostInstances`: at least one bound tightens on more than half of the 200 instances; filter `PresolveMILPTests`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-22 — MILP: fixing, forcing and freed rows as bounds (M2)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`, `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`. · *Design:* §7.3 · *Needs:* PRE-21, PRE-08, PRE-09
*Note:* in mode `.boundsOnly` the rules P2, P3 and P4 change bounds and remove nothing; they record no step, because the primal postsolve is the identity.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-22.1 | P2 in `.boundsOnly`: a redundant row keeps its place and gets the bounds ±∞; a redundant side alone is set to its infinity. | `aRedundantRowIsFreedNotRemoved`: row and column counts unchanged, the row's bounds are infinite. | Fable 5.2 · high | no |
| PRE-22.2 | P3 in `.boundsOnly`: a forcing row fixes its columns through their bounds (`xl_j = xu_j` = the forced bound) and stays. | `aForcingRowFixesThroughBounds`: counts unchanged, the forced columns have equal bounds, integer ones at integers. | Fable 5.2 · high | no |
| PRE-22.3 | P4 in `.boundsOnly`: a dominated column is fixed through its bounds; the unbounded case is recorded as in PRE-09.3. | `aDominatedColumnIsFixedThroughItsBounds`: counts unchanged, `xl_j = xu_j` at the dominated bound. | Fable 5.2 · high | no |
| PRE-22.4 | Test only: validity by enumeration. | `boundRulesKeepTheOptimum`: on 200 small `randomMILP` instances (40 in debug) `IntegerEnumeration.optimum` has the same objective before and after, to 1e-9. | Sonnet 5.5 · high | no |
| PRE-22.5 | The three rules run in the `.boundsOnly` pass after M1, under the members `.redundantRows`, `.forcingRows`, `.dominatedColumns`. | `swift test --filter ZTronLPBranchAndBoundTests` passes; `boundsOnlyKeepsEveryRowAndColumn` passes. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-23 — MILP: integer rows (M3)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`, `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`. · *Design:* §7.3 · *Needs:* PRE-21

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-23.1 | `integerScale(row:)`: the smallest power of ten up to 10⁶ that makes every active coefficient integral to 1e-9, for a row whose active columns are all integer; `nil` otherwise. | `integerScalesAreFound`: 1 for `2x + 4y`, 10 for `0.5x + 1.5y`, `nil` for `x/3 + y` and for a row with a continuous column. | Fable 5.2 · high | no |
| PRE-23.2 | `rowDivisor(row:scale:)`: the greatest common divisor of the scaled coefficients, by Euclid on `Int64`. | `divisorsAreFound`: 2 for `2x + 4y`, 5 for `0.5x + 1.5y` at scale 10, 1 for `2x + 3y`. | Fable 5.2 · high | no |
| PRE-23.3 | `integerRows()`: with g the divisor in the row's own units, `ru ← g·⌊ru/g + 1e-9⌋` and `rl ← g·⌈rl/g − 1e-9⌉` on the shifted bounds; gated by `.integerRows`; counts as bounds tightened. | `anIntegerRowIsRounded`: `2x + 4y ≤ 7` over integers becomes `≤ 6`. | Fable 5.2 · high | no |
| PRE-23.4 | Rounding that crosses the row's bounds is `.infeasible`; a row with a continuous active column is left alone. | `anIntegerRowThatCannotHoldIsInfeasible` (`2x + 4y = 7`) and `rowsWithAContinuousColumnAreLeftAlone` pass. | Fable 5.2 · high | no |
| PRE-23.5 | `.integerRows` joins `.all`. Test: validity by enumeration. | `integerRowsKeepEveryIntegerPoint`: `IntegerEnumeration.feasiblePoints` unchanged on 200 `randomMILP` instances with integral data (40 in debug). | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-24 — MILP: coefficient tightening (M4)
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`, `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`, `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`, `Tests/ZTronLPSimplexTests/CoefficientTighteningTests.swift` (new). · *Design:* §7.3 · *Needs:* PRE-22
*Note:* if the column overlay of MPR-03 exists, PRE-24.2 writes changed coefficients through it; otherwise it adds the same-pattern value array described there, and MPR-03 later moves M4 onto the overlay.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-24.1 | `tightenableEntry(row:column:)`: for a row with one finite side written `Σ a_j·x_j ≤ b` and a binary column with `a_j > 0`: δ = `b − (U_i − a_j)` when `U_i − a_j < b`, else `nil`. Rows with two finite sides return `nil`. | `theSlackOfABinaryCoefficientIsFound`: δ = 90 on `x + 100·z ≤ 100` with x in [0, 10]; `nil` when `U_i − a_j ≥ b`. | Fable 5.2 · high | no |
| PRE-24.2 | Changed values: `valueOverride: [Double]?` on the workspace, a copy of the matrix values made at the first change and read by every reader of an entry and by `assemble()`; the reduced matrix keeps its pattern. | `anIdentityOverrideChangesNothing`: with the override equal to the original values the reduced problem of the 13 netlib instances is identical. | Fable 5.2 · high | no |
| PRE-24.3 | Apply for `a_j > 0`: `a_j ← a_j − δ`, `b ← b − δ`, the row's activity recomputed; gated by `.coefficientTightening`; mode `.boundsOnly`. | `aBinaryCoefficientIsTightened`: `x + 100·z ≤ 100`, x in [0, 10], z binary, becomes `x + 10·z ≤ 10`. | Fable 5.2 · high | no |
| PRE-24.4 | The mirrored cases: a binary with a negative coefficient through its complement `1 − z`; a `≥` row through its negation. | `aBigMRowIsTightened`: `x ≤ 100·y`, x ≤ 10, y binary, becomes `x ≤ 10·y`; the `≥` form of the same row gives the same result. | Fable 5.2 · high | no |
| PRE-24.5 | Test only: validity by enumeration. | `coefficientTighteningKeepsEveryIntegerPoint`: `IntegerEnumeration.feasiblePoints` unchanged on 200 small `randomMILP` instances with planted big-M rows (40 in debug). | Sonnet 5.5 · high | no |
| PRE-24.6 | `.coefficientTightening` joins `.all`. Test: the relaxation does not get weaker. | `theRelaxationBoundDoesNotGetWorse`: on the 200 instances `Simplex(.dual)` on the tightened relaxation is ≥ the untightened one − 1e-9; `swift test --filter ZTronLPBranchAndBoundTests` passes. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### PRE-25 — Corpus and benchmark lines
*Files:* `Sources/ZTronLPBenchmarks/main.swift`, `Tests/ZTronLPIntegrationTests/CorpusTests.swift`. · *Design:* §11.1 · *Needs:* PRE-23, X-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRE-25.1 | Benchmark section "Netlib set, presolve of §7.2 on and off": rows and columns removed, pivots, seconds, for both methods, and how many of the 13 instances lose a row or a column. | `swift run -c release ZTronLPBenchmarks` prints the section with 13 lines and a total. | Sonnet 5.5 · medium | no |
| PRE-25.2 | Benchmark section "MIPLIB 3 set, presolve of §7.3 on and off": bounds tightened, nodes, seconds, per instance and in total. | The run prints the section with 10 lines and a total. | Sonnet 5.5 · medium | no |
| PRE-25.3 | Benchmark section "Planted family, 300 instances": planted reductions found against planted. | The run prints the two counts, and they are equal. | Sonnet 5.5 · medium | no |
| PRE-25.4 | Corpus test: the 13 netlib instances reach their reference optima with `rules: .all`, both methods. | `netlibOptimaHoldWithTheLargerPresolve` passes in release (`swift test -c release --filter CorpusTests`). | Sonnet 5.5 · medium | no |
| PRE-25.5 | Corpus test: the ten MIPLIB 3 instances reach their published optima with M1 to M4 on, both node engines; the debug subset as today. | `miplib3OptimaHoldWithMILPPresolve` passes in release and its debug subset in debug. | Sonnet 5.5 · medium | no |
| PRE-25.6 | Run the integration target in release, in the background. | `swift test -c release --filter ZTronLPIntegrationTests` passes. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

#### MPR — a MILP presolve that removes; probing

##### MPR-01 — Mode `.reduceMILP` and its primal postsolve
*Files:* `Sources/ZTronLPCore/Model/Presolve.swift`, `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`, `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`. · *Design:* §7.7 · *Needs:* PRE-17, PRE-22
*Note:* `Presolve.Mode.reduceMILP` is a new case of a public enum: source-breaking for a client that switches exhaustively, like `Simplex.Factorization.sparseLU` (§3.3).

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| MPR-01.1 | `Presolve.Mode.reduceMILP`; `Rules.milp` = `.all` plus `.doubletonEquations`; every `switch` over `Mode` compiles, with `.reduceMILP` removing rows and columns like `.full`. | `reduceMILPIsAMode`: on a planted LP without integer columns `.reduceMILP` and `.full` give the same reduced dimensions. | Fable 5.2 · high | no |
| MPR-01.2 | The rule table of §7.7 as `allows(_ rule:column:)`: v0.1 rules, P2, P3, P4, P7, M1 to M4 and doubletons always; P5, P6 and P8 only on continuous columns. | `integerColumnsAreNotSubstituted`: a pure-integer model with planted slack, free-singleton and duplicate columns keeps them; the same plants on continuous columns are removed. | Fable 5.2 · high | no |
| MPR-01.3 | The pass of `.reduceMILP`: the order of §7.4 with M3 after integer rounding, M1 after P1, M4 last. | `theMILPPassReachesAFixedPoint`: 50 planted MILPs reach a fixed point within 20 passes. | Fable 5.2 · high | no |
| MPR-01.4 | An integer column leaves only at an integral value: every fixing path (fixed columns, P3, P4) snaps with `integerSnap` and answers `.infeasible` when the value is not integral within `Tolerances.integrality`. | `integerColumnsLeaveAtIntegers`: on 200 small `randomMILP` instances with plants (40 in debug) every removed integer column has an integral `removedValue`. | Fable 5.2 · high | no |
| MPR-01.5 | Test only: the primal postsolve by enumeration. | `theReducedOptimumExpandsToAnOptimum`: on the 200 instances `expandPrimal` of `IntegerEnumeration.optimum` of the reduced problem is integral, has `maxViolation` ≤ 1e-9 on the original and the original's optimal objective to 1e-9. | Sonnet 5.5 · high | no |
| MPR-01.6 | `Presolve.hasDualPostsolve`: false in `.reduceMILP`, true otherwise; `.infeasible` and `unboundedColumn` are reported as in `.full`. | `reduceMILPHasNoDualPostsolve`, `anInfeasibleMILPIsCaughtByPresolve` and `anUnboundedColumnIsRecordedInReduceMILP` pass; filter `PresolveMILPTests`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### MPR-02 — Branch and bound on the reduced problem
*Files:* `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Tests/ZTronLPBranchAndBoundTests/ReducedSearchTests.swift` (new), `Tests/ZTronLPIntegrationTests/CorpusTests.swift`. · *Design:* §7.7 · *Needs:* MPR-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| MPR-02.1 | `public enum MILPPresolve: Sendable, Hashable { case boundsOnly, reduce }`; `BranchAndBound.presolve` and the `presolve:` parameter (after `cuts:` when it exists, else after `heuristics:`) in both initializers, default `.boundsOnly`. | `thePresolveModeDefaultsToBoundsOnly` passes; every existing call site compiles unchanged. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-02.2 | `search` with `.reduce`: `Presolve.run(problem, mode: .reduceMILP, options: .init(rules: .milp))`; tree, workers and heuristics are built on `pre.reduced`; the answer's `primal` is the incumbent through `expandPrimal`. | `reduceAndBoundsOnlyAgree`: on 50 small MILPs both modes give the same status and objective to 1e-9, and the point has `maxViolation` ≤ 1e-9 on the original. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-02.3 | Admission on the original (§4.1): in `TreeSearch.offer`, a candidate is expanded and must pass `IncumbentRule.admits` on the original problem before `SearchTree.offerIncumbent`; a refused point is dropped and counted in one warning. | `everyIncumbentIsAdmittedOnTheOriginal`: on the 50 MILPs every point of `incumbentHistory`, re-expanded, passes `IncumbentRule.admits` on the original; no warning is present. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-02.4 | Objectives are the original's: `.newIncumbent`, `incumbentHistory`, `objectiveValue` and `bound` include the constant of the removed columns. | `eventsCarryTheOriginalObjective`: on a model with a fixed column of cost 5 at value 2, every reported objective equals `problem`'s objective at the expanded point to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-02.5 | The root analysis for `.reduce`: its point expanded, duals and reduced costs `nil`, one warning "the root analysis describes the presolved relaxation"; `finalBasis` is the reduced basis through `expandBasis`. | `theRootAnalysisDescribesThePresolvedRelaxation`: `root.primal` has `problem.n` values, `root.dual` is `nil`, the warning is present, `finalBasis` has `problem.m` basic columns. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-02.6 | Outcomes of the presolve: `.infeasible` answers `.infeasible`; an unbounded column answers `.infeasibleOrUnbounded` with a warning; `.solved` answers `.optimal` with the expanded point after admission. | `presolveOutcomesBecomeStatuses` on three hand-built models, one per outcome. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-02.7 | Test only: determinism. | `reducedSearchIsDeterministic`: twenty runs with `deterministic: true` and `presolve: .reduce` on a small MILP give identical `primal`, `nodesProcessed` and `lpIterations`. | Fable 5.2 · high | no |
| MPR-02.8 | Corpus test with `presolve: .reduce`, both node engines. | `miplib3OptimaHoldOnTheReducedProblem`: the ten MIPLIB 3 instances reach their published optima in release (`swift test -c release --filter CorpusTests`). | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### MPR-03 — Doubleton equations: overlay and reduction
*Files:* `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`, `Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift` (new), `Sources/ZTronLPTestSupport/Generators.swift`, `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`. · *Design:* §7.8 · *Needs:* PRE-17
*Note:* the rule is gated by `.doubletonEquations`, which is in `Rules.milp` but not yet in `.all`; these steps test it with explicit `rules`, in any mode, on primal values only. If PRE-24's `valueOverride` exists, MPR-03.1 also moves M4 onto the overlay and deletes the override.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| MPR-03.1 | The column overlay: `columnOverlay: [Int: [(row: Int32, value: Double)]]` and `entries(ofColumn:)`, used by every reader of a column and by `assemble()`, which writes an overlaid column from the overlay. | `anIdentityOverlayChangesNothing`: with each column's own entries in the overlay the reduced problem of the 13 netlib instances is identical. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-03.2 | The row view: `entries(ofRow:)` reads the original row, takes overlaid values from the overlay, skips entries the overlay dropped, and appends the fill recorded in `rowFill`. | `rowAndColumnViewsAgree`: after 50 random overlay edits (changed, dropped and new entries) both views describe the same matrix, entry for entry. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-03.3 | `doubleton(row:)`: an equality row with two active columns. Removed column j: the continuous one (of two: fewer other entries, then lower index); two integers only if `a_k/a_j` and `b/a_j` are integral to 1e-9; `doubletonMaxColumn` = 4. | `doubletonsAreRecognised` on six hand-built rows: continuous pair, mixed pair, integral integer pair, non-integral integer pair (`nil`), three columns (`nil`), a column with 5 other entries (`nil`). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-03.4 | Bounds: the bounds of x_j become bounds on x_k through `x_j = (b − a_k·x_k)/a_j`, intersected with x_k's own by `setBounds` (rounded inward for an integer x_k); the step remembers which column supplied each end. | `theRemovedColumnsBoundsMoveToItsPartner`: `x + 2y = 4` with x in [0, 2] and y in [0, 5] gives y in [1, 2], both ends supplied by x; opposite signs swap the ends. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-03.5 | The substitution of §7.8: the other rows of column j through the overlay (`a_rk`, both row bounds), `c_k`, the constant; row i and column j removed; step `.doubleton(row:removed:kept:…)`. Not made if a coefficient would break the 1e8 limit. | `aDoubletonIsSubstituted`: on a 3-row hand-built model the reduced rows, bounds and costs equal the hand result; a substitution that would break the 1e8 limit is not made. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-03.6 | `expandPrimal`: `x_j = (b − a_k·x_k)/a_j`; `reducePrimal` drops x_j. | `doubletonsExpandToSatisfyTheirRow`: on 100 hand-seeded models the expanded point has `maxViolation` ≤ 1e-9 and the objective is reproduced to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-03.7 | Generator: planted column kind `.doubleton`, a new equality row `a·t + w·x_k = b` joining a new continuous column t (with cost and one or two entries in other rows, costs and row bounds compensated) to an existing column. | `plantedDoubletonsKeepTheKnownPoint` (`FixtureTests`, 100 seeds, violation ≤ 1e-9, objective unchanged) and `plantedDoubletonsAreRemoved` (100 instances, explicit `rules`). | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### MPR-04 — Doubleton equations: postsolve
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift`, `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`, `Tests/ZTronLPSimplexTests/DoubletonRoundTripTests.swift` (new). · *Design:* §7.8 · *Needs:* MPR-03
*Note:* the formula of §7.8 for `y_i` is the case where x_j comes back basic; when x_k's active bound was supplied by x_j, `y_i` is taken from column k instead, so that the reduced cost of the column that becomes basic is zero.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| MPR-04.1 | Dual postsolve, x_j basic (x_k not at a bound that x_j supplied): `y_i = (c_j − Σ_{r≠i} a_rj·y_r)/a_j` with the original c_j and column j. | `theDoubletonDualZeroesTheRemovedColumn`: on a hand-built model `d_j` is 0 to 1e-9 and `d_k` equals the reduced problem's reduced cost of x_k. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-04.2 | Dual postsolve, transferred bound: `y_i = (c_k − Σ_{r≠i} a_rk·y_r)/a_k` with the original c_k and column k, so `d_k = 0`; `d_j` then has the sign of the bound x_j rests on. | `aTransferredBoundPutsTheDualOnTheRemovedColumn`: on a hand-built model `d_k` is 0 and `d_j` has the right sign to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-04.3 | Basis postsolve in `expandBasis(_:duals:)`: transferred bound: x_j nonbasic at that bound and x_k basic; otherwise x_j basic; the logical of row i nonbasic and `.fixed`. Without duals: x_j basic. | `doubletonsPostsolveTheBasis`: m basic columns, and duals feasible and complementary, on 100 planted doubleton instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-04.4 | The zero-pivot oracle with `rules: .all` plus `.doubletonEquations`, mode `.full`, both methods. | `doubletonRoundTrips`: on 100 planted instances (30 in debug) presolve on and off agree to 1e-9 and the postsolved basis warm-starts `Simplex(method, presolve: false)` to `.optimal` in 0 iterations. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| MPR-04.5 | The switch: `.doubletonEquations` joins `.all`, so mode `.full` uses the rule and `usedRulesBeyondV01` covers it. | The two invariant suites of `PresolveTests` and `netlibRoundTrips` (if PRE-19 exists) pass with the rule on. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### MPR-05 — Panel numbers and the default mode
*Files:* `Scripts/miplib/Sources/Runner/main.swift`, `HANDBOOK.md`. · *Design:* §11.2 · *Needs:* MPR-02, BEN-02
*Note:* this group records; the default of `BranchAndBound(presolve:)` is G4's decision.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| MPR-05.1 | The runner builds `bbdual`, `bbprimal` and `automatic` with `presolve: .reduce` when the environment variable `ZTRONLP_MILP_PRESOLVE` is `reduce`; `run-panel.py` passes the environment through. | `ZTRONLP_MILP_PRESOLVE=reduce python3 -I Scripts/miplib/run-panel.py --only gt2 --strategy bbdual --limit 15` prints a record whose presolve counters show removed rows or columns and the optimum 21166. | Sonnet 5.5 · medium | no |
| MPR-05.2 | Two full panel runs in the background: `run-panel.py full --label presolve-bounds`, then the same with the variable set and `--label presolve-reduce`. | Both `.corpora/miplib2017/panel/presolve-*.jsonl` files hold records for the 34 instances. | Sonnet 5.5 · medium | no |
| MPR-05.3 | `python3 -I Scripts/miplib/compare.py presolve-bounds presolve-reduce`; paste its table, with rows and columns removed per instance from the BEN-02 counters, into HANDBOOK under "MILP presolve on the panel". | HANDBOOK holds the table for 34 instances; no source file changed in this step. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### G4 — Gate: MILP presolve
*Steps:* G4.1 to G4.3, with their agents and reviews, in §12.3 · *Needs:* PRE-25, MPR-05, G0

##### PRB-01 — Probing
*Files:* `Sources/ZTronLPCore/Model/PresolveRules+Probing.swift` (new), `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/ProbingTests.swift` (new). · *Design:* §7.9 · *Needs:* PRP-02, MPR-01
*Note:* `Rules.probing` is in neither `.all` nor `.milp`; the tests pass it explicitly. G11 decides whether `.milp` gains it. `Literal` is public because `CliqueTable` (PRB-02) is.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRB-01.1 | `Rules.probing`, a new bit outside `.all` and `.milp`; `public struct Literal: Sendable, Hashable` (`column: Int32`, `complemented: Bool`); `probingOrder() -> [Int32]`: active binary columns, longest first, ties to the lower index. | `probingIsOffByDefault`; `theProbingOrderIsByColumnLength` (filter `ProbingTests`): lengths 3, 5, 5, 1 order as columns 1, 2, 0, 3; `theRuleSetsAreConsistent` still passes. | Fable 5.2 · high | no |
| PRB-01.2 | `probe(column:value:on:workLimit:) -> ProbeOutcome` on a `LinearPropagator`: `mark`, `fix`, `propagate`; the outcome is `.infeasible`, `.limit`, or the columns changed since the mark with their bounds (from the trail); then `undo(to:)`. | `aProbeLeavesThePropagatorAsItWas`: bounds and activities equal their saved copies with `==`; on `x + y ≤ 1` over binaries the probe x = 1 reports y in [0, 0]. | Fable 5.2 · high | no |
| PRB-01.3 | `conclude`, the first two rows of §7.9's table: both probes infeasible ends presolve `.infeasible`, naming the column; one infeasible fixes the column at the other value with `fix` and `propagate`, kept in the propagator. | `aColumnInfeasibleAtOneIsFixedAtZero`: `x + y ≤ 1` with `x − y ≤ 0` fixes x at 0; adding `x + z ≥ 1` and `x − z ≥ 0` gives `aColumnInfeasibleAtBothValuesIsInfeasibility`. | Fable 5.2 · high | no |
| PRB-01.4 | Third row: a column whose bounds changed in both probes gets `[min(l⁰, l¹), max(u⁰, u¹)]` through `accepted` and `setBounds` when that is tighter; a probe that ended `.limit` contributes nothing. | `theHullOfTwoBranchesTightensAThirdColumn`: `z − 2x ≤ 3` with z in [0, 10] gives z ≤ 5; a column changed in one probe only keeps its bounds. | Fable 5.2 · high | no |
| PRB-01.5 | Fourth row: a binary y fixed by the probe x = 1 gives the edge (x, y) when fixed at 0 and (x, ȳ) when fixed at 1; the probe x = 0 gives the same with x̄. Edges collect in the workspace's `probingEdges: [(Literal, Literal)]`. | `implicationsBecomeEdges`: `x + y ≤ 1` gives (x, y); `x − y ≤ 0` gives (x, ȳ); `x + y ≥ 1` gives (x̄, ȳ). | Fable 5.2 · high | no |
| PRB-01.6 | `probeAll()`: in the order of PRB-01.1, two probes and `conclude` per column, until `work` passes `probingWorkFactor` = 50 times nnz. `.reduceMILP` runs it after the pass loop when `rules` holds `.probing`, then one more pass. | `aPlantedImpliedFixingIsFound`: the column of PRB-01.3 leaves the reduced problem at 0 and `statistics.fired(.probing)` is positive; `probingStopsAtItsWorkLimit`: with the factor 0 the reduced problem equals the one without the rule. | Fable 5.2 · high | no |
| PRB-01.7 | Test only: 200 small models (debug 40; at most 8 columns, binaries and integers in [0, 3]). | `probingKeepsEveryFeasiblePoint`: with `[.fixedColumns, .probing]` every enumerated feasible point, reduced, is feasible for the reduced problem; with `.milp.union(.probing)` the reduced optimum expands to the original's optimum to 1e-9. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### PRB-02 — The clique table
*Files:* `Sources/ZTronLPCore/Model/CliqueTable.swift` (new), `Sources/ZTronLPCore/Model/Presolve.swift`, `Tests/ZTronLPCoreTests/CliqueTableTests.swift` (new). · *Design:* §7.9 · *Needs:* PRB-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRB-02.1 | `public struct CliqueTable: Sendable`: sorted `cliques: [[Literal]]`, each with an `origin` (`.row`, `.probing`, `.merged`); `add` skips a clique of fewer than 2 literals or one already stored; `cliquesOf` holds each literal's clique ids. | `cliquesAreStoredSortedAndOnce` (filter `CliqueTableTests`): adding {z, x, y} and {y, x, z} leaves the one clique [x, y, z], and each of its literals lists clique 0. | Fable 5.2 · high | no |
| PRB-02.2 | `adjacent(_ a: Literal, _ b: Literal) -> Bool`: true when the two id lists share a clique (one merge walk) or b is the complement of a; false when a == b. | `adjacencyFollowsTheCliques`: in {x, y, z} every pair is adjacent; x and w are not; x and x̄ are; x and x are not. | Fable 5.2 · high | no |
| PRB-02.3 | `addRows(of lp:)`, one scan: a row on binary columns with coefficients ±1 is a clique on its ≤ side when `ru + (count of −1) == 1` (negative entries complemented), on its ≥ side when `(count of +1) − rl == 1` (positive ones complemented). | `packingRowsBecomeCliques`: `x + y + z ≤ 1` gives {x, y, z}; `x − y ≤ 0` gives {x, ȳ}; `x + y ≥ 1` gives {x̄, ȳ}; `x + y + z = 1` gives {x, y, z} once; `x + y ≤ 2` and a row with a continuous column give none. | Fable 5.2 · high | no |
| PRB-02.4 | `add(edges:)` stores each edge as a clique of size 2; `mergeEdges()` grows each such clique by literals adjacent to all its members, lowest literal index first, at most `mergeLimit` = 32 tried, and removes a clique contained in another. | `aTriangleOfEdgesBecomesOneClique`: edges (a, b), (b, c), (a, c) leave the single clique {a, b, c}; the path a–b–c stays two cliques; both results are the same for every order of the edges. | Fable 5.2 · high | no |
| PRB-02.5 | `Presolve.cliqueTable: CliqueTable?`: at the end of a `.reduceMILP` run, `addRows(of: reduced)`, plus the probing edges in reduced column indices (an edge on a removed column is dropped), then `mergeEdges`; `nil` in the other modes. | `theTableUsesReducedColumnIndices`: when presolve removes column 0, the row on original columns 1, 2, 3 is the clique of reduced columns 0, 1, 2; in mode `.full` the table is `nil`. | Fable 5.2 · high | no |
| PRB-02.6 | Test only: 200 small binary models (debug 40; at most 10 columns, rows with coefficients ±1), presolved with `[.fixedColumns, .probing]`. | `theTableIsSoundByEnumeration`: for every pair the table calls adjacent, no point of `IntegerEnumeration.feasiblePoints` of the reduced problem has both literals at 1; every pair inside a packing row is adjacent. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

#### CUT — cutting planes

##### CUT-01 — `CompiledLP.appendingRows`
*Files:* `Sources/ZTronLPCore/Model/CompiledLP.swift`, `Tests/ZTronLPCoreTests/SolveTypesTests.swift`. · *Design:* §6.4 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-01.1 | Add `public func appendingRows(_ rows: [(columns: [Int32], coefficients: [Double], lower: Double, upper: Double)], names: [String]? = nil) -> CompiledLP`; for `rows.isEmpty` return a copy with `scaling: nil` (§6.4). | `appendingNoRowsKeepsTheProblem` (filter `SolveTypesTests`): m, n, nnz, bounds, costs, names and integer columns equal the receiver's. | Fable 5.2 · high | no |
| CUT-01.2 | Non-empty case, the matrix: count new entries per column, build the new `colStart`/`rowIndex`/`values` with the appended rows numbered m…m+k−1, extend `rl`/`ru` by `lower`/`upper`. Cost O(z + m + n + new entries). | `appendingOneRowAddsItsEntries`: m grows by 1; every new entry reads back through `subscript`; every old entry is unchanged. | Fable 5.2 · high | no |
| CUT-01.3 | Rebuild the transpose of the result from the new matrix; keep the receiver's costs, column bounds, sense, objective offset and integer columns. | `appendingFiftyRowsMatchesADenseReference`: for 50 random rows every entry, through `subscript` and through the transpose, equals a dense (m+50) × n reference. | Fable 5.2 · high | no |
| CUT-01.4 | Row names: the receiver's, then `names` when given, else `cut1`…`cutk`. Column names unchanged. | `appendedRowsAreNamed`: default names are `cut1`…`cut50`; given names are used; integer columns equal the receiver's for 0, 1 and 50 appended rows. | Fable 5.2 · high | no |
| CUT-01.5 | `precondition`s: every column index in `0..<n`, `columns.count == coefficients.count`, `names?.count == rows.count`. State them in the doc comment under "Precondition:". | `appendedRowsAcceptTheLastColumn` passes (a row on column n−1 alone), and the doc comment of `appendingRows` has a "Precondition:" paragraph naming the out-of-range column. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### CUT-02 — Options and summary
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/Cuts.swift` (new), `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Tests/ZTronLPBranchAndBoundTests/BranchAndBoundTests.swift`. · *Design:* §6.9 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-02.1 | `public struct Cuts: Sendable, Hashable` exactly as §6.9 (`maxRounds` 10, `maxCutsPerRound` 100, `minEfficacy` 1e-5, `maxParallelism` 0.9, `.default`, `.none`) and `public enum CutFamily { case gomory, knapsackCover }`. | `cutOptionsHaveTheDocumentedDefaults` (filter `BranchAndBoundTests`): the six defaults; `.none` has both families off. | Sonnet 5.5 · medium | no |
| CUT-02.2 | `public struct CutSummary: Sendable, Hashable`: `rounds`, `separated` and `applied` per `CutFamily`, `kept`, `rootBoundBefore`, `rootBoundAfter` (optional), `lpIterations`, `seconds`; `static let empty`. | `theEmptyCutSummaryIsAllZero`: `.empty` has 0 rounds, 0 cuts in every count, `nil` bounds. | Sonnet 5.5 · medium | no |
| CUT-02.3 | `BranchAndBound`: stored `public let cuts: Cuts` and a `cuts:` parameter after `heuristics` in both initializers, default `.none` (until G5). | `branchAndBoundDefaultsToNoCuts`: `BranchAndBound().cuts == .none`; `swift build --build-tests` compiles every existing call site unchanged. | Sonnet 5.5 · medium | no |
| CUT-02.4 | `BranchAndBoundAnalysis.cuts: CutSummary`, an initializer parameter defaulting to `.empty`; `search` passes `.empty`. | `theAnalysisCarriesAnEmptyCutSummary`: a solved 3-column MILP has `analysis.cuts == .empty`; filter `ZTronLPBranchAndBoundTests` is green. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### CUT-03 — `Cut`: form, cleaning, measures
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/Cut.swift` (new), `Tests/ZTronLPBranchAndBoundTests/CutTests.swift` (new). · *Design:* §6.7 · *Needs:* CUT-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-03.1 | `struct Cut: Sendable` with the fields of §6.2; `init(columns:coefficients:atLeast:family:)` sorts columns ascending and sums duplicates; `init(columns:coefficients:atMost:family:)` negates into ≥ form. | `aCutIsStoredInGreaterEqualForm` (filter `CutTests`): `x + 2y ≤ 3` is stored as `−x − 2y ≥ −3`; unsorted input comes out ascending; a repeated column is summed. | Fable 5.2 · high | no |
| CUT-03.2 | `violation(at x:)` = `lower − a·x`; `norm` = `‖a‖₂`, computed with the largest magnitude divided out so that it neither underflows nor overflows; `mutating setEfficacy(at x:)` stores violation / norm in `efficacy` (0 when the norm is 0). | `violationAndEfficacyMatchHandComputation`: for `3x + 4y ≥ 10` at (1, 1) the violation is 3 and the efficacy 0.6, to 1e-12. | Fable 5.2 · high | no |
| CUT-03.3 | `cosine(with other:)` by a merge walk over the two sorted supports: `a·b / (‖a‖·‖b‖)`, each cut divided by its largest magnitude first; 0 for a cut without a nonzero coefficient, never NaN. | `cosineMatchesHandComputation`: parallel cuts give 1, disjoint supports 0, a hand-computed 3-term pair its value, to 1e-12. | Fable 5.2 · high | no |
| CUT-03.4 | `clean(against lp:minEfficacy:at:) -> Cut?`, part 1 (§6.7): `nil` when `lower` or a coefficient is not finite; drop coefficients below 1e-12 × the largest; move each dropped term to `lower` at the bound that weakens the cut; `nil` when that bound is infinite. | `aDroppedTermWeakensTheCutByItsBound`: `lower` falls by exactly `a_j·xu_j` (a_j > 0) or `a_j·xl_j` (a_j < 0); `aDroppedTermOnAnUnboundedColumnRejectsTheCut` returns `nil`. (CUT-05.14 replaces the rule: a small coefficient is dropped or raised, and only a free column rejects the cut.) | Fable 5.2 · high | no |
| CUT-03.5 | `clean`, part 2: return `nil` when largest / smallest coefficient magnitude exceeds 1e6, when there are more than `max(100, n/2)` terms, or when the efficacy at `x` is below `minEfficacy`. | `dynamismRejects`, `supportRejects`, `lowEfficacyRejects`: one hand-built cut each, and the same cut just inside each limit is kept. (After CUT-05.14 the dynamism limit is met only on a free column.) | Fable 5.2 · high | no |
| CUT-03.6 | `clean`, part 3: after the checks a `.gomory` cut has `lower` reduced by `1e-9·(1 + abs(lower))`, its efficacy is computed again, and it is `nil` when that is below `minEfficacy`; a `.knapsackCover` cut is unchanged. | `aGomoryCutIsRelaxed`: `lower` falls by exactly that amount for `.gomory` and by 0 for `.knapsackCover`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### CUT-04 — Tableau rows from a basis
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift` (new), `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`. · *Design:* §6.5 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-04.1 | `struct Tableau`: `init(lp:basis:x:) throws`; from `basis.status` build `basic: [Int32]` (structural j, logical n+i) and `position: [Int32]` (−1 when nonbasic). Keep `lp`, `basis` and `x`. | `theTableauFindsTheBasicColumns` (filter `CutTests`): on 5 solved LPs `basic.count == m` and `position[basic[k]] == k`. | Fable 5.2 · high | no |
| CUT-04.2 | In `init(lp:basis:x:strategy:)` (`strategy: Simplex = Simplex()`): `strategy.makeFactorization(rows: m)`, then `refactor(basic:lp:)` on the scaled copy of the LP (`Scaler.scale`, §6.5); the tableau unscales what its solves return; a singular basis rethrows the `NumericalError`. | `theTableauFactorsTheBasis`: `ftran` of each basic column of `[A −I]` gives the unit vector of its position to 1e-9 on 5 solved LPs. | Fable 5.2 · high | no |
| CUT-04.3 | `rho(position r:) -> [Double]`: `btran` of e_r. In the test file add `denseTableau(lp:basis:)`, which inverts B densely and returns `B⁻¹·[A −I]`. | `rhoIsARowOfTheInverse`: on 30 small solved LPs every ρ equals the matching row of the dense B⁻¹ to 1e-8. | Fable 5.2 · high | no |
| CUT-04.4 | `row(ofBasicColumn j:)`: with r = `position[j]`, ᾱ_k = ρ·a_k for each nonbasic structural k and ᾱ_{n+i} = −ρ_i for each nonbasic logical; return `(structural: [(column: Int32, entry: Double, error: Double)], logical: [(row: Int32, entry: Double)], value: Double, rowError: Double)?` (`error` is the entry's rounding bound e_j of §6.5 step 1, 0 for a sum shown exact; an entry is left out only when every one of its products has a zero factor, or when its sum is shown exact and is 0: a sum that cancelled to 0 through rounding has a bound above it and is handed out, and so has a product of two nonzero factors that underflowed to 0 (bound 2⁻¹⁰⁷⁴); `rowError` is `rowError(ofBasicColumn:)`, the error of the row's equation: each basic column's miss plus its rounding bound, weighed by the largest of 1, abs(x_k) and its finite bounds), `nil` when that error is not finite or reaches `Tableau.hopelessRowError` (0.5: min(f₀, 1 − f₀) is at most 0.5, so the cut relaxed by the error would be trivial); any smaller error is handed out, not judged. | `tableauRowsMatchTheDenseComputation`: on 30 small LPs solved to optimality every row agrees with `denseTableau` to 1e-8 on all nonbasic columns; `anExactSumCarriesNoBound`: an entry whose products and additions are all exact has `error` 0, one that is exactly 0 is left out, and a sum that cancels to 0 through an inexact product is handed out with `error` above 0; `theRowErrorWeighsABasicColumnByItsBounds`: a basic column at 0 with bounds [0, 1e6] and a miss d with rounding bound e adds (abs(d) + e) × 1e6, and with no upper bound (abs(d) + e) × 1; `aCorrectlyFactoredBasisKeepsItsRowsWhateverTheBounds` (healthy input is not refused): on the 30 solved LPs, with the bounds of every basic structural column widened to [−1e9, 1e9] and the basis factored by the product's own factorization, no row is `nil`, every row still agrees with `denseTableau` to 1e-8, every widened column's value is within the new bounds (required, not assumed), and at least 100 of the 140 rows have `rowError` above 1e-9, the limit the former filter refused at (measured: 127; so the test fails under that filter); `theRowErrorCoversAMissAtEveryFeasiblePoint` (the defect the measure over the bounds repairs): columns x0 integer [0, 10] and x1 continuous [−1e6, 1e6] basic, x2 integer [0, 10] and x3 continuous [0, 10] at lower, rows `x0 + 0.25·x2 + x3 = 2.5` and `x1 + 1e6·x3 = 0`, and the tableau given a factorization of the basis with 1e-12 written in place of the 0 of x1's column in the first row (a solve that is off): the row of x0 is handed out; `rowError` is exactly the double above 1e-6 (the product 1e-12 × 1e6 rounds down to 1e-6, and the error is rounded upward: a comparison with a rounded product could not tell); the left side L of the row's equation, x0 + Σ ᾱ_j·x_j + Σ ᾱ_{n+i}·s_i with s = A·x, which is 0 for an exact row (`value` is not a right-hand side), at the feasible point (2, −500000, 0, 0.5) is 5e-7 in magnitude to 1e-9 relative; `rowError` is at least that; at each of the 13 feasible points of the grid x2 ∈ 0…10, x3 ∈ {0, 0.25, …, 10} with x0 and x1 from the rows, `rowError` is at least abs(ρ₁·x1), the term the row's equation lacks (the largest is 1e-6), with no tolerance, and the left side of the handed-out equation differs from that term by no more than Σ e_j·abs(x_j), the entries' own rounding bounds (in exact arithmetic the miss is that term; in doubles the entry of x3 is itself rounded, and that rounding belongs to the entry's `error`, not to `rowError`: at the two points with x1 on its bound the left side passes `rowError` by 3e-17), and the guarantee itself is asserted there, abs(L) ≤ `rowError` + Σ e_j·abs(x_j); and the miss weighed at the LP point alone, 1e-12 × max(1, abs(x1)) = 1e-12, is below the miss at the far point and below 1e-9 (the former measure kept the row and covered nothing). (CUT-05.8 replaces the result of this step and CUT-05.15 removes the error of the row: the row keeps the terms of its basic columns.) | Fable 5.2 · high | no |
| CUT-04.5 | `value` in that result: `x[j]` for a structural basic column, the row activity `a_i·x` for a basic logical n+i. | `theTableauRowCarriesTheBasicValue`: on the same 30 LPs `value` equals the dense `B⁻¹·(−N·x_N)` entry to 1e-8. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### CUT-05 — Gomory: the shifted row and the formula
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift` (new), `Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift`, `Sources/ZTronLPBranchAndBound/Cuts/Cut.swift`, `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`. · *Design:* §6.5, §6.7 · *Needs:* CUT-04

Steps CUT-05.7 to CUT-05.16 rebuild the row after the group's review of CUT-05.6: the row
keeps the terms of its basic columns (§6.5 step 1), and the functions of CUT-05.2 and
CUT-05.6 are replaced by them (CUT-05.15).

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-05.1 | `gomoryFraction(_ value: Double) -> Double?`: f₀ = value − floor(value); `nil` outside [0.01, 0.99] (§6.5), the two ends compared with the named allowance `fractionSlack` (1e-9: as doubles 2.01 − 2 is below 0.01 and 2.99 − 2 above 0.99), and for a value that is not finite. The functions and constants of CUT-05, CUT-06 and CUT-07 are static members of the namespace `enum GomoryCuts`. | `fractionsOutsideTheRangeAreSkipped` (filter `CutTests`): 2.005 and 2.995 give `nil`; 2.5 gives 0.5; 2.01 and 2.99 are kept. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.2 | `struct ShiftedRow` (per nonbasic entry: column, a′, at-upper flag, integer flag and `error`, the entry's e_j, 0 for a logical; `value`, the right-hand side x̄ = −Σ ᾱ_j·bound_j of §6.5 step 2: computed from the bounds the statuses name, never taken from `row.value`, the point's coordinate; and `valueError`, what that number may be off by: (the number of products that are not zero) × `ulpOfOne` × Σ abs(ᾱ_j·bound_j) for the sum, plus Σ e_j·abs(bound_j) for the entries' own rounding, plus the row's `rowError`) and `shifted(row:lp:basis:) -> ShiftedRow?`: a′_j = ᾱ_j at lower, −ᾱ_j at upper; a `.fixed` entry adds to `value` and `valueError` and is left out (its t is 0); every other entry the tableau hands out is kept, however small; a nonbasic free column, or a status that names an infinite bound, with an entry handed out gives `nil`. | `theShiftFlipsColumnsAtUpper`: a hand-built row with one column at each bound; `aFreeNonbasicColumnDisqualifiesTheRow` returns `nil`, also for an entry within its rounding bound; `anEntryWithinItsRoundingBoundIsKeptWithItsBound`: at a finite bound it is in the row with its `error`, and `valueError` has its hand value; `theRightHandSideComesFromTheBounds`: for x₀ integer in [0, 10] basic and the row `0.01·x₀ ≥ 0.005` nonbasic at lower, `value` is 0.5 whether the point has x₀ = 0.5 or 0.49999. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.3 | `logicalIsInteger(row i:lp:)`: every column of the row is integer with an integral coefficient, tested exactly (`a == a.rounded()`): with a tolerance s_i is an integer only to that tolerance × Σ abs(x_j), and the integer formula invalid by as much. The row bounds are not part of the flag: `shifted` tests the bound the status names, and what reads the result reads `Entry.isInteger`, never the flag alone. Use it for the integer flag of logical entries (`integerFlags(of:)`); the flags hold only for the `lp` they were built from. | `integerLogicalsAreRecognized`: `2x + 3y ≤ 7` over integers is integer; with a continuous column, a coefficient 0.5 or a coefficient 3 + 1e-10 it is not; in `0.5 ≤ 2x + 3y ≤ 7` the logical's entry is integer at upper and continuous at lower. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.4 | `gamma(integer a′:f0:)`: f = a′ − floor(a′); f / f₀ when f ≤ f₀, else (ceil(a′) − a′) / (1 − f₀): the complement 1 − f is computed directly, because through f it loses an a′ just below an integer (for a′ = −1e-17, f rounds to 1.0 and γ to 0, short of the formula by 1e-17 / (1 − f₀)). | `gammaForIntegerColumnsMatchesTheFormula`: a′ = 1.25, f₀ = 0.5 gives 0.5; a′ = 0.75, f₀ = 0.5 gives 0.5; a′ = 0.9, f₀ = 0.3 gives 1/7, to 1e-12; a′ = −1e-17, f₀ = 0.5 gives 2e-17, not 0. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.5 | `gamma(continuous a′:f0:)`: a′ / f₀ when a′ ≥ 0, else −a′ / (1 − f₀). | `gammaForContinuousColumnsMatchesTheFormula`: a′ = 0.6, f₀ = 0.25 gives 2.4; a′ = −0.6, f₀ = 0.25 gives 0.8, to 1e-12. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.6 | `gomoryRow(_ row:lp:basis:) -> (terms: [(column: Int32, gamma: Double, atUpper: Bool)])?` joining steps 1–5, with f₀ the fraction of `ShiftedRow.value`: the cut Σ γ_j·t_j ≥ 1, each γ_j raised by `error / min(f₀, 1 − f₀)` (§6.5 step 3) and the sum taken `.nextUp`, for every γ, also one whose `error` is 0 (at γ near 1 a raise of 1e-17 would round away; one ulp more only weakens the cut; the rounding of the formula itself is relative, a few ulp of the right-hand side 1 over the whole cut, and is left to the relaxation: CUT-06.4 keeps `formulaRounding` for it); a γ that is exactly 0 with an `error` of 0 is no term and takes no step (an exact integer coefficient on an integer t_j, whose γ is 0 at every fraction: a step to 2⁻¹⁰⁷⁴ would put a coefficient on most columns of a 0/±1 model, for CUT-06 to expand and `Cut.clean` to judge against bounds that may not exist), while a γ of 0 with an error is a term; the result also carries `fraction` (f₀) and `valueError` for CUT-06.4, the latter with the rounding of f₀ itself added (2⁻⁵⁴ when x̄ lies in (−0.5, 0), where 1 + x̄ rounds; the fraction is exact elsewhere). `nil` when a γ is `nil` (never a term left out: dropping a term strengthens the cut) or when `valueError ≥ min(f₀, 1 − f₀)` (the relaxed cut would say nothing), when a raised γ is not finite, or when no term is left (the row then says that x_B is x̄ plus an integer at every point, which with a fractional x̄ is infeasibility: not a cut, and not for a separator to conclude from doubles). The step cannot see whether the row's basic column is an integer column: its caller guarantees it (CUT-06.3). Every part of `valueError` is summed upward (`Tableau.sumUpward`, `productUpward`): since a row's error is no longer refused at 1e-9 it can be near min(f₀, 1 − f₀), and a sum to nearest would fall short by a unit in the last place of the cut's right-hand side. The step does not assume that the γ of an integer column is at most the γ of a continuous one with the same entry: in doubles it fails where the fraction rounds onto f₀ (integer γ is 1, continuous γ can be 2⁻⁵⁴/(1 − f₀) below). | `theTextbookExampleGivesThePublishedCut`: on the two-row example (max 5.5x₀ + 2.1x₁, −x₀ + x₁ ≤ 2, 8x₀ + 2x₁ ≤ 17, both columns integer, LP optimum (1.3, 3.3)) both rows give γ = 2/7 and 1/3 to 1e-9 at f₀ = 0.3, worked out by hand in the test from the tableau (the cut is `5x₀ + 2x₁ ≤ 11`), and the cut holds at the 8 integer points of the example; a row with a free nonbasic column and a row with f₀ outside the range give `nil`; on the one-row model of CUT-05.2 with the point at 0.49999 the cut holds at x₀ = 1 (it does not when f₀ is taken from the point); `theRaisedCoefficientCoversTheEntrysRounding`: for an entry moved by its `error` in either direction the γ of the moved entry is at most the raised γ, on an integer and on a continuous column and across an integer; `theCutOfARowCarriesItsFractionAndItsError`: the rounding of the fraction is added only for x̄ in (−0.5, 0), and upward; the limit `valueError ≥ min(f₀, 1 − f₀)` holds to the last digit on both sides; an exact zero is no term and a zero with an error is one; a row with no term left gives `nil`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |
| CUT-05.7 | `Tableau.measuredDot(_ rho:column:of:) -> (value: Double, low: Double, error: Double)` (§6.5 step 1): Σ ρ_i·a_ik to second order. Each product of two factors that are not zero is taken with its remainder (one FMA); the high parts are summed with `sumRemainder`; the remainders are summed into a low part, and what each addition into the low part loses is added in magnitude to `error` with `sumUpward` (the accounting of `RowActivity.add`, written again here: that function is private to its file); a product below `smallestCertifiedProduct` in magnitude adds 2⁻¹⁰⁷⁴ to `error`. At the end (value, low) is the pair renormalized: value = fl(high + low), low the remainder of that addition. The exact sum is value + low + θ with abs(θ) ≤ error. A product, a sum or a remainder that is not finite gives an infinite `error`. `dot` stays as it is until CUT-05.15. | `theDotProductIsMeasuredToSecondOrder` (filter `CutTests`): ρ = (1, −1) on the column (1, 1) gives (0, 0, 0); ρ = (1, −fl(1/3)) on (1, 3) gives (2⁻⁵⁴, 0, 0), where `dot` gives 0 with a bound of 8.9e-16; ρ = (1, 2⁻⁶⁰) on (1, 1) gives (1, 2⁻⁶⁰, 0); ρ = (1, 2⁻⁶⁰, 2⁻¹²⁰) on (1, 1, 1) gives (1, 2⁻⁶⁰, 2⁻¹²⁰); ρ = (2⁻⁶⁰⁰) on (2⁻⁵⁰⁰) gives value 0, low 0 and `error` 2⁻¹⁰⁷⁴; ρ = (1e200) on (1e200) gives an infinite `error`; on the 30 solved LPs of CUT-04.3, for every ρ and every column, abs((`dot`.value − value) − low) ≤ `dot`.error + error, abs(low) ≤ ulp(value)/2, and `error` ≤ `dot`.error. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.8 | `struct Tableau.Row` (`structural: [(column: Int32, entry: Double, low: Double, error: Double)]`, `logical: [(row: Int32, entry: Double, low: Double, error: Double)]`, `basicColumn: Int32`, `value: Double`) and `wholeRow(ofBasicColumn j:) -> Row` (§6.5 step 1): with ρ = `rho(position:)`, an entry by `measuredDot` for **every** structural column, the basic ones included, ascending, left out only when entry, low and error are all 0; (−ρ_i, 0, 0) for every logical with ρ_i ≠ 0, the basic ones included; `value` as in CUT-04.5. There is no error of the row and no refusal: the result is not optional. The row reads Σ (entry + low)·x_k + Σ (entry + low)·s_i = 0 to within the errors, at every point with s = A·x. `row(ofBasicColumn:)` stays until CUT-05.15. | `theWholeRowIsAnIdentity`: on the 30 solved LPs, for every basic column, the nonbasic entries agree with `denseTableau` to 1e-8, the entry of the row's own column is within 1e-8 of 1 and those of the other basic columns within 1e-8 of 0; at 5 points per LP that are not feasible (each coordinate drawn in [−1e3, 1e3], s = A·x) the left side is 0 to within Σ error·abs(x_k) plus the rounding of evaluating it and s, both summed with their remainders in the test: the identity asks nothing of the point. On the model of `theRowErrorCoversAMissAtEveryFeasiblePoint` (CUT-04.4), with its factorization that is off by 1e-12, the row of x0 carries the entry −1e-12 on the basic column x1 with low and error 0, and its left side at (2, −500000, 0, 0.5) is 0 to 1e-18, where the row without that term is off by 5e-7. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.9 | `struct GomoryCuts.Bounds` (`lower`, `upper`: one pair per column of [A −I]) and `bounds(of lp:lower:upper:) -> Bounds` (§6.5 step 2). `lower` and `upper` are bounds of the structural columns, `lp.xl` and `lp.xu` by default; the caller's promise is that they hold at every feasible point. A structural column keeps the pair given. The logical of row i gets max(rl_i, `minActivityBelow(i)`) and min(ru_i, `maxActivityAbove(i)`) of a `RowActivity` over the pair given: the row's own side where the activity is infinite or wider. | `theBoundsOfALogicalAreTheTighterOfSidesAndActivity`: `x + y ≤ 4` with x and y in [0, 1] gives the logical [0, 2]; with y in [0, +∞) it gives [0, 4]; `1 ≤ x − y` with both in [0, 3] gives [1, 3]; a row with both sides infinite gets both activity bounds over bounded columns and none over a free column; for `0.1·x + 0.2·y ≤ 5` with x and y in [0, 1] the upper bound is 0.30000000000000004, not below the exact sum of the two doubles; the structural pairs come back bit for bit, a NaN included. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.10 | `GomoryCuts.eliminate(column k:in row: inout Tableau.Row, lp:bounds:) -> Bool` (§6.5 step 2) for a structural column k with an entry in the row. Among the rows i of column k in which every other column has a finite bound in `bounds` and whose logical has one, take the largest abs(a_ik), the lowest i on a tie; `false` when there is none. q = fl(entry_k / a_ik); ε = (abs(the remainder of that division, by one FMA) + abs(low_k) + error_k) / abs(a_ik), every operation upward. Each structural column j ≠ k of row i has −q·a_ij added to its entry (the product with its remainder, the sum with its own, what the low part loses into `error`) and ε·abs(a_ij) added to its `error`; a column that had no entry gets one. The logical of row i becomes −ρ_i + q with the remainder of that sum in `low` and ε in `error`. Column k leaves the row: for the vector ρ − q·e_i with the exact q = α_k / a_ik its coefficient is 0 by algebra. Anything that is not finite gives `false` and leaves the row as it was. | `aColumnWithoutABoundIsEliminatedExactly`: columns x0 integer [0, 10], x1 continuous and free, x2 integer [0, 10], x3 continuous [0, 1e9], x4 continuous [0, 10], rows `x0 + x1 + 0.25·x2 + x4 = 2.5` and `3·x1 − x3 = 0`, the row of x0 for ρ = (1, −fl(1/3)), in which x1 has the entry 2⁻⁵⁴: row 1 is chosen (abs(a) = 3 against 1); afterwards x1 has no entry, x3 has the entry fl(1/3) with a low part within 1e-33 of 2⁻⁵⁴/3 and an `error` that is not 0 and at most 1e-32, the logical of row 1 the same numbers, and the left side of the row is 0 within its bounds at 5 points with x1 = ±1e12 (before, the row had 2⁻⁵⁴·x1 = ±5.6e-5 there on a column it cannot bound); a column each of whose rows holds another column without a bound gives `false`; a row with both sides infinite and an activity that is not bounded does not qualify; a row that is not chosen is not touched. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.11 | `enum GomoryCuts.Refusal: Hashable` (`fraction`, `unbounded(column: Int32)`, `notFinite`, `trivial`, `noTerm`, `continuousBasicColumn`, `cleaned`); `struct GomoryCuts.Shifted` (`terms`, each with `column`, `coefficient` a′, `error` = abs(low) + error of the entry, upward, `bound`, `atUpper`, `isInteger`, `isBasic`, `range` = upper − lower, upward, +∞ when one is infinite, and `distance` t*: 0 for a nonbasic column, for a basic one its distance from `bound` at `x`, a row's activity for a logical, never below 0; `fraction` f₀; `valueError` δ) and `shifted(_ row: Tableau.Row, lp:basis:x:bounds:integer:) -> Result<Shifted, Refusal>` (§6.5 step 2). Per entry: a `.fixed` column whose two bounds are equal goes to β only, and one whose bounds differ (the bounds given are wider than those the LP was solved with) is measured like a basic column; a nonbasic one is measured from the bound its status names, from the other where that is infinite; a basic one from its finite bound nearer to its value, the lower on a tie; a column with no finite bound takes no part when it is flagged integer and its entry is an exact integer (low and error 0), else `eliminate` (every elimination before any term is built), else `.failure(.unbounded)`. `isInteger` is the flag and an integral bound. β = −Σ (entry + low)·bound over the terms and the fixed columns, as a pair with the accounting of CUT-05.7; δ = what that sum lost + Σ error·abs(bound) + 2⁻⁵⁴ where taking the fraction rounds, summed upward; f₀ = (high − floor(high)) + low, brought into [0, 1); `.failure(.fraction)` when `gomoryFraction(f₀)` is `nil`; `.failure(.notFinite)` for an entry, an error, a product or a sum that is not finite. `integer` defaults to `integerFlags(of:)`, `bounds` to `bounds(of: lp)`. | `everyColumnOfTheRowIsShifted`: a hand-built row with one nonbasic column at each bound has a′ = entry at lower and −entry at upper, distance 0; a basic column in [−4, 10] is measured from −4 at the value 1 (distance 5, range 14), from −4 at 3 (the tie) and from 10 at 8 (at upper, a′ = −entry, distance 2); a basic column in [0, +∞) at 30 from 0 with an infinite range; a column `.atLower` whose lower bound is −∞ and upper 5 from 5; a free integer column with the entry exactly 1 gives no term and no refusal; with a low part of 2⁻⁶⁰ and no row that qualifies it gives `.unbounded` with its column; `theFractionComesFromTheBoundsOfEveryColumn`: on the model of CUT-05.10 with x1 in [−1e9, 1e9] the fraction of x0's row is 0.5 + 2⁻⁵⁴·1e9 = 0.5000000555111512 to 1e-15 with `valueError` below 1e-20, and with [−1e15, 1e15] it is 0.5555111512312578 to 1e-12; for x₀ integer in [0, 10] basic and the row `0.01·x₀ ≥ 0.005` nonbasic at lower the fraction is 0.5 whether the point has x₀ = 0.5 or 0.49999. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.12 | `struct GomoryCuts.GomoryRow` (`terms: [(column: Int32, gamma: Double, atUpper: Bool, bound: Double)]`, `fraction`, `valueError`, `dropped`, `basicColumn`) and `gomoryRow(_ row: Tableau.Row, lp:basis:x:bounds:integer:) -> Result<GomoryRow, Refusal>` (§6.5 step 3): `shifted`, then for every term, those of the basic columns included, γ by `gamma(integer:f0:)` or `gamma(continuous:f0:)` on `coefficient`, raised by `error / min(f₀, 1 − f₀)` and stepped `.nextUp`; a γ that is exactly 0 with an `error` of 0 is no term; `.failure(.trivial)` when `valueError ≥ min(f₀, 1 − f₀)`; `.failure(.notFinite)` for a γ that is `nil` or not finite; `.failure(.noTerm)` when no term is left. `dropped` is 0 in this step. The function of CUT-05.6 with the same name stays until CUT-05.15. | `theCutOfAWholeRowCarriesItsBasicTerms`: on the textbook example of CUT-05.6 both rows give 2/7 and 1/3 to 1e-9 on the two nonbasic logicals at f₀ = 0.3 to 1e-12, and every other term is below 1e-13; on the model of CUT-05.8 with its factorization that is off, the row of x0 has f₀ = 0.499999 to 1e-12 and the terms 2e-12 on x1 (measured from −1e6, distance 1e6), 0.500001 on x2 and 2.000002 on x3, each to 1e-6 relative, and Σ γ_j·t_j ≥ 1 holds at each of the 13 feasible integer points of the grid of that model, where the cut of the plain formula on the row without x1's term (0.5·x2 + 1.999998·x3 ≥ 1, worked out in the test) is violated at (2, −500000, 0, 0.5) by 1e-6; a row whose fraction is outside the range gives `.fraction`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.13 | The small terms (§6.5 step 3), in `gomoryRow`: `GomoryCuts.termFloor` = 2 / `Cut.maxDynamism`; floor = `termFloor` × the largest γ. For each term with γ below the floor: the cost of dropping is γ·(range − distance), where the range is finite, and the cost of raising is (floor − γ)·distance; the term is dropped when dropping costs less (left out, and γ·range is added to `dropped`, with `productUpward` and `sumUpward`), and otherwise its γ becomes the floor. `.failure(.trivial)` when `valueError / min(f₀, 1 − f₀) + dropped`, summed upward, is 1 or more; `.failure(.noTerm)` when no term is left. | `aSmallTermIsDroppedOrRaisedByItsCost`: on the model of CUT-05.8 x1's term is dropped and `dropped` is 3.999992e-6 to 1e-6 relative; on the model of CUT-05.10 with x1 in [−1e9, 1e9] `dropped` is 2.2204e-7 to 1e-4 relative, and with [−1e15, 1e15] it is 0.199856 to 1e-5; with the rows `x0 + x1 + 0.25·x2 + c·x3 = 2.5` and `3·x1 − K·x3 = 0`, K = 2³², c = 1 − fl(1/3)·K, x1 in [0, +∞) basic at 0, x1's term is raised to the floor 4e-6 and `dropped` is 0; with x1 basic at 30 it is raised and the left side at the LP point is 1.2e-4 to 1e-3 relative; a nonbasic column in [0, +∞) with γ = 1.1e-16 is raised; a term exactly at the floor is not touched; with equal costs the term is raised. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.14 | `Cut.clean(against:minEfficacy:at:lower:upper:)` (§6.7; `lower` and `upper` are the bounds it works against, the lp's by default): `Cut.floorRatio` = 2 / `maxDynamism` takes the place of `dropRatio`. With floor = `floorRatio` × the largest coefficient in magnitude, a coefficient a_j below the floor is dropped (as before: `lower` falls by a_j·upper_j for a_j > 0 and by a_j·lower_j for a_j < 0) or raised to the floor in magnitude with its sign (for a_j > 0 `lower` moves by (floor − a_j)·lower_j; for a_j < 0 by −(floor − abs(a_j))·upper_j; rounded toward the weaker cut). The cost of dropping is abs(a_j) × the distance of x_j from the bound it is dropped at, the cost of raising (floor − abs(a_j)) × its distance from the other; the cheaper is used, dropping on a tie; where one of the two bounds is infinite, the one that is left; with neither, `nil`. The dynamism test stays as a guard. | `aSmallCoefficientIsDroppedOrRaised`: for `x0 + 1e-9·x1 ≥ 1` with x0 in [0, 10]: with x1 in [0, 10] at x1 = 0 the coefficient becomes 2e-6 and `lower` stays; at x1 = 10 the term is dropped and `lower` falls by exactly fl(1e-9 × 10); with x1 in [0, +∞) it is raised; in (−∞, 10] dropped; in [−5, +∞) raised and `lower` falls by 5 × (2e-6 − 1e-9) to 1e-12 relative; x1 free gives `nil`; the mirror for −1e-9; a cut with a coefficient of 1e-8 of the largest, which the first rule rejected, is returned; at the corners of the box and at the point, each cleaned cut holds wherever the cut before cleaning holds. The tests of CUT-03.4 and CUT-03.5 are rewritten for the rule: `aDroppedTermWeakensTheCutByItsBound` at a point where dropping is the cheaper, `aSmallTermOnAFreeColumnRejectsTheCut` in place of `aDroppedTermOnAnUnboundedColumnRejectsTheCut`, and `dynamismRejects` on a free column. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.15 | The first design leaves the code. Removed: `Tableau.row(ofBasicColumn:)` as it was, `rowError(ofBasicColumn:)`, `weight`, `hopelessRowError`, `dot`, `GomoryCuts.TableauRow`, `ShiftedRow`, `shifted(row:lp:basis:integer:)` and the `gomoryRow` of CUT-05.6; `wholeRow` is renamed `row`. Their tests are ported to the new functions where the claim still stands (`tableauRowsMatchTheDenseComputation`, `anExactSumCarriesNoBound`, `theTableauRowCarriesTheBasicValue`, `theShiftFlipsColumnsAtUpper`, `anEntryWithinItsRoundingBoundIsKeptWithItsBound`, `theRightHandSideComesFromTheBounds`, `theTextbookExampleGivesThePublishedCut` under the name `theTextbookExampleGivesItsCut`, `theRaisedCoefficientCoversTheEntrysRounding`, `theCutOfARowCarriesItsFractionAndItsError`) and removed where the claim was about the error of the row (`theRowErrorWeighsABasicColumnByItsBounds`, `aCorrectlyFactoredBasisKeepsItsRowsWhateverTheBounds`, `theRowErrorCoversAMissAtEveryFeasiblePoint`: what they proved is proved again in CUT-05.8 and CUT-05.16); `aFreeNonbasicColumnDisqualifiesTheRow` becomes `aFreeNonbasicColumnIsEliminatedOrRefused`. The doc comments of `Tableau` and `GomoryCuts` say what the code does now. | Filter `CutTests` is green; `grep -rn -E "rowError[^a-zA-Z]" Sources/ZTronLPBranchAndBound` and the same for `hopelessRowError` print nothing; the names of the tests removed and of the tests ported are in a note of the step (`STEPS.jsonl`). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-05.16 | Test only: the owner's two claims at the level of the cut's row, and the gap of the first design. Every left side is evaluated with its remainders, and a point is feasible when its rows hold within the rounding of evaluating them. | `aCorrectlyFactoredBasisKeepsItsCutsWhateverTheBounds` (healthy input is not refused): on the 30 solved LPs, every structural column flagged integer, the bounds of every basic structural column widened to [−1e9, 1e9] and the basis factored by the product's own factorization, `gomoryRow` succeeds for every basic structural column whose fraction it finds in [0.01, 0.99], and `valueError / min(f₀, 1 − f₀) + dropped` is below 1e-3 on each (the largest measured is in the test's comment); on the model of CUT-05.10 with x1 in [−1e9, 1e9], [−1e12, 1e12] and [−1e15, 1e15] it succeeds with the right-hand side above 1 − 3e-7, 1 − 3e-4 and 0.80 (the first design refused the row at 1e9 by its first filter and at 1e15 by its second), is violated at the LP point (2.5, 0, 0, 0, 0) by the whole right-hand side, and holds at every feasible integer point of the grid x0 and x2 ∈ 0…10, x4 ∈ {0, 0.25, …, 10} with x1 and x3 from the rows; `theRowOfASolveThatIsOffStillGivesAValidCut` (the defect is repaired): on the model of CUT-05.8 with its factorization that is off, `gomoryRow` succeeds, the cut Σ γ_j·t_j ≥ 1 − `dropped` − `valueError / min(f₀, 1 − f₀)` holds at each of the 13 feasible integer points with a least slack of 5.0e-6 to 1e-2 relative and is violated at the LP point by 0.999996 to 1e-6; `theGapOfTheFirstDesignIsClosed`: on the model of CUT-05.13 at K = 2³² and K = 2⁴⁰, with the row of the product's own factorization, the cut holds to 1e-12 at every feasible integer point of the grid x0 and x2 ∈ 0…10 with x3 and x1 from the rows, where the cut of the first design (the same row without x1's term, worked out in the test) is violated by 7.9e-8 and 2.0e-5 to 1e-2 relative; `aNoiseTermOnAColumnWithoutAFarBoundKeepsItsCut`: the model of CUT-05.10 with x1 in [−1e9, 1e9] and one more nonbasic column in [0, +∞), continuous with the entries (1, 3) or integer with (0, 3): the row succeeds and the column's term is at the floor. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### CUT-06 — Gomory: back to structural columns
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift`, `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`. · *Design:* §6.5 · *Needs:* CUT-05, CUT-03

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-06.1 | `substituteStructurals`: replace t_j by `x_j − bound` (at lower) or `bound − x_j` (at upper) for structural j, with the bound the term carries (CUT-05.12), never read again from the problem; accumulate coefficients in a dense scatter array and the constant in a scalar, each with the rounding it has taken (§6.5 step 4): `coefficientError[k]` and `constantError`, the remainders of every product (by FMA) and of every addition (by an error-free sum), in magnitude, summed upward. A coefficient that is one ±γ_j is exact. | `structuralShiftsAreSubstituted` (filter `CutTests`): `2·t₁ + 3·t₂ ≥ 1` with x₁ at lower 1 and x₂ at upper 4 becomes `2x₁ − 3x₂ ≥ −9` with no rounding recorded; with γ = 0.1 at a lower bound 3 `constantError` is 2⁻⁵⁵, the remainder of 0.1 × 3. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-06.2 | `substituteLogicals`: for logical n+i, t = `s_i − bound` or `bound − s_i` with the bound the term carries and `s_i = a_i·x`, expanded through row i of the transpose into the same scatter array with the same accounting: each product γ·a_ik and each addition leaves its remainder in `coefficientError[k]`, each γ·bound in `constantError`. | `logicalShiftsAreSubstituted`: a cut on the logical of `x + y ≤ 4` at upper with γ = 2 becomes `−2x − 2y ≥ −7` with no rounding recorded; with γ = 0.1 on the logical of `3x + y ≤ 4` the `coefficientError` of x is 2⁻⁵⁵. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-06.3 | `gomoryCut(fromRow:lp:basis:x:bounds:integer:minEfficacy:) -> Result<Cut, GomoryCuts.Refusal>`: `gomoryRow` (CUT-05.12; its refusal is passed on), steps 1–2, collect the structural terms whose coefficient or `coefficientError` is not zero, constants to the right, `Cut(…atLeast:family: .gomory)`, `setEfficacy(at: x)`; `.failure(.continuousBasicColumn)` when the basic column of the row is not flagged integer (the flags of CUT-05.3: `gomoryRow` assumes it and cannot see it). | `theTextbookCutInStructuralSpace`: the example of CUT-05.6 gives `−(50/21)·x₀ − (20/21)·x₁ ≥ −110/21` (that is `5x₀ + 2x₁ ≤ 11`), coefficients and right-hand side to 1e-9; a row whose basic column is continuous gives `.continuousBasicColumn`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-06.4 | Finish `gomoryCut`. First the substitution's rounding is put on the cut's weak side (§6.5 step 4): a coefficient with `coefficientError` E > 0 moves to `c + E` when the lower bound of its column in `bounds` is finite, taking `2·E·max(0, −lower)` off `lower`, else to `c − E` when its upper bound is finite, taking `2·E·max(0, upper)` off, and gives `.failure(.unbounded)` on a column with neither; `constantError` comes off `lower`; every step rounds toward the weaker cut. Then the cut is relaxed by what its derivation measured (§6.5 steps 2 and 3): `valueError / min(f₀, 1 − f₀) + dropped + GomoryCuts.formulaRounding` (8 × ulp(1): the rounding of the γ formula, CUT-05.6) comes off `lower`, rounded toward the weaker cut; nothing is refused here for the size of it (CUT-05.13 has refused the row whose relaxed cut would be trivial). Then `Cut.clean(against:minEfficacy:at:lower:upper:)` with the structural bounds of `bounds`, whose efficacy test sees the relaxed cut; its `nil` is `.failure(.cleaned)`. | `theCutIsViolatedByTheLPOptimum`: on the textbook example the violation at x* equals `1 − Σ γ·t*` times the scaling the substitution implies, to 1e-9; `theSubstitutionsRoundingWeakensTheCut`: with a coefficient error E on a column in [0, 1e9] the coefficient rises by E and `lower` stays; on a column in [−5, ∞) `lower` drops by 10·E; on a free column the result is `.unbounded`; `aRowsErrorRelaxesTheCutAndDoesNotRefuseIt`: with `valueError` 9e-9 and f₀ = 0.25 `lower` drops by 3.6e-8 (to the rounding of that quotient) and the cut is returned; with `dropped` 1e-4 beside it `lower` drops by that much more; with both 0 only `formulaRounding` comes off; `aCorrectlyFactoredBasisWithLargeBoundsYieldsItsCut` (healthy input is not refused): columns x0 integer [0, 10] and x1 continuous [−1e9, 1e9] basic, x2 integer [0, 10], x3 continuous [0, 1e9] and x4 continuous [0, 10] at lower, rows `x0 + x1 + 0.25·x2 + x4 = 2.5` and `3·x1 − x3 = 0`, the basis factored by the product's own factorization: `gomoryCut` returns a cut with coefficients 0.5 on x2, 2/3 on x3 and 2 on x4 to 1e-6, no term on x1 and `lower` in [1 − 1e-5, 1], violated at the LP point (2.5, 0, 0, 0, 0) by more than 0.99 and holding at every feasible integer point of the grid x2 ∈ 0…10, x3 ∈ {0, 0.75, 1.5, 3}, x4 ∈ {0, 0.25, …, 10} (the first filter of the first design refused this row); with x1 in [−1e15, 1e15] a cut is returned too, with `lower` in [0.79, 0.81], violated at the LP point by more than 0.79 and holding on the same grid (the first design handed out no row at such bounds); `theCutOfARowWithAMissHoldsAtEveryFeasiblePoint` (the defect is repaired): the model and the off factorization of `theRowErrorCoversAMissAtEveryFeasiblePoint` (CUT-04.4): the cut of the plain formula on the row without its basic terms (0.5·x2 + 1.999998·x3 ≥ 1, worked out in the test) has its left side below 1 − 9e-7 at the feasible integer point (2, −500000, 0, 0.5), violated there by more than the 2e-9 that §6.7's fixed relaxation covers; the cut `gomoryCut` returns holds at that point and at each of the 13 feasible integer points of the grid of that test, and is violated at the LP point (2.5, 0, 0, 0) by more than 0.99. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-06.5 | Test only: enumerate every integer point of the textbook example in its bounds with nested loops. | `theTextbookCutHoldsAtEveryIntegerPoint`: the cut holds to 1e-9 at every integer-feasible point. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### CUT-07 — Gomory separator, validity by enumeration
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift`, `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`. · *Design:* §6.5 · *Needs:* CUT-06, X-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-07.1 | `gomoryCandidates(lp:basis:x:) -> [Int32]`: basic integer columns with a fraction in [0.01, 0.99], ordered by the distance of f₀ from 0.5, smallest first, ties to the lower column. | `candidatesAreMostFractionalFirst` (filter `CutTests`): values 2.5, 3.4, 1.1, 7.6 order as columns of 2.5, then 3.4 and 7.6 by index, then 1.1. | Fable 5.2 · high | no |
| CUT-07.2 | `gomoryCuts(lp:basis:x:bounds:limit:minEfficacy:) -> (cuts: [Cut], refused: [GomoryCuts.Refusal])`: one `Tableau`, one `GomoryCuts.Bounds` and one set of integer flags, at most `limit` candidate rows tried in that order, each through `gomoryCut(fromRow:lp:basis:x:bounds:integer:minEfficacy:)`; the cuts are returned, and beside them the refusal of every row that gave none, in the order tried (§6.5 step 3: a refusal is counted, never silent); both empty when the tableau cannot be factored. | `theSeparatorRespectsItsLimit`: with `limit` 1 at most one cut; an integral LP optimum gives no cut and no refusal; the textbook example gives at least one cut; `cuts.count + refused.count` is the number of rows tried. | Fable 5.2 · high | no |
| CUT-07.3 | Test only: 200 `InstanceGenerator.randomMILP` instances (pure integer, at most 12 columns; debug 40), cuts separated from the LP optimum of `Simplex(.dual, presolve: false)`. | `gomoryCutsAreValidByEnumeration`: every cut holds to 1e-7 at every point of `IntegerEnumeration.feasiblePoints`. | Sonnet 5.5 · high | no |
| CUT-07.4 | Test only, same instances. | `aFractionalOptimumIsCutOff`: whenever the LP optimum is fractional on an integer column, at least one returned cut has `violation(at:) > 0` there. | Sonnet 5.5 · high | no |
| CUT-07.5 | Test only: call the separator twice on each of 50 instances. | `theGomorySeparatorIsDeterministic`: the two results are equal element for element (columns, coefficients, `lower`, bit for bit). | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### CUT-08 — Knapsack rows
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift` (new), `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`. · *Design:* §6.6 · *Needs:* CUT-03

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-08.1 | `struct KnapsackRow` (`items: [(column: Int32, weight: Double, complemented: Bool)]`, `capacity`); `knapsackRow(row:upperSide: true, lp:)` for a row `Σ a_j·x_j ≤ ru` on binary columns with a_j > 0. | `aPureKnapsackIsExtracted` (filter `CutTests`): `3x + 4y + 5z ≤ 8` over binaries gives weights 3, 4, 5 and capacity 8. | Fable 5.2 · high | no |
| CUT-08.2 | The lower side: a finite `rl` gives `Σ (−a_j)·x_j ≤ −rl`; a ranged row yields one `KnapsackRow` per finite side. | `bothSidesOfARangedRowAreExtracted`: `2 ≤ x + y + z ≤ 2.5` gives two rows; the lower side goes on to step 3 with all weights negative. | Fable 5.2 · high | no |
| CUT-08.3 | Complement binaries with a negative coefficient: x → 1 − x̄, weight −a_j, capacity −= a_j, `complemented = true` (§6.6). | `negativeCoefficientsAreComplemented`: `3x − 2y ≤ 2` gives weights 3 and 2 (y complemented) and capacity 4. | Fable 5.2 · high | no |
| CUT-08.4 | Every non-binary column is replaced by the bound that weakens the row (`xl_j` for a_j > 0, `xu_j` for a_j < 0), moved into the capacity; an infinite bound gives `nil`. | `aBoundedContinuousColumnIsSubstituted`: `3x + 4y + w ≤ 9`, w in [1, 5], gives capacity 8; `anUnboundedColumnSkipsTheRow` gives `nil`. | Fable 5.2 · high | no |
| CUT-08.5 | Return `nil` when no binary is left, when the capacity is negative, or when the weights sum to at most the capacity (no cover exists). | `rowsWithoutACoverAreSkipped`: a row with no binaries, `x + y ≤ 5` over binaries, and a row whose capacity ends below 0 all give `nil`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### CUT-09 — Cover cuts
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift`, `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`. · *Design:* §6.6 · *Needs:* CUT-08, X-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-09.1 | `greedyCover(_ k: KnapsackRow, x:) -> [Int]?`: with x̂_j = x_j, or 1 − x_j when complemented, take items by increasing `(1 − x̂_j) / weight` (ties lower column) until the weights exceed the capacity. | `theGreedyCoverExceedsTheCapacity` (filter `CutTests`): on `3x + 4y + 5z ≤ 8` at (1, 1, 0.2) the cover is {x, y, z}. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-09.2 | `minimalCover`: drop items, largest `(1 − x̂_j)` first, while the remaining weights still exceed the capacity. | `theCoverIsMinimal`: removing any one item of the result brings the weight to at most the capacity, on the example and on 100 random knapsacks. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-09.3 | `extended(cover:)`: add every item whose weight is at least the largest weight in the cover. | `theExtensionAddsHeavyItems`: on `5a + 5b + 6c + 9d ≤ 10` with cover {a, c} the extension adds d and not b. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-09.4 | `coverCut(_:cover:extension:)`: `Σ_{E(C)} x̂_j ≤ size(C) − 1`, mapped back through the complementation (x̂ = 1 − x moves 1 to the right), built with `Cut(…atMost:family: .knapsackCover)`. | `theCoverCutMapsBackThroughComplementation`: a cover holding complemented y gives `x − y ≤ 0` for cover {x, ȳ}. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-09.5 | `coverCuts(lp:x:minEfficacy:) -> [Cut]`: every row, both sides, steps 1–4; a cut is kept when `violation(at: x) > 1e-6` and `Cut.clean(against:minEfficacy:at:)` does not reject it (§6.7 holds for every cut; `clean` stores the efficacy that selection orders by, and does not relax a cover cut). | `aFractionalKnapsackOptimumIsCutOff`: on a knapsack whose LP optimum is fractional, at least one returned cover cut is violated by it. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-09.6 | Test only: 200 binary instances with knapsack rows (debug 40), covers separated from the LP optimum. | `coverCutsAreValidByEnumeration`: every cut holds to 1e-7 at every point of `IntegerEnumeration.feasiblePoints`. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### CUT-10 — Selection
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/CutPool.swift` (new), `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`. · *Design:* §6.7 · *Needs:* CUT-03

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-10.1 | `struct CutPool`: `mutating add(_ cut: Cut)`; a cut with the same columns as a stored one and coefficients and `lower` equal to 1e-9 relative is not stored again (§6.7). | `identicalCutsAreOneCut` (filter `CutTests`): adding a cut twice, and once more scaled by (1 + 1e-12), leaves `count == 1`. | Fable 5.2 · high | no |
| CUT-10.2 | `ordered() -> [Cut]`: efficacy descending, ties by family, then columns lexicographically, then `lower`, then coefficients — a total order. | `thePoolOrderIsTotal`: 60 random cuts, 12 of them with equal efficacy, come out in the same order from 20 shuffled insertions. | Fable 5.2 · high | no |
| CUT-10.3 | `select(_ options: Cuts) -> [Cut]`: walk `ordered()`; skip a cut whose `cosine(with:)` to any chosen cut exceeds `options.maxParallelism`. | `nearlyParallelCutsAreSkipped`: of two cuts with cosine 0.95 the more efficacious is chosen alone; with cosine 0.85 both are chosen. | Fable 5.2 · high | no |
| CUT-10.4 | Stop `select` at `options.maxCutsPerRound` chosen cuts. | `selectionIsCapped`: 150 cuts on disjoint supports select exactly 100, the 100 most efficacious. | Fable 5.2 · high | no |
| CUT-10.5 | Test only. | `selectionDoesNotDependOnInsertionOrder`: 20 shuffles of 60 random cuts select equal arrays; an empty pool selects `[]`. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### CUT-11 — Re-solving with appended rows
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift` (new), `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`. · *Design:* §6.3 · *Needs:* CUT-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-11.1 | `extension Basis { func extended(byRows k: Int) -> Basis }`: k statuses `.basic` appended after the logicals (§6.4). | `anExtendedBasisHasTheNewLogicalsBasic` (filter `CutTests`): the count grows by k and the number of basic entries is m + k. | Fable 5.2 · high | no |
| CUT-11.2 | `augmented(_ lp: CompiledLP, with cuts: [Cut], firstName: Int) -> CompiledLP` through `appendingRows`: each cut as `(columns, coefficients, lower, +∞)`, named `cut<firstName>`… | `cutsBecomeRows`: 3 cuts give m + 3 rows with the cuts' entries and lower bounds, and upper bounds `+∞`. | Fable 5.2 · high | no |
| CUT-11.3 | `static func resolveBudget(m:n:) -> Int` = `4 * max(1_000, 10 * (m + n))` (§6.3). | `theResolveBudgetIsFourNodeBudgets`: (10, 20) gives 4,000; (500, 1,500) gives 80,000. | Fable 5.2 · high | no |
| CUT-11.4 | `resolve(lp:from:context:gate:) async throws -> SimplexOutcome`: `Simplex(.dual, presolve: false).makeEngine(for:context:)`, `run(method: .dual, warmStart: .basis(extended), cutoff: nil, iterationLimit: budget, gate:)`. | `aResolveAfterOneCutIsOptimal`: on 5 solved LPs, after one violated row is appended, the outcome is `.optimal` and the row holds at its point. | Fable 5.2 · high | no |
| CUT-11.5 | Test only: 30 solved LPs (debug 10), one violated row appended to each. | `theResolveEqualsAColdSolve`: the objective equals a cold `Simplex(.dual, presolve: false)` solve of the augmented LP to 1e-9, in fewer pivots. | Sonnet 5.5 · high | no |
| CUT-11.6 | `resolve` returns the outcome for `.infeasible` and `.iterationLimit` as it is; only a `StopSignal` is thrown. | `aContradictoryRowMakesTheResolveInfeasible`: appending `x ≥ xu + 1` gives `.infeasible`; a budget of 1 iteration gives `.iterationLimit`, not an error. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### CUT-12 — The loop
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`. · *Design:* §6.3 · *Needs:* CUT-07, CUT-09, CUT-10, CUT-11, PRP-01
*Note:* once STB-03 exists, the bound of each round is `CompiledLP.dualBound(y:tolerance:)` of the re-solve's duals instead of its objective; this is not a dependency.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-12.1 | `struct CutLoopResult` (`lp`, `x`, `basis`, `bound`, `cuts`, `summary`, `infeasible`); `runCutLoop(lp:x:basis:objective:options:context:gate:)`: a round is the enabled separators → `CutPool` → `select`; an empty selection ends the loop. Before the first round a `LinearPropagator` on `lp` is propagated once (`propagate(workLimit:)`, PRP-01.5); when it ends `.consistent` or at its limit its column bounds are the `bounds` of the Gomory separator in every round (§6.5 step 2: they hold at every feasible point), otherwise the lp's own are; a column whose propagated bounds pass each other (§8.2 leaves a continuous column crossed within its allowance) keeps the lp's own. | `anIntegralRootNeedsNoRound` (filter `CutTests`): an LP whose optimum is integral returns 0 rounds, the same LP and `summary.rounds == 0`. | Fable 5.2 · high | no |
| CUT-12.2 | In the round: `augmented`, `resolve`, take the new x*, basis and bound; count rounds, cuts separated and applied per family, the Gomory rows refused per reason (`GomoryCuts.Refusal`, a column's index left out of the key), LP iterations and seconds in the `CutSummary`. | `oneRoundRaisesTheBound`: on a knapsack model `rootBoundAfter > rootBoundBefore` and `applied` equals the number of rows added. | Fable 5.2 · high | no |
| CUT-12.3 | Stops: `options.maxRounds`; a re-solve that is `.infeasible` sets `infeasible = true`; a re-solve at its budget ends the loop with the LP, point and cuts of the previous round. | `theLoopStopsAtMaxRounds` (`maxRounds` 2 gives at most 2 rounds), `anInfeasibleCutLPIsReported`, `aResolveAtItsBudgetKeepsThePreviousRound`. | Fable 5.2 · high | no |
| CUT-12.4 | Stall stop: end when the bound moved by less than `1e-4·max(1, abs(bound))` in each of the last three rounds. | `theLoopStopsWhenTheBoundStalls`: a stub separator that returns valid, barely violated cuts ends the loop after exactly three stalled rounds. | Fable 5.2 · high | no |
| CUT-12.5 | `gate.check()` once per round; a `StopSignal` from it or from `resolve` is caught and the loop returns what it has (§3.2). | `aStopInsideTheLoopIsNotAnError`: with the stop flag set before the call the loop returns 0 rounds without throwing. | Fable 5.2 · high | no |
| CUT-12.6 | Test only: 50 small MILPs (debug 15). | `theLoopIsValidOnSmallModels`: the bound never decreases between rounds; rounds ≤ `maxRounds`; every applied cut holds at every enumerated point; the optimum by enumeration is feasible for the final LP to 1e-7. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### CUT-13 — Dropping slack cuts
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`. · *Design:* §6.4 · *Needs:* CUT-12

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-13.1 | `bindingCuts(of result: CutLoopResult, originalRows m: Int) -> [Int]`: indices of the appended rows whose logical is not `.basic` in the final basis (§6.4). | `slackCutsAreIdentified` (filter `CutTests`): on a loop result with one binding and one slack cut only the binding index is returned. | Fable 5.2 · high | no |
| CUT-13.2 | `droppingSlackCuts(_ result:original:) -> CutLoopResult`: `augmented(original, with: binding cuts)`; basis = the statuses of the original n + m entries followed by those of the kept logicals. | `onlyBindingCutsRemain`: every cut row of the returned LP has a nonbasic logical, and the basis has m + kept basic entries. | Fable 5.2 · high | no |
| CUT-13.3 | Test only: 30 loop results (debug 10). | `droppingKeepsTheOptimum`: the reduced LP has the same optimum to 1e-9, and `Simplex(.dual, presolve: false)` warm-started with `.basis` is optimal in 0 pivots. | Sonnet 5.5 · high | no |
| CUT-13.4 | `runCutLoop` ends with `droppingSlackCuts`; `summary.kept` is the number of cuts left. | `theSummaryCountsKeptCuts`: `kept` equals the returned LP's rows minus the original m, and `kept ≤` the total applied. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### CUT-14 — Wiring into the search
*Files:* `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Tests/ZTronLPBranchAndBoundTests/BranchAndBoundTests.swift`. · *Design:* §6.8 · *Needs:* CUT-13

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-14.1 | In `search`, after an optimal root LP: when `cuts.gomory` or `cuts.knapsackCover`, the model has integer columns and `rootResult.state` is a `Basis`, call `runCutLoop`; keep only its summary for now. | `theCutLoopRunsAtTheRoot` (filter `BranchAndBoundTests`): a knapsack model with `cuts: .default` has `analysis.cuts.rounds > 0`; with `.none` the summary is `.empty`. | Fable 5.2 · high | no |
| CUT-14.2 | Build the workers (`engine.makeWorker(lp:context:)`) and `TreeSearch` on the loop's LP; root state = the loop's basis; root objective, x and reduced costs from its last re-solve. | `cutsDoNotChangeTheOptimum`: 30 small MILPs (debug 10) have the same optimum with cuts on and off, equal to enumeration to 1e-6. | Fable 5.2 · high | no |
| CUT-14.3 | A loop result with `infeasible == true` returns `.infeasible` with the root analysis. | `anInfeasibleCutLPEndsTheSearch`: `2x + 2y = 3` over integers in [0, 3] answers `.infeasible` with `cuts: .default`. | Fable 5.2 · high | no |
| CUT-14.4 | Emit `.boundImproved` for every round that raised the bound; the tree's root bound is the LP value after the last round (§6.8). No event case is added. | `cutRoundsReportBoundImprovements`: a recording sink sees one `.boundImproved` per improving round, in increasing order, before the first node event. | Fable 5.2 · high | no |
| CUT-14.5 | `BranchAndBoundAnalysis.cuts` = the loop's summary; `root` stays the engine's analysis of the relaxation as given, without cuts. | `theRootAnalysisIgnoresCuts`: `analysis.root.objectiveValue` equals `cuts.rootBoundBefore` to 1e-9 and `cuts.kept` is at most the total applied. | Fable 5.2 · high | no |
| CUT-14.6 | Test only. | `aKnapsackModelNeedsFewerNodesWithCuts`: `nodesProcessed` with `.default` is below `.none`; the existing determinism tests pass unmodified with `cuts: .none`; filter `ZTronLPBranchAndBoundTests` is green. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### CUT-15 — Engines with another state type
*Files:* `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Tests/ZTronLPBranchAndBoundTests/EngineStubTests.swift`. · *Design:* §6.4 · *Needs:* CUT-14

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-15.1 | When `rootResult.state` is not a `Basis`: the loop first solves the LP with its own `Simplex(.dual, presolve: false)` to get x* and a basis, then runs as in CUT-14. | `theLoopFindsItsOwnBasis` (filter `EngineStubTests`): with a stub engine whose `State` is `Int`, `analysis.cuts.rounds > 0` on a knapsack model. | Sonnet 5.5 · medium | no |
| CUT-15.2 | After the loop, for such an engine: `engine.makeWorker(lp: augmented, context:)` and `engine.solveRoot` on the augmented LP give the root state and root values (§6.4). | `aStubEngineSolvesWithCuts`: the stub engine solves a small MILP with `cuts: .default` to the optimum known by enumeration. | Sonnet 5.5 · medium | no |
| CUT-15.3 | Test only. | `aStubEngineWithoutCutsIsUnchanged`: with `cuts: .none` the stub engine's node count and optimum equal the values recorded before CUT-14. | Sonnet 5.5 · medium | no |
| CUT-15.4 | Test only: run the suite untouched. | `swift test --filter L5LimitRetryTests` passes without a change to that file. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### CUT-16 — Liveness and determinism
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, `Tests/ZTronLPLivenessTests/L1CancellationTests.swift`, `Tests/ZTronLPBranchAndBoundTests/BranchAndBoundTests.swift`. · *Design:* §6.8 · *Needs:* CUT-14

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-16.1 | `gomoryCuts` and `coverCuts` take `gate: inout WorkGate` and call `gate.tick()` once per row tried; a `StopSignal` ends the separation with the cuts found so far (§3.2). | `aStopInsideSeparationKeepsTheCutsSoFar` (filter `CutTests`): with the stop flag set after the first row, the separator returns without throwing. | Sonnet 5.5 · medium | no |
| CUT-16.2 | A stop inside `resolve` ends the loop with the previous round; `search` then goes on and its status comes from the search as in v0.1 (§6.8). | `aDeadlineInsideTheCutLoopGivesASearchStatus` (filter `BranchAndBoundTests`): the status is `.feasible(stoppedBy:)` or `.noSolution(stoppedBy:)`, never an error. | Sonnet 5.5 · medium | no |
| CUT-16.3 | Add a case with `cuts: .default` to the cancellation-latency test of `L1CancellationTests`. | `swift test --filter L1CancellationTests`: the latency with cuts on is inside `LatencyBounds` (rule L1, p99 at most 50 ms). | Sonnet 5.5 · medium | no |
| CUT-16.4 | Test only: cancel while the loop runs, on a model whose root needs at least 5 rounds. | `finishedIsDeliveredOnceWhenTheStopLandsInTheLoop`: the recording sink sees exactly one `.finished`. | Sonnet 5.5 · medium | no |
| CUT-16.5 | Test only: `BranchAndBound(cuts: .default, deterministic: true)` twenty times on 3 small MILPs. | `twentyDeterministicRunsWithCutsAreIdentical`: status, objective, nodes, LP iterations, incumbent history and cut summary (seconds apart) are equal in all runs. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### CUT-17 — Corpus tests
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, `Tests/ZTronLPIntegrationTests/CorpusTests.swift`. · *Design:* §10 · *Needs:* CUT-14

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-17.1 | A parameterized corpus test over the MIPLIB 3 set with `BranchAndBound(cuts: .default)` and the primal node engine. | `miplib3WithCutsPrimalNodes` (filter `CorpusTests`): the ten instances reach the published optima in release; the debug subset as today. | Sonnet 5.5 · medium | no |
| CUT-17.2 | The same with `BranchAndBound(engine: Simplex(.dual), cuts: .default)`. | `miplib3WithCutsDualNodes`: the same instances reach the published optima. | Sonnet 5.5 · medium | no |
| CUT-17.3 | `static func rootCuts(_ problem:context:) async throws -> [Cut]` on `BranchAndBound` (internal): bounds-only presolve, root LP, `runCutLoop`; returns the cuts kept for the search. | `rootCutsAreExposedToTests`: on `p0033` it returns as many cuts as `analysis.cuts.kept` of a full solve. | Sonnet 5.5 · medium | no |
| CUT-17.4 | Test only: for each instance, the optimal point found with `cuts: .none`. | `keptCutsHoldAtTheKnownOptimum`: every cut of `rootCuts` holds at that point to 1e-6, on the ten instances in release and the debug subset in debug. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### CUT-18 — Benchmark lines and the default
*Files:* `Sources/ZTronLPBenchmarks/main.swift`, `Scripts/miplib/Sources/Runner/main.swift`, `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `HANDBOOK.md`. · *Design:* §11.1 · *Needs:* CUT-17, X-01, BEN-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-18.1 | Benchmark section "MIPLIB 3, cuts": per instance and node engine, nodes and seconds with `cuts: .none`. | `swift run -c release ZTronLPBenchmarks` prints the section with ten rows per engine. | Sonnet 5.5 · medium | no |
| CUT-18.2 | Add the `cuts: .default` columns: nodes, seconds, root gap closed = (bound after − bound before) / (optimum − bound before), and the Gomory rows refused, per reason. | The section prints both settings side by side and a gap-closed percentage per instance. | Sonnet 5.5 · medium | no |
| CUT-18.3 | Print the verdict of §11: every instance optimal; nodes at most half on at least 5 of 10; none more than 1.25× slower; total seconds not higher. | The section ends with one line, `cuts default: .default` or `cuts default: .none`, and the four measured figures. | Sonnet 5.5 · medium | no |
| CUT-18.4 | Runner: the environment variable `ZTRONLP_CUTS=on` or `off` selects `cuts: .default` or `.none` for the `bbdual`, `bbprimal` and `automatic` strategies. | `ZTRONLP_CUTS=on python3 -I Scripts/miplib/run-panel.py --only gt2 --strategy bbdual --limit 15` writes a record whose `cuts` field is `on`. | Sonnet 5.5 · medium | no |
| CUT-18.5 | Start the full panel twice in the background: `ZTRONLP_CUTS=off … full --label cuts-off` and `ZTRONLP_CUTS=on … full --label cuts-on`. | `python3 -I Scripts/miplib/compare.py cuts-off cuts-on` prints proved, gap and seconds per instance; the table is pasted into HANDBOOK under "Cuts on the panel". | Sonnet 5.5 · medium | no |
| CUT-18.6 | Set the default of `cuts:` in both initializers to what CUT-18.3 printed, with the four figures in a comment beside it; update the test of defaults. | `branchAndBoundDefaultsToNoCuts`, renamed for the outcome, passes; the benchmark's verdict line matches the code. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### G5 — Gate: cuts
*Steps:* G5.1 to G5.3, with their agents and reviews, in §12.3 · *Needs:* CUT-15, CUT-16, CUT-18, G0

##### CUT-19 — MIR: the base inequality and bound substitution
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift` (new), `Sources/ZTronLPTestSupport/Enumeration.swift`, `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift` (new). · *Design:* §6.10 · *Needs:* CUT-03, X-02
*Note:* the mixed oracle takes the LP solver as a closure, so `ZTronLPTestSupport` imports nothing new; the tests pass `Simplex(.dual, presolve: false)`.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-19.1 | `IntegerEnumeration.mixedOptimum(of:limit:lp:)`, `async rethrows`: an odometer over the integer columns (`nil` if one is unbounded or the box exceeds `limit`, default 20,000); the closure `lp` solves each assignment (`withColumnBounds`). | `mixedOptimumAgreesWithBranchAndBound` (filter `MIRCutTests`): on 30 small mixed models (debug 10) its objective equals that of `BranchAndBound().solve` to 1e-7, or both find nothing. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-19.2 | `IntegerEnumeration.worstCutViolation(columns:coefficients:atLeast:on:limit:lp:)`: per integer assignment, minimize `a·x` over the continuous columns (`withObjective`); the largest `atLeast − minimum` over feasible assignments, or `nil`. | `aValidCutHasNoViolation`: for `x + t ≤ 2.5`, x integer in [0, 3], t in [0, 1], the cut `−x ≥ −2` gives at most 0 and `−x − t ≥ −2.4` gives 0.1 to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-19.3 | `struct MIRBase` (`columns`, `coefficients`, `rhs`, read as Σ a_j·x_j ≤ rhs) and `mirBases(row:lp:) -> [MIRBase]`: the row with `ru` when it is finite, the negated row with `−rl` when it is finite. | `aRangedRowGivesTwoBases`: `1 ≤ x + 2y ≤ 4` gives `x + 2y ≤ 4` and `−x − 2y ≤ −1`; a free row gives none; an equality gives two. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-19.4 | `variableUpperBounds(of lp:) -> [Int32: (binary: Int32, bound: Double)]`: one scan of two-entry rows that read `x − u·y ≤ 0` on either side, x continuous, y binary, u > 0; the lowest such row of a column wins. | `variableUpperBoundsAreFound`: `x − 5y ≤ 0` gives (y, 5); `−2x + 8y ≥ 0` gives (y, 4); `x − 5y ≤ 1` and a row on two continuous columns give none. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-19.5 | `substituteContinuous`, per term a_j·x_j: a variable upper bound tight at x* (to 1e-6) gives `x = u·y − t` (y gains a_j·u, t gets −a_j); else the nearer simple bound, `x = xl + t` or `x = xu − t`, constant to `rhs`; `nil` if it is infinite. | `continuousColumnsAreSubstituted`: one hand-built row per kind gives the stated coefficients and `rhs` to 1e-12; a free continuous column gives `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-19.6 | `substituteIntegers`: `x = xl + x̄` when x* is nearer to `xl`, else `x = xu − x̄`. The result, `SubstitutedRow`, holds integer terms (column, a′, complemented, upper), continuous terms (column, c′, kind) and b′; `nil` on an infinite bound. | `integerColumnsAreShiftedOrComplemented`: `3x + 2y ≤ 12.5`, x in [1, 4] at 3.6, y in [0, 5] at 0.2 gives `−3x̄ + 2ȳ ≤ 0.5`; `substitutionPreservesTheSlack` on 100 random rows to 1e-9. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### CUT-20 — MIR: the formula, the divisor, complementation
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, `Sources/ZTronLPBranchAndBound/Cuts/Cuts.swift`, `Sources/ZTronLPBranchAndBound/Cuts/Cut.swift`, `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`. · *Design:* §6.10 · *Needs:* CUT-19
*Note:* once `Cut.origin` exists (DEF-02), this separator and the clique separator of CUT-23 fill it with the source rows and the multipliers, as the Gomory and cover separators do.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-20.1 | `relaxed(_ row: SubstitutedRow) -> RelaxedRow` (§6.10 step 2): continuous terms with c′ ≥ 0 are dropped; the others form s with weights −c′; integer terms and b′ are unchanged. | `nonnegativeContinuousTermsAreDropped` (filter `MIRCutTests`): `2x̄ + 3t₁ − 4t₂ ≤ 5` keeps `2x̄` and the weight 4 on t₂; at 1,000 random nonnegative points the relaxed row holds wherever the row does. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-20.2 | `mirRow(_ r: RelaxedRow, delta:) -> MIRRow?` (step 3): β = b′/δ, f its fraction, `nil` unless 0.05 ≤ f ≤ 0.95; integer coefficient `⌊ā⌋ + max(0, f_j − f)/(1 − f)`; each s-term gets `−weight/(δ·(1 − f))`; right-hand side ⌊β⌋. | `theFormulaMatchesTheWorkedExample`: `1.9x̄₁ + 2.25x̄₂ − s ≤ 3.75` with δ = 1 gives `1.6x̄₁ + 2x̄₂ − 4s ≤ 3` to 1e-12; b′ = 3.99 gives `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-20.3 | `divisors(_ r:at:) -> [Double]`: the distinct `abs(a′_j)` (equal to 1e-9 relative) of integer terms whose x̄* is strictly between 0 and its upper bound, largest x̄* first, at most 6. | `theDivisorListIsBoundedAndOrdered`: 9 distinct eligible coefficients give the 6 with the largest x̄*; a term at a bound contributes none; equal coefficients appear once. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-20.4 | `bestMIRRow(_ r:at:) -> (row: MIRRow, delta: Double)?`: the efficacy (violation over norm, in the substituted space) for each divisor, then for the best one divided by 2, 4 and 8; the highest positive efficacy wins, ties to the larger δ. | `halvingIsTried`: on a hand-built row where only δ/2 gives a violated cut, that cut is returned; a row with no violated cut returns `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-20.5 | Complementation pass (step 4): each integer term strictly between its bounds, in column order, is substituted the other way, and the change is kept when the efficacy of `bestMIRRow` rises by more than 1e-9. | `complementingNeverLowersTheEfficacy` on 200 random rows (debug 50); on a hand-built row, flipping one named column raises the efficacy and is kept. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-20.6 | `mirCut(base:x:lp:vubs:) -> Cut?`: steps 1–5 end to end, substitutions undone onto structural columns, `Cut(…atMost:family: .mir)`. `CutFamily.mir`; `Cuts.mir = false`; `clean` relaxes a `.mir` cut as it does a `.gomory` one. | `theCutIsEquallyViolatedInBothSpaces` (1e-9, 100 random rows); `theFixedChargeRowGivesItsCover`: `x₁ + x₂ + x₃ ≥ 5` with `x_i ≤ 2y_i` at y* = 5/6 gives `y₁ + y₂ + y₃ ≥ 3`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### CUT-21 — MIR: aggregation
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`. · *Design:* §6.10 · *Needs:* CUT-20

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-21.1 | `startRows(lp:x:) -> [(row: Int, base: MIRBase)]`: bases tight at x* (slack ≤ 1e-6·max(1, abs(rhs)); both sides of an equality) that hold an integer column with a fractional x*, most fractional column first, ties to the lower row. | `startRowsAreTightAndFractional` (filter `MIRCutTests`): a slack row and a row whose integer columns are all integral are left out; fractions 0.4, 0.5, 0.9 order as 0.5, 0.4, 0.9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-21.2 | `columnToCancel(_ base:x:lp:) -> Int32?`: among the base's continuous columns whose x* is more than 1e-6 from both bounds, the one farthest from its nearer bound (an infinite distance first), ties to the lower column. | `theFarthestContinuousColumnIsChosen`: distances 0.2, 1.5 and a free column choose the free one; without it, the 1.5 one; every column at a bound gives `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-21.3 | `partner(for:in:used:x:lp:) -> (row: Int, multiplier: Double)?`: a row not in `used` that holds the column and has a side, tight at x*, whose multiplier `−a_base / a_row` (row in ≤ form) is positive; fewest entries first. | `aTightUnusedRowIsFound`: of three rows holding the column, the used one and the slack one are skipped; an equality always qualifies, by one of its two sides. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-21.4 | `aggregate(_ base:row:multiplier:cancelling:lp:) -> MIRBase`: the base plus multiplier times the row's ≤ form, supports merged in column order, the cancelled column removed exactly. | `aggregationCancelsTheColumn`: the column is absent from the result; on 100 random pairs the result's slack equals `slack(base) + multiplier × slack(row)` to 1e-9 at random points. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-21.5 | `aggregatedMIRCuts(start:x:lp:vubs:) -> [Cut]`: `mirCut` on the start base; then at most `maxAggregation` = 4 times: `columnToCancel`, `partner`, `aggregate`, `mirCut`; every cut violated at x* by more than 1e-6 is returned. | `aggregationFindsWhatOneRowCannot`: on 100 three-period lot-sizing models built in the test (debug 20), a cut that needs at least one aggregation is found on at least 10 (debug 2); the test prints the count. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| CUT-21.6 | Test only: 100 small mixed models (debug 20; at most 5 integer columns of at most 4 values, at most 4 continuous ones), every start row, cuts separated from the LP optimum. | `aggregatedCutsAreValidByMixedEnumeration`: `worstCutViolation` of every cut is at most 1e-7; two runs return equal cuts. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### CUT-22 — MIR in the loop
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, `Scripts/miplib/Sources/Runner/main.swift`, `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`, `HANDBOOK.md`. · *Design:* §6.10 · *Needs:* CUT-21, CUT-12, BEN-02
*Note:* CUT-22.4 creates `ZTRONLP_CUTS` if CUT-18.4 has not run yet; both read `on` as `.default` and `off` as `.none`.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-22.1 | `mirCuts(lp:x:limit:) -> [Cut]`: `variableUpperBounds` once; `startRows` in order, at most `limit` of them; `aggregatedMIRCuts` for each; every cut through `Cut.clean` and `setEfficacy`. | `theMIRSeparatorRespectsItsLimit` (filter `MIRCutTests`): `limit` 1 tries one start row; an integral x* gives `[]`; the fixed-charge model of CUT-20.6 gives its cover. | Fable 5.2 · high | no |
| CUT-22.2 | `runCutLoop`: when `options.mir`, the round adds `mirCuts(lp:x:limit: options.maxCutsPerRound)` to the `CutPool`; `CutSummary` counts `.mir`; the root runs the loop when any family is on. | `mirCutsRaiseTheRootBound`: on the fixed-charge model with only `mir` on, `rootBoundAfter` exceeds `rootBoundBefore` and `applied[.mir]` is positive; with `mir` off the summary is what it was. | Fable 5.2 · high | no |
| CUT-22.3 | Test only: 200 small mixed models (debug 40), `Cuts` with only `mir` on. | `mirCutsAreValidInTheLoop`: every applied cut has `worstCutViolation` ≤ 1e-7; `BranchAndBound` reaches the objective of `mixedOptimum` to 1e-6 with `mir` on and off; twenty deterministic runs are identical. | Sonnet 5.5 · high | no |
| CUT-22.4 | Runner: `ZTRONLP_CUTS` takes `on`, `off`, or a comma list of `gomory`, `cover`, `mir`; an unknown name is an error that names it. The record's `cuts` field echoes the value and gains `rootBoundBefore` and `rootBoundAfter`. | `ZTRONLP_CUTS=mir python3 -I Scripts/miplib/run-panel.py --only aflow30a --strategy bbdual --limit 15` writes a record with `cuts` equal to `mir` and both root bounds. | Fable 5.2 · high | no |
| CUT-22.5 | Start in the background the quick panel with `ZTRONLP_CUTS=gomory,cover` (label `cuts-base`) and with `gomory,cover,mir` (label `cuts-mir`); when both have ended, compare them. | `python3 -I Scripts/miplib/compare.py cuts-base cuts-mir` prints both; HANDBOOK, "Gates of v0.2", has the root gap closed, (after − before) / (reference − before), on `aflow30a` and `a1c1s1` for both labels. | Sonnet 5.5 · medium | Opus 5.5 · high, the whole group |

##### CUT-23 — Clique cuts
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/CliqueCuts.swift` (new), `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Tests/ZTronLPBranchAndBoundTests/CliqueCutTests.swift` (new). · *Design:* §6.11 · *Needs:* PRB-02, CUT-12, CUT-14, MPR-02
*Note:* CUT-23.5 passes the presolve's table from `search`, which assumes CUT-14 and MPR-02 (both precede this group in §12.2); without a table the loop builds one from the rows.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| CUT-23.1 | `CutFamily.clique`; `Cuts.clique = false`; `orderedLiterals(table:x:) -> [Literal]`: the literals of the table's cliques whose value (x_j, or 1 − x_j when complemented) exceeds 0.05, by decreasing value, ties by (column, complemented). | `literalsAreOrderedByValue` (filter `CliqueCutTests`): values 0.5, 0.9, 0.04, 0.9 give the two 0.9 literals by column, then the 0.5 one; the 0.04 one is left out; `Cuts.default.clique` is false. | Fable 5.2 · high | no |
| CUT-23.2 | `growClique(from seed:among ordered:table:) -> [Literal]`: start with the seed; walk `ordered` and add each literal that is adjacent to every member and is not the complement of one. | `theGreedyCliqueIsAClique`: on 100 random tables every pair of the result is adjacent; on K4 less one edge, seeded at a vertex of degree 3, it has 3 members. | Fable 5.2 · high | no |
| CUT-23.3 | `cliqueCut(_ clique:) -> Cut`: plain literals get +1, complemented ones −1, and the cut is `≤ 1 − (number complemented)`, built with `Cut(…atMost:family: .clique)`. | `complementedLiteralsMoveToTheRightHandSide`: {x, ȳ} gives `x − y ≤ 0`; {x, y, z} gives `x + y + z ≤ 1`; {x̄, ȳ} gives `−x − y ≤ −1`. | Fable 5.2 · high | no |
| CUT-23.4 | `cliqueCuts(lp:x:table:limit:) -> [Cut]`: each ordered literal is a seed; a clique seen before, or contained in a clique of origin `.row`, is skipped; the cut is kept when `violation(at: x) > 1e-6`; at most `limit` cuts. | `theOddCycleWithChordsIsCutOff`: on K5 given as ten rows `x_i + x_j ≤ 1`, maximizing Σx, the LP optimum 2.5 violates the returned cut `Σx ≤ 1`, and the LP with that cut has the optimum 1. | Fable 5.2 · high | no |
| CUT-23.5 | `runCutLoop(… cliques: CliqueTable? = nil)`: when `options.clique`, the given table or one built once by `addRows(of: lp)`; cuts go to the pool; the summary counts `.clique`; `search` passes `pre.cliqueTable`; the runner accepts `clique`. | `cliqueCutsCloseTheGapOnK5`: with only `clique` on, the reported root bound after the loop is 1 and `applied[.clique]` is 1; with `clique` off the summary is what it was. | Fable 5.2 · high | no |
| CUT-23.6 | Test only: 200 set-packing models (debug 40; at most 12 binaries), `Cuts` with only `clique` on. | `cliqueCutsAreValidByEnumeration`: every cut holds to 1e-7 at every point of `IntegerEnumeration.feasiblePoints`; the optimum equals `IntegerEnumeration.optimum` with `clique` on and off; twenty deterministic runs are identical. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

#### HEU — propagation and primal heuristics

##### PRP-01 — The propagator
*Files:* `Sources/ZTronLPCore/Model/Propagation.swift` (new), `Tests/ZTronLPCoreTests/PropagationTests.swift` (new), `Sources/ZTronLPCore/Model/RowActivity.swift`, `Tests/ZTronLPCoreTests/RowActivityTests.swift`. · *Design:* §8.2 · *Needs:* X-06

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRP-01.1 | `struct LinearPropagator: Sendable`: `init(_ lp: CompiledLP, tolerances: Tolerances = .default)` keeps `lp`, working `lower`/`upper` (copies of `xl`/`xu`, except that the bounds of an integer column are rounded inward by rule 6 of §5.3 with `Tolerances.integrality`, the rounding `accepted` uses: a bound within the tolerance of an integer is that integer; an integer column whose rounded bounds cross is left crossed for `propagate` to report), a `RowActivity` (X-06) over those working bounds, a flagged row `queue`, `work = 0`; every row starts queued. | `aNewPropagatorHoldsTheProblemBounds` (filter `PropagationTests`): bounds equal the LP's and the queue holds m rows; an integer column in [0.5, 3.0000000001] starts at [1, 3], one in [3.2, 3.8] starts crossed at [4, 3], a continuous column keeps its bounds bit for bit, and the activities are those of the rounded bounds. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRP-01.2 | `impliedBounds(row:entry:) -> (lower: Double, upper: Double)`: rule M1 of §7.3 for one entry, from the row's activity without that column; a side whose residual activity is infinite gives ∓∞. The residual is taken rounded outward (`RowActivity.minActivityBelow(_:withoutEntry:lower:upper:)` and `maxActivityAbove`, added here: the residual one ulp down, or up, when its low part says the rounded value lies inside, and further by the error the double-double sum itself has taken: `RowActivity` accumulates, per row and side, the remainders of its low-part additions, exactly and in magnitude, 0 for data that sums exactly), and so is every step after it: a residual rounded to nearest moves the bound inward by up to half an ulp of the residual over abs(a), which no threshold of `tighten` absorbs. | `impliedBoundsMatchHandComputation`: `x + y ≤ 4`, x, y ≥ 0 gives x ≤ 4; `x − y ≤ 4` with y unbounded above gives no bound on x; `anImpliedBoundKeepsEveryFeasiblePointOfALargeRow`: in `0.05x + y + z ≤ 1e15 + 0.125` with y fixed at 1e15, z in [0.0749999, 1] and x in [0, 1] the upper bound of x is at least 1 (rounded to nearest the residual gives 0); `residualsRoundOutward` (filter `RowActivityTests`): on that row the residual minimum without x is below 1e15 + 0.0749999 and one ulp from the nearest value; `aSumsOwnErrorMovesTheResidualOutward`: with y (coefficient 0.6063151133477824) moved from 1644299513976797 to 0 beside z = −0.05942802945410417 the stored minimum is one ulp above z, the allowance is above 0 and `minActivityBelow` is at most z; on integer data the allowance is 0 and nothing moves. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRP-01.3 | `accepted(new:old:range:integer:lowerSide:) -> Double?`: integer bounds round inward with `Tolerances.integrality`; a bound is taken when it improves by more than `1e-6·max(1, abs(old))` (integer) or `1e-3·max(1, range)` (continuous; with an infinite range `1e-3·max(1, abs(old))`: the other bound is missing, not far, and a threshold of ∞ would refuse every bound of a one-sided column), or becomes finite, or reaches or crosses the column's other bound (improvement ≥ range, range finite: fixing a column and finding it empty are what propagation is for, and neither can repeat). An integrality tolerance that is negative or not finite takes no integer bound. | `boundsAreRoundedInwardAndThresholded`: 2.9999999 as an integer upper bound becomes 3; 2.4 becomes 2; a continuous improvement of 1e-5 on a range of 1 is refused; on a continuous column in [0, ∞) a lower bound of 5 is taken and one of 1e-5 is refused; on an integer column in [1999999, 2000000] an upper bound of 1999998.2 is taken as 1999998 (it crosses), and in [5000000, 5000005] an upper bound of 5000000 is taken (it fixes). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRP-01.4 | `mutating tighten(row:)`: steps 2–3 for every entry of the row; on a change set the bound, call `RowActivity.update(column:from:to:)`, queue the other rows of that column (and the row itself when it holds the column more than once: its other entry has not seen the change); add the row's length to `work`, and the column's length once for each entry whose column's bounds changed (one update and one queueing walk it, whether one side moved or both; a bound that ends as no change counts nothing; a column the row holds twice and changes through both entries counts twice). Every implied bound carries the allowance of its row (§8.2): for a = a_ik > 0 the upper bound is (ru + E − L′)/a, with L′ the minimum activity without the entry, rounded outward, and E = (1 + 3r)·τ·(u_i + Σ abs(a_ij) over the row's other continuous columns) + 3r·Σ abs(a_ij·b_j) over its other columns (b_j the bound the minimum uses, u_i = min(1, the row's largest abs(a_ij)), r = `LinearPropagator.roundoff` = 1e4 × ulp(1), the incumbent rule's of §9.5); the numerator N is widened by 2r·abs(N) before the division; every operation rounds outward; the lower bound and a < 0 are the mirrors, with the maximum activity. `rowAllowance(row:atMinimum:without:)` gives E in one pass over the row (`without: nil` for all entries, PRP-01.5). Nothing is clamped and no column is fixed for a crossing: a bound that passes the column's other bound is set as it is, for `propagate` to judge (a row that holds with equality at fixed columns no longer implies a crossing: `x + y = 0.3` with x fixed at 0.1 and y at 0.2 implies x ≤ 0.1000002). A bound of an integer column that rounds to zero is +0, never −0 (in the initializer too). A side that a threshold refused is offered once more when the other side of the same entry was then taken (the threshold depends on the range). When an integer bound was taken strictly inside its unrounded implied value, the row itself is queued again after the loop (the rounding moved what the row's other columns are measured against; `enqueue` of a queued row is no change). | `tighteningARowQueuesItsNeighbours`: `2x + 3y ≤ 6` over integers in [0, 10] gives x ≤ 3 and y ≤ 2, and a second row holding x is queued; `anImpliedBoundCarriesTheAllowanceOfItsRow`: on `x + y = 0.3` with x fixed at 0.1 and y at 0.2 nothing changes and nothing is queued; on the row `x ≤ −1e-12` with x continuous in [0, 1] the upper bound becomes 1e-7 − 1e-12 to 1e-15 (the row's τ: not crossed, not fixed), and on `x ≤ −1e-3` it becomes −1e-3 + 1e-7 to 1e-12; on `1e-5·x + y = 1000000.3000030001` and on `2⁻¹⁷·x + y = 1000000.3000022889` with x fixed at 0.3 and y at 1000000.3 nothing changes; `x + x ≤ 6` leaves the row queued once; on a column that is crossed already (an integer in [5, 3] with `x ≤ 2`, a continuous one in [2³⁰ + 256, 2³⁰] with `x ≤ 2³⁰ − 512`) a bound that is tighter is set and none is loosened; an integer x fixed at 2e7 with `x ≤ 2e7 − 1` gives [2e7, 2e7 − 1], and x fixed at 100 with `x ≤ 99` gives [100, 99]; `0.01·x ≤ 0.029999985` with x an integer in [3, 10] gives [3, 2] (x = 3 misses the row by 1.5e-8 and the row's allowance is τ × 0.01 = 1e-9: the incumbent rule does not admit it either), `0.01·x ≤ 0.0299999995` gives [3, 3], and `0.01·x ≤ 0.025` gives [3, 2]; an integer x in [3, 10] with the row `x ≤ 2.9999999` stays at 3 (with its allowance the bound is 3 to within rounding and rounds to 3); an integer column whose lower bound is 0, given (x in [0, 5]) or implied (`x ≥ 0` on x in [−5, 5]), holds +0 (`sign == .plus`); one `tighten` of `0.5 ≤ x − x ≤ 1` on x in [0, 10], stored as two entries, adds 6 to `work` (the row's 2, and the column's 2 for each of the two entries that change it); `aRefusedSideIsOfferedAgainAfterTheOtherMoves`: one call on `0.05 ≤ x ≤ 1` with x continuous in [0, 100] gives [0.05 − 1e-7, 1 + 1e-7] to 1e-11, and one call on `x = 5000003` with x integer in [5000000, 5000010] fixes x; `anIntegerRoundingQueuesTheRowAgain`: on `3u + 2v = 10` with u and v integers in [0, 5] the first call gives u ≤ 3 and v ≥ 1 and leaves the row queued, the second gives u ≤ 2 and v ≥ 2 and leaves it queued, the third changes nothing and does not queue it. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRP-01.5 | `enum Result { consistent, infeasible(row: Int?), limit }` (the row that fails or whose `tighten` crossed a column; for a column crossed before any row was processed the first stored row of the lowest crossed column, `nil` when that column enters no row); `mutating propagate(workLimit:)`: FIFO over the queue, each row tested before it is tightened; infeasible (§8.2) when the minimum activity, rounded outward, is above ru + E or the maximum below rl − E (E = `rowAllowance` over all the row's entries; an activity that is infinite decides nothing), when a row's sides contradict each other (`ru == −∞`, `rl == +∞`, or `rl − ru > 2·τ·u_i + 2r·(abs(rl) + abs(ru))`: the activity tests cannot see the last while the columns have room, nor the others when the activity is infinite too; asked of every row once, in the initializer, and reported before the queue and before any bound moves), or when a column is crossed: `lower − upper > (τ + r·abs(lower)) + (τ + r·abs(upper))` for a continuous column, `lower > upper` for an integer one, `lower == +∞` or `upper == −∞` for either; a continuous column crossed by less is no finding and is used as it stands; a NaN row side is no side; `.limit` once the work of this call passes the limit while a row is still queued (the limit is per call, measured from `work` at entry; a queue emptied by the row that passed it is `.consistent`; a negative limit examines nothing). In a call: a row whose sides contradict first, then a column already crossed, then the queue, and after each `tighten` a column it crossed. A row found infeasible stays queued and nothing is changed, so a later call reports it again; the row whose `tighten` crossed a column is kept (`crossingRow`) and every later call names it while a column is crossed. The row test reads the activities rounded outward, so the sums' own rounding never fails a row that holds. | `propagationReachesAFixedPoint` on a chain of three rows, on `0.05 ≤ x ≤ 1` with x continuous in [0, 100] and on `3u + 2v = 10` with a second row over u and v: after `.consistent` a `tighten` of any row changes no bound and queues nothing; `anInfeasibleRowIsReported`; with `workLimit` 1 the result is `.limit` and a second call ends at the same bounds as one unlimited call; `aCrossingMadeByTighteningIsReported`: rows `x + y ≤ 10` and `2x = 1` with x and y integers in [0, 1] give `.infeasible(row: 1)` with x in [1, 0], a `work` of 5 and rows 0 and 1 queued, and a second call gives `.infeasible(row: 1)` again at the same `work` (without the check after `tighten`, or with a crossed count that `tighten` does not keep, the work is 7 and only row 1 is queued); `aRowWhoseSidesContradictIsReported`: `1e7 + 0.5 ≤ x ≤ 1e7 + 0.4` with x in [1e7, 1e7 + 1], `1 ≤ x + y ≤ 0.5` with x and y in [0, 10], `1 ≤ x + y ≤ 0` with x and y free and `0.6 ≤ x ≤ 0.4` with x in [0, 1] each give `.infeasible(row: 0)` with no bound changed and a `work` of 0; `0.50000005 ≤ x ≤ 0.5` and `0.50000015 ≤ x ≤ 0.5` with x in [0, 1] (the sides differ by less than 2τ: x = 0.500000075 is admitted in the second) are `.consistent`, with x in [0.49999995, 0.5000001] and in [0.50000005, 0.5000001] to 1e-11, and `0.5000003 ≤ x ≤ 0.5` is `.infeasible(row: 0)`; `theVerdictDoesNotDependOnTheOrderOfTheRows`: `1e-3·x ≤ 3e-3 − 5e-8` and `x ≥ 3` (a row) with x continuous in [0, 10], and `0.01·x ≤ 0.029999985` and `x ≥ 3` with x an integer in [0, 10], are `.infeasible` in both orders of the two rows; `1000·x ≤ 300` with x continuous given as [0.3 + 5e-8, 0.3] is `.consistent`; `theRowTestReadsOutwardActivities`: the lossy row of `anImpliedBoundKeepsEveryFeasiblePointOfALargeRow` with `ru` at the stored sum and a feasibility tolerance of 0 is `.consistent` with x fixed at 0; `aCreepingRowEndsAtTheLimit`: `2x + 2y = −9` with x ≤ 4 and y ≥ −2 integers gives `.limit` at a limit of 10,000 with a `work` of 10,004 (the limit plus the last `tighten`: its row and the two columns it changed), and an unlimited call ends `.consistent` at x ≤ −1000000 and y ≥ 999996 with a `work` of 3,999,994 (the threshold of an integer column ends it there; the row has no integer point, and `.consistent` does not say it has). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRP-01.6 | `mutating setBounds(column:lower:upper:)` and `fix(column:value:)`: intersect with the working bounds (the bounds given to an integer column are rounded inward first, as in the initializer; nothing is clamped: a continuous column whose bounds pass each other is left as given, by the initializer too, and `propagate` judges it by the rule of PRP-01.5), update the activities, queue the column's rows, and add the column's length to `work` once when a bound changed. | `fixingAColumnImpliesItsPartner`: in `x + y = 1` over binaries, `fix(x, 1)` then `propagate` gives y in [0, 0]; `boundsWithinTheAllowanceAreNotACrossing`: a continuous column given as [0.30000000000000004, 0.3], or as [0.3 + 5e-8, 0.3] with the row `1000·x ≤ 300`, keeps its bounds as given and `propagate` is `.consistent`, by the initializer and through `setBounds` on a column in [0, 1] in either order of the two sides; [0.4, 0.3] is left crossed either way and `propagate` is `.infeasible`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRP-01.7 | `extension CompiledLP { func lockCounts() -> (down: [Int32], up: [Int32]) }`: an up-lock for each entry with a_ij > 0 and finite `ru`, or a_ij < 0 and finite `rl`; down-locks mirrored. | `lockCountsMatchHandComputation`: in `x + y ≤ 1` both columns have 1 up-lock and 0 down-locks; an equality row gives 1 of each; a free row gives none. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| PRP-01.8 | Test only: 200 pure-integer models (debug 40) with at most 6 columns and domains of at most 5 values, feasible points listed by a brute-force loop in the test; 100 single-row models with one fix each. | `propagationKeepsEveryFeasiblePoint`: each feasible point lies inside the propagated bounds; on single-row models `.infeasible` is returned only when no point survives the fix, and always when the fix puts the row's activity range outside its bounds (not "exactly when": `2x₁ + 2x₂ = 1` has no integer point and no bound moves); two runs give equal bounds; `noAdmittedPointIsExcluded`: on 200 small mixed models (debug 40; at most 4 columns, integer and continuous, the sides and the bounds moved by up to 2τ off a grid of step 0.25), every grid point that the incumbent rule admits (the rule of §9.5 written again in the test: it lives in another module) lies within the propagated bounds, a continuous coordinate within τ + r·abs(bound), and the result is not `.infeasible` when such a point exists, in the given order of the rows and in the reverse. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### PRP-02 — Trail and undo
*Files:* `Sources/ZTronLPCore/Model/Propagation.swift`, `Tests/ZTronLPCoreTests/PropagationTests.swift`. · *Design:* §8.2 · *Needs:* PRP-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRP-02.1 | `trail: [(column: Int32, lower: Double, upper: Double)]`: every bound change in `tighten`, `setBounds` and `fix` pushes the old bounds first; `func mark() -> Int` returns the trail height. | `everyBoundChangeIsTrailed` (filter `PropagationTests`): the height grows by exactly the number of changed bounds in a propagation. | Fable 5.2 · high | no |
| PRP-02.2 | `mutating undo(to mark: Int)`: pop entries back to `mark`, restoring the bounds through the one place that keeps the count of crossed columns (PRP-01.5); empty the queue and clear its flags; forget the crossing row when no column is crossed after the undo. | `undoRestoresTheBounds`: after `fix`, `propagate`, `undo`, `lower` and `upper` equal their saved copies with `==`; `anUndoneCrossingIsForgotten`: on `2x − y = 0` with x an integer in [0, 1] and y an integer in [0, 2], `fix(y, 1)` and `propagate` give `.infeasible(row: 0)` with x in [1, 0], and after `undo` a `propagate` is `.consistent` at the saved bounds. | Fable 5.2 · high | no |
| PRP-02.3 | Exact activities: beside each trailed change, save the `RowActivity` entries of the column's rows (finite parts with their low parts, infinite counts, and the error allowances of PRP-01.2) on a second stack; `undo` writes them back instead of re-deriving them. | `undoRestoresActivitiesBitForBit`: after 1,000 random `fix` / `propagate` / `undo` sequences the activity arrays equal their saved copies with `==`, and the error allowances (`minFiniteError`, `maxFiniteError`), which `==` leaves out, equal their saved copies bit for bit in a comparison of their own. | Fable 5.2 · high | no |
| PRP-02.4 | Test only: nested marks five deep, undone in reverse order, including one level that ended `.infeasible`. | `nestedMarksUnwindInOrder`: after each `undo` the bounds equal those recorded at that mark, and a new `propagate` gives the bounds of a fresh propagator given the same bounds. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### FJ-01 — Feasibility Jump: state and incremental activities
*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift` (new), `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift` (new). · *Design:* §8.3 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| FJ-01.1 | `struct FeasibilityJump`: `init(lp:tolerances:seed:run:start: [Double]? = nil)`; `values` = the start clamped into the bounds, else each column at the bound nearer zero (0 when free); integer columns rounded inside their bounds (§8.3). | `theStartPointIsInsideTheBounds` (filter `FeasibilityJumpTests`): on 20 random models every value is within its bounds and integral on integer columns; a given start is clamped. | Fable 5.2 · high | no |
| FJ-01.2 | `activity[i] = a_i·x` through the transpose; `violation(row:)` = `max(rl − act, act − ru, 0)`, zero within the feasibility tolerance; `weights` all 1; the violated rows as an index list with a position array (O(1) insert and remove). | `activitiesAndViolatedRowsMatchDirectComputation`: equal to a direct computation on 20 random models, activities to 1e-12. | Fable 5.2 · high | no |
| FJ-01.3 | `mutating move(column:to:)`: set the value, update the activities along the column and the violated set; `work += column length`. | `movesKeepActivitiesCurrent`: after 1,000 random moves the activities equal a recomputation to 1e-9 and the violated set is the same set. | Fable 5.2 · high | no |
| FJ-01.4 | Maintain `weightedViolation` = Σ w_i·violation_i and `objective` = c·x inside `move`; add `objectiveWeight = 0` and `increment = 1`. | `totalsStayCurrent`: after 1,000 random moves both totals equal a recomputation to 1e-7 relative. | Fable 5.2 · high | no |
| FJ-01.5 | `struct SplitMix64` (the mixer `roundingHeuristic` uses) with `nextUniform()` and `nextIndex(below:)`; the run's generator is seeded with `seed ^ (run &* 0x9E37_79B9_7F4A_7C15)`. | `theGeneratorIsSeeded`: equal (seed, run) give equal first 100 draws; another run index gives a different sequence; `nextIndex(below: 7)` stays in 0..<7 over 10,000 draws. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### FJ-02 — Feasibility Jump: jump values
*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift`, `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift`. · *Design:* §8.3 · *Needs:* FJ-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| FJ-02.1 | `rowInterval(row:entry:) -> (lo: Double, hi: Double)`: the values v of the column for which the row holds, others fixed: with rest = act − a·x_j, `(rl − rest)/a` and `(ru − rest)/a`, ends swapped for a < 0, ±∞ for infinite sides. | `rowIntervalsMatchHandComputation` (filter `FeasibilityJumpTests`): `2x + y ≤ 6` with y = 2 gives (−∞, 2]; `−x + y ≥ 1` with y = 3 gives (−∞, 2]. | Fable 5.2 · high | no |
| FJ-02.2 | `breakpoints(column:)` into an engine-owned buffer: each finite interval end as (value, slope change `w_i·abs(a_ij)`); the base slope is `objectiveWeight·c_j` minus the weights of the rows violated to the left of everything. | `breakpointsAreCollected`: a column in 3 rows with 4 finite interval ends yields 4 breakpoints whose slope changes are the weighted magnitudes. | Fable 5.2 · high | no |
| FJ-02.3 | `jumpValue(continuous column:)`: sort the breakpoints, walk the slope from the lower bound, return the first point in [xl, xu] where the slope turns nonnegative (a bound when it never does). | `continuousJumpValuesMinimizeTheWeightedViolation`: on 200 random columns the value's objective is within 1e-6 of the minimum over a 10,001-point grid. | Fable 5.2 · high | no |
| FJ-02.4 | Integer columns: each breakpoint is rounded to the integer on its row's feasible side; candidates are those integers and the bounds; the best candidate is returned. | `integerJumpValuesMatchBruteForce`: on 500 random integer columns with at most 50 values the result's objective equals the minimum of a scan over every value. | Fable 5.2 · high | no |
| FJ-02.5 | Ties: among equal minimizers take the value nearest the current one, then the smaller. | `jumpValueTiesAreDeterministic`: a column whose objective is flat on [2, 5] with current value 4 returns 4; with current value 9 it returns 5. | Fable 5.2 · high | no |
| FJ-02.6 | `mutating recompute(column:)`: store `jumpValue[j]` and `score[j]` = the fall of `weightedViolation + objectiveWeight·c·x` if the column moved there; `work += column length`. | `scoresPredictTheMove`: for 500 random columns the stored score equals the measured difference of the totals before and after `move`, to 1e-9 relative. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### FJ-03 — Feasibility Jump: scores, moves and weights
*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift`, `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift`. · *Design:* §8.3 · *Needs:* FJ-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| FJ-03.1 | The set of columns with a positive score: an index list `good` with a position array, kept by `recompute(column:)`. | `theGoodSetHoldsPositiveScores` (filter `FeasibilityJumpTests`): after 300 random moves with recomputation `good` equals the set of columns with `score > 0`. | Fable 5.2 · high | no |
| FJ-03.2 | `sampleMove() -> Int?`: draw up to 25 columns from `good`; return the best score, ties to the lower column; with probability 0.001 return the first drawn instead; `nil` when `good` is empty. | `theSampledMoveIsTheBestOfItsSample`: with a recorded draw sequence the returned column is the best of the 25; equal seeds return equal columns. | Fable 5.2 · high | no |
| FJ-03.3 | After `move`: `recompute` every column of each row of the moved column whose violation or slack changed. | `scoresStayCurrentAfterMoves`: after each of 300 moves every `jumpValue` and `score` equals a full recomputation, to 1e-9. | Fable 5.2 · high | no |
| FJ-03.4 | `mutating bumpWeights()`: each violated row's weight += `increment`; `increment *= 1.01`; recompute the columns of those rows; when a weight exceeds 1e20 multiply all weights, `increment` and `objectiveWeight` by 1e-20. | `weightsGrowAtLocalMinima`: two bumps raise a violated row's weight by 1 and then 1.01; a weight forced to 2e20 leaves every weight below 1e20 afterwards. | Fable 5.2 · high | no |
| FJ-03.5 | A local minimum with no violated row: store a candidate (values, objective), `objectiveWeight += increment`, recompute every column. | `aFeasiblePointBecomesACandidate`: on `x + y ≥ 1` over binaries started at (1, 1) one call stores (1, 1) and leaves `objectiveWeight > 0`. | Fable 5.2 · high | no |
| FJ-03.6 | `mutating step() -> Step` (`moved`, `bumped`, `candidate`): `sampleMove` and `move`, or the local-minimum handling of steps 4–5. | `threeStepsSolveACoveringRow`: on `x + y ≥ 1` over binaries started at (0, 0) a candidate appears within 3 steps. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### FJ-04 — Feasibility Jump: effort, restarts, acceptance
*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift`, `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift`. · *Design:* §8.3 · *Needs:* FJ-03

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| FJ-04.1 | `mutating run(budget:gate:) async`: `step()` with `gate.tick()` each time; ends when `work` passes `budget`, when a `StopSignal` arrives (caught), or after `budget / 4` work without a new best `weightedViolation` measured at unit weights. | `aRunRespectsItsBudget` (filter `FeasibilityJumpTests`): `work` at return is at most the budget plus one step's work; a run without progress ends near a quarter of the budget. | Fable 5.2 · high | no |
| FJ-04.2 | `static func search(lp:seed:effort:gate:) async -> [Candidate]`: total budget `effort × (1,000,000 + 200·nnz)`; run 0 from the default start; run r ≥ 1 from the previous run's best point with unit weights, until the budget is spent. | `restartsShareOneBudget`: the work of all runs sums to at most the budget plus one step; each run index appears once. | Fable 5.2 · high | no |
| FJ-04.3 | Acceptance: a candidate is returned only when `IncumbentRule.admits(point, on: lp, feasibility:)` holds; the result is ordered by objective, best first. | `returnedPointsAreAdmitted`: on 200 feasible `randomMILP` instances (debug 40) every returned point passes `admits`, and a point is returned on at least 150 (debug 30). | Fable 5.2 · high | no |
| FJ-04.4 | Test only: run `search` twice with one seed on 50 instances. | `equalSeedsGiveEqualPoints`: the two candidate lists are equal bit for bit. | Sonnet 5.5 · high | no |
| FJ-04.5 | Test only: a deadline of 50 ms on a model with at least 200,000 nonzeros. | `aDeadlineEndsTheRun`: `search` returns within `LatencyBounds` of the deadline, without throwing, with the candidates found so far. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### FPR-01 — Fix and propagate: orders and the dive
*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift` (new), `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift` (new). · *Design:* §8.4 · *Needs:* PRP-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| FPR-01.1 | `enum FixStrategy { case locks, objective, domain }`; `preferredDown(column:strategy:)`: locks → the direction with fewer locks (`lockCounts()`, ties down); objective → down when c_j ≥ 0 (minimization form); domain → the bound nearer zero. | `preferredDirectionsFollowTheTable` (filter `FixPropagateRepairTests`): one hand-built column per strategy and direction, six cases (§8.4). | Fable 5.2 · high | no |
| FPR-01.2 | `order(strategy:attempt:seed:) -> [Int32]` over the integer columns: locks → fewest locks in the preferred direction; objective → largest abs(c_j); domain → binaries, then the smallest domain. Ties to the lower column when `attempt` is 0. | `ordersFollowTheTable`: a 6-column model gives the expected order for each strategy. | Fable 5.2 · high | no |
| FPR-01.3 | Ties when `attempt` is 1: by `mix(seed ^ UInt64(column))`, a private SplitMix64 finalizer in this file. | `theSecondAttemptBreaksTiesBySeed`: with all keys equal, attempt 1 gives a permutation that differs from attempt 0 and is the same for the same seed. | Fable 5.2 · high | no |
| FPR-01.4 | `dive(strategy:attempt:seed:workLimit:) -> (assignment: [Double], repairMode: Bool)`: for each column of the order still unfixed: `mark`, `fix` at the preferred bound, `propagate`. Total propagation work at most `100·nnz`. | `aDiveOnACoveringModelAssignsEveryColumn`: on 50 generated set-covering models (debug 10) every integer column ends fixed inside its bounds and `repairMode` is false. | Fable 5.2 · high | no |
| FPR-01.5 | On `.infeasible`: `undo(to:)`, fix the same column at its other bound and propagate once; if that fails too, `undo`, set `repairMode`, and from then on write values into `assignment` without propagating (§8.4, step 2). | `aDoubleFailureEntersRepairMode`: a model built so that both bounds of one column fail returns `repairMode == true` and a complete assignment inside the original bounds. | Fable 5.2 · high | no |
| FPR-01.6 | Test only. | `divesAreDeterministic`: on 30 models the same (strategy, attempt, seed) gives the same assignment bit for bit; a work limit of 1 still returns a complete assignment. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### FPR-02 — Repair and the LP for continuous columns
*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/ContinuousCompletion.swift` (new), `Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift`, `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift`. · *Design:* §8.4 · *Needs:* FPR-01, FJ-04

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| FPR-02.1 | `completeContinuous(lp:fixing:context:gate:) async -> [Double]?` in `ContinuousCompletion.swift`: the LP with `xl = xu = value` on integer columns, `Simplex(.dual, presolve: true)`, at most `10·(m + n)` iterations; returns the optimum. | `continuousColumnsAreCompletedByAnLP` (filter `FixPropagateRepairTests`): on a knapsack with continuous columns the point passes `admits`; an infeasible fixing gives `nil`. | Fable 5.2 · high | no |
| FPR-02.2 | `repair(_ assignment:seed:effort:gate:)`: one `FeasibilityJump` run started from the assignment (`start:`) with a tenth of the usual budget; returns its best candidate. | `repairFixesAFewViolatedRows`: on 50 models (debug 10) whose dive ends in repair mode with at most 2 violated rows, at least 25 (debug 5) return a point with no violated row; the test prints the count. | Fable 5.2 · high | no |
| FPR-02.3 | `FeasibilityJump.search`: a candidate that fails `admits` on a model with continuous columns goes through `completeContinuous` before it is dropped. | `feasibilityJumpCompletesContinuousColumns`: on 50 mixed models the admitted count is not lower than before this step, and every returned point passes `admits`. | Fable 5.2 · high | no |
| FPR-02.4 | `FixPropagateRepair.run(lp:seed:effort:context:gate:) async -> [Candidate]`: 3 strategies × 2 attempts; each is dive → `repair` when in repair mode → `completeContinuous` when continuous columns exist → `admits`; stops on the gate. | `theAttemptScheduleIsThreeByTwo`: at most 6 attempts are counted, in the order of §8.4; equal seeds give equal candidate lists. | Fable 5.2 · high | no |
| FPR-02.5 | Test only: private generators in the test file for set-covering, assignment-with-equalities and knapsack-with-continuous models, 50 of each (debug 10). | `everyFamilyGetsAPoint`: `run` returns at least one point on every instance of each family, each admitted by `IncumbentRule.admits`. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### HEU-01 — Heuristics before and beside the root LP
*Files:* `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPBranchAndBound/Heuristics/PresolveHeuristics.swift` (new), `Tests/ZTronLPBranchAndBoundTests/PresolveHeuristicsTests.swift` (new), `Tests/ZTronLPLivenessTests/L1CancellationTests.swift`. · *Design:* §8.5 · *Needs:* FJ-04, FPR-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| HEU-01.1 | `Heuristics` gains `feasibilityJump: Bool = true`, `fixPropagateRepair: Bool = true`, `pump: Bool = false`, `effort: Double = 1`, as trailing initializer parameters; `.none` turns every heuristic off (§8.5). | `heuristicsHaveTheDocumentedDefaults` (filter `PresolveHeuristicsTests`); `swift build --build-tests` compiles every existing call site unchanged. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| HEU-01.2 | `enum PresolveHeuristics { static func run(lp:heuristics:seed:context:gate:offer:) async }`: `FeasibilityJump.search`, then `FixPropagateRepair.run`, each when enabled, calling `offer(objective, x, source)` per candidate. | `presolveHeuristicsOfferAdmittedPoints`: on a feasible 20-column model at least one offer arrives, its source is `"feasibilityJump"` or `"fixPropagateRepair"`, and each point passes `admits`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| HEU-01.3 | Deterministic mode: in `search`, after the tree is created and before the root LP, `await PresolveHeuristics.run` to its budget; `offer` goes to `tree.offerIncumbent` and its events to the sink. | `deterministicRunsWithHeuristicsAreIdentical`: twenty runs with `deterministic: true` on 3 small MILPs agree on status, objective, nodes and incumbent history. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| HEU-01.4 | Default mode: the same call as one child task (`async let`) started before `engine.solveRoot`, with its own `WorkGate` on the solve's deadline and `tree.stopFlag`; awaited after the root LP. No new `@unchecked Sendable`. | `heuristicsRunBesideTheRootLP`: a 2-thread solve of a covering model has an incumbent with a heuristic source in `incumbentHistory`; `Scripts/lint.sh` holds. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| HEU-01.5 | In the `catch` of the root solve's `StopSignal`: join the child task; when the tree holds an incumbent, answer `.feasible(stoppedBy:)` with its point and objective instead of `.noSolution`. | `aStoppedRootLPStillReturnsThePoint`: with a stub engine whose `solveRoot` waits for the deadline, the answer at a 0.3 s limit is `.feasible(stoppedBy: .timeLimit)` with a point that passes `admits`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| HEU-01.6 | After the root LP, with an incumbent: close the search when the root bound is within the gap of it, and run `applyReducedCostFixing` at the root with `currentCutoff()`. `NodeLPStrategy` does not change. | `anEarlyIncumbentPrunesFromTheRoot`: on a model whose heuristic point is optimal and equals the root bound, `nodesProcessed` is at most 1 and the status is `.optimal`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| HEU-01.7 | Test only: `Heuristics.none` against the results recorded before this group. | `noHeuristicsReproducesEarlierResults`: the existing determinism tests pass unmodified with `heuristics: .none`; nodes and LP iterations equal the recorded values on 3 models. | Fable 5.2 · high | no |
| HEU-01.8 | Add a case to the cancellation-latency test: cancel while `PresolveHeuristics.run` is working on a model with at least 200,000 nonzeros. | `swift test --filter L1CancellationTests`: the latency inside the heuristics is within `LatencyBounds`, and `.finished` is delivered once. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### HEU-02 — Dives with propagation
*Files:* `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Tests/ZTronLPBranchAndBoundTests/DiveTests.swift` (new). · *Design:* §8.6 · *Needs:* PRP-02, SPX-04

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| HEU-02.1 | `WorkerScratch` gains a `LinearPropagator` built once per worker and a dive counter; `dive` takes a `mark()`, loads the node's `changes` with `setBounds`, and ends with `undo(to:)`. | `aDiveLeavesThePropagatorClean` (filter `DiveTests`): after a dive the propagator's bounds equal the LP's with `==`. | Fable 5.2 · high | no |
| HEU-02.2 | After choosing the column and value: `fix`, `propagate(workLimit: 10·nnz)`; every column whose working bounds changed since the level's mark is merged into `current` as a `BoundChange` before `engine.solveNode` (§8.6). | `propagatedFixingsReachTheLP`: on a set-partitioning row, fixing one column at 1 hands the LP the other columns fixed at 0, in one node solve. | Fable 5.2 · high | no |
| HEU-02.3 | When the propagation is `.infeasible` or the LP is not `.optimal` below the cutoff: `undo` to the level's mark, fix the column at its other neighbouring integer once and retry; a second failure ends the dive. | `aFailedLevelFlipsOnce`: a stub engine that refuses the first fixing sees exactly one retry at the other integer, and the dive ends after a second refusal. | Fable 5.2 · high | no |
| HEU-02.4 | Column choice: even-numbered dives as today (the fraction nearest an integer); odd dives the fractional column with the fewest locks (`lockCounts()`) in its rounding direction, ties to the lower column. | `oddDivesChooseByLocks`: with two fractional columns the even dive picks the one nearest an integer and the odd dive the one with fewer locks. | Fable 5.2 · high | no |
| HEU-02.5 | Keep the old loop as `diveWithoutPropagation`, chosen by an internal `divePropagates` flag (default true), for this comparison. Test on 50 generated set-partitioning models (debug 10). | `propagatingDivesFindAtLeastAsManyPoints`: within the same `divingIterationLimit` the new dive offers at least as many admitted incumbents in total as the old one, and every offered point passes `admits`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### HEU-03 — Summary, events, panel numbers
*Files:* `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Scripts/miplib/Sources/Runner/main.swift`, `Tests/ZTronLPBranchAndBoundTests/PresolveHeuristicsTests.swift`, `HANDBOOK.md`. · *Design:* §8.5 · *Needs:* HEU-01, BEN-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| HEU-03.1 | `public struct HeuristicSummary: Sendable, Hashable`: per heuristic `name`, `runs`, `workUnits`, `offered`, `admitted`, `seconds`; `BranchAndBoundAnalysis.heuristics`, defaulting to empty; `PresolveHeuristics.run` returns the entries. | `theAnalysisCarriesAHeuristicSummary` (filter `PresolveHeuristicsTests`): after a solve the entry `feasibilityJump` has `runs ≥ 1` and `admitted ≤ offered`. | Sonnet 5.5 · medium | no |
| HEU-03.2 | Incumbents of the new heuristics carry the sources `"feasibilityJump"`, `"fixPropagateRepair"`, `"pump"` in `.newIncumbent(objective:node:source:)` and in `IncumbentEvent.source`. | `heuristicIncumbentsNameTheirSource`: a recording sink and `incumbentHistory` show the same sources in the same order. | Sonnet 5.5 · medium | no |
| HEU-03.3 | Runner: `ZTRONLP_HEURISTICS=off` runs the search strategies with `feasibilityJump` and `fixPropagateRepair` false; the record's incumbents-by-source field (BEN-02) lists the new sources. | `python3 -I Scripts/miplib/run-panel.py --only aflow30a --strategy bbdual --limit 15` writes a record with the sources field and a `heuristics` field `on`. | Sonnet 5.5 · medium | no |
| HEU-03.4 | Start the full panel twice in the background: `ZTRONLP_HEURISTICS=off … full --label heur-off` and `… full --label heur-on`. | Both `.corpora/miplib2017/panel/heur-off.jsonl` and `heur-on.jsonl` hold 34 instances; `python3 -I Scripts/miplib/compare.py heur-off heur-on` prints its table. | Sonnet 5.5 · medium | no |
| HEU-03.5 | Paste that table into HANDBOOK under "Heuristics on the panel", with the number of instances holding a feasible point per class, off and on, and the first-incumbent source per instance. | HANDBOOK has the section with both counts for each of the five panel classes. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### PMP-01 — Objective changes on a warm engine
*Files:* `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, `Tests/ZTronLPSimplexTests/CostChangeTests.swift` (new). · *Design:* §8.7 · *Needs:* SPX-04

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PMP-01.1 | `mutating func setCosts(_ c: [Double]) async`: replace `trueCost` and `cost` on the n structural columns, in the engine's own column space; logical costs stay 0; clear `costsPerturbed`; `computeDualsAsync()`; `resetPricingWeights()`. | `reducedCostsFollowNewCosts` (filter `CostChangeTests`): after `setCosts` on a solved LP, d equals `c − Aᵀy` computed densely, to 1e-9. | Fable 5.2 · high | no |
| PMP-01.2 | `mutating func continuePrimal(iterationLimit:gate:) async throws -> SimplexOutcome`: the primal method from the current basis and factorization, with no `loadBasis` and no refactorization (§8.7). | `thePrimalMethodContinuesAfterACostChange`: after `setCosts` on a solved LP the outcome is `.optimal` and the refactorization count rose by at most the number of interval refactorizations. | Fable 5.2 · high | no |
| PMP-01.3 | Test only: 30 solved LPs (debug 10), each given random new costs. | `aWarmCostChangeEqualsAColdSolve`: the objective equals a cold `Simplex(.primal, presolve: false)` solve of the new LP to 1e-9, in fewer iterations on at least 25 (debug 8). | Sonnet 5.5 · high | no |
| PMP-01.4 | Test only: `setCosts(original)` and `continuePrimal` after step 3. | `restoringTheCostsRestoresTheOptimum`: the objective returns to the first optimum to 1e-9 on all 30 (debug 10). | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### PMP-02 — The feasibility pump
*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityPump.swift` (new), `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Tests/ZTronLPBranchAndBoundTests/FeasibilityPumpTests.swift` (new). · *Design:* §8.7 · *Needs:* PMP-01, HEU-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PMP-02.1 | `pumpCosts(target:alpha:) -> [Double]` in minimization form: binary j gets +1 when x̃_j = 0 and −1 when x̃_j = 1; every column gets `+ alpha·c_j/‖c‖₂·√(binaries)`; other columns have no distance term (§8.7). | `pumpCostsMeasureTheDistance` (filter `FeasibilityPumpTests`): with `alpha` 0, at any 0/1 point the cost value plus the number of ones in x̃ equals the Hamming distance to x̃. | Fable 5.2 · high | no |
| PMP-02.2 | `rounded(_ x:)`: integer columns to the nearest integer inside their bounds; `isIntegral(_ x:)` with `Tolerances.integrality`. | `roundingStaysInsideTheBounds`: 2.5 in [0, 2] gives 2; a point within 1e-7 of integers is integral; 0.4 is not. | Fable 5.2 · high | no |
| PMP-02.3 | `flipMostDistant(_ target: inout [Double], from x:, count: 10)`: flip the binaries with the largest `abs(x_j − x̃_j)`, ties to the lower column. | `aCycleFlipsTheTenMostDistant`: with 30 binaries exactly the 10 with the largest distance change, and equal distances resolve by index. | Fable 5.2 · high | no |
| PMP-02.4 | `FeasibilityPump.run(lp:rootBasis:rootX:context:gate:)`: an engine of `Simplex(.primal, presolve: false)` warm from the root basis; at most 50 rounds: `setCosts`, `continuePrimal`, `alpha *= 0.9`, rounding, the cycle rule, `gate.check()`. | `thePumpEndsWithinFiftyRounds`: on 30 generated binary models with equality rows (debug 10) it returns within 50 rounds, and equal inputs give equal results. | Fable 5.2 · high | no |
| PMP-02.5 | An integral LP point is finished with `completeContinuous(lp:fixing:context:gate:)` and returned only when `IncumbentRule.admits` holds. | `pumpPointsAreAdmitted`: every returned point passes `admits`; a point is returned on at least 8 of the 30 models (debug 3 of 10); the test prints the count. | Fable 5.2 · high | no |
| PMP-02.6 | In `search`: when `heuristics.pump` and the root state is a `Basis`, run the pump once after the root LP and offer its point with the source `"pump"`. | `thePumpIsWiredBehindItsOption`: with `pump: true` a pump point appears in `incumbentHistory` with that source on a model where the pump succeeds; with `pump: false` the results equal those before this step. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### G9 — Gate: heuristics
*Steps:* G9.1 to G9.3, with their agents and reviews, in §12.3 · *Needs:* HEU-02, HEU-03, G0

#### TRE — the search: propagation, dual proofs, restarts, sub-MIPs, symmetry

##### TRE-01 — Propagation at the nodes
*Files:* `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPBranchAndBound/SearchTree.swift`, `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Tests/ZTronLPBranchAndBoundTests/NodePropagationTests.swift` (new). · *Design:* §8.8 · *Needs:* PRP-02
*Note:* if the stored property `search` collides with the private method `search(_:context:sink:started:)`, TRE-01.1 renames the method `runSearch`; rows that say "in `search`" mean that method.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| TRE-01.1 | `public struct SearchOptions: Sendable, Hashable` (`nodePropagation`, `dualProofs`, `restarts`, `symmetry`, all `false`; `static let none`); `BranchAndBound.search` and a `search:` parameter, placed just before `gap:`, in both initializers. | `searchOptionsDefaultToOff` (filter `NodePropagationTests`): `BranchAndBound().search == .none`; every existing call site compiles unchanged. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-01.2 | `SearchTree`: `globalLower`, `globalUpper` (the search problem's bounds), `globalVersion`; `tightenGlobal(column:lower:upper:)` intersects and raises the version on a change; `globalBounds(ifNewerThan:)` returns a snapshot or `nil`. | `globalBoundsOnlyTighten`: a looser bound changes nothing and keeps the version; a tighter one raises it by 1; a stale version gets the snapshot, the current one `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-01.3 | In `search`, after the root LP and the cut loop, when `search.nodePropagation`: a `LinearPropagator` on the search problem, `propagate(workLimit: 10·nnz)`; `.infeasible` answers `.infeasible`; every changed bound goes to `tightenGlobal`. | `rootPropagationTightensGlobalBounds`: `2x + 3y ≤ 6` over integers in [0, 10] gives the global upper bounds 3 and 2 before the first node; a model infeasible by activity answers `.infeasible` with 0 nodes. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-01.4 | After an improving incumbent, in `TreeSearch.offer`: the fixing rule of `applyReducedCostFixing` with the root's `NodeState` and the new cutoff; its fixings go to `tightenGlobal` instead of a node's changes. | `aBetterIncumbentTightensGlobalBounds`: on a knapsack with 30 items far worse than the critical one, the first incumbent raises `globalVersion` and fixes those 30 columns at 0. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-01.5 | `WorkerScratch` gains a `LinearPropagator` and a bounds version. In `solveAndExpand`, before the LP: refresh from `globalBounds(ifNewerThan:)`, `mark`, `setBounds` per change, `propagate(workLimit: 10·nnz)`; `.infeasible` closes the node. | `aNodeInfeasibleByPropagationNeedsNoLP`: on a model where the branch `x ≥ 1` contradicts a row by activity, that child is closed with `lpIterations` unchanged and `nodesClosedByPropagation == 1`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-01.6 | §8.8 step 4: bounds of integer columns that propagation tightened are merged into the node's `changes` with `merge(_:into:)`, so its children inherit them; tightened bounds of continuous columns go to this node's LP call only. | `integerTighteningsReachTheChildren`: both children's `changes` hold the implied integer bound; an implied continuous bound is in neither, and the node's LP point respects it to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-01.7 | Test only: 100 small MILPs (debug 25), `SearchOptions(nodePropagation: true)` against `.none`, deterministic. | `propagationKeepsTheOptimum`: same status and objective to 1e-9; the node LPs, summed over the models, rise by at most 5% (the test prints both sums); twenty runs with propagation on are identical. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### TRE-02 — Dual proofs from infeasible nodes
*Files:* `Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift`, `Sources/ZTronLPBranchAndBound/DualProofPool.swift` (new), `Sources/ZTronLPCore/Model/Propagation.swift`, `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Sources/ZTronLPBranchAndBound/SearchTree.swift`, `Tests/ZTronLPBranchAndBoundTests/DualProofTests.swift` (new). · *Design:* §8.9 · *Needs:* TRE-01, CUT-03
*Note:* the pool is a struct owned by the `SearchTree` actor, so it needs no `@unchecked Sendable`; `capacity` (1,000) and `idleLimit` (500) are its own constants until DEF-06 supplies them. With `dualProofs` on and `nodePropagation` off, the node step of TRE-01.5 runs with the pool's rows alone.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| TRE-02.1 | `NodeLPStrategy.infeasibilityRay(_ w: borrowing Worker) -> [Double]?`, default `nil`; `Simplex` returns the engine's `lastDualRay` after an `.infeasible` run, converted as `SimplexAnalysis.dualRay` is (unscaled, `farkasCheck`'s signs). | `anInfeasibleNodeLPReportsItsRay` (filter `DualProofTests`): after `solveNode` on an infeasible node the ray passes `farkasCheck` on `lp.applying(changes)`; a stub engine returns `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-02.2 | `struct DualProofRow: Sendable` (`columns`, `coefficients`, `constant`, `usesCutoff`, `lastActive`), read as `p·x ≥ constant`; `fromRay(_ y:lp:)`: p = Aᵀy on the structural columns, constant ρ = Σ(y⁺·rl − y⁻·ru), compensated sums. | `theRowOfARayIsTheAggregatedRow`: for `x + y ≥ 3` and `x − y ≤ 1` with the ray (1, −0.5) the row is `0.5x + 1.5y ≥ 2.5` to 1e-12. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-02.3 | `cleaned(globalLower:globalUpper:n:) -> DualProofRow?`: the dropping rule of CUT-03.4 with the global bounds; `nil` if the support exceeds max(50, n/5) or the coefficients span more than 1e8; the constant falls by 1e-9·(1 + abs(constant)). | `smallTermsWeakenTheRow`: the constant falls by the dropped term's largest value; `wideOrDenseRowsAreRejected`; a dropped term on an unbounded column rejects the row. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-02.4 | `struct DualProofPool: Sendable` (`rows`, `version`): `add(_:node:)` refuses a row equal to a stored one (to 1e-9 relative); at `capacity` the row idle longest leaves. `SearchTree` owns one: `addProof`, `proofs(ifNewerThan:)`. | `thePoolHoldsEachRowOnce`; `aFullPoolDropsItsOldestIdleRow` (with a capacity of 3 in the test); the version rises on every change. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-02.5 | `LinearPropagator.tightenExtra(columns:coefficients:atLeast:) -> Bool`: `false` when the row's maximum activity over the working bounds is below `atLeast − τ`; else rule M1 per entry through `accepted` and `setBounds`; `work` grows. | `anExtraRowTightensAndDetectsInfeasibility` (filter `PropagationTests`): `x + y ≥ 3` with x, y in [0, 2] gives the lower bounds 1 and 1; with x ≤ 0 it returns `false`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-02.6 | In `solveAndExpand`, when `search.dualProofs` and the node LP is `.infeasible`: `infeasibilityRay`, verified by `farkasCheck` on the node's problem, then `fromRay`, `cleaned`, `await tree.addProof`; a ray failing the check is counted only. | `anInfeasibleNodeFeedsThePool`: a search with infeasible nodes ends with `proofsAdded > 0`; with `dualProofs` off the counter is 0 and the deterministic results equal those recorded before this step. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-02.7 | §8.8 step 2: before `propagate`, the worker's pool snapshot (refreshed with the global bounds) goes row by row through `tightenExtra`; `false` closes the node; rows that closed or tightened get the node's id as `lastActive`. | `aPooledRowClosesTheSiblingSubtree`: on a model whose two subtrees are infeasible for one reason, the second is closed with `nodesClosedByPropagation ≥ 1` and fewer node LPs than with `dualProofs` off; the optimum is the same. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-02.8 | Test only: 100 small pure-integer models (debug 25), deterministic, `nodePropagation` and `dualProofs` on; the pool is read from the tree's summary. | `rayRowsHoldAtEveryFeasiblePoint`: every pool row with `usesCutoff == false` holds to 1e-7 at every point of `IntegerEnumeration.feasiblePoints`; the optimum equals `IntegerEnumeration.optimum`. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### TRE-03 — Dual proofs from the cutoff; the pool
*Files:* `Sources/ZTronLPBranchAndBound/DualProofPool.swift`, `Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift`, `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Sources/ZTronLPBranchAndBound/SearchTree.swift`, `Tests/ZTronLPBranchAndBoundTests/DualProofTests.swift`. · *Design:* §8.9 · *Needs:* TRE-02

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| TRE-03.1 | `DualProofRow.fromCutoff(y:reducedCosts:lp:)`: coefficients d on the structural columns, constant ρ = Σ(y⁺·rl − y⁻·ru) plus the objective's constant, `usesCutoff` true; `atLeastForm(cutoff:)` returns (−d, ρ − U): `d·x ≤ U − ρ` in ≥ form. | `theCutoffRowFollowsWeakDuality` (filter `DualProofTests`): on 50 small LPs, for random y and d = c − Aᵀy, `c·x ≥ ρ + d·x − 1e-9` at 200 points that satisfy the rows. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-03.2 | `NodeLPStrategy.lastDuals(_ w: borrowing Worker) -> (y: [Double], reducedCosts: [Double])?`, default `nil`; `Simplex` returns the engine's current unscaled duals and reduced costs, also after a run that stopped on the cutoff. | `theSimplexReportsItsDualsAfterACutoff`: after a `.cutoff` node the pair satisfies `d = c − Aᵀy` to 1e-9 on the node's problem; a stub engine returns `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-03.3 | When `search.dualProofs` and a node is closed by its bound (`.optimal` at or above the cutoff: y, d from its reduced costs; `.cutoff`: `lastDuals`): `fromCutoff`, kept if the least `d·x` over the node's bounds exceeds U − ρ, cleaned, added. | `aNodeAboveTheCutoffFeedsThePool`: on a model with an early incumbent, `proofsAdded` includes rows with `usesCutoff`; a row that would not have closed its own node is not added. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-03.4 | The step of TRE-02.7 reads a cutoff row through `atLeastForm(cutoff: currentCutoff())` each time it runs; the row is skipped while there is no incumbent. | `theCutoffRowTightensWithTheIncumbent`: one row leaves a node open at the cutoff 12 and closes it at the cutoff 10; with an infinite cutoff it is skipped. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-03.5 | Ageing: `mutating age(now:)` removes rows with `node − lastActive ≥ idleLimit`; the tree calls it at every 100th node it hands out. In deterministic mode `addProof` is applied in node order, when nodes finish. | `idleRowsLeaveThePool` (an active row stays); `deterministicRunsWithDualProofsAreIdentical`: twenty runs agree on status, objective, nodes and `proofsAdded`; a 2-thread run reaches the same optimum. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-03.6 | Test only: 100 small pure-integer models (debug 25); a test hook records every cutoff row together with the cutoff at its insertion. | `cutoffRowsHoldAtEveryBetterPoint`: each recorded row, read at its recorded cutoff, holds to 1e-7 at every enumerated feasible point whose objective is at most that cutoff. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### TRE-04 — Restarts
*Files:* `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPBranchAndBound/SearchTree.swift`, `Sources/ZTronLPBranchAndBound/PresolveChain.swift` (new), `Tests/ZTronLPBranchAndBoundTests/RestartTests.swift` (new). · *Design:* §8.11 · *Needs:* MPR-02, CUT-14, TRE-01
*Note:* `rootRestartShare` (0.20), `treeRestartShare` (0.30), `maxRootRestarts` (2) and `treeRestartNodeLimit` (10,000) are package constants that the tests may lower; the count of restarts is `TreeSummary.restarts`.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| TRE-04.1 | `SearchTree.fixedShare() -> Double`: the integer columns with `globalLower == globalUpper` now, less those fixed when the search problem was set, over the integer columns that were free then; 0 when none was free. | `theFixedShareCountsNewFixingsOnly` (filter `RestartTests`): 2 of 10 fixed at the start and 4 more fixed later give 0.5; no free column gives 0. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-04.2 | `struct PresolveChain`: `[Presolve]` in the order applied; `expandPrimal` runs them in reverse, `reducePrimal` forward, `expandBasis` in reverse. `search` uses the chain where MPR-02 used `pre`. | `aChainOfTwoPresolvesRoundTrips`: on 50 planted MILPs (debug 15) a feasible original point, reduced then expanded, has `maxViolation` ≤ 1e-9 on the original and the same objective to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-04.3 | Root restart, after the cut loop, root rounding and root fixing, when `search.restarts`, `fixedShare() ≥ 0.20` and fewer than 2 restarts: the search problem with the global bounds, cut rows removed, is presolved again; the root is redone. | `aRootRestartReachesTheSameOptimum`: on a knapsack where root fixing fixes 25% of the columns, `restarts == 1`, and status and objective equal those with `restarts` off to 1e-9. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-04.4 | `SearchTree.rebase(onto:incumbent:)`: the new problem's global bounds, the incumbent through `reducePrimal`, pseudocosts and the dual-proof pool emptied; the new root separates cuts afresh; MPR-02.3's admission expands through the chain. | `incumbentsSurviveARestart`: with the share lowered to force two restarts, every point of `incumbentHistory` passes `IncumbentRule.admits` on the original, and the final objective is not worse than the carried incumbent's. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-04.5 | Restart in the tree, once: after the fixings of TRE-01.4, when `nodesProcessed < 10,000` and `fixedShare() ≥ 0.30`, the tree closes with the reason `.restart`, the workers return, and `search` redoes TRE-04.3 with the incumbent. | `aTreeRestartHappensOnce`: on a model whose first incumbent comes below the root and fixes 30%, `restarts == 1` and the optimum equals the one with `restarts` off; with the node limit lowered to 0 there is no restart. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| TRE-04.6 | Test only: 50 small MILPs (debug 15), `restarts` on with both shares lowered to 0.05, deterministic. | `restartsKeepTheOptimum`: status and objective equal those with `restarts` off to 1e-9; `restarts` is at most 3; twenty runs are identical. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### SUB-01 — Sub-MIPs
*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/SubMIP.swift` (new), `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPBranchAndBound/SearchTree.swift`, `Tests/ZTronLPBranchAndBoundTests/SubMIPTests.swift` (new). · *Design:* §8.10 · *Needs:* MPR-02, HEU-01
*Note:* the cutoff reaches the inner search as its initial cutoff, not as an appended row (this group does not need CUT-01). `SubMIPBudget` holds the numbers of §13.6 until DEF-06 owns them. An inner `.infeasible` means "no better point here" and is never reported.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SUB-01.1 | `Heuristics` gains `rens: Bool = false`, `rins: Bool = false` as trailing initializer parameters; `.none` keeps both false. `BranchAndBound` gains the package properties `isSubMIP = false` and `initialCutoff: Double? = nil`. | `subMIPHeuristicsDefaultToOff` (filter `SubMIPTests`); every existing call site compiles unchanged. | Fable 5.2 · high | no |
| SUB-01.2 | `SubMIP.restricted(_ lp:lower:upper:) -> CompiledLP?`: the given bounds intersected with the problem's, integer bounds rounded inward, through `lp.withColumnBounds(xl:xu:)`; `nil` when a pair crosses. | `theRestrictedProblemKeepsRowsAndTightensColumns`: rows, costs and integer columns are the outer problem's; bounds are the intersection; crossing bounds give `nil`. | Fable 5.2 · high | no |
| SUB-01.3 | `SearchTree` takes `initialCutoff`: the search starts with that cutoff and `offerIncumbent` refuses a point whose objective is not below it. | `anInitialCutoffRefusesWorsePoints`: on a small minimization MILP with optimum 10, cutoff 10.5 returns the optimum and cutoff 10 returns no point. | Fable 5.2 · high | no |
| SUB-01.4 | `SubMIP.inner(nodeLimit:cutoff:)`: `BranchAndBound(engine: Simplex(.dual), presolve: .reduce, deterministic: true)` with the node limit, `isSubMIP` and `initialCutoff`; heuristics: rounding, the dives and Feasibility Jump only. | `theInnerSearchIsConfiguredAsASubMIP`: `isSubMIP`, `deterministic` and the limits hold the given values; `rens`, `rins`, `fixPropagateRepair` and `pump` are false. | Fable 5.2 · high | no |
| SUB-01.5 | `SubMIP.solve(outer:lower:upper:cutoff:nodeLimit:context:gate:) async -> (point: [Double], objective: Double, lpIterations: Int)?`: `restricted`, `inner`, solve; `nil` when the problem is `nil` or no point comes back. | `aSubMIPOverTheFullBoundsFindsTheOptimum`: on 20 small MILPs (at most 12 columns) the objective equals `BranchAndBound().solve` to 1e-6. | Fable 5.2 · high | no |
| SUB-01.6 | Inner context: `context.nested().silenced()`, one thread, `timeLimit` = the gate's remaining seconds, the same ledger. A point comes back only if `IncumbentRule.admits` holds on the outer problem. Package counter `subMIPRuns`. | `aSubMIPPointIsAdmittedOnTheOuterProblem` on the 20 models; `aSubMIPNeverStartsAnother`: an inner run built with `rens` and `rins` on reports `subMIPRuns == 0`. | Fable 5.2 · high | no |
| SUB-01.7 | `struct SubMIPBudget` (package) on `TreeSearch`: `spent` LP iterations of all sub-MIPs; `allows(mainIterations:) -> Bool` is `spent ≤ mainIterations / 10 + 5_000`; `SubMIP.solve`'s caller adds the inner iterations. | `theBudgetStopsFurtherSubMIPs`: with 0 main iterations, `spent` 4,999 allows and 5,001 refuses; with 100,000 main iterations 14,999 allows. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### SUB-02 — RENS
*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/SubMIP.swift`, `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Tests/ZTronLPBranchAndBoundTests/SubMIPTests.swift`. · *Design:* §8.10 · *Needs:* SUB-01, CUT-14
*Note:* the tests switch every other heuristic off, so that the sub-MIP's point is the first incumbent and its source can be asserted.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SUB-02.1 | `SubMIP.rensBounds(lp:x:integrality:) -> (lower: [Double], upper: [Double], fixedShare: Double)`: an integer column within `integrality` of an integer is fixed there; any other gets `⌊x_j⌋` and `⌈x_j⌉`; continuous columns keep theirs. | `rensFixesIntegralValuesAndBoxesTheRest`: integer values 2, 0.4, 3.0000001 give [2, 2], [0, 1], [3, 3]; a continuous 1.5 keeps its bounds; the share is 2/3. | Fable 5.2 · high | no |
| SUB-02.2 | In `search`, after the cut loop (or the root LP when no cuts run), before the tree: if `heuristics.rens`, not `isSubMIP`, share ≥ 0.5 and the budget allows: `SubMIP.solve`, node limit 5,000, the incumbent's cutoff, source `"rens"`. | `rensFindsTheFirstIncumbent`: on 30 `randomMILP(rows: 5, columns: 60)` models (debug 10) with only `rens` on, `incumbentHistory` starts with a `"rens"` entry and the final point passes `admits`. | Fable 5.2 · high | no |
| SUB-02.3 | Skips are counted in the package counter `rensSkipped`: a share under 0.5, or a budget that refuses. | `rensNeedsHalfTheColumnsFixed`: the 9-cycle packing model (`x_i + x_{i+1} ≤ 1`, maximize Σ x), whose root LP is 0.5 everywhere, runs no sub-MIP and counts one skip. | Fable 5.2 · high | no |
| SUB-02.4 | Test only: determinism and the off switch. | `rensRunsAreDeterministic`: twenty deterministic runs with `rens` on agree on status, objective, nodes and incumbent history; the existing determinism tests pass unmodified with `heuristics: .none`. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### SUB-03 — RINS
*Files:* `Sources/ZTronLPBranchAndBound/Heuristics/SubMIP.swift`, `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Tests/ZTronLPBranchAndBoundTests/SubMIPTests.swift`. · *Design:* §8.10 · *Needs:* SUB-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SUB-03.1 | `SubMIP.rinsBounds(lp:x:incumbent:integrality:) -> (lower:upper:fixedShare:)`: an integer column whose LP value and incumbent value differ by at most `integrality` is fixed at the incumbent's; every other column keeps the problem's bounds. | `rinsFixesWhereTheTwoPointsAgree`: x = (1, 0.3, 2) and incumbent (1, 0, 3) fix the first column only; the share is 1/3. | Fable 5.2 · high | no |
| SUB-03.2 | In `TreeSearch.expand`: if `heuristics.rins`, not `isSubMIP`, an incumbent, `node.id > 0`, `node.id % rinsInterval == 0` (200), share ≥ 0.5 and the budget allows: `SubMIP.solve`, cutoff `currentCutoff()`, node limit 1,000, source `"rins"`. | `rinsRunsAndItsPointsImprove`: on 30 `randomMILP(rows: 5, columns: 60)` models with `rinsInterval = 5`, `rinsRuns > 0` on at least 20 (printed), and every `"rins"` entry is better than the entry before it. | Fable 5.2 · high | no |
| SUB-03.3 | Test only: the conditions. | `rinsWaitsForAnIncumbentAndItsInterval`: with every heuristic that finds points off and a node limit of 3, `rinsRuns == 0`; with the interval at 200 on a search of fewer than 200 nodes, `rinsRuns == 0`. | Sonnet 5.5 · high | no |
| SUB-03.4 | RENS and RINS draw on the same `SubMIPBudget`; a refusal is counted in `rinsSkipped`. | `subMIPsStopAtTheBudget`: with a package override that makes the budget refuse after its first charge, `subMIPRuns == 1` over a whole search with both heuristics on. | Fable 5.2 · high | no |
| SUB-03.5 | Test only: determinism and the off switch. | `rinsRunsAreDeterministic`: twenty deterministic runs with `rins` on agree on status, objective, nodes and incumbent history; `heuristics: .none` reproduces the recorded results. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### SYM-01 — Symmetry: colour refinement
*Files:* `Sources/ZTronLPBranchAndBound/Symmetry/SymmetryDetector.swift` (new), `Sources/ZTronLPTestSupport/Generators.swift`, `Tests/ZTronLPBranchAndBoundTests/SymmetryTests.swift` (new). · *Design:* §8.12 · *Needs:* nothing
*Note:* in the generator every item, job and vertex gets a distinct seeded size or cost, so the only symmetries are those of the bins, machines or colours.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SYM-01.1 | `InstanceGenerator.symmetric(_ kind: SymmetricKind, seed:shuffle: UInt64? = nil)`: `.binPacking(items:bins:)` (`Σ_k x_jk = 1`, `Σ_j s_j·x_jk ≤ C·y_k`, min `Σ y_k`) and `.identicalMachines(jobs:machines:)` (`Σ_j s_j·x_jk ≤ T`, min T). | `theSymmetricModelsHaveAFeasiblePoint` (filter `SymmetryTests`): "item j in bin j mod bins" has `maxViolation` ≤ 1e-9 for 5 seeds of each kind; `shuffle` permutes columns and rows and keeps m, n, nnz. | Fable 5.2 · high | no |
| SYM-01.2 | Kinds `.colouring(vertices:colours:)` (`Σ_c x_vc = 1`, `x_uc + x_vc ≤ w_c` on the edges of a seeded cycle with chords, min `Σ γ_c·w_c` with equal γ) and `.asymmetric(columns:)` (knapsack rows, pairwise distinct costs and columns). | `theOtherKindsAreBuilt`: a proper colouring is feasible for `colouring(5, 3)`; in `asymmetric(columns: 20)` no two columns have the same cost. | Fable 5.2 · high | no |
| SYM-01.3 | `struct SymmetryPartition`: `columnColour`, `rowColour`, `colourCount`, `isDiscrete`, `isDiscreteOnColumns`. `initialPartition(_ lp:)`: colours by sorted keys, columns by (integer, lower, upper, cost), then rows by (lower, upper). | `initialColoursGroupEqualData`: on `binPacking(items: 4, bins: 3)` the 12 x columns share one colour, the 3 y columns another, and the rows fall into 2 colours. | Fable 5.2 · high | no |
| SYM-01.4 | `refineOnce(_:lp:) -> SymmetryPartition`: a column's key is its colour and the sorted list of (coefficient, row colour); rows likewise through `lp.aT`. Keys are hashed, compared inside a bucket, and numbered by sorting (old colour, key). | `oneRoundSplitsColumnsByTheirRows`: on `binPacking(4, 3)` after one round, `x_jk` and `x_j'k'` share a colour exactly when j = j'. | Fable 5.2 · high | no |
| SYM-01.5 | `refine(_:lp:work:) -> SymmetryPartition`: rounds until the colour count stops growing; `work` grows by nnz per round. | `refinementReachesAFixedPoint`: a second `refine` changes nothing; `asymmetric(columns: 12)` ends discrete on columns; in `binPacking(4, 3)` the three bins' columns of every item still share a colour. | Fable 5.2 · high | no |
| SYM-01.6 | `enum SymmetryVertex { case column(Int32), row(Int32) }`; `individualize(_:in:) -> SymmetryPartition`: the vertex gets the new colour `colourCount`; nothing else changes. | `individualizingSplitsACell`: after individualizing `x_11` and refining `binPacking(4, 3)`, `x_11` and `y_1` are alone in their cells and bins 2 and 3 still share colours. | Fable 5.2 · high | no |
| SYM-01.7 | Test only: invariance under renumbering. | `aPermutedCopyGetsTheSameColourHistogram`: for the four kinds and 5 shuffles each, the sorted cell sizes of the refined partition equal those of the unshuffled model. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### SYM-02 — Symmetry: generators
*Files:* `Sources/ZTronLPBranchAndBound/Symmetry/SymmetryDetector.swift`, `Tests/ZTronLPBranchAndBoundTests/SymmetryTests.swift`. · *Design:* §8.12 · *Needs:* SYM-01
*Note:* only a generator that passes `verify` is ever kept, so a hash collision or a missed candidate costs symmetries and never validity (§8.12).

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SYM-02.1 | `struct SymmetryGenerator: Sendable` (`columnImage`, `rowImage`). `verify(_:lp:) -> Bool`, exact: types, bounds and costs of columns, bounds of rows, and every `a_ij == a_σ(i)σ(j)` through a lookup in the image column's sorted rows. | `verificationAcceptsOnlyAutomorphisms`: a hand-built swap of two bins of `binPacking(4, 3)` passes; a swap of two columns of different items fails; on 50 random permutations the answer equals a dense check in the test. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-02.2 | `leaderCell(of:) -> (leader: Int32, members: [Int32])?`: the largest column cell with more than one member, the lowest colour on a tie; the leader is its lowest column; `nil` when no such cell exists. | `theLeaderIsTheLowestColumnOfTheLargestCell`: on a hand-built partition with cells of sizes 3, 3 and 2 the first cell's lowest column leads. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-02.3 | `descend(_ a:_ b:lp:work:) -> (a, b)?`: until discrete, individualize in each copy the lowest member of the lowest-coloured cell with several members and refine; `nil` if the copies' cell sizes differ or after 32 rounds. | `theDescentEndsDiscreteOrGivesUp`: on `binPacking(3, 3)` with `x_11` and `x_12` individualized it returns two discrete partitions; two hand-made unequal partitions give `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-02.4 | `candidateMap(_ a:_ b:) -> SymmetryGenerator`: the vertex of colour c in a goes to the vertex of colour c in b, for columns and for rows. | `theCandidateMapIsAPermutation`: both images are permutations; equal partitions give the identity. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-02.5 | `generators(leader:members:partition:lp:work:)`: for each other member, in index order, not yet in the leader's orbit: individualize leader and member in two copies, refine, `descend`, `candidateMap`, `verify`, keep. | `binSwapsAreFound`: on `binPacking(4, 3)` at least one generator is returned, every one passes the dense check, and one of them has order 2. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-02.6 | The limits: at most `maxCandidates` = 64 members per leader, and `work ≤ symmetryWorkLimit` = 200·nnz, tested before each candidate; past either the function returns what it has. | `theLimitsEndTheSearchCleanly`: with the work limit overridden to nnz the result holds only verified generators; with the default on `binPacking(6, 4)` the orbit of `y_1` under the generators has 4 members. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-02.7 | `detect(_ lp:) -> SymmetryChain` (`leaders`, `generatorSets`): P_1 = the refined initial partition; round k finds S_k for its leader; P_{k+1} = P_k with that leader individualized, refined; stops with no leader cell or at the work limit. | `everyGeneratorFixesTheEarlierLeaders`: on the three symmetric kinds each generator of S_k maps leaders 1…k−1 to themselves and passes the dense check. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-02.8 | Test only: no symmetry, some symmetry, determinism. | `anAsymmetricModelHasNoGenerators` for `asymmetric(columns: 20)`; `colouring(5, 3)` yields at least one generator; two calls of `detect` return equal chains. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### SYM-03 — Symmetry: orbits and rows
*Files:* `Sources/ZTronLPBranchAndBound/Symmetry/SymmetryRows.swift` (new), `Tests/ZTronLPBranchAndBoundTests/SymmetryTests.swift`. · *Design:* §8.12 · *Needs:* SYM-02
*Note:* validity is tested with a brute-force enumeration local to the test file (integer boxes of at most 65,536 points), because this group does not need X-02.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SYM-03.1 | `struct ColumnUnionFind` (`init(count:)`, `find`, `union`, `add(_ generator:)` uniting every column with its image, `members(of:) -> [Int32]` ascending). | `theUnionFindFollowsGenerators`: after adding the swap of bins 1 and 2 of `binPacking(4, 3)`, `x_j1` and `x_j2` share a class for every j and `x_j3` is alone. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-03.2 | `SymmetryRows.orbits(of chain:) -> [[Int32]]`: from the last round backwards, add S_k to the union–find, then O_k is the class of leader k. So O_k is the orbit under S_k ∪ S_{k+1} ∪ … (§8.12). | `everyOrbitIsClosedUnderItsGenerators`: on the three symmetric kinds O_k holds leader k and is mapped onto itself by every generator of rounds k and later. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-03.3 | `SymmetryRows.rows(chain:orbits:) -> [(columns: [Int32], coefficients: [Double], lower: Double, upper: Double)]`: `x_leader − x_j ≥ 0` for every other member j of every O_k, in round order. | `theRowsOrderEachOrbitUnderItsLeader`: the number of rows is Σ(size of O_k − 1); each has the entries +1 on the leader and −1 on the member, lower 0, upper +∞. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-03.4 | The cap `max(100, n/10)` rows: orbits by decreasing size (the earlier round on a tie); an orbit that does not fit keeps its lowest members. | `theCapKeepsTheLargestOrbitsFirst`: with the cap overridden to 3 on `binPacking(6, 4)` exactly 3 rows remain, all from the largest orbit. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| SYM-03.5 | Test helper `bruteForceOptimum(_ lp:extraRows:) -> (objective: Double, optimalPoints: Int)?` in the test file: every point of the integer box (at most 65,536; no continuous columns), feasibility by `maxViolation` ≤ 1e-9 and the extra rows. | `bruteForceAgreesWithTheSearch`: equal to `BranchAndBound().solve` to 1e-9 on `binPacking(4, 3)`, `identicalMachines(3, 3)` and `colouring(4, 3)`. | Fable 5.2 · high | no |
| SYM-03.6 | Test only: validity of the rows. | `theRowsKeepTheOptimum`: for those three models and 5 seeds each, the optimum with the rows equals the optimum without. `theRowsRemoveSymmetricOptima`: the number of optimal points falls on `binPacking(4, 3)`. | Fable 5.2 · high | no |
| SYM-03.7 | Test only: nothing where there is nothing, and subsets stay valid. | `noSymmetryNoRows` for `asymmetric(columns: 12)`; with the work limit overridden to nnz and with the cap at 1, the rows still keep the optimum on the 15 cases of SYM-03.6. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### SYM-04 — Symmetry in the search
*Files:* `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Scripts/miplib/Sources/Runner/main.swift`, `Tests/ZTronLPBranchAndBoundTests/SymmetryTests.swift`, `HANDBOOK.md`. · *Design:* §8.12 · *Needs:* SYM-03, MPR-02, HEU-01, BEN-02, CUT-01
*Note:* `SearchOptions` is TRE-01's: if it exists use its `symmetry` field, else create the struct here with `nodePropagation`, `dualProofs`, `restarts`, `symmetry`, all false, and the `search:` parameter. The rows are appended with `CompiledLP.appendingRows` (CUT-01). They carry DEF-02's row tag if it exists, else the list `symmetryRowIndices`.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| SYM-04.1 | `SearchOptions.symmetry` (default false) and `BranchAndBound(search:)`, as the note says. | `symmetryDefaultsToOff` (filter `SymmetryTests`); every existing call site compiles unchanged. | Fable 5.2 · high | no |
| SYM-04.2 | In `search`, after presolve and before the root LP, if `search.symmetry`: `detect`, `orbits`, `rows`; append them (`sym1`…) to the search problem; keep `symmetryRowIndices`; package fields `symmetryRows`, `symmetryGenerators`. | `symmetryRowsEnterTheSearchProblem`: on `binPacking(4, 3)` `symmetryRows > 0`, and the optimum equals the one with symmetry off to 1e-9, with `.boundsOnly` and with `.reduce`. | Fable 5.2 · high | no |
| SYM-04.3 | The heuristics and the dives run on the problem with the rows; `TreeSearch` keeps `admissionProblem`, the problem without them, and `IncumbentRule.admits` (and MPR-02.3's check on the original) never sees a symmetry row. | `thePointSatisfiesTheRowsAndTheOriginal`: on the three symmetric kinds and 5 seeds the returned point passes `admits` on the original and has `x_leader ≥ x_j` for every symmetry row. | Fable 5.2 · high | no |
| SYM-04.4 | Test only: the tree shrinks. | `symmetryRowsShrinkTheTree`: on `binPacking(6, 4)` and `identicalMachines(6, 3)`, deterministic and with `heuristics: .none`, the optimum is equal on 10 seeds and `nodesProcessed` is not higher with symmetry on at least 7 of them (printed). | Sonnet 5.5 · high | no |
| SYM-04.5 | Test only: determinism and the off switch. | `symmetricSearchIsDeterministic`: twenty deterministic runs with symmetry on agree on the point, the nodes and the LP iterations; `SearchOptions()` reproduces the recorded results of the existing determinism tests. | Sonnet 5.5 · high | no |
| SYM-04.6 | Runner: `ZTRONLP_SYMMETRY=on` sets `search.symmetry` for the search strategies; record fields `symmetry`, `symmetryRows`, `symmetryGenerators`. Start in the background the quick panel with it off and on (labels `sym-off`, `sym-on`). | Both `.corpora/miplib2017/panel/sym-off.jsonl` and `sym-on.jsonl` hold 6 instances; the second's `bbdual` records carry the three fields. | Sonnet 5.5 · medium | no |
| SYM-04.7 | Paste `python3 -I Scripts/miplib/compare.py sym-off sym-on` into HANDBOOK under "Symmetry on the quick panel", with the rows and generators found per instance. | HANDBOOK has the section with a line for each of the 6 instances; the guards `gt2` and `22433` are proved in both runs. | Sonnet 5.5 · medium | Opus 5.5 · high, the whole group |

##### G11 — Gate: proof machinery
*Steps:* G11.1 to G11.3, with their agents and reviews, in §12.3 · *Needs:* CUT-22, CUT-23, TRE-03, TRE-04, SUB-02, SUB-03, SYM-04, DEF-06, DEF-16, G4, G5, G9

#### SYS — interior point, memory, input, routing

##### MEM-01 — The memory ledger
*Files:* `Sources/ZTronLPCore/Solve/Strategy.swift`, `Sources/ZTronLPNumerics/MemoryLedger.swift` (new), `Sources/ZTronLPNumerics/Concurrency.swift`, `Sources/ZTronLPNumerics/WorkGate.swift`, `Tests/ZTronLPNumericsTests/MemoryLedgerTests.swift` (new). · *Design:* §9.2 · *Needs:* nothing
*Note:* `SolveContext` lives in Core, which cannot import Numerics: Core declares the protocol and the error, `MemoryLedger` conforms, as `SolveAccelerator` does for the Metal tier.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| MEM-01.1 | Core: `struct MemoryBudgetExceeded: Error, Sendable, Hashable` (`requested`, `remaining`, `what`); `protocol MemoryCharging: Sendable` (`charge(_:for:)` throwing it, `release(_:)`, `remaining`); `SolveContext.ledger`, default `nil`. | `theContextCarriesALedger` (`SolveTypesTests`): default `nil`; `nested()` and `silenced()` return the same instance (`===`). | Fable 5.2 · high | no |
| MEM-01.2 | `final class MemoryLedger: MemoryCharging`: `limit`, `ManagedAtomic<Int>` for `used` and `peak`; `charge` is a compare-exchange loop that throws when `used + bytes > limit`, leaving `used` as it was; `release`; `remaining`; `peakBytes`. | `chargesAddAndRefuse`: limit 100: 60 is charged, 50 more throws with `remaining == 40`, after `release(60)` `remaining == 100`, `peakBytes == 60`. Filter: `MemoryLedgerTests`; `Scripts/lint.sh` passes. | Fable 5.2 · high | no |
| MEM-01.3 | Concurrency test, no new code: 8 tasks each doing 2,000 times `charge(1024)` then `release(1024)` on success, under a limit of 4,096. | `concurrentChargesNeverExceedTheLimit`: `remaining == 4,096` at the end, `peakBytes ≤ 4,096`, successes plus refusals equal 16,000. | Fable 5.2 · high | no |
| MEM-01.4 | `MemoryBudget.ledger(for: SolveContext) -> any MemoryCharging`: the context's ledger, else a new `MemoryLedger(limit: MemoryBudget.resolve(context))`. `SolveContext.attachingLedger()` returns a copy that carries it. | `theLedgerComesFromTheBudget`: `memoryBudgetBytes = 1 << 20` gives `remaining == 1,048,576`; a context that has a ledger gets the same instance back. | Fable 5.2 · high | no |
| MEM-01.5 | `StopSignal.memoryBudget`, with `stopReason == .memoryBudget`; every switch over `StopSignal` handles the case (a mechanical edit), so an engine can end as `.noSolution(stoppedBy: .memoryBudget)` by throwing it. | `memoryIsAStopReason` (`WorkGateTests`): the mapping holds; the package builds with warnings as errors; `swift test --filter ZTronLPLivenessTests` passes. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### MEM-02 — Engines charge the ledger
*Files:* `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Sources/ZTronLPNumerics/Sparse.swift` (`SparseQRFactorization`), `Sources/ZTronLPSimplex/Simplex.swift` (`makeFactorization`, `makeEngine`), `Sources/ZTronLPSimplex/SimplexEngine.swift` (`refactorize`), `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPOptimizer/Portfolio.swift`, `Tests/ZTronLPSimplexTests/MemoryChargeTests.swift` (new). · *Design:* §9.2 · *Needs:* MEM-01, LU-07

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| MEM-02.1 | `BasisFactorization.factorBytes: Int`, default 0 in an extension. `DenseLUBasis`: `8·m·m`; `SparseLUBasis`: 24 bytes per nonzero of L and U; `SparseQRBasis`: the symbolic factorization's `factorSize_Double`. | `factorBytesAreReported` (`BasisFactorizationTests`): dense with m = 50 gives 20,000; sparse LU on a triangular basis with z nonzeros gives 24·z; sparse QR gives a positive number. | Fable 5.2 · high | no |
| MEM-02.2 | `SimplexEngine.ledger` and `chargedBytes`, set in `makeEngine` from `MemoryBudget.ledger(for:)`. `refactorize()`: after `refactor`, release the old charge and charge `factor.factorBytes`; a refusal throws `StopSignal.memoryBudget`. | `aFactorOverTheBudgetStopsTheSolve`: a 100-row LP, dense LU forced: under 1 KB `.noSolution(stoppedBy: .memoryBudget)`; under 1 MB `.optimal`, and after `releaseCharges()` at the end of `Simplex.solve` the ledger is back at its limit. | Fable 5.2 · high | no |
| MEM-02.3 | `makeFactorization(rows:ledger:)`: `.automatic` takes dense LU only when `ledger.remaining ≥ 8·m·m`; otherwise `SparseLUBasis`. | `automaticAvoidsADenseFactorItCannotPayFor`: m = 1,000 under a 1 MB budget: the engine's factorization is `SparseLUBasis` and the LP ends `.optimal`. | Fable 5.2 · high | no |
| MEM-02.4 | `SparseQRFactorization`: symbolic first, `predictedBytes`, numeric second. `SparseQRBasis` charges the prediction to its `ledger` (set by `makeFactorization`); a refusal throws the new `NumericalError.memoryBudget(bytes:)`. | `sparseQRGivesWayToSparseLU`: on that error `refactorize()` swaps in `SparseLUBasis` once: `.sparseQR` forced on a 2,000-row LP under a budget below its prediction ends `.optimal` with the warning "sparse QR needs … bytes; using sparse LU". | Fable 5.2 · high | no |
| MEM-02.5 | Branch and bound: the workers' engines charge the solve's one ledger. A worker whose engine cannot be charged is not started; with no worker at all the answer is `.noSolution(stoppedBy: .memoryBudget)`. Charges are released at the end. | `aRefusingLedgerRunsWithFewerWorkers` (`ZTronLPBranchAndBoundTests`): a stub `MemoryCharging` that accepts one engine's charges: 4 threads reach the optimum of the unlimited run on a small MILP; a stub that refuses all gives the status. | Fable 5.2 · high | no |
| MEM-02.6 | `Automatic` and `Conditioned` call `attachingLedger()`; `Portfolio` gives each member its own `MemoryLedger` with `MemoryBudget.resolve(context) / count`, in place of the split of `memoryBudgetBytes` alone. | `facadesAttachALedger` (`ZTronLPOptimizerTests`): the context a stub strategy receives from each facade has a ledger; two portfolio members get two ledgers of half the budget each. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### IPM-01 — Predicted factor size and time; refusal
*Files:* `Sources/ZTronLPNumerics/Sparse.swift` (`SparseSymmetricSolver`), `Sources/ZTronLPNumerics/Dense.swift`, `Sources/ZTronLPInteriorPoint/IPMWorker.swift`, `Sources/ZTronLPInteriorPoint/InteriorPoint.swift`, `Sources/ZTronLPOptimizer/Automatic.swift`, `Tests/ZTronLPNumericsTests/SparseTests.swift`, `Tests/ZTronLPInteriorPointTests/RefusalTests.swift` (new). · *Design:* §9.1 · *Needs:* MEM-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| IPM-01.1 | `SparseSymmetricSolver.predictedFactorBytes`, `predictedWorkspaceBytes` from the symbolic factorization (`factorSize_Double`, `workspaceSize_Double`). If Accelerate lacks these fields, note what it reports and derive both from that. | `symbolicSizesAreReported` (`SparseTests`): a tridiagonal pattern of order 1,000 predicts between 8·1,999 and 64·8·1,999 bytes; a full pattern of order 200 at least 8·20,100. | Fable 5.2 · high | no |
| IPM-01.2 | `IPMWorker.predictedFactorBytes` (sparse path: the solver's two numbers added; dense path: `8·m·m`) and `predictedFactorNonzeros` (factor bytes / 8). | `theWorkerPredictsItsFactor` (`RefusalTests`): a 500-row sparse LP reports the solver's numbers; a 100-row LP reports 80,000 bytes. | Fable 5.2 · high | no |
| IPM-01.3 | In `InteriorPoint`, before the worker runs: `MemoryBudget.ledger(for: context).charge(predictedFactorBytes, for: "interior-point factor")`, released at the end. A refusal answers `.noSolution(stoppedBy: .memoryBudget)`, bytes in a warning. | `aFactorOverTheBudgetIsRefused`: a 2,000-row LP under a 64 KB budget gets that status in under 1 s, and the warning contains the predicted bytes. | Fable 5.2 · high | no |
| IPM-01.4 | `static let choleskyFlopRate: Double` beside `DenseCholesky`: factor one fixed 600 × 600 positive definite matrix and divide `600³/3` by the seconds; computed once per process. | `theFlopRateIsMeasuredOnce` (`DenseTests`): finite, between 1e8 and 1e12; two reads are equal. | Fable 5.2 · high | no |
| IPM-01.5 | `IPMOutcome.Status.declined(String)`. In `IPMWorker.run`, before the first numeric factorization: if `predictedFactorNonzeros² / m / rate` exceeds `gate.remainingSeconds`, return `.declined`. Worker property `flopRateOverride: Double?`. | `aFactorThatCannotFitIsDeclinedAtOnce`: a worker with the override at 1 flop/s under a 1 s deadline returns `.declined` in under 0.2 s; without the override it runs. | Fable 5.2 · high | no |
| IPM-01.6 | `factorNormalEquations` records `lastFactorSeconds`; before each later factorization, `gate.remainingSeconds < lastFactorSeconds` returns `.declined`. Worker property `lastFactorSecondsOverride: Double?` for the test. | `aSecondFactorThatCannotFitIsNotStarted`: with the override at 10 s and a 1 s deadline the worker returns `.declined` after exactly one factorization. | Fable 5.2 · high | no |
| IPM-01.7 | `InteriorPoint` maps `.declined(text)` to `.noSolution(stoppedBy: .timeLimit)` with the text as a warning. `InteriorPointAnalysis.refusal: String?` (package) is set for the memory refusal and for both time refusals, `nil` otherwise. | `refusalsAreMarked`: the answer of IPM-01.3's run has a non-nil `refusal`; a run stopped by an ordinary 0.01 s time limit has `nil`; `InteriorPointStopTests` passes. | Fable 5.2 · high | no |
| IPM-01.8 | `Automatic.afterInteriorPoint(_:refusal:) -> Choice?`: `.dualSimplex` for a refusal. Package `solve(_:context:interiorPointRows:)`, which `solve` calls with the constant: after a refusal, `Simplex(.dual)` with the time left and a warning. | `aDeclinedLPIsSolvedByTheSimplex` (`ZTronLPOptimizerTests`): a 300-row LP, `interiorPointRows: 0`, budget 64 KB: `.optimal` with the warning "the interior point declined (…); solved by the dual simplex"; without the budget, no warning. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### IPM-02 — Dense columns outside the factor
*Files:* `Sources/ZTronLPInteriorPoint/IPMWorker.swift`, `Sources/ZTronLPInteriorPoint/SchurComplement.swift` (new), `Sources/ZTronLPOptimizer/Automatic.swift`, `Tests/ZTronLPInteriorPointTests/DenseColumnTests.swift` (new). · *Design:* §9.1 · *Needs:* IPM-01

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| IPM-02.1 | `StandardForm.splitColumns: [Int]`: the columns above `denseLimit` (0.3 of the kept rows, more than 3 rows), or empty when there are more than `maxSplitColumns = 100` of them. `denseColumns` keeps its meaning. | `denseColumnsAreListed`: an LP of 500 rows with 2 columns of 400 entries lists those 2; with 101 such columns the list is empty. Filter: `DenseColumnTests`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| IPM-02.2 | The normal-equations pattern in `IPMWorker.init` and `normalMatrixValues` leave the split columns out: M_s = A_s·Θ_s·A_sᵀ + δ·I. | `thePatternLeavesTheDenseColumnOut`: with one dense column in a 500-row LP the pattern equals that of the LP without the column, and the worker takes the sparse path (`useDense == false`). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| IPM-02.3 | `struct SchurComplement`: from a closure that solves with M_s, the k split columns and Θ_d, compute V = M_s⁻¹A_d (k solves) and factor `Θ_d⁻¹ + A_dᵀV` with `DenseCholesky`; `apply(_ rhs:)` returns the correction of §9.1. | `theSchurSolveMatchesADenseSolve`: on 20 random positive definite 30 × 30 M_s with k = 3, `M_s⁻¹r` minus the correction equals a dense solve with the full M to 1e-9 relative. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| IPM-02.4 | `factorNormalEquations` builds the `SchurComplement` after each factorization when columns are split; `solveFactored` applies the formula of §9.1. | `splitSolvesMatchTheFullMatrix`: on 20 LPs with 1 to 3 dense columns the solve agrees with the unsplit worker's (dense path) to 1e-8 relative at three values of Θ. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| IPM-02.5 | One refinement step after every split solve: `x ← x + solve(r − M·x)` with the full M through `applyNormalMatrix`. | `refinementRecoversTheResidual`: with Θ spread over 1e8 the relative residual `‖M·x − r‖ / ‖r‖` is at most 1e-10 with the step and larger without it. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| IPM-02.6 | `run`: the warning "the normal equations will be dense" is given only when dense columns exist and were not split; `denseColumnCount` is unchanged. | `aDenseColumnLPIsSolvedSparse`: a 1,000-row LP with one dense column ends `.optimal` within 1e-7 of `Simplex(.dual)`'s objective, without that warning. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| IPM-02.7 | `Automatic.choice(for:)`: `.sparseSimplex` only when more than 100 columns are dense; otherwise the interior point as for any LP above `interiorPointRows`. | `automaticKeepsTheInteriorPointForFewDenseColumns` (`ZTronLPOptimizerTests`): 12,000 rows and 1 dense column gives `.interiorPoint`; 101 dense columns give `.sparseSimplex`. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### IO-01 — `$` comments in MPS
*Files:* `Sources/ZTronLPCore/IO/MPSFormat.swift`, `Tests/ZTronLPCoreTests/MPSFormatTests.swift`. · *Design:* §9.3 · *Needs:* nothing

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| IO-01.1 | `droppingComment(_:section:)`: a token starting with `$` ends the line when it is in field 3 or follows a complete data line (ROWS: type, name; COLUMNS, RHS, RANGES: one or two pairs; BOUNDS: a full bound). Call after `fields(of:fixed:)`. | `aDollarCommentEndsAColumnsLine`: a model whose COLUMNS section holds the literal line `C0063540  LB_full  0   $ empty column` reads, free and fixed format, to the same problem as the file without the comment. | Sonnet 5.5 · medium | no |
| IO-01.2 | Tests for the other sections and for names: `$` comments at the end of ROWS, RHS, RANGES and BOUNDS lines; a column named `$x` (field 2) and a row named `$r` in ROWS (field 2) still read as names. | `dollarCommentsInEverySection` and `aNameMayStartWithADollarInFieldTwo` pass; `swift test --filter MPSFormatTests` and `swift test --filter ReaderStructureTests` pass. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### IO-02 — Indicator constraints as big-M rows
*Files:* `Sources/ZTronLPCore/IO/MPSFormat.swift`, `Sources/ZTronLPCore/IO/IndicatorRows.swift` (new), `Tests/ZTronLPCoreTests/MPSIndicatorTests.swift` (new), `Tests/ZTronLPCoreTests/Golden/indicator.mps` (new). · *Design:* §9.3 · *Needs:* X-06

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| IO-02.1 | Parse `INDICATORS` into `[(row: String, column: String, value: Int, line: Int)]` from lines `IF row column value`; another keyword, or a value other than 0 or 1, is a syntax error naming the line. The section is still refused after parsing. | `indicatorLinesAreParsed`: three lines give three records; a value of 2 gives a syntax error with its line number. Filter: `MPSIndicatorTests`. | Fable 5.2 · high | no |
| IO-02.2 | Validation: the column must be an integer column with bounds [0, 1]; the row must exist and not be the objective; a row may carry one indicator. Each failure is an `invalid model` error naming the row. | `indicatorsAreValidated`: one test case per failure, each message contains the row's name. | Fable 5.2 · high | no |
| IO-02.3 | `IndicatorRows.bigM(…) -> Double?` from `RowActivity` (X-06) over the row without the binary: for `≤ b`, `M = maxActivity − b`; for `≥ b`, `M = b − minActivity`; `nil` when the activity needed is infinite; 0 when M would be negative. | `bigMFromActivity`: `x + y ≤ 4` with x, y in [0, 10] gives 16; `x + y ≥ 4` gives 4; an unbounded column gives `nil`. | Fable 5.2 · high | no |
| IO-02.4 | Rewriting a `≤` row: for value 1 add the coefficient `+M` on the binary and raise the right-hand side to `b + M`; for value 0 add `−M` and keep b. | `aLessRowHoldsExactlyWhenActive`: over z in {0, 1} and a grid of x in the bounds, the new row holds exactly when z differs from the value or `aᵀx ≤ b`. | Fable 5.2 · high | no |
| IO-02.5 | `≥` rows (the mirror) and equalities: the row becomes its `≤` half in place and a new row `<name>_ge` with the `≥` half is appended. | `greaterAndEqualRowsAreRewritten`: the grid test of IO-02.4 for a `≥` row and an equality; the equality yields two rows with those names. | Fable 5.2 · high | no |
| IO-02.6 | In `MPSFormat.parse`, once BOUNDS are known, convert every indicator; a `nil` `bigM` throws `unsupported` with "indicator row R needs a finite activity bound". `LAZYCONS` and the other refused sections keep today's error. | `unboundedIndicatorsStayUnsupported` (message contains the row name) and `lazyConstraintsAreStillRefused` pass. | Fable 5.2 · high | no |
| IO-02.7 | Golden file `indicator.mps`: two rows, two continuous columns in [0, 5], one binary, one indicator on a `≤` row. | `theGoldenIndicatorModelReads`: 2 rows, 3 columns, the binary's coefficient is the hand-computed M and the right-hand side `b + M`; `swift test --filter ZTronLPCoreTests` passes. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### IO-03 — `LAZYCONS` rows
*Files:* `Sources/ZTronLPCore/IO/MPSFormat.swift`, `Tests/ZTronLPCoreTests/MPSLazyRowsTests.swift` (new). · *Design:* §9.3 · *Needs:* nothing
*Note:* IO-03.1 looks before anything is changed; if the two files do not have the format §9.3 describes, the step records what they have in HANDBOOK and the group stops there.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| IO-03.1 | List the collection's files with a `LAZYCONS` section (`unzip -p` and `zgrep -l`, into a scratch directory); print the 5 lines after each section header. Record in HANDBOOK, section "Gates of v0.2", whether every line there is a `ROWS`-format line (a type letter and a row name). | HANDBOOK names the two files and quotes one line of each; the format is confirmed or the group is marked stopped. | Sonnet 5.5 · medium | no |
| IO-03.2 | In `MPSFormat`, remove `LAZYCONS` from the refused sections; read its lines with the `ROWS` line parser, appending the rows after those of `ROWS`. A row declared in both sections is `invalid model`. | `lazyRowsAreOrdinaryRows` (filter `MPSLazyRowsTests`): a 2-column model with one `ROWS` row and one `LAZYCONS` row reads as m = 2 with both rows' coefficients and bounds; a duplicate name throws. | Sonnet 5.5 · medium | no |
| IO-03.3 | Test the round trip and the unchanged refusals. | `otherSectionsAreStillRefused`: `SOS` and `QUADOBJ` still throw `unsupported`; a model written by `MPSFormat.write` after reading lazy rows reads back equal; `swift test --filter ZTronLPCoreTests` passes. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### AUT-01 — `Automatic` as a portfolio on integer models
*Files:* `Sources/ZTronLPCPSAT/CPSAT.swift`, `Sources/ZTronLPOptimizer/Automatic.swift`, `Tests/ZTronLPOptimizerTests/FacadeTests.swift`, `Tests/ZTronLPOptimizerTests/AutomaticPortfolioTests.swift` (new). · *Design:* §9.4 · *Needs:* nothing
*Note:* a `Portfolio` with one thread runs its members in turn and the first would use the whole limit, so with fewer than two threads `Automatic` keeps branch and bound alone. The node engine stays `Simplex(.primal)` until G7 decides.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| AUT-01.1 | `public static func CPSAT.accepts(_ problem: CompiledLP) -> Bool`: true when `CPModel(problem)` loads, false when it throws `SolverError.unsupported` — the loader in `CPModel.swift` is the one test of the model class (§9.4). | `cpsatAcceptsItsModelClass` (filter `AutomaticPortfolioTests`): a binary knapsack is accepted; a continuous column, an integer column with an infinite bound and a coefficient 0.1234567 are each refused. | Fable 5.2 · high | no |
| AUT-01.2 | `Automatic.Choice.integerPortfolio`; `choice(for:)` returns it when every column is integer and `CPSAT.accepts(problem)`, and `.branchAndBound` for any other model with integer columns. Update the type's comment. | `integerModelsChooseThePortfolio`: a pure-integer model gives `.integerPortfolio`; the same with one continuous column gives `.branchAndBound`; the LP assertions of `AutomaticTests` are unchanged. | Fable 5.2 · high | no |
| AUT-01.3 | `solve` for `.integerPortfolio`, with at least two threads: `Portfolio([BranchAndBound(engine: Simplex(.primal)), CPSAT()])`, returned as `AnySolutionAnalysis` with the portfolio's engine name, as the other cases are. | `automaticProvesWhatCPSATProves`: on `2·Σ x_i = 41` over 40 binaries `Automatic()` answers `.infeasible` within a 2 s limit and its `engine` names the portfolio. | Fable 5.2 · high | no |
| AUT-01.4 | With `context.resolvedThreads < 2` the choice `.integerPortfolio` runs branch and bound alone, with the warning "one thread: the integer portfolio was not used". | `oneThreadKeepsBranchAndBound`: with `context.threads = 1` on a 10-column knapsack the answer is `.optimal`, `engine` starts with `BranchAndBound`, and the warning is present. | Fable 5.2 · high | no |
| AUT-01.5 | Test only: the facade's existing tests, with their expectations for integer models brought up to date. | `swift test --filter ZTronLPOptimizerTests` passes; `Scripts/lint.sh` holds. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### UNB-01 — Unbounded integer problems are decided
*Files:* `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPBranchAndBound/SearchTree.swift`, `Tests/ZTronLPBranchAndBoundTests/UnboundedRelaxationTests.swift`. · *Design:* §9.5 · *Needs:* STB-01
*Note:* the test models are built by hand: x, y binary, z ≥ 0 integer and in no row, minimize −z, with the row `x + y = 1` (unbounded) or `2x + 2y = 1` (no integer point). The limit case uses a package test seam.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| UNB-01.1 | Package option `stopAtFirstIncumbent`: `SearchTree.offerIncumbent` closes with the new reason `.firstIncumbent`, mapped to `.feasible(stoppedBy: .nodeLimit)`. Only the feasibility search sets it; that status never reaches a caller. | `theSearchCanStopAtItsFirstIncumbent` (filter `UnboundedRelaxationTests`): a 20-column knapsack run with the option ends with `incumbents == 1` and a point that passes `admits`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| UNB-01.2 | `feasibilitySearch(_ lp:context:) async throws -> (FeasibilityOutcome, [Double]?)`; `enum FeasibilityOutcome { feasible, infeasible, undecided }`: this strategy on `lp.withObjective(zeros)`, stopping at its first incumbent, silenced. | `theFeasibilitySearchDecidesSmallModels`: `.feasible` with an admitted point on the first model, `.infeasible` on the second. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| UNB-01.3 | In `search`, case `.unbounded` with integer columns: take `primalRay` from the root's `SimplexAnalysis`; if `lp.rayCheck(ray)` is `nil`, run `feasibilitySearch` and answer by §9.5's table; with no verified ray, today's answer and a warning. | `anUnboundedIntegerModelIsAnsweredUnbounded` on the first model; `anUnboundedRelaxationWithoutIntegerPointsIsInfeasible` on the second. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| UNB-01.4 | The `.unbounded` answer: `primal` is the feasible point, `objectiveValue` and `bound` are `nil`, `incumbentHistory` has one entry with source `"feasibility"`, and a warning says that a feasible point and an improving ray prove it. | `theUnboundedAnswerCarriesAPointAndARay`: the point passes `admits`, `root.primalRay` passes `rayCheck`, and the warning is present. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| UNB-01.5 | Package test seam `feasibilityOutcomeOverride: FeasibilityOutcome?`; the `.undecided` case answers `.infeasibleOrUnbounded` with today's warning. Bring the suite's older expectations up to date. | `aLimitLeavesTheOldAnswer`: with the override at `.undecided` the first model answers `.infeasibleOrUnbounded` and a recording sink sees `.finished` once; the whole suite passes. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### G10 — Gate: interior point, memory, input
*Steps:* G10.1 to G10.3, with their agents and reviews, in §12.3 · *Needs:* IPM-02, MEM-02, IO-01, G0, AUT-01, UNB-01, IO-02, DEF-10, DEF-11, IO-03

#### DEF — risk defenses

##### DEF-00 — The audit switch and the defense record
*Files:* `Sources/ZTronLPCore/Solve/Strategy.swift`, `Sources/ZTronLPCore/Solve/Analysis.swift`, `Sources/ZTronLPCore/Solve/DefenseLog.swift` (new), `Sources/ZTronLPSimplex/Simplex.swift`, `Sources/ZTronLPBranchAndBound/SearchTree.swift`, `Tests/ZTronLPCoreTests/DefenseRecordTests.swift` (new). · *Design:* §13.0 · *Needs:* nothing
*Note:* the library reads no environment variable; the runner's side (`ZTRONLP_AUDIT`, `--reference`, the `defenses` field of a record) is DEF-04.6. The thirteen kinds: postsolveRepaired, invalidCut, hotStartDisagreed, finalCheckFailed, presolveLostTheOptimum, escapeCheckContradiction, governorLimit, fillFallback, updateDemoted, memoryUnaccounted, pruneNotConfirmed, symmetryRowsInvalid, proofContradiction.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-00.1 | `public struct AuditOptions: OptionSet, Sendable, Hashable` with `.presolve`, `.cuts`, `.hotStart`, `.prunes`, `.all`; `SolveContext.audit` (default `[]`) and `SolveContext.referenceSolution: [Double]?` (default `nil`). | `theContextCarriesTheAuditSwitch` (filter `DefenseRecordTests`): both defaults hold; `nested()` and `silenced()` keep both values; `.all` contains the four others. | Sonnet 5.5 · medium | no |
| DEF-00.2 | `public struct DefenseEvent: Sendable, Hashable` (`kind: Kind`, `detail: String`); `Kind` is `CaseIterable`, with the thirteen cases named in this group's note, each with a `description`. | `everyDefenseKindHasAName`: `Kind.allCases.count == 13` and each case has a distinct, non-empty `description`. | Sonnet 5.5 · medium | no |
| DEF-00.3 | `SolveRecord.defenses: [DefenseEvent]`, a trailing initializer parameter with default `[]`; `AnalysisDecorator` and `AnySolutionAnalysis` forward it like `warnings`. | `recordsCarryDefenses`: a record built with two events returns them through a decorator and through `AnySolutionAnalysis`; every existing call site compiles unchanged. | Sonnet 5.5 · medium | no |
| DEF-00.4 | `struct DefenseLog: Sendable` (Core, package): `mutating record(_ kind:, _ detail:)` drops an event equal to one already held, keeps at most 32 and counts the rest in `dropped`; `events`; `warnings` gives one line per event. | `theLogDeduplicatesAndCaps`: recording one event 5 times holds 1; 40 distinct events hold 32 with `dropped == 8`; `warnings.count == events.count`. | Sonnet 5.5 · medium | no |
| DEF-00.5 | `SimplexEngine.defenseLog` (package); `Simplex` builds its `SolveRecord` with the log's events and appends the log's warnings; `SimplexEngine.faults.plantedDefense` records one event at the start of a run. | `aPlantedEventReachesTheAnalysis` (`ZTronLPSimplexTests`): with the hook, `defenses.count == 1` and one warning names it; without it both are empty on the 13 netlib instances. | Sonnet 5.5 · medium | no |
| DEF-00.6 | `SearchTree` (the actor) gains `defenseLog` and `recordDefense(_:_:)`; `BranchAndBound.search` puts its events and warnings into the record of `finished(…)`. | `theSearchReportsDefenses` (`ZTronLPBranchAndBoundTests`): an event recorded through a test seam before the root LP is in `analysis.defenses` exactly once; `Scripts/lint.sh` passes. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### DEF-01 — D1: certified postsolve
*Files:* `Sources/ZTronLPCore/Model/OptimalityCheck.swift` (new), `Sources/ZTronLPCore/Model/Presolve.swift`, `Sources/ZTronLPSimplex/Simplex.swift`, `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift`, `Sources/ZTronLPInteriorPoint/InteriorPoint.swift`, `Tests/ZTronLPSimplexTests/CertifiedPostsolveTests.swift` (new). · *Design:* §13.1 · *Needs:* DEF-00, PRE-18
*Note:* the repair follows the table of §4.2 and is written inline here; if STB-02's `resolved(first:second:secondViolation:certified:)` exists, DEF-01.4 calls it instead.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-01.1 | `struct OptimalityViolation` (`primal`, `dual`, `complementarity`, `basicCount`); `CompiledLP.optimalityViolation(x:y:d:status:tolerances:)` takes its primal and dual measures from `Simplex.unscaledViolation`, which now forwards to it. | `theMovedMeasureAgrees` (filter `CertifiedPostsolveTests`): on 20 solved LPs both functions return the same values; `ScalingOptimalityTests` passes unchanged. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-01.2 | Add the two basis tests of §13.1: `basicCount` = the number of `.basic` entries minus m; `complementarity` = the largest reduced cost beyond the dual tolerance on a column or row that is not at the bound its sign names. | `aBasisWithTooFewBasicEntriesIsCaught` (count −1); `aReducedCostOffItsBoundIsCaught`: a nonbasic column moved 0.5 inside its bounds with d = 1 reports complementarity 1. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-01.3 | In `Simplex.solveReduced`, when presolve removed something and the answer is `.optimal`: measure the expanded x, y, d and basis on `original`; count `postsolveChecks`; keep the violation for the next step. No change of the answer yet. | `everyPresolvedSolveIsMeasuredOnce`: on 60 planted instances `postsolveChecks == 1` per solve and no violation is found; objectives are unchanged to 1e-12. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-01.4 | On a violation: solve `original` with `presolve: false` from `.basis(expanded)`. A repair that is `.optimal` without violation is returned, else the first answer with a warning; record `.postsolveRepaired` with the rules that fired. | `aCleanRunRepairsNothing`: on the planted family and the 13 netlib instances `defenses` is empty and no second solve runs (a counter `postsolveRepairs == 0`). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-01.5 | Fault hook: `Presolve.Options.postsolveFault: PostsolveFault?` (package), `.flipDual(step: Int)` negates the dual that the given step restores in `expandDuals`. | `aFlippedDualIsRepaired`: with the hook on step 0 of 30 planted instances that have a dual postsolve: one `.postsolveRepaired` event, status `.optimal`, objective to 1e-9, expanded duals feasible and complementary. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-01.6 | The same check and repair in `InteriorPoint.solve`: a crossover vertex is measured with its basis, any other point by the primal and dual parts only; the repair is `Simplex(.dual, presolve: false)` from `.primalPoint(expanded)`. | `theInteriorPointCertifiesItsPostsolve` (`ZTronLPInteriorPointTests`): no event on 30 planted instances; with the hook one event and an objective within 1e-7 of the simplex's. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-01.7 | With `.presolve` in `context.audit`, `Presolve.run` keeps per step the working bounds, row bounds, costs and active flags from before it (`Presolve.Snapshot`), while steps × (m + n) ≤ 50,000,000; `problem(beforeStep:)` rebuilds that LP. | `snapshotsRebuildTheIntermediateProblems`: on 20 planted instances `problem(beforeStep: 0)` equals the original and `problem(beforeStep: steps.count)` equals `reduced`, entry for entry. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-01.8 | `Presolve.auditedExpand(x:y:d:basis:)` undoes one step at a time and applies `optimalityViolation` on `problem(beforeStep:)` after each; the first failing step (rule, index) ends the solve as a numerical failure that names it. | `theReplayNamesTheFaultyStep`: with `.flipDual(step: k)` for 5 values of k the error names step k and its rule; without the hook the replay passes on 60 planted instances. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### DEF-02 — D2: cuts tested at known points
*Files:* `Sources/ZTronLPBranchAndBound/Cuts/Cut.swift`, `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Tests/ZTronLPBranchAndBoundTests/CutDefenseTests.swift` (new). · *Design:* §13.2 · *Needs:* DEF-00, CUT-14, HEU-01
*Note:* `RowKind` is introduced here for every row appended to the search problem; §8.9 and §8.12 tag their rows with it. The audit of DEF-02.6 is skipped, with one warning, when the reference solution violates a `.symmetry` row.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-02.1 | `enum RowKind: Sendable, Hashable { case model, cut(CutFamily), symmetry, dualProof }`; `CutLoopResult.rowKinds` (one per row of its LP, `.model` for the first m) and `TreeSearch.rowKinds`, kept right when slack cuts are dropped. | `appendedRowsAreTagged` (filter `CutDefenseTests`): after a loop that keeps 3 Gomory cuts on a 10-row model the kinds are 10 × `.model` then 3 × `.cut(.gomory)`. | Fable 5.2 · high | no |
| DEF-02.2 | `TreeSearch.violatedCut(at:) -> (row: Int, family: CutFamily, excess: Double)?`: the activity of every `.cut` row at the point; a violation is an excess above `1e-6·(1 + abs(lower))`; the largest is returned. Other kinds are not evaluated. | `aViolatedCutIsFound`: a hand-built point misses one of two cut rows by 0.5 and that row is returned; a point violating only a row tagged `.symmetry` or `.dualProof` returns `nil`. | Fable 5.2 · high | no |
| DEF-02.3 | In `TreeSearch.offer`, after `IncumbentRule.admits`, for a source other than a node LP: `violatedCut(at:)`; a hit records `.invalidCut` (family, row, excess) and closes the tree with the reason `.invalidCut(family)`. Count `cutChecks`. | `aCleanSearchChecksAndFindsNothing`: on 30 small MILPs with `cuts: .default` and heuristics on, `defenses` is empty and `cutChecks` equals the heuristic incumbents admitted. | Fable 5.2 · high | no |
| DEF-02.4 | In `BranchAndBound.search`: a tree closed by `.invalidCut(family)` is run again from the root with that family off, the incumbent offered first; a second such close runs once more with `cuts: .none`. | `anInvalidFamilyIsSwitchedOffOnce`: with a test seam that reports `.invalidCut(.gomory)` at the first heuristic incumbent, the final `analysis.cuts` has no Gomory cut and the optimum equals enumeration. | Fable 5.2 · high | no |
| DEF-02.5 | Fault hook `BranchAndBound.cutFault` (package): `.shiftLower(family:by:)` raises the right-hand side of the first selected cut of that family in `runCutLoop`. | `aShiftedCutIsCaughtAndTheOptimumSurvives`: on 20 knapsack models with the shift 2.0, at least 15 record `.invalidCut(.knapsackCover)`, and all 20 end at the optimum by enumeration to 1e-6. | Fable 5.2 · high | no |
| DEF-02.6 | `Cut.origin` (source rows and multipliers; filled by the Gomory and cover separators). With `.cuts` in `context.audit` and a reference solution, each separated cut is evaluated at it before selection; a violation is a numerical failure. | `theAuditNamesTheCut`: with the shift hook and the optimum by enumeration as reference, the failure text holds the family and a source row index; without the hook the audit passes on 30 MILPs. | Fable 5.2 · high | no |
| DEF-02.7 | The skip of the audit when the reference solution violates a `.symmetry` row, with one warning; and the determinism of the restart. | `theAuditStepsAsideForSymmetryRows`: a hand-tagged symmetry row that the reference violates gives the warning and no failure; twenty deterministic runs with the shift hook are identical. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### DEF-03 — D3: sampled cold re-solves and weight sanity
*Files:* `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, `Tests/ZTronLPBranchAndBoundTests/HotStartDefenseTests.swift` (new), `Tests/ZTronLPSimplexTests/WeightSanityTests.swift` (new). · *Design:* §13.3 · *Needs:* DEF-00, SPX-04
*Note:* the counters are package properties of `SimplexEngine`; `SimplexDiagnostics` (SPX-06) reports them once it exists.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-03.1 | `TreeSearch.isSampled(node id: Int) -> Bool`: `(UInt64(id) &* 0x9E3779B97F4A7C15) >> 58 == 0`, one node in 64, the same on every run; `true` for every node when `context.audit` contains `.hotStart`. | `theSampleIsOneIn64AndFixed` (filter `HotStartDefenseTests`): of the ids 0..<64,000 between 900 and 1,100 are sampled, twice the same set; with the audit all are. | Fable 5.2 · high | no |
| DEF-03.2 | `SimplexEngine.lastStartWasHot` and a one-shot `forceColdStart`; `NodeLPStrategy.coldResolve(_:changes:parent:cutoff:iterationLimit:gate:)`, default `nil`; `Simplex` implements it by setting the flag and calling `solveNode`. | `aForcedColdStartIsCold`: after a hot node, `coldResolve` raises `coldStarts` by 1, leaves `hotStarts`, and returns the status and objective of the hot solve to 1e-9 on 30 nodes. | Fable 5.2 · high | no |
| DEF-03.3 | In `TreeSearch.solveAndExpand`, after a hot node LP that `isSampled`: `coldResolve`. The two agree when both are optimal within 1e-6 relative, both infeasible, or both at or above the cutoff. Count `coldChecks`. | `sampledNodesAgreeOnACleanSearch`: a 2,000-node search has `coldChecks` between 1/128 and 1/32 of its hot nodes and no event; twenty deterministic runs are identical. | Fable 5.2 · high | no |
| DEF-03.4 | On a disagreement the cold result is the node's result; `.hotStartDisagreed` is recorded with the node id and both values; a shared flag makes every worker set `SimplexEngine.hotStartsAllowed = false`, read by SPX-04's hot path. | `aDisagreementTurnsHotStartsOff`: with a test seam that reports a disagreement at the first sampled node, `hotStarts` stops growing after it and one event is recorded. | Fable 5.2 · high | no |
| DEF-03.5 | Fault hook `SimplexEngine.faults.staleValueAfterHotStart: Double?`: after the hot path, x of the first basic column is shifted by that amount and the recomputation of x_B is skipped once. | `aStaleValueIsCaught`: with the shift 0.5 and the `.hotStart` audit on 10 small MILPs, each records `.hotStartDisagreed`, and each optimum equals the run without the hook to 1e-9. | Fable 5.2 · high | no |
| DEF-03.6 | Weight sanity in `runDual`, where `exactWeight` is known: `dse[r] < 0.25·exactWeight` counts `dseUnderestimates` and marks a ring of the last 100 iterations; 25 marks reset every weight to 1, clear the ring, count `dseResets`. | `staleWeightsAreReset` (filter `WeightSanityTests`): a hook that sets every weight to 1e-6 at iteration 50 gives `dseResets ≥ 1` and the same optimum to 1e-9; 30 small LPs from the slack basis give `dseResets == 0`. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### DEF-04 — D4: the independent checker and the solution store
*Files:* `Scripts/miplib/check_solution.py` (new), `Scripts/miplib/verdict.py` (new), `Scripts/miplib/selftest-check.sh` (new), `Scripts/miplib/Sources/Runner/main.swift`, `Scripts/miplib/run-panel.py`, `Scripts/miplib/compare.py`, `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPOptimizer/Portfolio.swift`, `Tests/ZTronLPBranchAndBoundTests/FinalCheckTests.swift` (new). · *Design:* §13.4 · *Needs:* BEN-01, DEF-00
*Note:* DEF-04.6 and DEF-04.8 use the types of DEF-00, which is done first. `sweep.py` (BEN-03) takes its verdicts through `verdict.py` as well; whichever of the two lands second makes that one-line change. The checker imports nothing from the package.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-04.1 | `check_solution.py`, parser part 1: whitespace-split fields; `*` lines and `$` fields are comments; sections NAME, OBJSENSE (also on one line), ROWS, COLUMNS with `MARKER` `INTORG`/`INTEND`, ENDATA. Add the hand-written `selftest/m1.mps`. | `python3 -I Scripts/miplib/check_solution.py --dump Scripts/miplib/selftest/m1.mps` prints 3 rows, 4 columns (2 integer), 9 entries for the hand-written `m1.mps` (added here). | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-04.2 | Parser part 2: RHS (an objective-row entry is minus the constant) and RANGES (N: none; G: [rhs, rhs + abs r]; L: [rhs − abs r, rhs]; E: by the sign of r). Every number becomes a `fractions.Fraction` from its text. | `--dump` of `m2.mps` (hand-written: one row of each type with a range, an objective constant 5) prints the six row intervals and the constant exactly as written in `m2.expected`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-04.3 | Parser part 3: BOUNDS — UP, LO, FX, FR, MI, PL, BV, LI, UI; any other type exits with code 2. A marker-integer column without a BOUNDS line gets the default `MPSFormat` documents, and the count of such columns is printed. | `--dump` of `m3.mps` (one column per bound type) prints the nine intervals of `m3.expected`; a file with an `SC` bound exits 2 with a message naming the line. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-04.4 | The `.sol` format (`# objective <v>`, `# status <s>`, then `name value` lines); the evaluation in `Fraction`: largest excess over a bound and over a row, largest distance of an integer column from an integer, the objective. One JSON line. | On `m1.mps` with `m1-good.sol` the JSON shows three zero violations and the objective 7 exactly. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-04.5 | Acceptance: bounds and rows to `1e-6·max(1, abs(bound))`, integrality 1e-6, objective equal to the header's to 1e-6 relative; an unknown name or a missing column rejects. Exit 0 accepted, 1 rejected, 2 unreadable. | `Scripts/miplib/selftest-check.sh` runs one accepted point and one per rejection reason (bound, row, integrality, objective, unknown name, missing column) on `m1`–`m3`, in fixed and free layout, and prints `12 of 12`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-04.6 | Runner: `--solution-dir <dir>` writes each returned point as `<instance>.<strategy>.sol` with 17 significant digits; `--reference <file>` fills `context.referenceSolution`; `ZTRONLP_AUDIT` fills `context.audit`; records gain `defenses`. | `run-panel.py --only gt2 --strategy bbdual --limit 15 --label d4` leaves `gt2.bbdual.sol`; `check_solution.py` on it and the extracted model exits 0 with the objective 21166. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-04.7 | `verdict.py`: `verdict(record, reference, checker)`, the rules of BEN-01.6 with feasibility taken from the checker's JSON. `run-panel.py` runs the checker on every `.sol` and stores its JSON in the record; `compare.py` reads it. | `run-panel.py quick --label d4q`: every record that returned a point has a `checker` field; `gt2` and `22433` under `bbdual` are ✓; a hand-edited `.sol` of `gt2` with one value moved by 1 turns its verdict into ✗. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-04.8 | The store `.corpora/miplib2017/solutions/<instance>.sol`: `run-panel.py` replaces a stored point, by a rename, when the checker accepts the new one and its objective is better (or none is stored); `--reference store` passes it on. | After `d4q` the store holds `gt2.sol` and `22433.sol`; a second run with a worse point leaves the files byte-identical; `--reference store --only gt2` logs the reference's objective. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-04.9 | The final check of §13.4 in `BranchAndBound`: `IncumbentRule.admits` on the problem as given, and the objective recomputed by Neumaier summation equal to the reported one to 1e-9 relative; else `.finalCheckFailed`. Count `finalChecks`. | `aCleanAnswerPassesItsFinalCheck` (filter `FinalCheckTests`): on 50 small MILPs `finalChecks == 1`, no event; with the hook `finalCheckFault` that moves one integer value by 0.5 the status is the numerical failure and the event is recorded. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-04.10 | The same check in `Portfolio` on the winner's point, against the problem the portfolio was given. | `thePortfolioChecksItsWinner` (`ZTronLPOptimizerTests`): a stub strategy that returns `.optimal` with an infeasible point loses to the failure status and one `.finalCheckFailed` event; a clean portfolio records none. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |

##### DEF-05 — D5: the optimum through presolve; the escape check
*Files:* `Sources/ZTronLPCore/Model/Presolve.swift`, `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`, `Sources/ZTronLPBranchAndBound/Heuristics/EscapeCheck.swift` (new), `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Tests/ZTronLPCoreTests/PresolveAuditTests.swift` (new), `Tests/ZTronLPBranchAndBoundTests/EscapeCheckTests.swift` (new). · *Design:* §13.5 · *Needs:* DEF-00, DEF-04, MPR-02, FJ-04, CUT-01
*Note:* the cutoff row of DEF-05.5 is added with `CompiledLP.appendingRows` (CUT-01), which must be done before that step.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-05.1 | `Presolve.Options.Rules.keepsEveryFeasiblePoint`: the v0.1 rules, P2, P3, P7, M1, M3, M4, doubleton equations and probing, as §13.5 lists them; `keepsAnOptimum`: P4, P5, P6, P8. | `everyRuleHasAClass` (filter `PresolveAuditTests`): each member of `Rules.all` and `Rules.milp` is in exactly one of the two sets — the test fails when a new member is in neither. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-05.2 | `Presolve.Options.referenceSolution`, kept by the workspace as `auditPoint`; `checkAuditPoint(after:)`: active columns inside working bounds, active rows (with the shift of removed columns) inside working row bounds, to tolerance × terms. | `theReferenceSurvivesCleanRules`: on 100 planted instances with the known solution as reference, every call after a feasibility-preserving rule passes and `Presolve.auditFailure` is `nil`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-05.3 | Call it after each firing of a rule in `keepsEveryFeasiblePoint`; the first failure becomes `Presolve.auditFailure` (rule, row or column, excess) and no further rule runs. Hook `Options.reductionFault = .fixAtWrongBound(column:)`. | `theAuditNamesTheRuleThatLostThePoint`: with the hook on a column the reference holds at its other bound, `auditFailure.rule` is the fixed-column rule on 30 planted instances. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-05.4 | `search` with `.reduce` and the `.presolve` audit passes the reference into the options; an `auditFailure`, or a proved optimum worse than the reference objective by more than the gap, records `.presolveLostTheOptimum` and fails the solve. | `aLostOptimumIsAnErrorInAudit` (filter `EscapeCheckTests`): the hook on P4 (a dominated column fixed at its expensive bound) gives the event and the failure on 20 models; without the hook none. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-05.5 | `EscapeCheck.run(original:proved:gap:seed:effort:gate:) async -> [Double]?`: for an optimum z append `cᵀx ≤ z − gap.slack(for: z)` (nothing for infeasibility); `FeasibilityJump.search` at `0.1 × effort`; the first point `admits` accepts. | `theEscapeCheckFindsWhatAProofMissed`: on 30 knapsack-with-slack models, given a value 5 above the true optimum it returns a point on at least 25, and given the true optimum it returns `nil` on all 30. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-05.6 | In `search`: a `.reduce` run that ends `.optimal` or `.infeasible` after presolve removed something runs the escape check; a point records `.escapeCheckContradiction`, and the problem is solved again with `.boundsOnly` in the time left. | `aContradictedProofIsSolvedAgain`: with the P4 hook the answer equals enumeration to 1e-6 on at least 15 of 20 models, each with the event and `resolves == 1`; none ends with an optimum worse than enumeration unflagged. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-05.7 | Test only: cost and determinism on clean runs. | `theEscapeCheckIsCheapAndSilent`: on 50 small MILPs with `.reduce` no event; the check's work is at most a tenth of Feasibility Jump's budget (a counter); twenty deterministic runs are identical. | Fable 5.2 · high | Fable 5.2 · xhigh, the whole group |

##### DEF-06 — D6: the governor
*Files:* `Sources/ZTronLPBranchAndBound/WorkBudget.swift` (new), `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, the file of each governed feature (probing, sub-MIPs, restarts, the dual-proof pool, node propagation), `Tests/ZTronLPBranchAndBoundTests/GovernorTests.swift` (new). · *Design:* §13.6 · *Needs:* DEF-00, CUT-12, PRB-01, SUB-01, TRE-03, TRE-04
*Note:* each step from DEF-06.3 on replaces the local limit its feature's own group wrote by a `WorkBudget` created in `search` and recorded in the summary. A limit that is hit records one `.governorLimit` event per feature per solve.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-06.1 | `struct WorkBudget: Sendable` (`limit`, `spent`, `mutating charge(_ units: Int) -> Bool` — adds, returns whether `spent ≤ limit` — `exhausted`, `remaining`); a `nil` limit never exhausts. | `aBudgetCountsAndStops` (filter `GovernorTests`): limit 10: `charge(6)` is true, `charge(6)` is false, `exhausted` is true, `remaining == 0`. | Fable 5.2 · high | no |
| DEF-06.2 | `public struct EffortSummary` (`entries`: feature, `spent`, `limit`, `limitHit`; features cutLoop, rootWithCuts, probing, subMIP, restarts, dualProofPool, nodePropagation); `BranchAndBoundAnalysis.effort`, filled at the end of `search`. | `theSummaryListsEveryFeature`: a solve with every feature off has seven entries with `spent == 0` and no limit hit. | Fable 5.2 · high | no |
| DEF-06.3 | The cut loop: re-solve LP iterations ≤ `max(1,000, 2 × root iterations)`, tested between rounds; selection stops when kept cut nonzeros pass `max(10,000, nnz/2)`; a round gaining under a tenth of the first round's bound per iteration ends. | `theCutLoopStopsAtEachOfItsLimits`: three stub separators drive one limit each; every time the loop ends with a valid LP whose bound is not below the root's, and `effort` marks `cutLoop` hit. | Fable 5.2 · high | no |
| DEF-06.4 | The root LP with cuts: each re-solve's cap becomes `max(1,000, 3 × root iterations)`; a re-solve at its cap drops every cut, and the search goes on from the root LP's point and basis (replacing the previous-round rule of CUT-12.3). | `aCostlyCutLPDropsItsCuts`: with a stub that makes the re-solve hit its cap, `analysis.cuts.kept == 0`, the optimum equals the run with `cuts: .none`, and `rootWithCuts` is marked hit. | Fable 5.2 · high | no |
| DEF-06.5 | Probing takes `budget: inout WorkBudget` with the limit `50·nnz` in place of its own counter; at exhaustion the pass ends and keeps the fixings, bounds and edges found so far. | `probingStopsAtItsBudget`: with a limit of 1 the pass makes at most one probe and the problem is unchanged or validly tightened (the optimum by enumeration is unchanged on 30 models). | Fable 5.2 · high | no |
| DEF-06.6 | Sub-MIPs: before each one, `spent ≤ 0.1 × the main search's LP iterations + 5,000`, else it is skipped; its own iteration limit is what the allowance leaves; its iterations are charged at return. | `subMIPsStayInsideTheirShare`: on a 5,000-node search with RINS on, the sub-MIPs' iterations are at most a tenth of the main ones plus 5,000, and at least one sub-MIP was skipped or ran. | Fable 5.2 · high | no |
| DEF-06.7 | Restarts: a budget of 2 at the root and one of 1 in the tree, each charged 1 per restart; an exhausted one makes the restart test of §8.11 answer no. | `restartsAreCounted`: a model built to qualify for a restart after every root gives exactly 2 root restarts and the optimum by enumeration; `restarts` is marked hit. | Fable 5.2 · high | no |
| DEF-06.8 | The dual-proof pool: at most 1,000 rows; each row carries the node count of its last use (a bound tightened or a node closed); a row idle for 500 nodes leaves; a full pool evicts its oldest idle row for a new one. | `thePoolAgesAndEvicts`: 1,100 distinct rows added leave 1,000; after 500 nodes without use a row is gone; a row used at node 400 is still there at node 800. | Fable 5.2 · high | no |
| DEF-06.9 | Propagation at a node: `propagate(workLimit:)` is given `10·nnz` from a budget that is reset per node; `.limit` sends the node to its LP with the bounds found so far. | `aNodeAtItsPropagationLimitStillSolves`: with the limit 1 the search gives the optimum by enumeration on 30 models, and `nodePropagation` is marked hit; twenty deterministic runs are identical. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### DEF-07 — D7: the fill monitor and its ladder
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Sources/ZTronLPSimplex/SimplexEngine.swift` (`refactorize`), `Tests/ZTronLPNumericsTests/FillLadderTests.swift` (new), `Tests/ZTronLPSimplexTests/FillFallbackTests.swift` (new). · *Design:* §13.7 · *Needs:* DEF-00, LU-20, LU-21, MEM-02
*Note:* the thresholds live in `SparseLU.FillPolicy` so that a test can lower them and reach each rung on a small matrix; the defaults are those of §13.7.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-07.1 | `Workspace.fillNonzeros`: the nonzeros of L and U recorded so far plus the active ones, kept current by the singleton pivots and by `eliminate`; `fillRatioSoFar` = that over the nonzeros of B. | `theFillCounterMatchesARecount` (filter `FillLadderTests`): on the 40 matrices of LU-04 the counter equals a recount after every pivot, and its final value over nnz(B) equals `fillRatio`. | Fable 5.2 · high | no |
| DEF-07.2 | `struct FillPolicy: Sendable` (`denseBlockMinimum` 64, `denseBlockDensity` 0.5, `retryRatio` 20, `giveUpRatio` 40, `acceptAny` false) on `SparseLU.init` and `SparseLUBasis`; test helpers `denseNucleusMatrix`, `fillingMatrix`. | `thePolicyHasTheDocumentedDefaults`; both helpers give nonsingular matrices that factor and solve to 1e-8 against `denseSolve` with `acceptAny: true`. | Fable 5.2 · high | no |
| DEF-07.3 | Rung 1: LU-21's hand-over to the dense block reads its two thresholds from the policy, and the monitor notes `.denseBlock(order:)` in `SparseLU.fillRungs`. | `aFullNucleusBecomesADenseBlock`: `denseNucleusMatrix(m: 300, k: 80)` notes `.denseBlock(80)` and solves to 1e-8; with `denseBlockMinimum: 200` no rung is noted. | Fable 5.2 · high | no |
| DEF-07.4 | Rung 2: when `fillRatioSoFar` passes `retryRatio`, elimination is abandoned and started again once with `searchLimit` 16 (LU-20); `.widerSearch(before:after:)` is noted with the two final ratios. | `aFillingMatrixIsFactoredTwice`: with `retryRatio: 2` on `fillingMatrix(m: 200, perRow: 6)` the factorization runs twice (`attempts == 2`), notes the rung, and solves to 1e-8. | Fable 5.2 · high | no |
| DEF-07.5 | Rung 3: a ratio above `giveUpRatio` after the retry throws `NumericalError.excessiveFill(ratio:)` unless `acceptAny`. `refactorize()` catches it: `factor` becomes a `DenseLUBasis` if the ledger grants `8·m·m`, else retries with `acceptAny`. | `excessiveFillFallsBackToDense` (filter `FillFallbackTests`): an LP on `fillingMatrix` with `giveUpRatio: 3` ends `.optimal` on `DenseLUBasis`; under a 1 KB ledger it ends `.optimal` on the sparse factors. | Fable 5.2 · high | no |
| DEF-07.6 | `refactorize()` turns each new entry of `fillRungs` into `defenseLog.record(.fillFallback, …)`, once per rung kind per solve. Test the clean case. | `fillRungsAreReported`: the LP of DEF-07.5 has one `.fillFallback` event per rung reached; the 13 netlib instances with `.sparseLU` note no rung and keep the fill ratios LU-11 printed. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### DEF-08 — D8: the kernel work meter
*Files:* `Sources/ZTronLPNumerics/SparseLU.swift`, `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Tests/ZTronLPNumericsTests/KernelMeterTests.swift` (new). · *Design:* §13.8 · *Needs:* LU-18
*Note:* the demotion is a diagnostic, not a `DefenseEvent`: `SolveScratch.demotions` holds the counts, and `SimplexDiagnostics` (SPX-06) reports them once it exists.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-08.1 | The sparse and the hyper-sparse kernels return their work: nonzeros of the factors visited, plus the length of the reach for the hyper-sparse one (search and numeric pass both counted). `SolveScratch.lastWork` keeps it. | `kernelWorkMatchesARecount` (filter `KernelMeterTests`): on a permuted triangular matrix of order 200 with unit right-hand sides, the returned work equals a count made by an instrumented reference loop. | Fable 5.2 · high | no |
| DEF-08.2 | `SolveScratch.noteWork(kind:hyperWork:resultNonzeros:rows:)`: per kind, a window of 64 hyper-sparse solves summing the work and the estimate `rows + resultNonzeros`; at 64 the kind is demoted if the first sum exceeds 1.5 × the second. | `theWindowDemotesOnlyCostlyKinds`: 64 notes of work 2·m against 0.02·m result nonzeros demote; 64 notes of work 0.1·m do not; 63 costly notes do not yet. | Fable 5.2 · high | no |
| DEF-08.3 | `SolveScratch.demoted[kind]`, read by the switch rule of LU-18.8 (a demoted kind takes the sparse kernel); `demotions[kind]` counts; `refactored()` clears `demoted` and the windows, and `SimplexEngine.refactorize()` calls it. | `aDemotedKindUsesTheSparseKernelUntilRefactorization`: after a demotion the next 100 solves of that kind make no hyper-sparse call; after `refactored()` the hyper-sparse kernel is used again. | Fable 5.2 · high | no |
| DEF-08.4 | Test of the whole path: a basis whose factors hold a full triangle of order 60 inside m = 1,500, solved 200 times for the unit vector that enters the triangle (result 4% dense, below the history switch). | `aDenseSubBlockDemotesItsKind`: `demotions` for that kind is at least 1 within the first 128 solves, and every result equals the dense kernel's to 1e-12. | Sonnet 5.5 · high | no |
| DEF-08.5 | Test only: the clean case. | `sparseBasesAreNeverDemoted`: 1,000 unit right-hand sides on the final basis of the 2,000 × 20,000 transport LP (debug: 200 × 2,000) give `demotions == 0` and results equal to the run without the meter. | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### DEF-09 — D9: the update sentinel and the demotion ladder
*Files:* `Sources/ZTronLPNumerics/BasisFactorization.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Primal.swift` (`exchange`), `Tests/ZTronLPNumericsTests/UpdateSentinelTests.swift` (new), `Tests/ZTronLPSimplexTests/UpdateDemotionTests.swift` (new). · *Design:* §13.9 · *Needs:* DEF-00, LU-19, LU-15
*Note:* the engine records its events through whatever path DEF-00 gives `SimplexEngine` for `DefenseEvent`s; the counter of misses is a package property, not part of `SimplexDiagnostics`, which this group does not need.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-09.1 | `SparseLUBasis` keeps a sparse copy of the latest `ftranEntering` right-hand side and the leaving position. `BasisFactorization.sentinelError(scratch:) -> Double?` (default `nil`) solves it again and returns `max abs(x − e_p)`. | `theSentinelIsZeroAfterACleanUpdate` (filter `UpdateSentinelTests`): for each update kind, after 1, 16 and 40 updates on the LU-04 matrices the error is under 1e-10; `nil` right after a refactorization. | Fable 5.2 · high | no |
| DEF-09.2 | Fault hook `SparseLUBasis.faults.corruptUpdate: Int?` (package): the stored update with that index has its pivot (μ, the eta pivot or the new `u_s'`) multiplied by 1 + 1e-3 when it is appended. | `aCorruptedUpdateIsSeen`: with update 5 corrupted the sentinel error after it is above 1e-6 for each kind, and back under 1e-10 after `refactor`. | Fable 5.2 · high | no |
| DEF-09.3 | In `exchange`, after `factor.update`: every `sentinelInterval` = 16 updates call `sentinelError`; above `sentinelTolerance` = 1e-9 count the iteration in `sentinelMisses` and return `false`, which both loops answer by refactoring. | `aSentinelMissRefactorsAtOnce` (filter `UpdateDemotionTests`): `degen2` with update 16 corrupted ends `.optimal` at the reference objective to 1e-9 with one miss counted; the clean run counts none. | Fable 5.2 · high | no |
| DEF-09.4 | `SparseLUBasis.demote() -> Bool` (protocol default `false`): `.forrestTomlin` to `.middleProductForm` to `.productForm`; then halve `refactorInterval`, not below `sentinelIntervalFloor` = 25; `false` when nothing is left to lower. | `theLadderGoesDownAndStops` (`UpdateSentinelTests`): from `.forrestTomlin` with interval 100 the kinds and intervals are MPF 100, PF 100, PF 50, PF 25, then `false`. | Fable 5.2 · high | no |
| DEF-09.5 | Three misses within `sentinelWindow` = 200 iterations: the engine calls `demote()`, refactors, clears the window, and records `DefenseEvent(kind: .updateDemoted, detail: from, to, iteration)` with one warning. | `aCorruptedSolveIsDemotedAndStillOptimal`: `degen2`, `sparseLUUpdate = .forrestTomlin`, every 16th update corrupted: `.optimal` at the reference objective, at least one `.updateDemoted` event; the clean run has no event. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### DEF-10 — D10: refusals recorded and replayed
*Files:* `Sources/ZTronLPInteriorPoint/IPMWorker.swift`, `Sources/ZTronLPInteriorPoint/InteriorPoint.swift`, `Tests/ZTronLPInteriorPointTests/RefusalTests.swift`, `Scripts/miplib/Sources/Runner/main.swift`, `Scripts/miplib/run-panel.py`, `Scripts/miplib/fixtures/refusals.jsonl` (new). · *Design:* §13.10 · *Needs:* IPM-01, BEN-03

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-10.1 | `struct IPMRefusal` (package): `kind` (`memory`, `timeCertain`, `timeMeasured`), `predictedBytes`, `budgetLeft`, `predictedSeconds`, `secondsLeft`; `InteriorPointAnalysis.refusalRecord`; the warning states the kind's two numbers. | `aRefusalCarriesItsNumbers` (filter `RefusalTests`): the run of `aFactorOverTheBudgetIsRefused` has kind `.memory`, `predictedBytes` above `budgetLeft`, and both numbers in its warning. | Sonnet 5.5 · medium | no |
| DEF-10.2 | The certain time test of IPM-01.5 refuses only when the estimate exceeds `refusalSafetyFactor` × the time left; the constant is 2, named, with what it protects. | `theCertainTestRefusesOnlyBeyondTwiceTheTimeLeft`: with `flopRateOverride` set for an estimate of 1.5 s under a 1 s deadline the worker runs; for 2.5 s it returns `.declined` with kind `.timeCertain`. | Sonnet 5.5 · medium | no |
| DEF-10.3 | `InteriorPoint.forceRefusedSolves` (package, default `false`): the memory refusal and both time refusals are skipped, and the factor's bytes are not charged. | `aForcedRunIgnoresTheRefusal`: the 2,000-row LP of `aFactorOverTheBudgetIsRefused`, with the option on and the same 64 KB budget, ends `.optimal` with `refusalRecord == nil`. | Sonnet 5.5 · medium | no |
| DEF-10.4 | The runner sets it when `ZTRONLP_IPM_FORCE=1` and emits a `refusal` object. `run-panel.py --replay-refusals <label>` reruns refused records with it set, watched, into `<label>-replay.jsonl`; replays ending `optimal` are false refusals. | `swift build -c release --package-path Scripts/miplib` succeeds; `run-panel.py --replay-refusals fixtures/refusals --dry-run` lists as its only job the one fixture record of two that has a `refusal`. | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### DEF-11 — D11: the ledger reconciled with the footprint
*Files:* `Sources/CLAPACKShim/CLAPACKShim.c`, `Sources/CLAPACKShim/include/CLAPACKShim.h`, `Sources/ZTronLPNumerics/MemoryLedger.swift`, `Sources/ZTronLPNumerics/WorkGate.swift`, `Tests/ZTronLPNumericsTests/MemoryLedgerTests.swift`, `Tests/ZTronLPSimplexTests/MemoryChargeTests.swift`. · *Design:* §13.11 · *Needs:* MEM-02
*Note:* the footprint is read in C because Swift 6 refuses the C global `mach_task_self_`. The stop fires at growth above the limit plus the 64 MB slack of the charge rule, so that unit tests with budgets of a few KB keep their statuses; §13.11 says "above the limit".

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-11.1 | C: `uint64_t ztlp_physical_footprint(void)` through `task_info(mach_task_self(), TASK_VM_INFO, …)`, returning `phys_footprint`, 0 on failure. Swift: `enum ProcessMemory { static func footprint() -> Int }` in `MemoryLedger.swift`. | `theFootprintGrowsWithTouchedMemory` (filter `MemoryLedgerTests`): after allocating and writing 200 MB the footprint is at least 150 MB above the value before; `Scripts/lint.sh` passes. | Fable 5.2 · high | no |
| DEF-11.2 | `MemoryLedger`: `baseline`, `unaccounted`, `lastReconcile`; `reconcile(now:footprint:) -> Bool`, once per 0.5 s: growth above `1.25·used + 64 MB` sets `unaccounted = growth − used` (`remaining` subtracts it); true above `limit + 64 MB`. | `reconcileChargesWhatWasNotAccounted`: limit 1 GB, used 100 MB, growth 400 MB: `unaccounted` is 300 MB, `remaining` 600 MB; a call 0.1 s later changes nothing; growth of 1.2 GB returns true. | Fable 5.2 · high | no |
| DEF-11.3 | `init(limit:footprint:)` takes the footprint source (default `ProcessMemory.footprint`); `reconcile()` reads clock and source; `charge` calls it first; the first rise of `unaccounted` stores one warning (the gap in MB) for `takeWarnings()`. | `anAllocationOutsideTheLedgerIsCharged`: a 1 GB ledger with nothing charged; after the test writes 200 MB and 0.6 s pass, `charge(1, for:)` leaves `unaccounted` ≥ 100 MB and `takeWarnings()` has one entry, then none. | Fable 5.2 · high | no |
| DEF-11.4 | `WorkGate.ledger: MemoryLedger?`; `check()` calls `reconcile()` and throws `StopSignal.memoryBudget` when it returns true. `MemoryLedger.stopsOnly` (set for a deterministic search) keeps `unaccounted` at 0 and leaves the stop. | `aFootprintOverTheLimitStopsTheGate` (`WorkGateTests`): a ledger whose injected source reports growth of limit + 100 MB makes `check()` throw `.memoryBudget`; with `stopsOnly` and growth under the limit `remaining == limit − used`. | Fable 5.2 · high | no |
| DEF-11.5 | Wherever a solve builds its `WorkGate` (`Simplex`, `InteriorPoint`, `BranchAndBound.search` and its workers, CP-SAT), set `gate.ledger` from the context's ledger; strategies append `takeWarnings()`; a deterministic search sets `stopsOnly`. | `aSolveStopsWhenItsFootprintPassesTheBudget` (`MemoryChargeTests`): a ledger whose source jumps to limit + 1 GB ends a netlib solve as `.noSolution(stoppedBy: .memoryBudget)`; a jump of 300 MB under 1 GB ends `.optimal` with the warning. | Fable 5.2 · high | Opus 5.5 · high, the whole group |

##### DEF-12 — D12: a lint for this file and a step journal
*Files:* `Scripts/spec-lint.py` (new), `Scripts/spec-lint-selftest.sh` (new), `Scripts/lint.sh`, `Scripts/step.py` (new), `Scripts/step-selftest.sh` (new), `verification/implementation/STEPS.jsonl` (new, empty). · *Design:* §13.12 · *Needs:* nothing
*Note:* do this group first: every later step is started and closed through `step.py`. Gates have no rows of their own in §12.4; the lint checks their "Needs" only.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-12.1 | `spec-lint.py [file]` (default `SPECIFICATION-v0.2.md`): parse §12.4 (a `#####` heading `<id> — <title>`, its `*Needs:*` line, its table); steps run `<id>.1` to `<id>.k` without gaps, five cells per row. A line per problem; exit 1 if any. | `python3 -I Scripts/spec-lint.py` exits 0 and prints the number of groups and steps it read. | Sonnet 5.5 · medium | no |
| DEF-12.2 | Needs: every name in a `*Needs:*` field is a group or gate of the overview table of §12.1; the overview and §12.4 list the same ids; the graph of needs has no cycle (a cycle is printed as a path). | `python3 -I Scripts/spec-lint.py` exits 0 and prints "needs: acyclic". | Sonnet 5.5 · medium | no |
| DEF-12.3 | References: every `§n` or `§n.m` not preceded by "v0.1" or "README" names a heading of the file; no section number is used twice; every group or gate id in the text exists. | `python3 -I Scripts/spec-lint.py` exits 0 and prints the number of references it resolved. | Sonnet 5.5 · medium | no |
| DEF-12.4 | `spec-lint-selftest.sh`: break a temp copy five ways (a gap in step numbers, a row of two cells, an unknown name in Needs, a cycle, a reference to a missing section), expecting exit 1 and the matching line. `lint.sh` runs `spec-lint.py`. | `Scripts/spec-lint-selftest.sh` prints five lines `rejected: …` and exits 0; `Scripts/lint.sh` passes. | Sonnet 5.5 · medium | no |
| DEF-12.5 | `step.py` on the lint's parser; journal `verification/implementation/STEPS.jsonl` (step, `start` or `done`, UTC time; `--journal <path>` for tests). `start <id>` refuses unknown ids and steps whose predecessor or needed groups are undone. | With an empty temp journal, `step.py --journal <tmp> start LU-01.2` exits 1 naming `LU-01.1`; `start LU-01.1` exits 0, prints the row and appends one line. | Sonnet 5.5 · medium | no |
| DEF-12.6 | `done <id> [--filter <name>]`: run the standing build of §3.4 and, with `--filter`, `swift test --filter <name>`; on success append `done` with the seconds since `start`; above 480 s print the split rule of §3.4. `--no-build` skips both. | With a temp journal whose `start` of `LU-01.1` is 9 minutes old, `step.py --journal <tmp> done LU-01.1 --no-build` prints the split rule and records between 530 and 560 seconds. | Sonnet 5.5 · medium | no |
| DEF-12.7 | `status`: an `ORDER` list in the script (groups as §12.2 names them, then the rest in the overview's order), written by `--write-order`, verified by `--check-order` in `Scripts/lint.sh`; print the next undone step and the steps over 480 s. | The new `Scripts/step-selftest.sh` (refusals, the long step, `status`) exits 0; on the empty tracked journal `python3 -I Scripts/step.py status` prints the first step of the first group §12.2 names. | Sonnet 5.5 · medium | no |
| DEF-12.8 | `done` also records a snapshot of the tree: a commit object of every file that is not ignored, new files included, built on a temporary index (`GIT_INDEX_FILE`, `git add -A`, `git write-tree`, `git commit-tree` on `HEAD`; `git stash create` leaves new files out) and kept under `refs/steps/<id>`, or `HEAD` when the tree is clean. `diff <id>` prints `git diff` from the snapshot of the last reviewed step before `<id>` to that of `<id>`; `diff --group <id>` starts at the group's first step. | In a temp repository with two steps done and a file changed between them, `step.py --journal <tmp> diff <second>` prints exactly that change; the selftest covers a clean tree and a new, untracked file. | Sonnet 5.5 · medium | no |
| DEF-12.9 | `review <id> --by <model> --effort <e> --findings <n> --fixed <m>` appends a `review` line. `start <id>` refuses when the step before it names a review in its row (the fifth cell is not `no`) and has no `review` line; `status` lists open findings. | Selftest: after `done` of a step whose row names a review, `start` of the next exits 1 naming the missing review; after `review … --findings 2 --fixed 2` it exits 0; `status` then lists no open finding. | Sonnet 5.5 · medium | Sonnet 5.5 · medium, the whole group |

##### DEF-13 — D13: the holdout panel and the checksums
*Files:* `Scripts/miplib/draw-holdout.py` (new), `Scripts/miplib/panel-holdout.txt` (new, generated once), `Scripts/miplib/panels.sha256` (new), `Scripts/miplib/run-panel.py`, `Scripts/miplib/compare.py`, `Scripts/miplib/test_panels.py` (new). · *Design:* §13.13 · *Needs:* BEN-01
*Note:* the holdout is drawn once and never edited; nobody looks at its per-instance results outside a gate.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-13.1 | `draw-holdout.py --classes`: a class per problem the first sweep read, first match: `stability` (a ✗ or numerical failure), `guard` (proved by `bbdual`), `no-proof` (a point), `lp-speed` (dual relaxation over 10 s), else `no-incumbent`. | `python3 -I Scripts/miplib/draw-holdout.py --classes` prints five counts that sum to 893. | Sonnet 5.5 · medium | no |
| DEF-13.2 | Draw: drop the 34 panel instances and files whose uncompressed size (gzip trailer) exceeds the panel's largest; `random.Random(20261128)`; sample each class's sorted names at the panel's count (10, 5, 5, 6, 8); write `panel-holdout.txt`. | `wc -l Scripts/miplib/panel-holdout.txt` gives 34; a second run leaves it byte-identical; `comm -12` of its sorted names with `panel-full.txt`'s is empty. | Sonnet 5.5 · medium | no |
| DEF-13.3 | `run-panel.py holdout`: the third panel, with the limits and strategies of `full`; its records and summary as for any label. | `python3 -I Scripts/miplib/run-panel.py holdout --dry-run` lists 34 instances × 3 strategies and starts no process. | Sonnet 5.5 · medium | no |
| DEF-13.4 | `run-panel.py --write-checksums` writes `panels.sha256` (`shasum` format). Every run verifies the three files first: a mismatch exits 2 naming the file, unless `--allow-edited` (records get `panelEdited`). `--panel-dir` for tests. | `shasum -a 256 -c Scripts/miplib/panels.sha256` passes; `python3 -I Scripts/miplib/test_panels.py`: in a temp copy with one edited panel file a dry run exits 2 naming it, and exits 0 with `--allow-edited`. | Sonnet 5.5 · medium | no |
| DEF-13.5 | `compare.py <a> <b> --holdout <ha> <hb>`: proved, holding a point and total seconds, panel and holdout side by side; a measure better on the panel and worse on the holdout by over 10% prints `held on the panel only` and gives exit code 3. | `test_panels.py`: fixture records where the panel proves 2 more and the holdout 3 fewer of 20 print that line and exit 3; with both improving the exit code is 0. | Sonnet 5.5 · medium | Sonnet 5.5 · medium, the whole group |

##### DEF-14 — D14: the constant registry, the literal lint, the sensitivity run
*Files:* `Scripts/lint.sh`, `Scripts/lint-selftest.sh`, `Scripts/tolerance-allowlist.txt` (new, generated), `Sources/ZTronLPSimplex/Constants.swift` (new) and one `Constants.swift` in each other target, `Sources/ZTronLPCore/Solve/Strategy.swift` (`Tolerances`), `Scripts/miplib/Sources/Runner/main.swift`, `Scripts/miplib/run-panel.py`, `Scripts/miplib/compare.py`. · *Design:* §13.14 · *Needs:* BEN-01
*Note:* a constant this specification names that does not exist yet is declared in its target's `Constants.swift` by the step that introduces it; the allowlist only shrinks.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-14.1 | `lint.sh --write-tolerance-allowlist` writes `Scripts/tolerance-allowlist.txt`: sorted lines `file<TAB>literal<TAB>count` for every literal like `1e-9` in code lines of `Sources/`, outside `Constants.swift` files and `Tolerances`. | The file exists and a second run leaves it byte-identical; `Scripts/lint.sh` still passes. | Sonnet 5.5 · medium | no |
| DEF-14.2 | The check in `Scripts/lint.sh`: recompute the table; a pair (file, literal) not on the allowlist, or with a larger count, fails with `raw tolerance literal`; a smaller count prints a note to regenerate the allowlist and does not fail. | `Scripts/lint.sh` passes on the tree. | Sonnet 5.5 · medium | no |
| DEF-14.3 | `Scripts/lint-selftest.sh` gains three cases: a source file with a new `1e-9` is rejected; the same literal in a file named `Constants.swift` and in a comment line is accepted. | `Scripts/lint-selftest.sh` passes. | Sonnet 5.5 · medium | no |
| DEF-14.4 | `Sources/ZTronLPSimplex/Constants.swift`: `enum SimplexConstants` with the target's named constants that exist now (`stallWindow`, `stallProgress`, `artificialBound`, any of §4.9), each with a `/// Protects:` line. Regenerate the allowlist. | `swift test --filter ZTronLPSimplexTests` passes; `git diff --stat Scripts/tolerance-allowlist.txt` shows deletions only. | Sonnet 5.5 · medium | no |
| DEF-14.5 | The same file in `ZTronLPCore`, `ZTronLPNumerics`, `ZTronLPInteriorPoint`, `ZTronLPBranchAndBound`, `ZTronLPCPSAT`, `ZTronLPOptimizer`, with the named constants each has now (such as `IndexedVector.sparseDensity`). Regenerate the allowlist. | `swift build --build-tests -Xswiftc -warnings-as-errors` succeeds; `Scripts/lint.sh` passes; the allowlist's diff shows deletions only. | Sonnet 5.5 · medium | no |
| DEF-14.6 | `Tolerances.scaled(by:)`: `primalFeasibility`, `dualFeasibility` and `harris` multiplied, the rest unchanged. The runner builds its engines with `Tolerances().scaled(by:)` when `ZTRONLP_TOLERANCE_SCALE` is set and records the scale. | `scaledTolerancesKeepTheirOrder` (`SolveTypesTests`): at 0.1 and at 10 the three fields scale, `pivot` and `integrality` do not, and `harris` stays below `primalFeasibility`. | Sonnet 5.5 · medium | no |
| DEF-14.7 | `run-panel.py full --only-class stability --tolerance-scale <s>`; `compare.py --same-answers <a> <b>` exits 1 if a status differs or objectives differ by over 1e-6 relative. Run 0.1 and 10 (background); list the differences in HANDBOOK. | `python3 -I Scripts/miplib/compare.py --same-answers tol-0.1 tol-10` prints one line per instance and strategy of the stability class, and HANDBOOK holds its list of differences (G6 and G12 want it empty). | Sonnet 5.5 · medium | Opus 5.5 · medium, the whole group |

##### DEF-15 — D15: the warm-start report and the presolve skip
*Files:* `Sources/ZTronLPCore/Model/Presolve.swift`, `Sources/ZTronLPSimplex/Simplex.swift`, `Tests/ZTronLPCoreTests/PresolveTests.swift`, `Tests/ZTronLPSimplexTests/WarmStartReportTests.swift` (new). · *Design:* §13.15 · *Needs:* PRE-17

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-15.1 | `Presolve.reduceBasisCounted(_:) -> (basis: Basis, kept: Int, dropped: Int)`: `reduceBasis` plus how many basic entries of the given basis (columns and row logicals) survive the reduction and how many do not; `reduceBasis` uses it. | `reducedBasesAreCounted` (filter `PresolveTests`): an identity presolve keeps m of m; a problem that loses 3 rows whose logicals were basic reports `dropped == 3`; kept + dropped is the basic count given. | Fable 5.2 · high | no |
| DEF-15.2 | `public struct WarmStartReport: Sendable, Hashable` (`basicKept`, `basicDropped`, `shareKept`, `presolveSkipped`, `iterations`); `SimplexAnalysis.warmStart`, `nil` without a `.basis` warm start, a trailing initializer parameter. | `aWarmSolveReportsWhatItKept` (filter `WarmStartReportTests`): a netlib LP re-solved from its own final basis reports `shareKept == 1` and 0 iterations; a cold solve reports `nil`. | Fable 5.2 · high | no |
| DEF-15.3 | In `Simplex.solve`, with `.basis` given and presolve on: when `kept < warmStartKeepShare·(kept + dropped)` (0.75, named), solve the problem as given from that basis, warning "presolve skipped: it would drop N of M basic entries". | `aBasisThatPresolveWouldGutSkipsPresolve`: a planted problem whose presolve drops 40% of the basic rows: `presolveSkipped`, the warning, the presolved solve's objective to 1e-9; at 10% dropped presolve runs. | Fable 5.2 · high | no |
| DEF-15.4 | Test only: the 13 netlib instances with costs perturbed by 1% (seeded), solved from the unperturbed optimum's basis and cold, presolve on, both methods. | `warmStartsNeverCostMoreThanColdOnes`: on every instance the warm iterations do not exceed the cold ones (debug: 5 instances). | Sonnet 5.5 · high | Opus 5.5 · high, the whole group |

##### DEF-16 — D16: prune confirmation and the proof contradiction check
*Files:* `Sources/ZTronLPBranchAndBound/PruneConfirmation.swift` (new), `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, `Sources/ZTronLPBranchAndBound/BranchAndBound.swift`, `Tests/ZTronLPBranchAndBoundTests/PruneConfirmationTests.swift` (new), `Scripts/miplib/compare.py`, `Scripts/miplib/test_compare.py` (new). · *Design:* §13.16 · *Needs:* DEF-00, DEF-04, TRE-03, SYM-04
*Note:* a valid symmetry row closes nodes whose LP without it is feasible, so "with that row relaxed" (§13.16) cannot be the test. DEF-16.5 confirms the inference with the rows kept; DEF-16.6 tests the rows themselves against the reference solution.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| DEF-16.1 | `enum PruneCause { propagation, dualProof, symmetryRow }`; `PruneConfirmation.isSampled(node:audit:)`: every node when the audit holds `.prunes`, else when the node id, mixed as in `roundingHeuristic`, is 0 modulo `pruneSampleRate` = 64. | `oneNodeIn64IsSampled` (filter `PruneConfirmationTests`): of the ids 0 to 63,999 between 900 and 1,100 are sampled, the same set on two calls; with `.prunes` all are. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-16.2 | Where §8.8 closes a node without an LP, a sampled node is solved by `engine.solveNode` with its bound changes and the cutoff; `.infeasible`, `.cutoff` or an optimum at or above the cutoff confirms. Cause `dualProof` if a pool row decided. | `cleanPrunesAreConfirmed`: 30 small MILPs with `nodePropagation` and `dualProofs` on and audit `.prunes`: every closed node is confirmed, no event, the optimum equals the one with both off. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-16.3 | A disagreement: the node stays open and goes to its LP; the feature that closed it is off for the rest of the solve; `DefenseEvent(kind: .pruneNotConfirmed)` with cause and node, one warning. Hook `PruneFaults.propagatorReportsInfeasible`. | `aFalsePropagationPruneIsCaught`: with the hook (the first sampled node is declared infeasible) the optimum equals the enumerated one, one event with cause `propagation`, and no later node is closed by propagation. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-16.4 | Hook `PruneFaults.shiftDualProof`: every right-hand side entering the pool is raised by 1. Test only. | `aShiftedDualProofIsCaught`: with the hook and audit `.prunes` on 20 small MILPs: an event with cause `dualProof` wherever a pool row closed a node, dual proofs off afterwards, every optimum the enumerated one. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-16.5 | A prune whose deciding row is a symmetry row has cause `symmetryRow` and is confirmed by the node LP of the search problem, symmetry rows included; a disagreement switches `symmetry` propagation off as DEF-16.3 does. | `symmetryPrunesAreConfirmed`: 20 `InstanceGenerator.symmetric` models with symmetry on and audit `.prunes`: no event, each optimum equal to the one with symmetry off. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-16.6 | Audit with a reference solution: permute it level by level (chained generators bring each orbit's largest value to its leader); the image must pass every symmetry row and `admits`, else `.symmetryRowsInvalid` and a restart without the rows. | `theReferenceHasARepresentativeUnderTheRows`: no event on the 20 models; with a planted row `x_i ≥ x_j + 1` on a leader the event fires and the optimum is still the enumerated one. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-16.7 | Proof contradiction check at the end of `BranchAndBound.search`, given an admitted `referenceSolution`: `.infeasible`, or an optimum worse than it by more than the gap, becomes `numericalFailure` with the event `.proofContradiction`. | `aProofThatContradictsTheReferenceIsWithdrawn`: with a hook that makes the search answer `.infeasible`, a feasible reference gives the failure and the event; a reference that `admits` refuses is ignored with a warning. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |
| DEF-16.8 | `compare.py`: an instance's reference objective is the better of the solution store's point and the solu value; a record `infeasible` where one exists, or `optimal` worse than it by over the gap, is a "proof contradiction"; exit code 1. | `python3 -I Scripts/miplib/test_compare.py`: of three fixture records (clean, `infeasible` against a stored point, an optimum worse than the solu value) two are listed and the exit code is 1. | Sonnet 5.5 · medium | Fable 5.2 · xhigh, the whole group |

##### G12 — Gate: defenses
*Steps:* G12.1 to G12.3, with their agents and reviews, in §12.3 · *Needs:* DEF-01, DEF-02, DEF-03, DEF-05, DEF-07, DEF-08, DEF-09, DEF-10, DEF-11, DEF-12, DEF-13, DEF-14, DEF-15, G10, G11

#### Closing, and the campaign

##### X-03 — README and HANDBOOK
*Files:* `README.md`, `HANDBOOK.md`. · *Design:* §12.3 · *Needs:* G2, G4, G5, G6, G7, G8, G9, G10, G11, G12

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| X-03.1 | README §2: a row for every declaration of Appendix A in the table of its target (README §2.2, README §2.5, README §2.7, README §2.8), with the default each gate decided. | The cross-check script used for v0.1's README reports no public name missing from an API table. | Sonnet 5.5 · medium | no |
| X-03.2 | README §4, "Defects" and "Limits by design": remove what the gates closed (no sparse LU, no cuts, six-rule presolve, rounding-only heuristics); state each new limit (root-only cuts, the root analysis under `.reduceMILP`, MPS sections). | `grep -n "sparse QR above" README.md` finds nothing; each limit of §13 has a line in §4. | Sonnet 5.5 · medium | no |
| X-03.3 | README §4, "Open findings, not yet fixed": N-9, the memory budget and each of the six contradictions of the sweep are closed or restated with what G6 and G10 measured (instance, before, after). | `grep -n "N-9" README.md` shows the finding with its status and G10's numbers; all six instance names appear with a result. | Sonnet 5.5 · medium | no |
| X-03.4 | README §5: the gate tables (G1, G2, G3, G4, G5, G7, G8, G9) and the panel before and after, from `python3 -I Scripts/miplib/compare.py base-full release`. | The cross-check script reports that every number in §5 appears in a gate's output recorded in HANDBOOK. | Sonnet 5.5 · medium | no |
| X-03.5 | HANDBOOK decisions: one entry per default of §3.3 and §5.13, changed or kept, with the measurement that decided it. Decision 7 is rewritten: which presolve mode branch and bound uses by default and why (§7.7). | `grep -n "^7\. " HANDBOOK.md` shows the new text; each of G1 to G10 is cited by at least one decision. | Sonnet 5.5 · medium | no |
| X-03.6 | HANDBOOK "Benchmarks", "Known gaps" and "Not verified": the four panel commands of §11.2, what the second sweep still has to show (X-05), what was not measured. Then run the cross-check script and `Scripts/lint.sh` and fix what they report. | Both scripts report nothing; the "Benchmarks" section names `run-panel.py`, `compare.py` and `sweep.py`. | Sonnet 5.5 · medium | no |

##### X-04 — Release gate
*Files:* `HANDBOOK.md` (the record); logs under `.build/gate/`. · *Design:* §12.3 · *Needs:* X-03

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| X-04.1 | Start the four commands of §12.3 in the background, each writing a log under `.build/gate/`: `swift test`, the release filter, the Thread Sanitizer filter, `swift run -c release ZTronLPBenchmarks`. Waiting is not tool time. | Four logs exist; the three test logs end with a passed summary and no failure line; the benchmark log ends with its last workload's wall-time line. | Sonnet 5.5 · medium | no |
| X-04.2 | The iOS and Mac Catalyst builds of v0.1's release gate with `xcodebuild`, each to a log under `.build/gate/`. | Both logs end with `BUILD SUCCEEDED`; `grep -c "warning:"` on each prints 0. | Sonnet 5.5 · medium | no |
| X-04.3 | Run `python3 -I Scripts/miplib/run-panel.py full --label release` in the background, then write the HANDBOOK section "Release gate v0.2": date, commit, the six results, test counts, and the comparison with `base-full`. | `python3 -I Scripts/miplib/compare.py base-full release` exits 0; `grep -n "Release gate v0.2" HANDBOOK.md` finds the section. | Sonnet 5.5 · medium | no |

##### X-05 — The second sweep
*Files:* `Scripts/miplib/second-sweep.txt` (new), `Scripts/miplib/sweep.py`, `HANDBOOK.md`, `SPECIFICATION-v0.2.md` (§11.5), `README.md` (§5). · *Design:* §11.5 · *Needs:* X-04
*Note:* the sweep takes about two days of machine time and is started by the user. No step starts it.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| X-05.1 | `second-sweep.txt`: the 934 problems the first sweep finished on the current tree, one per line, from the `job` records of `.corpora/miplib2017/sweep/results-current.jsonl`. `sweep.py` gains `--only-file <path>`. | `wc -l Scripts/miplib/second-sweep.txt` gives 934; `python3 -I Scripts/miplib/sweep.py --dry-run --only-file Scripts/miplib/second-sweep.txt` lists 934 jobs and starts nothing. | Sonnet 5.5 · medium | no |
| X-05.2 | HANDBOOK section "The second sweep": the command `python3 -I Scripts/miplib/sweep.py --only-file Scripts/miplib/second-sweep.txt --limit 60 --threads 2 --budget 4096 --parallel 4`, about two days, where records go, that the user starts it. | `grep -n "The second sweep" HANDBOOK.md` finds the section; the command in it, with `--dry-run` added, lists 934 jobs. | Sonnet 5.5 · medium | no |
| X-05.3 | Only after the user has run the sweep: build tables and report from `.corpora/miplib2017/sweep2/` with the first sweep's `tables.py` and `report.py`; fill the "second sweep" column of §11.5 here and the matching table of README §5. | Every row of §11.5 has a number in the "second sweep" column, and each equals the count in the regenerated report's section 2 or 3. | Sonnet 5.5 · medium | no |

##### PRF-05 — A round of the campaign
*Files:* `Scripts/miplib/campaign.py` (new), `HANDBOOK.md`, `MIPLIB2017-PROOF-LEDGER.md`, `Scripts/miplib/ledger-notes.tsv`, `SPECIFICATION-v0.2.md`. · *Design:* §11.4 · *Needs:* PRF-03, PRF-04, X-04
*Note:* this group is repeated, once per round of §11.3 and then once per turn of §11.4's loop; the journal records each pass. The author starts every run of the proof sweep; a finding is checked by the author.

| Step | Do | Done when | Agent · effort | Code review at the end |
|---|---|---|---|---|
| PRF-05.1 | `campaign.py next`: the first round whose records file is missing or incomplete, its command, its number of problems, its machine-time bound. Write the command into HANDBOOK, "The proof sweep", under "Next round", for the author to start. | Before any round exists, `python3 -I Scripts/miplib/campaign.py next` prints `round 1: 853 problems, at most 7.1 h`, and the command it prints, with `--dry-run` added, lists 853 jobs. | Fable 5.2 · high | no |
| PRF-05.2 | After the author has run the round: `python3 -I Scripts/miplib/ledger.py > MIPLIB2017-PROOF-LEDGER.md`. `campaign.py check`: the round has a `job` line per listed problem, and the problems with blocker `wrong` or `killed` are printed first. | `python3 -I Scripts/miplib/campaign.py check` prints the round as complete, and its counts of proved problems and of each blocker equal the ledger's head. | Fable 5.2 · high | no |
| PRF-05.3 | `campaign.py pick`: the largest blocker class (`wrong` first) and its five smallest problems. For each: `run-panel.py --only <name> --strategy automatic --limit 60`, a 10 s `sample`, and a line in `ledger-notes.tsv` on where the time went. | `ledger-notes.tsv` has five new lines, each for an instance that `campaign.py pick` printed, and `python3 -I Scripts/miplib/ledger.py --rows` merges them without an error. | Fable 5.2 · high | no |
| PRF-05.4 | Act on each note: a defect or a too-tight limit of §13.6 becomes a step of its owning group; a missing capability a group `CMP-nn` here (design paragraph, row in §12.1, steps under §3.4); what this machine lacks a finding with its number. | `python3 -I Scripts/spec-lint.py` exits 0, and `python3 -I Scripts/miplib/campaign.py pick --unanswered` lists none of the five (each note names a step, a group or a finding). | Fable 5.2 · high | no |

## 13. Risks and their defenses, open questions

**Nothing is cut.** Every group of §12 is required, in the order of §12.2. Revision 2 had a cut
list and a stretch list here; the first is gone and the second is specified (§5.14, §5.15,
§6.10, §6.11, §7.9, §8.8–§8.12). If a session ends before a step is done, the step is redone
from its row; `Scripts/step.py status` (§13.12) says where the work stands.

**A risk is not answered by care.** Each risk below has a mechanism that is built, runs, and
leaves a record when it fires. There are two kinds:

- **runtime defenses** are always on, cost at most a few percent, and change the answer back
  to a safe one (a repair solve, a restart without the suspect feature, a fallback);
- **audits** are expensive checks behind `SolveContext.audit`, on in the tests, in the audit
  run of every gate and wherever a reference solution is given.

Every firing appends a `DefenseEvent` (kind, detail) to `SolveRecord.defenses` and one
warning. The panel counts firings per instance. A firing of a wrong-answer defense (D1–D5,
D16) is a defect to fix, not a success to count: gate G12 passes only when the panel and the
holdout panel show none.

| # | Risk | Likelihood | Impact | Defense | Group |
|---|---|---|---|---|---|
| 1 | A postsolve that is right for values and wrong for duals or the basis | High | A wrong dual or a non-optimal basis handed to a warm start | D1: the expanded answer is certified before it is returned; step-wise replay in audit | DEF-01 |
| 2 | An invalid cut | Medium | A wrong optimum, silently | D2: every kept cut is tested at every admitted point; every separated cut at the reference solution in audit | DEF-02 |
| 3 | A hot start that carries stale values or weights | Medium | A wrong node bound, a wrong prune | D3: sampled cold re-solves; weight sanity | DEF-03 |
| 4 | A heuristic point that is not feasible, or a reader that misreads the model | Medium | A wrong incumbent | D4: an independent exact checker outside the package; a final check at return | DEF-04 |
| 5 | A MILP presolve that removes what the optimum needs | Medium | A wrong optimum | D5: the reference solution is carried through every rule in audit; an escape check on the original problem at runtime | DEF-05 |
| 6 | Cuts that slow the search down | Medium | Slower solves by default | D6: a governor in work units | DEF-06 |
| 7 | A nucleus that is large and fills | Medium | Refactorization slower than sparse QR | D7: a fill monitor and a ladder of fallbacks | DEF-07 (with LU-20, LU-21) |
| 8 | Hyper-sparse kernels chosen for results that turn out dense | Medium | Slower solves | D8: a work meter that demotes the kernel | DEF-08 |
| 9 | The middle product form losing accuracy between refactorizations | Low | Wrong pivots, extra refactorizations | D9: an update sentinel and a demotion ladder | DEF-09 |
| 10 | Refusing an interior-point solve that would have fit | Low | The slower route | D10: a refusal record and a forced replay | DEF-10 |
| 11 | A ledger that undercounts | Medium | The budget exceeded without a refusal | D11: reconciliation with the measured footprint | DEF-11 |
| 12 | A step that hides a coupling and cannot be done alone | High | A stalled session | D12: a lint for this file and a step journal | DEF-12 |
| 13 | Tuning to 34 instances | Medium | A proof sweep below the panel's promise | D13: a holdout panel and checksums | DEF-13 |
| 14 | Tolerances in new places | Medium | Flaky behaviour on ill-conditioned input | D14: a registry, a literal lint, a sensitivity run | DEF-14 |
| 15 | Presolve removing what a warm start names | Low | A warm start that helps less | D15: the basis decides whether presolve runs | DEF-15 |
| 16 | A node closed by propagation, a dual proof or a symmetry row that an LP would not have closed | Medium | A wrong optimum | D16: sampled LP confirmation of every LP-free prune; the proof contradiction check | DEF-16 |
| 17 | The proof machinery of §8.8–§8.12 spending more than it saves | Medium | Slower proofs | D6's governor, which covers probing, sub-MIPs, restarts and the dual-proof pool | DEF-06 |
| 18 | The goal of §1 out of reach for some problems on this machine | High | An open-ended plan | The ledger of §11.3: every unproved problem carries a measured blocker and an owner | PRF-02, PRF-05 |

### 13.0 The switch and the record (DEF-00)

`SolveContext.audit: AuditOptions` is an option set — `.presolve`, `.cuts`, `.hotStart`,
`.prunes`, `.all` — empty by default. `SolveContext.referenceSolution: [Double]?` is a feasible
point of the problem as given, when one is known. `SolveRecord.defenses: [DefenseEvent]`.
The library reads no environment variable; the panel runner sets the two fields from
`ZTRONLP_AUDIT` and from the solution store (§13.4). Events are collected through a
`DefenseLog`, which merges repeats and keeps at most 32 per solve.

### 13.1 D1 — The expanded answer is certified

Runtime, in `Simplex` and `InteriorPoint` after postsolve: the expanded point, duals, reduced
costs and basis are measured on the original problem with the measure of
`Simplex.unscaledViolation`, plus two tests of the basis: exactly m basic entries, and
complementary slackness (a column or row with a reduced cost beyond the tolerance sits at the
bound its sign names). A failure starts a repair: the original problem is solved without
presolve, warm-started from the expanded basis, under the rule of §4.2 (the repair may only
improve). The event names the rules that fired.

Audit (`.presolve`): postsolve is replayed one step at a time, and after each step the three
invariants are tested on the problem as it was before that step. The first step that breaks
one is named in the error, so a faulty rule is found without bisecting.

### 13.2 D2 — Cuts are tested where truth is known

Runtime: heuristic incumbents are admitted on the original problem, without the cut rows.
Each one is evaluated in every kept cut; a violation beyond 1e-6·(1 + |right-hand side|) means
the cut is invalid. The search then restarts once from the root with that cut family off,
keeping the incumbent; a second invalid cut after that restart restarts once more with no
cuts at all.

Audit (`.cuts`, with a reference solution): every cut is evaluated at the reference solution
when it is separated, before selection. A violated cut is an error that names the family, the
source rows and the multipliers (`Cut.origin`, which every separator fills). The audit is
skipped, with a warning, when the reference solution violates a symmetry row: cuts separated
from an LP that holds symmetry rows are valid only for the points those rows keep.

Every row appended to the search problem carries a `RowKind`: `model`, `cut(family)`,
`symmetry` or `dualProof`. Rows that are meant to remove feasible points are not cuts and are
exempt: symmetry rows
(§8.12), and dual proofs that use the cutoff (§8.9), which are tested only at points better
than the cutoff.

### 13.3 D3 — Hot starts are sampled against cold ones

Runtime: one hot node in 64, chosen by its id, is solved again from a loaded basis on the
same worker after its hot solve. The two must agree on the status and, to 1e-6 relative, on
the objective. A disagreement uses the cold answer, turns hot starts off for the rest of the
solve, and is recorded. Audit (`.hotStart`): every node.

Weight sanity, in the dual loop: the exact weight ‖ρ‖² of the leaving row is known at every
iteration. When the stored weight is below a quarter of it, the exact value replaces it and
the event is counted; 25 such events in 100 iterations reset every weight to 1.

### 13.4 D4 — A checker that shares nothing with the package

`Scripts/miplib/check_solution.py`: its own MPS parser (fixed and free format, the sections
the package reads) and exact rational arithmetic (`fractions.Fraction`). Given a model and a
solution file it reports the largest violation of a bound, of a row and of integrality, and
the objective. Accepted: bounds and rows to 1e-6·max(1, |bound|), integrality to 1e-6, the
objective equal to the reported one to 1e-6 relative.

The runner writes every returned point to
`.corpora/miplib2017/<run>/<instance>.<strategy>.sol`. The panel's and the sweep's verdicts
come from the checker, not from `CompiledLP.maxViolation`. The best accepted point of each
problem is kept in `.corpora/miplib2017/solutions/<instance>.sol`: the **solution store**,
which feeds `referenceSolution` in audits and the proof contradiction check of §13.16.

Runtime, at return from every search strategy: the returned point passes
`IncumbentRule.admits` on the problem as given and its objective, recomputed with compensated
summation, equals the reported one to 1e-9 relative. Otherwise the answer is
`numericalFailure("the returned point failed its final check")`.

### 13.5 D5 — The optimum is followed through presolve

Rules are of two classes. *Feasibility-preserving* rules keep every feasible point: fixed and
empty columns, singleton rows, P2, P3, P7, M1, M3, M4, probing's fixings and bounds, doubleton
equations. *Optimum-preserving* rules may remove feasible points and keep an optimal one: P4,
P5, P6, P8.

Audit (`.presolve`, with a reference solution): after each firing of a feasibility-preserving
rule the reference solution, reduced, must be feasible for the workspace; the first rule that
loses it is named. At the end, whatever fired, a proved optimum worse than the reference
objective by more than the gap is the error `presolveLostTheOptimum`.

Runtime, **escape check**: when a search on a reduced problem ends with a proof (an optimum z,
or infeasibility), Feasibility Jump runs once on the *original* problem with the extra row
`cᵀx ≤ z − gap` (no extra row for infeasibility), at a tenth of its usual effort. An admitted
point contradicts the proof: the event is recorded and the problem is solved again with
`.boundsOnly`, whose answer is returned.

### 13.6 D6 — A governor in work units

No feature may spend without a limit that is counted in work units (LP iterations or
nonzeros visited), so that the limit is the same on every run.

| Feature | Limit | When it is hit |
|---|---|---|
| The cut loop | LP iterations ≤ max(1,000, 2 × the root LP's); kept cut nonzeros ≤ max(10,000, nnz/2); a round whose bound gain per LP iteration is under a tenth of the first round's ends the loop | the loop ends with the cuts it has |
| The root LP with cuts | more than 3 × the iterations of the root LP without them | every cut is dropped |
| Probing | 50·nnz | probing ends; what it found stays |
| Sub-MIP heuristics | the sub-MIPs' LP iterations ≤ 10% of the main search's + 5,000 | no further sub-MIP |
| Restarts | at most 2 at the root, 1 in the tree | no further restart |
| The dual-proof pool | 1,000 rows; a row that has not tightened a bound in 500 nodes leaves | the oldest idle row leaves |
| Propagation at a node | 10·nnz | the node goes to its LP with what was found |

`BranchAndBoundAnalysis.effort` reports, per feature, the work spent and whether its limit
was hit.

### 13.7 D7 — A fill monitor and a ladder

During elimination the factorization tracks the nonzeros of L and U so far plus the active
ones. Three rungs, in order, each recorded:

1. the active submatrix is at least 64 × 64 and more than half full: it is factored densely by
   LAPACK and kept as a dense block (§5.14);
2. the fill ratio passes 20: the factorization starts again with the pivot search widened
   from 4 to 16 candidate positions (count buckets make that cheap, §5.14);
3. the fill ratio still passes 40 and 8·m² fits the ledger: this solve switches to
   `DenseLUBasis`.

The thresholds are fields of `SparseLU.FillPolicy`, so that a test can lower them.

### 13.8 D8 — A work meter for the kernels

Every kernel returns the work it did. `SolveScratch` keeps, per solve kind, the mean work of
the hyper-sparse kernel and the estimate `m + nonzeros of the result` of the sparse one. When
the first exceeds 1.5 times the second over 64 consecutive solves of a kind, that kind uses
the sparse kernel until the next refactorization. The demotion is a diagnostic
(`SimplexDiagnostics`), not a warning.

### 13.9 D9 — An update sentinel

Every 16 updates, the entering column of the last update is solved again through the updated
factorization: the result must be the unit vector of the pivot position, to 1e-9 in the
largest entry. A miss refactors at once. Three misses within 200 iterations demote the update
kind for the rest of the solve — Forrest–Tomlin to the middle product form, that to the
product form with the refactorization interval halved, down to 25.

### 13.10 D10 — Refusals are recorded and replayed

A refusal of §9.1 carries its numbers: predicted bytes and the budget left, or the lower
estimate of the seconds and the time left. The certain time test refuses only when the
estimate exceeds twice the time left. `run-panel.py --replay-refusals <label>` runs every
refused case again with the refusal off, under the watchdog; a replay that ends `optimal`
within its limit and budget is a false refusal, listed by G10 and fixed as a defect.

### 13.11 D11 — The ledger is reconciled with the footprint

`MemoryLedger.reconcile()` reads the process's physical footprint (`task_vm_info`) at most
twice a second, from charge points and from `WorkGate.check()`. Measured growth since the
ledger was created above 1.25 times the charges plus 64 MB is charged as `unaccounted`, with
one warning that names the gap, so later charges see the room that is really left. Measured
growth above the limit plus 64 MB is `StopSignal.memoryBudget`. In deterministic mode only the stop
applies, because a charge could change which factorization is chosen.

### 13.12 D12 — A lint for this file and a journal of steps

`Scripts/spec-lint.py` checks this file: group and step ids, steps numbered from 1 without
gaps, every "Needs" resolvable and acyclic, every `§` reference resolving, five cells per
row. `Scripts/lint.sh` runs it.

`Scripts/step.py` keeps `verification/implementation/STEPS.jsonl` (append-only, tracked):

- `start <id>` refuses when the step before it, or a step of a needed group, is not done;
- `done <id> [--filter <name>]` runs the standing build and the named test filter and records
  the seconds; a step that was open for more than 8 minutes prints the split rule of §3.4;
- `status` prints the next step in the order of §12.2, the steps that ran long and the review
  findings still open;
- `done` also records a snapshot of the tree, `diff <id>` prints what a reviewer is given, and
  `review <id> …` records a review; `start` refuses the step after one whose review (§3.5) has
  not been recorded.

### 13.13 D13 — A holdout panel

A second panel of 34 instances, drawn once by a seeded stratified sample (seed 20261128,
the classes and proportions of §11.2) from the sweep's problems outside the panel, in
`Scripts/miplib/panel-holdout.txt`. Nobody tunes on it: it runs only inside gates G4, G5, G7,
G9, G11 and G12, and its numbers are reported beside the panel's. A measure that improves on
the panel and worsens on the holdout by more than 10% is recorded as "held on the panel
only", and the default it would decide is not changed.

The sha256 of the three panel files is written into HANDBOOK by G0. `run-panel.py` refuses to
run a panel whose file no longer matches, unless `--allow-edited`, which marks the record.

### 13.14 D14 — A registry, a lint, a sensitivity run

Every named constant of this file lives in one `Constants.swift` per target, with a comment
that says what it protects. `Scripts/lint.sh` fails on a floating literal of the form `1e-N`
in `Sources/` outside those files and `Tolerances`, unless the file and literal are on
`Scripts/tolerance-allowlist.txt`, which DEF-14 generates from today's code and which only
shrinks.

`Tolerances.scaled(by:)` and the runner's `ZTRONLP_TOLERANCE_SCALE` run the stability class
at 0.1 and at 10 times the tolerances. Statuses must not change and objectives must agree to
1e-6 relative (G6, G12).

### 13.15 D15 — The basis decides whether presolve runs

`Presolve.reduceBasis` also returns how many basic entries of the given basis survive. When a
caller passes `.basis` and fewer than 75% survive, the solve runs without presolve, with a
warning: the basis is worth more than the reduction. `SimplexAnalysis.warmStart` reports the
share kept and the iterations.

### 13.16 D16 — LP-free prunes are confirmed, and proofs are compared with what is known

Runtime: one node in 64 that propagation closes without an LP — from a model row, a dual
proof or a symmetry row — is given to the LP anyway. The LP, which holds the same rows, must
be infeasible or above the cutoff: this confirms the inference, whatever row it came from. A
disagreement keeps the node open, disables the feature that closed it for the rest of the
solve, and is recorded (`pruneNotConfirmed`). Audit (`.prunes`): every such node.

A symmetry row cannot be confirmed that way, because a valid one closes nodes whose LP
without it is feasible. The rows themselves are tested in the audit, where a reference
solution is given: it is permuted, level by level with the generators of §8.12, into the
representative the rows keep, and that point must satisfy every symmetry row and pass
`IncumbentRule.admits`. A failure is the event `symmetryRowsInvalid` and one restart without
the rows.

**Proof contradiction check**, wherever a reference solution is given: an answer `infeasible`,
or an optimum worse than the reference objective by more than the gap, is the event
`proofContradiction` and the status `numericalFailure`. `compare.py` applies the same test to
every record, using the solution store and the solu file.

### 13.17 Open questions for the author

1. **What the goal can mean for MIPLIB's hard instances.** They were "solved in longer runs
   possibly using nonstandard hardware and/or algorithms". The plan treats them like the
   others and lets the ledger say, problem by problem, what stops this machine. Is a recorded,
   measured blocker an acceptable end state for a problem?
2. Should cuts also feed CP-SAT's LP propagator, which solves the same relaxation? Not
   specified here; the cut loop is written so that it could.
3. `Simplex.Factorization.sparseLU`, `Simplex.Perturbation.automatic` and
   `Presolve.Mode.reduceMILP` break exhaustive switches in client code. Acceptable before a
   tagged release, or should the selections move to structs?
4. §7.7 reverses HANDBOOK decision 7 behind G4: with `.reduce`, `BranchAndBoundAnalysis.root`
   describes the presolved relaxation and carries no duals. Acceptable?
5. §8.5 changes an answer: a root LP stopped by the limit, with a heuristic point in hand,
   gives `.feasible(stoppedBy:)` where today it gives `.noSolution`. README §2 would say so.
6. §9.4 makes `Automatic()` a portfolio for integer models, which uses every thread it is
   given. Acceptable as the default?
7. BEN-01 puts the runner and the sweep driver under version control in `Scripts/miplib/`;
   the corpus, the records and the solution store stay in `.corpora/` (ignored). Is that
   where you want them?
8. The link given with Galabova's thesis in the reference list opens another paper
   (Appendix B, [CB26]). The crash of §5.15 is written from what is generally known of the
   Idiot crash, not from the thesis. Should the thesis be read before CRA-01 starts?

## Appendix A — Public declarations added

| Target | Declaration |
|---|---|
| `ZTronLPNumerics` | `struct SparseLUBasis: BasisFactorization` with `enum Update { productForm, middleProductForm, forrestTomlin }`, `init(update:refactorInterval:pivotThreshold:dropTolerance:singularityTolerance:)`, `refactorInterval`, `pivotThreshold`, `dropTolerance`, `singularityTolerance`, `fillRatio`; on `BasisFactorization`, each with a default implementation: `ftran(_:scratch:kind:)`, `btran(_:scratch:kind:)`, `ftranEntering(_:scratch:)`, `btranPivotRow(_:scratch:)`, `ftranEnteringDetached`, `adoptEnteringPartial` (the pair that lets a parallel task solve for the entering column, §5.12), `mark()`, `rollback(to:)`, `sentinelError(scratch:)`, `demote()`; `struct SolveScratch`, `enum SolveKind`, `struct UpdateMark`; `final class MemoryLedger: MemoryCharging` (`charge(_:for:)`, `release(_:)`, `remaining`, `peakBytes`, `reconcile()`), `MemoryBudget.ledger(for:)`, `StopSignal.memoryBudget` |
| `ZTronLPSimplex` | `Simplex.Factorization.sparseLU`; `Simplex.Perturbation.automatic`; `enum Simplex.Parallelism { serial, singleIteration, acrossIterations(candidates:) }`, `Simplex.parallelism` and the `parallelism:` initializer parameter; `CrashKind.penalty`; `struct SimplexDiagnostics`, `SimplexAnalysis.diagnostics`; `struct WarmStartReport`, `SimplexAnalysis.warmStart` |
| `ZTronLPCore` | `CompiledLP.appendingRows(_:names:)`, `CompiledLP.rayCheck(_:)`, `CompiledLP.dualBound(y:tolerance:)`, `CompiledLP.lockCounts()`; `struct Violation`, `SolveRecord.violation`; `struct DefenseEvent`, `SolveRecord.defenses`; `struct AuditOptions`, `SolveContext.audit`, `SolveContext.referenceSolution`; `protocol MemoryCharging`, `struct MemoryBudgetExceeded`, `SolveContext.ledger`, `SolveContext.attachingLedger()`; `Presolve.Options` (`rules`, `maxPasses`), `Presolve.Options.Rules` (with `.milp`, `.doubletonEquations`, `.probing`), `Presolve.Statistics`, `Presolve.statistics`, `Presolve.run(_:tolerances:mode:options:)`, `Presolve.Mode.reduceMILP`, `Presolve.hasDualPostsolve`, `Presolve.reduceBasisCounted(_:)`; `struct RowActivity`, `struct LinearPropagator`, `struct Literal`, `struct CliqueTable`; `Tolerances.scaled(by:)` |
| `ZTronLPBranchAndBound` | `struct Cuts` (with `mir`, `clique` beside `gomory`, `knapsackCover`), `enum CutFamily`, `struct CutSummary`; `BranchAndBound.cuts` and the `cuts:` initializer parameter; `BranchAndBoundAnalysis.cuts`; `enum MILPPresolve { boundsOnly, reduce }`, `BranchAndBound.presolve` and the `presolve:` initializer parameter; `Heuristics.feasibilityJump`, `.fixPropagateRepair`, `.pump`, `.rens`, `.rins`, `.effort`; `struct HeuristicSummary`, `BranchAndBoundAnalysis.heuristics`; `struct SearchOptions` (`nodePropagation`, `dualProofs`, `restarts`, `symmetry`), `BranchAndBound.search` and the `search:` initializer parameter; `struct EffortSummary`, `BranchAndBoundAnalysis.effort`; `NodeLPStrategy.infeasibilityRay(_:)`, `lastDuals(_:)` and `coldResolve`, each with a default |
| `ZTronLPOptimizer`, `ZTronLPCPSAT` | `Automatic.Choice.integerPortfolio`; `CPSAT.accepts(_:)` |
| `ZTronLPInteriorPoint` | `struct IPMRefusal`, `InteriorPointAnalysis.refusalRecord`; new warnings, and `.noSolution(stoppedBy: .memoryBudget)` where the solve is refused |
| `ZTronLPTestSupport` (not part of the facade) | `enum IntegerEnumeration` (with `mixedOptimum(of:limit:lp:)`, which takes the LP solver as a closure); `InstanceGenerator.planted(_:rows:seed:)`, `planted(_:columns:seed:)`, `plantedInfeasible(_:seed:)`, `plantedUnbounded(_:seed:)`, `symmetric(_:seed:)`; `struct PlantedInstance`, `enum PlantedRowKind`, `enum PlantedColumnKind` |

`SparseLU`, `PresolveWorkspace`, `Cut`, `Tableau`, the separators, `FeasibilityJump`,
`FixPropagateRepair`, `FeasibilityPump`, `PresolveHeuristics`, `DualProofPool`,
`SymmetryDetector`, `SubMIP`, `PenaltyCrash`, `DefenseLog`, `WorkBudget` and `RowKind` are
internal.

## Appendix B — References

**Read for this revision** (fetched on Nov 28, 2026; what was taken from each):

- **[HH18]** Q. Huangfu, J. A. J. Hall. "Parallelizing the dual revised simplex method."
  *Mathematical Programming Computation* 10(1), 119–142, 2018. DOI 10.1007/s12532-017-0130-5.
  Read as arXiv:1503.01889, which is also Technical Report ERGO-14-011. Taken: the anatomy
  of the serial iteration and its Table 1 (§5.10); dual suboptimization, the candidate
  cut-off 0.95 and the two parallel schemes (§5.12); Table 6 (means 0.64, 2.34, 1.51, 1.15).
- **[HH15]** Q. Huangfu, J. A. J. Hall. "Novel update techniques for the revised simplex
  method." *Computational Optimization and Applications* 60, 587–608, 2015.
  DOI 10.1007/s10589-014-9689-1. Read as Technical Report ERGO-13-001. Taken: the middle
  product form and its derivation, and the measured efficiencies quoted in §5.9.
- **[CB26]** D. Cederberg, S. Boyd. "Presolving for GPU-Accelerated First-Order LP Solvers."
  arXiv:2604.23951, 27 Apr 2026. This is the page the reference list's link for Galabova's
  thesis opens. Read in part. Taken: the grouping of presolve rules by cost and the finding
  that the cheap ones keep about 90% of a commercial presolver's reduction (§7.7).
- **[Sp26]** S. Spoorendonk. "Presolve heuristics in HiGHS: implementation and computational
  study." arXiv:2609.22938v1, 19 Sep 2026. Read in part; the instance counts quoted in §8.1
  come from a machine summary of the page and should be checked before they are quoted
  elsewhere. Taken: which LP-free heuristics HiGHS runs before the root LP, and the constants
  of Feasibility Jump (§8.3).
- **[MIPLIB]** miplib.zib.de, index page, with solu file 37 of Sep 24, 2026. Taken: the
  definitions of the statuses easy, hard and open quoted in §11.3 and §13.17. The count of
  instances per status was not obtained; PRF-01 downloads it.

**Named in the request, not read:**

- **[Ga23]** I. Galabova. *Presolve, Crash and Software Engineering for HiGHS.* PhD
  dissertation, University of Edinburgh, 2023. §5.15 names it as the place where HiGHS's
  Idiot crash is documented; the crash specified there is not taken from it.
- **[Ha20]** J. A. J. Hall. "HiGHS: High-performance open-source software for linear
  optimization." Presentation, 2020.

**Background, cited from memory and not fetched:** A. Koberstein, *The dual simplex method,
techniques for a fast and stable implementation*, PhD thesis, Paderborn, 2005 (phase 1 by a
subproblem, the ratio test); A. Neumaier, O. Shcherbina, "Safe bounds in linear and
mixed-integer linear programming", 2004 (§4.4); J. R. Gilbert, T. Peierls, "Sparse partial
pivoting in time proportional to arithmetic operations", 1988 (§5.8); J. J. Forrest,
J. A. Tomlin, "Updated triangular factors of the basis to maintain sparsity in the product
form simplex method", 1972 (§5.4); B. Luteberget, G. Sartor, "Feasibility Jump: an LP-free
Lagrangian MIP heuristic", 2023 (§8.3); D. Salvagnin, R. Roberti, M. Fischetti, "A
fix-propagate-repair heuristic for mixed integer programming", 2024 (§8.4); M. Fischetti,
F. Glover, A. Lodi, "The feasibility pump", 2005, and T. Achterberg, T. Berthold, "Improving
the feasibility pump", 2007 (§8.7); H. Marchand, L. A. Wolsey, "Aggregation and mixed integer
rounding to solve MIPs", 2001 (§6.10); M. W. P. Savelsbergh, "Preprocessing and probing
techniques for mixed integer programming problems", 1994 (§7.9); J. Witzig, T. Berthold,
S. Heinz, "Experiments with conflict analysis in mixed integer programming", 2017, and their
later work on dual proofs (§8.9); T. Berthold, "RENS", 2014, and E. Danna, E. Rothberg,
C. Le Pape, "Exploring relaxation induced neighborhoods to improve MIP solutions", 2005
(§8.10); L. Liberti, J. Ostrowski, "Stabilizer-based symmetry breaking constraints for
mathematical programs", 2014, and D. Salvagnin, "Symmetry breaking inequalities from the
Schreier–Sims table", 2018 (§8.12). Their constants are named in this file so that a wrong
recollection is one edit, not a design change.
