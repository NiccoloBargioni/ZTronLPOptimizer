# ZTronLPOptimizer — handbook

The view from inside: how the package is put together, how it is tested, the full benchmark
output, and where it departs from its specification. The view from outside — intent, the
public API with its costs, risks, known defects and limits, measured performance — is in
[README.md](README.md).

A Swift package for declaring and solving linear programs (LP) and mixed-integer linear
programs (MILP) on Apple platforms, built on Accelerate and, where single precision is
acceptable, Metal. It implements *ZTronLPOptimizer — Technical Specification v0.1*; section
numbers below (§) refer to that document.

- **Platforms:** iOS 15, macOS 12, Mac Catalyst 15. Swift tools 6.0, every target in the Swift 6
  language mode (complete concurrency checking is an error).
- **Dependencies:** `swift-atomics` and `swift-collections`, nothing else.
- **Numerics:** everything that decides feasibility or optimality runs in IEEE double precision
  on the CPU. The GPU only proposes candidates that the CPU verifies.

**Status of v0.1.** Everything the specification puts in v1 is implemented, the optional
conditioning analyzer and the items on the cut list of §15 included. On the development
machine (Apple M3, macOS 27, Swift 6.4) the test suite passes in debug and release builds, the
Thread Sanitizer run is clean, the package builds for iOS 15 and Mac Catalyst 15, and every
acceptance row of §14.3 holds. One of them, the CP-SAT row, holds because CP-SAT runs with
its LP propagator, which the specification leaves as a post-v1 hook that is off by default;
here it is implemented and on by default. [Known gaps](#known-gaps-against-the-specification)
and [Not verified](#not-verified) say exactly what is missing.

## Quick start

```swift
import ZTronLPOptimizer

enum Vars: LPVariable {
    case ship(Plant, Market)
    case open(Plant)

    var domain: VariableDomain {
        switch self {
        case .ship: return .continuous      // x ≥ 0
        case .open: return .binary
        }
    }
}

let model = LPModel<Vars>()
    .minimizing(
        sum(over: plants) { p in
            fixedCost[p] * Vars.open(p)
                + sum(over: markets) { m in cost[p, m] * Vars.ship(p, m) }
        }
    )
    .subjectTo {
        for p in plants {
            (sum(over: markets) { m in Vars.ship(p, m) } <= supply[p] * Vars.open(p))
                .named("supply[\(p.id)]")
        }
        for m in markets {
            sum(over: plants) { p in Vars.ship(p, m) } >= demand[m]
        }
    }

let solution = try await BranchAndBound().solve(model)      // default node engine: Simplex(.primal)
guard solution.status.isOptimal else { return }
let opened = plants.filter { solution.value(of: .open($0)) > 0.5 }
let rootIterations = solution.analysis.root.iterations      // the decorated root-LP analysis
```

A variable family is an enum; an indexed variable is a case with associated values. Expressions
are generic over the variable type, canonical (each variable once, no zero coefficients,
insertion order kept) and linear by construction: there is no `*` between two expressions, so a
nonlinear model does not compile. `sum(over:_:)` nests to any depth in linear time.

## Strategies

Every solver is a value conforming to `SolverStrategy`: configured in its initializer, run with
`solve(_:)`, reusable, and safe to run concurrently.

| Strategy | What it is | Analysis |
|---|---|---|
| `Simplex(.dual)` / `Simplex(.primal)` | Bounded-variable revised simplex; Devex, steepest-edge, Dantzig or partial pricing; Harris ratio tests; dense-LU or sparse-QR basis; four warm starts | `SimplexAnalysis` |
| `InteriorPoint()` | Mehrotra predictor–corrector on Accelerate's sparse Cholesky, with crossover-lite to a vertex | `InteriorPointAnalysis` |
| `BranchAndBound(engine:)` | Parallel tree search; the node LP engine is a `NodeLPStrategy` (`Simplex(.primal)` by default, `Simplex(.dual)`, `InteriorPoint`, or your own) | `BranchAndBoundAnalysis<Engine.Analysis>` |
| `CPSAT()` | CDCL with lazy bound literals, linear propagation and the linear relaxation as a propagator, for pure integer/Boolean models; `CPSAT(lpPropagator: false)` is the CDCL core alone | `CPSATAnalysis` |
| `Automatic()` | `Simplex(.dual)` up to 4,000 rows, `InteriorPoint` above, `BranchAndBound` when integer columns exist | `AnySolutionAnalysis` |
| `Portfolio([…])` | Runs strategies concurrently, returns the first to conclude, cancels the rest | `PortfolioAnalysis` |
| `Conditioned(inner)` | Runs `inner`, then attaches a `ConditioningReport` | `ConditionedAnalysis<Inner.Analysis>` |

```swift
let lp   = try await Simplex(.dual).solve(model)                           // Solution<Vars, SimplexAnalysis>
let mip  = try await BranchAndBound(engine: Simplex(.dual)).solve(model)   // Solution<Vars, BranchAndBoundAnalysis<SimplexAnalysis>>
let root = mip.analysis.root.basis                                         // the engine's decorated root-LP analysis
var ctx  = SolveContext(); ctx.timeLimit = 10
let ipm  = try await InteriorPoint().solve(compiled.lp, context: ctx)      // InteriorPointAnalysis
let sat  = try await CPSAT(workers: 4).solve(model)
let auto = try await Conditioned(Automatic()).solve(model)                 // ConditionedAnalysis<AnySolutionAnalysis>
```

Run-level resources — time limit, threads, memory budget, Metal policy, warm start, progress
callback — travel in `SolveContext`. There is no global options bag: an initializer carries
exactly the knobs its engine reads.

**Results.** `SolutionAnalysis` is the interface every result conforms to (status, objective,
bound, primal, duals, reduced costs, seconds, warnings). Each engine decorates a shared
`SolveRecord` with its own facts — the final basis and iteration counts, the interior-point
residuals, the node count and incumbent history. Values are unscaled and refer to the problem
as given; the objective and bound are in the model's own sense; `dual[i]` is the sensitivity of
the reported objective to the right-hand side of row *i*; `reducedCosts` has *n + m* entries,
structural then logical.

**Contracts that hold for every strategy.** Cancellation is a result, not an error: cancelling
the task that awaits `solve` returns `.feasible(stoppedBy: .cancelled)` or
`.noSolution(stoppedBy: .cancelled)` with whatever exists. `solve` throws only `SolverError`.
`.finished` is the last progress event and is delivered exactly once on every exit path.
An `.infeasible` LP result carries a dual ray that `CompiledLP.farkasCheck` certifies on the
problem as given (a Farkas certificate; none when a bound pair crosses) and an `.unbounded` one a
primal ray.

## Targets

```
ZTronLPOptimizer            Automatic, Portfolio, Conditioned; re-exports everything below
├─ ZTronLPBranchAndBound    NodeLPStrategy, SearchTree actor, workers, branching, heuristics
├─ ZTronLPCPSAT             CDCL core, bound literals, clause/linear/LP propagators, portfolio
├─ ZTronLPInteriorPoint     Mehrotra predictor–corrector, normal equations, crossover-lite
├─ ZTronLPSimplex           primal and dual simplex, pricing, ratio tests, warm starts
├─ ZTronLPMetal             optional fp32 GPU tier: reducedCostScan, batchedActivity
├─ ZTronLPConditioning      optional analyzer: ConditioningReport
├─ ZTronLPNumerics          BLAS/LAPACK/vDSP kernels, Accelerate Sparse wrappers, basis
│                           factorizations, Deadline, WorkGate, ConcurrencyBudget
├─ ZTronLPCore              DSL, LPModel, CompiledLP, presolve-lite, scaling, MPS/LP I/O
├─ CLAPACKShim (C)          legacy BLAS/LAPACK with deprecations silenced, Int32 wrappers
└─ ZTronLPTestSupport       netlib fixtures, reference values, generators, liveness harness
```

Each layer imports only the layers beneath it, with one exception inside a layer:
`ZTronLPInteriorPoint` imports `ZTronLPSimplex` for crossover-lite (decision 1 below). So three
targets below the facade import an LP engine: branch and bound (both engines), CP-SAT (the
simplex) and the interior point (the simplex) (§3). `ZTronLPCore` is pure Swift; every engine
needs Accelerate. `LayeringTests` (in `Tests/ZTronLPTestSupportTests`) holds the `import` lines
of `Sources/` against the `dependencies:` and the `// MARK: Layer N` comments of `Package.swift`.

## Testing

```bash
Scripts/fetch-miplib.sh
```

```bash
Scripts/fetch-satlib.sh
```

```bash
swift test
```

The thirteen netlib LP instances of §14.1 are bundled (with the netlib README the reference
optima were verified against). The MIPLIB 3 and SATLIB instances are fetched by the two scripts
into `.corpora/` with pinned SHA-256 checksums; tests that need a missing instance report a
known issue instead of failing.

Correctness rests on the oracles of §14.1: constructed optima (instances whose optimum is known
by construction), published optima on netlib and MIPLIB 3, cross-engine agreement, and
certificates (every infeasible result's dual ray and every unbounded result's primal ray are
checked numerically). CP-SAT adds two of its own: with the CDCL core alone every learned
clause is replayed from its reason set (§14.2), and with the LP propagator — where a clause
no longer follows by unit propagation — every clause an LP worker learns is checked against
every feasible point of small models by enumeration. The liveness rules of §12.2 each have
a test in `ZTronLPLivenessTests`.
A debug build runs a reduced corpus; the full one (1,000 constructed instances per engine, the
slow MIPLIB instances) needs an optimized build:

```bash
swift test -c release --filter 'ZTronLPIntegrationTests|ZTronLPLivenessTests'
```

(`ZTRONLP_SLOW_TESTS=1` runs the slow MIPLIB instances in a debug build as well. Without it a
debug run reports the three tests of `MIPLIBCorpusTests` whose names end in
`OnTheSlowInstances` as skipped: twelve of the 23 MIPLIB cases, on `stein45`, `lseu`, `mod008`
and `enigma`, or `p0201` in its place for CP-SAT with the LP propagator. The Thread Sanitizer
command below is a debug build too, so it does not cover those twelve.) The latency
bounds of rule L1 are the specification's in an optimized build and four times wider in a
debug one. Under Thread Sanitizer, which slows the code about tenfold and is there to find
races, `ZTRONLP_LATENCY_SCALE` widens them, and the time limits of the corpus tests, further:

```bash
ZTRONLP_LATENCY_SCALE=20 swift test --sanitize=thread --filter 'ZTronLPIntegrationTests|ZTronLPLivenessTests|ZTronLPBranchAndBoundTests|ZTronLPCPSATTests'
```

`Scripts/lint.sh` runs the greps behind the concurrency rules: no `nonisolated(unsafe)`, no
global mutable state, every `@unchecked Sendable` listed with its invariant, no blocking
primitives. Global mutable state is looked for in library code, the other three in the tests
as well. `Scripts/lint-selftest.sh` holds a violation of each kind that the lint must reject
and the look-alikes it must accept. `.github/workflows/ci.yml` runs the build with warnings
as errors, the lint and its self-test, the tests, the Thread Sanitizer job and an iOS
Simulator build.

## Benchmarks

```bash
swift run -c release ZTronLPBenchmarks
```

prints the table of §14.3. The numbers below were measured with it on the machine this package
was developed on — a MacBook with an Apple M3 (8 cores, 24 GB), macOS 27, Swift 6.4, release
build. The specification's reference devices are an M1 MacBook Air, an iPhone 13 and an iPhone
15 Pro; none of them was available, so the last column says what holds on an M3, and nothing
has been **measured on the reference devices**.

| Workload (§14.3) | Measured on the M3 | Acceptance (on an M1) | Result |
|---|---|---|---|
| Netlib set, primal simplex, cold | 0.106 s in total | ≤ 2 s | met |
| Netlib set, dual simplex | 0.088 s in total | ≤ 2 s | met |
| Netlib set, IPM + crossover-lite | 0.037 s in total; at most 17 IPM iterations, crossover at most 127 | ≤ 3 s | met |
| Transport LP, 2,000 × 20,000 | `DenseLUBasis` 1.52 s dual, 2.78 s primal; `SparseQRBasis` 0.59 s dual, 0.95 s primal | both ≤ 10 s; the faster becomes the automatic choice | met; sparse QR is the automatic choice above 1,500 rows |
| MIPLIB 3 set, B&B, primal vs dual node strategy | all ten optimal with both; slowest is `stein45`, 19.6 s primal and 15.9 s dual; the primal strategy takes 0.60–1.65× the dual's LP iterations | every instance ≤ 60 s with both | met |
| MIPLIB 3 set, CP-SAT | 7 of 7 proven optimal: `p0033`, `enigma` 0.00 s, `stein27` 0.08 s, `stein45` 15.0 s, `lseu` 0.23 s, `mod008` 0.22 s, `p0201` 0.56 s | every pure-integer instance ≤ 60 s | met |
| The same with `CPSAT(lpPropagator: false)`, the subset of §10.2 alone | 5 of 7 proven optimal: `p0033`, `enigma` 0.00 s, `stein27` 0.07 s, `stein45` 15.0 s, `lseu` 1.19 s; `mod008` stops at the limit on 327 against 307, `p0201` stops at the limit on 7675 against 7615 | the same | **not met** (see Known gaps) |
| `reducedCostScan`, Metal vs CPU | 0.99× at 200,000 columns, 1.75× at 1,000,000, 2.36× at 3,000,000 in this run; over 11 runs 0.35–1.23×, 1.08–1.89× and 1.17–2.30×, at or above 1.5× in 0, 2 and 9 of them; the 64 candidates agree with fp64 every time | ≥ 1.5× at 5,000 × 200,000, or the threshold is raised | threshold raised to n ≥ 3,000,000 and nnz ≥ 6,000,000 |
| Cancellation latency | p99 4.4 ms, max 5.5 ms over 211 measured of 240 solves across 6 engine configurations | p99 ≤ 50 ms | met |

Peak resident memory over the whole run was 1.3 GB: 1.1 GB after the branch-and-bound section
(the `stein45` trees), the rest from the 3,000,000-column problem of the Metal section. A
solve's default budget is a quarter of the machine's memory.

That run was made before decisions 16 to 18 changed the simplex and the interior point. Two
runs after them were made with other builds loading the machine (load averages of 40 to 60
on 8 cores) and are not printed here: the linear-programming sections came out the same
(identical pivot counts; totals within 2 %), the search and latency sections cannot be
compared under that load. README §5 says what was compared instead. In the latency section of
that run a solve that had returned before it was cancelled entered the quantiles as 0 ms; the
benchmark now leaves such solves out and prints how many it measured.

<details>
<summary>The full output of that run</summary>

```text
# ZTronLPOptimizer benchmarks (specification §14.3)
machine: arm64, 8 cores, 24 GB; build: release

## Netlib set
acceptance for v1: primal ≤ 2 s, dual ≤ 2 s, IPM + crossover-lite ≤ 3 s in total on M1
instance  primal it  s        dual it  s        IPM it  xover it  s        max rel. error
afiro     16         0.001    14       0.000    10      1         0.001    6.1e-12
sc50a     49         0.000    49       0.000    9       0         0.001    6.7e-12
sc50b     49         0.000    49       0.000    8       0         0.000    2.0e-16
sc105     99         0.002    99       0.001    10      6         0.002    5.6e-12
kb2       58         0.000    57       0.001    12      0         0.001    3.5e-12
adlittle  109        0.001    68       0.001    12      6         0.001    1.1e-11
blend     89         0.001    89       0.001    13      4         0.001    5.6e-12
share2b   107        0.001    110      0.002    16      14        0.002    3.4e-12
stocfor1  88         0.001    107      0.001    12      10        0.001    1.1e-11
scagr7    164        0.002    154      0.002    14      0         0.001    1.3e-11
beaconfd  98         0.002    95       0.001    12      4         0.003    6.0e-12
israel    123        0.003    108      0.003    17      3         0.005    3.4e-12
degen2    1011       0.098    539      0.073    13      127       0.022    7.9e-16
total seconds: primal 0.112, dual 0.087, IPM + crossover-lite 0.038
(netlib: 0.272 s wall, peak memory so far 28 MB)

## Random transport LP, 2,000 × 20,000
acceptance for v1: DenseLUBasis and SparseQRBasis both ≤ 10 s on M1; the faster becomes the automatic choice at that size
rows 2000, columns 20000, nonzeros 40000
basis         method   status      iterations  refactors  seconds   objective
DenseLUBasis  dual     optimal     1000        11         2.041     162355.0000
DenseLUBasis  primal   optimal     1942        21         3.616     162355.0000
SparseQRBasis dual     optimal     1000        21         0.639     162355.0000
SparseQRBasis primal   optimal     1942        40         1.032     162355.0000
(interior point)       optimal     12          -          0.141     162355.0000
(transport: 7.472 s wall, peak memory so far 131 MB)

## MIPLIB 3 set, branch and bound, primal vs dual node strategy
acceptance for v1: both solve every instance in ≤ 60 s on M1; the table reports the ratio
instance primal: status  nodes   LP it    s       dual: status  nodes   LP it    s       it ratio objective (reference)
p0033    optimal         915     8005     0.02    optimal       733     5538     0.01    1.45     3089.0000 (3089.0)
stein27  optimal         4383    27247    0.19    optimal       4149    18430    0.16    1.48     18.0000 (18.0)
stein45  optimal         55254   555548   19.63   optimal       54744   343009   15.92   1.62     30.0000 (30.0)
enigma   optimal         2674    93600    0.09    optimal       5001    157026   0.15    0.60     0.0000 (0.0)
lseu     optimal         31697   127732   0.39    optimal       30930   77318    0.36    1.65     1120.0000 (1120.0)
mod008   optimal         5229    37547    0.11    optimal       6630    30111    0.13    1.25     307.0000 (307.0)
flugpl   optimal         3066    3693     0.02    optimal       2938    3390     0.02    1.09     1201500.0000 (1201500.0)
egout    optimal         5784    60903    0.49    optimal       5602    41026    0.43    1.48     568.1007 (568.1007)
misc03   optimal         667     35409    0.27    optimal       1214    34441    0.27    1.03     3360.0000 (3360.0)
p0201    optimal         550     36101    0.30    optimal       503     23647    0.27    1.53     7615.0000 (7615.0)
(mip: 39.255 s wall, peak memory so far 1162 MB)

## MIPLIB 3 set, CP-SAT
acceptance for v1: every pure-integer instance ≤ 60 s on M1
instance configuration              status              conflicts  decisions  LP solves  s        objective (reference)
p0033    CPSAT()                    optimal             1585       2019       424        0.00     3089.0000 (3089.0)
p0033    CPSAT(lpPropagator: false) optimal             2886       3481       0          0.00     3089.0000 (3089.0)
stein27  CPSAT()                    optimal             84729      89911      2920       0.09     18.0000 (18.0)
stein27  CPSAT(lpPropagator: false) optimal             91267      96803      0          0.10     18.0000 (18.0)
stein45  CPSAT()                    optimal             10674216   11324212   9872       18.62    30.0000 (30.0)
stein45  CPSAT(lpPropagator: false) optimal             10699050   11347846   0          19.11    30.0000 (30.0)
enigma   CPSAT()                    optimal             938        1294       209        0.00     0.0000 (0.0)
enigma   CPSAT(lpPropagator: false) optimal             1172       1706       0          0.00     0.0000 (0.0)
lseu     CPSAT()                    optimal             89089      142089     30333      0.36     1120.0000 (1120.0)
lseu     CPSAT(lpPropagator: false) optimal             709366     1217662    0          1.66     1120.0000 (1120.0)
mod008   CPSAT()                    optimal             14400      37293      11835      0.26     307.0000 (307.0)
mod008   CPSAT(lpPropagator: false) feasible/timeLimit  3468156    13645603   0          60.00    329.0000 (307.0)
p0201    CPSAT()                    optimal             137682     170763     7488       0.79     7615.0000 (7615.0)
p0201    CPSAT(lpPropagator: false) feasible/timeLimit  23931691   28690683   0          60.00    7675.0000 (7615.0)
proven optimal within the limit: 7 of 7 by default, 5 of 7 without the LP propagator
(cpsat: 161.017 s wall, peak memory so far 1162 MB)

## reducedCostScan, Metal vs CPU
acceptance for v1: Metal ≥ 1.5× faster on a 5,000 × 200,000 LP, or the threshold is raised
rows    columns    nonzeros   CPU ms    Metal ms  speedup  candidates agreeing with fp64
5000    200000     400000     0.550     1.373     0.40×    64 of 64
10000   1000000    2000000    2.577     2.071     1.24×    64 of 64
20000   3000000    6000000    9.138     5.986     1.53×    64 of 64
automatic thresholds in force: n ≥ 3000000 and nnz ≥ 6000000
(metal: 0.939 s wall, peak memory so far 1360 MB)

## Cancellation latency
acceptance for v1: p99 ≤ 50 ms across engines
engine                      solves  interrupted  p50 ms   p99 ms   max ms
Simplex(.primal)            40      31           0.56     3.13     3.13
Simplex(.dual)              40      33           0.82     2.86     2.86
InteriorPoint               40      8            0.40     3.46     3.46
BranchAndBound              40      34           0.85     1.68     1.68
CPSAT                       40      30           0.69     1.71     1.71
CPSAT(lpPropagator: false)  40      40           2.34     4.43     4.43
all engines: p99 3.64 ms, max 4.43 ms over 240 solves
(latency: 139.964 s wall, peak memory so far 1360 MB)
```

</details>

## Decisions where the specification left room, or contradicts itself

1. **`ZTronLPInteriorPoint` imports `ZTronLPSimplex`.** §3 says engines never depend on each
   other, but crossover-lite (§8.4) runs the simplex engine and `InteriorPointAnalysis.crossover`
   is a `SimplexAnalysis` (§11.3). That one import is unavoidable.
2. **Metal reaches the engines by dependency injection.** §3 has no engine importing the Metal
   target, yet §7.5 and §9.5 have the simplex and branch and bound use its kernels. The kernel
   protocols (`ReducedCostScanning`, `BatchedActivityEvaluating`, `CandidateKernelProvider`) live
   in `ZTronLPNumerics`, and the provider travels in `SolveContext.accelerator`. `Automatic`,
   `Portfolio` and `Conditioned` attach `MetalAccelerator.shared` themselves; a direct engine
   call opts in with `context.attachMetal()`. The same seam lets the tests inject a kernel that
   lies and watch it being disabled.
3. **One `@unchecked Sendable`, not the two §12.1 anticipates.** Rule C3 expects it on
   MetalContext's buffer wrapper and on `NodeState`. Neither needs it: the Metal kernels are
   actors, and `NodeState` is an immutable class of `Sendable` properties. The one occurrence
   is the wrapper around Accelerate's sparse QR factorization (`SparseQRFactorization`), whose
   handles are C structs of raw pointers; without it `SparseQRBasis` could not satisfy
   `BasisFactorization: Sendable` (§6.3). It carries its `// INVARIANT:` comment.
4. **Perturbation: the primal method perturbs bounds, the dual method costs.** §7.3 says "costs
   (primal) or bounds (dual)", and then "the other method cleans up". Cleaning up with the other
   method only works the classical way round — after a bound perturbation the basis stays dual
   feasible, so the dual method repairs it, and vice versa — so that is what is implemented.
5. **The dual regularization is relative to each pivot of M**, not one scalar δ·‖M‖. Near the
   solution the pivots of AΘAᵀ span twenty orders of magnitude; a scalar swamps the small ones
   and the primal residual stalls (netlib `beaconfd` and `israel` did not converge).
6. **Crossover-lite uses the duals as well as the primal point.** §8.4 describes a crash from
   the primal point followed by phase 1 and phase 2. On a degenerate problem that is not
   enough: netlib `degen2` took 278 iterations that way against a budget of 202 (20% of the
   1,011 a cold primal solve takes). Two additions, both on the simplex engine:
   - *The optimal face first.* The duals say which columns rest on a bound in every optimal
     solution; the crash holds them there, so phase 1 ends on a vertex of the optimal face
     instead of somewhere off it. The crash itself ranks logical and structural columns together
     and matches them to rows along augmenting paths, so it recovers the optimal basis from a
     near-vertex point.
   - *A dual push.* The basis of that vertex holds columns the duals pin to a bound (177 of 444
     on `degen2`), so its own duals are far from feasible and repairing them by primal pivots is
     one degenerate pivot after the other. The interior-point duals are feasible already; they
     are moved in a straight line towards the duals of the basis, and each time a nonbasic
     reduced cost reaches zero that column replaces a held one — at most one pivot per held
     column, every pivot counted as a crossover iteration. `degen2` now takes 127.

   This is still not full crossover (there is no primal push of superbasic columns; the crash and
   phase 1 stand in for it), which stays post-v1.
7. **Branch and bound presolves bounds only** (integer rounding, singleton rows to bounds) and
   keeps every row and column, so node LPs, bases, bound changes and the root analysis all live
   in the original column space.
8. **MILP "optimal" means optimal within the gap**, as the comment on `SolveStatus.optimal` says.
   `StopReason.gapReached` is what an LP solve reports when the dual method stops on a cutoff.
9. **An empty column with an improving cost** makes the model unbounded only if the rest of it
   is feasible, so the rest is still solved to tell `.unbounded` (with its ray) from
   `.infeasible`, rather than reported without solving (§5.3 rule 4).
10. **The `reducedCostScan` threshold is raised** from n ≥ 50,000 / nnz ≥ 500,000 to
    n ≥ 3,000,000 / nnz ≥ 6,000,000, as §14.3 prescribes when the kernel is not 1.5× faster than
    the CPU at the specified size. The measurement moves a good deal from run to run — the
    kernel's time depends on the state the GPU is in when the benchmark reaches it — so the
    threshold rests on eleven runs, not one: at 200,000 columns Metal was never 1.5× faster
    (0.35–1.23×); at 1,000,000 it was in two runs (1.08–1.89×); at 3,000,000 in nine
    (1.17–2.30×; the two below were both taken inside the full benchmark, after minutes of
    all-core load). An earlier state of this package had the threshold at 1,000,000, from the
    first two runs alone.
11. **Shader packaging.** Xcode compiles `Shaders/Kernels.metal` into `default.metallib`. The
    command-line build of Swift 6.4 also tries to, and fails outright when the Metal Toolchain
    component is not installed, so `Package.swift` processes the shader only when the manifest
    is evaluated by Xcode (or `ZTRONLP_METAL_PRECOMPILE=1`) and otherwise copies the source,
    which `MetalContext` compiles with `makeLibrary(source:)` at first use.
12. **Small additions to the specified API.** `SolverStrategy.engineName`;
    `SolveContext.accelerator`; `CPSAT(deterministic:)` (§10.3 refers to it, §11.2's initializer
    omits it); `NodeLPStrategy.probe` returns `.infinity` for a child proven infeasible;
    `CompileOptions.lowerSingletonConstraints`; `LPModel` chaining methods are `consuming`;
    `CPSATAnalysis.lpSolves`. One default differs from §11.2: `CPSAT(lpPropagator:)` is `true`
    (decision 15).
13. **Integer columns handed to an LP engine** are relaxed, with a warning.
14. **File formats.** MPS is written in free format by default (fixed format on request, lossy by
    nature). A range row has no portable spelling in LP format and is written as an equality
    against an `Rg…` column, as Gurobi and CPLEX do. The LP reader needs each section keyword on
    its own line. An LP file identifies columns by name: it reads back with its columns in order
    of first appearance, and the writer declares a column that no line would name by a zero
    term in the objective.

15. **The LP propagator is implemented, and on by default.** §10.4 leaves
    `CPSAT(lpPropagator:)` as a post-v1 hook and §11.2 defaults it to `false`. Without it the
    CP-SAT row of §14.3 is not met (see Known gaps), so it is implemented and the default is
    `true`; `CPSAT(lpPropagator: false)` is the subset of §10.2 on its own. With the
    propagator every other worker, starting with the first, solves the linear relaxation over
    its current domains — dual simplex, warm-started from the previous basis — each time
    propagation reaches a fixed point. An infeasible relaxation, or one the incumbent rules
    out, is a conflict; reduced costs tighten bounds; an integral optimum is taken as a
    solution; a fractional one names the variable to branch on. None of this rests on
    floating point: the engine's duals (or its Farkas ray) are rounded to integer
    multipliers, the combination of the model's rows they describe is formed in exact Int64
    arithmetic, and conflicts, bound changes and their lazy explanations are read off that
    row. A non-negative integer combination of valid rows is valid whatever the multipliers
    are, so a wrong dual can only prove nothing. Three things keep the default from costing
    anything where the relaxation has nothing to say: rows that are clauses stay out of it,
    so a model made of clauses is searched exactly as before; every look at it is bounded in
    simplex iterations; and a worker whose relaxation keeps proving nothing looks at it less
    and less often. The other half of the portfolio stays pure CDCL.

16. **An unlimited simplex run ends with a second look at tighter tolerances.** "Optimal"
    in v0.1 means that no bound and no reduced-cost sign is violated by more than 1e-7. On an
    ill-conditioned problem several neighbouring bases satisfy that, and their vertices can
    lie far apart: on the 8 × 8 Hilbert matrix as an equality system the basis with seven of
    the eight columns satisfies every row to 2e-10, at distance 1 from the only solution, and
    every engine of the first v0.1 build returned such a point. So when the recomputed
    optimal vertex still shows a violation that stands clear of rounding — above 1e-10, and
    above 1e4 units of roundoff on the terms it is computed from, which is what keeps the
    pass from chasing noise on badly scaled problems — the method goes on at that tolerance,
    with pivots down to the same relative size, for at most min(500, max(50, 2·m)) pivots
    (`SimplexEngine.refine`). The pass can only replace an optimal answer by a better one:
    anything but an optimal ending returns the engine to the basis it started from. If the
    fresh factorization the pass starts with refuses that basis and puts other columns in
    its place (sparse QR and dense LU both do, on badly scaled data solved without scaling),
    the replacement is not looked at: the answer stays the one the method reached on updated
    factors, provided it is an optimal point when measured without a factorization
    (`SimplexEngine.answerCheck`), and carries a warning; if it is not, the status is
    `.numericalFailure`. The same is done when the factorization accepts the basis but the
    vertex recomputed on it is not optimal at the run's own tolerances and the pass cannot
    repair it: "optimal" was true of the method's iterates, not of that vertex. It runs
    only when the run has no cutoff and no iteration budget, so branch-and-bound nodes,
    probes and CP-SAT's looks at its relaxation are not touched. On the netlib set and on
    several hundred constructed instances, badly scaled ones included, it changes nothing —
    not a pivot, not a warning; on Hilbert problems up to order 8 every LP
    strategy now returns the solution to about 1e-6, which is what a dense solve in double
    precision gives. Beyond that order the residual that separates the neighbouring bases is
    below 1e-10 and cannot be told from rounding, so the engine stays where it is; the
    answer is then optimal within the tolerances and carries a warning. The warning comes
    from a condition estimate of the optimal basis — `dgecon` on the dense factors, Hager's
    estimate through `ftran` and `btran` otherwise. A stop signal that lands inside the pass
    restores the answer from a copy and returns without factoring anything.
17. **The interior point hands a stall to the simplex.** The normal equations square the
    condition number, so on such a problem the residuals stop falling around 1e-6 while
    the complementarity goes to zero. v0.1's test for "not converging" read that as
    infeasible-or-unbounded, which was wrong. A run whose complementarity is closed and
    whose residuals are stuck below 1e-4 is now "stalled": with `crossover: .lite` the
    simplex finishes from the last iterate and its verdict is the answer; with
    `crossover: .none` the result is a numerical failure that says so. Two rules were added
    after the verification of v0.2. (a) The worker's "infeasible or unbounded" is also only
    "not converging" (absolute tests on μ, on the residual and on the size of the iterates),
    so with `crossover: .lite` the simplex decides that case too, from the last iterate; with
    `crossover: .none` the result is a numerical failure that says the iterations did not
    converge. The size test (1e12) fires on the starting point itself when a right-hand
    side, a cost or a finite bound has that size; the 1e-4 boundary now only chooses
    between the words "stalled" and "did not converge". Both tests keep their values: past
    them the iteration has exits (iteration limit, a direction that is not a number) that
    do not reach the simplex. (b) "Converged" means
    residuals that are small relative to the largest right-hand side, which an infeasible
    model can meet (x + y = 1e8 with x + y = 1e8 + 1, at a point that misses both rows by
    0.5). So when crossover-lite does not end optimal, the interior point is returned in its
    place only if it satisfies the problem as given
    (`InteriorPoint.unexplainedViolation(at:of:)`: 1e-7 absolute plus the rounding of each
    row's evaluation); an `.infeasible` from the simplex, which is certified, always stands.
    Without crossover no engine follows the iterations, and their convergence test is
    relative to the shifted standard form: in a box of ±1e11 a duality gap of 190 passed it
    (finding B3-02). So with `crossover: .none` the iterate is measured on the problem as
    given before it is called optimal (`InteriorPoint.answerRejection`): rows and bounds to
    1e-7, and the bound its duals prove within 1e-8 × (1 + |objective|) of its objective.
    The worker asks at every iterate that passes its own test and goes on while the answer
    is no, at most ten times; after that the result is a numerical failure that says what
    failed. From bounds of about 1e8 the proof is out of reach of double precision (a reduced
    cost of 1e-15 times the bound), and that failure is the honest answer.
18. **Small pivots as a last resort, and tolerances kept in proportion.** A ratio test that
    finds no entry above the pivot tolerance used to conclude at once: the dual method that
    the row proves infeasibility, the primal method that the step is blocked or unbounded,
    and phase 1 that the infeasibility has no direction of descent. Each of those is only
    true if it is true of the entries that were set aside as too small, so they now get a
    second look, down to a thousandth of the tolerance; a pivot taken there is followed by a
    refactorization, must agree in its own digits when computed by row and by column, and
    counts against a limit of m + 50 per run. Separately, a caller who lowers the
    feasibility tolerances and nothing else gets the pivot tolerance and the Harris slack
    lowered in the proportion the defaults have (`Tolerances.consistent`): with a pivot
    tolerance above the feasibility tolerance the method keeps breaking the feasibility it
    has just restored, which on the Hilbert problem ended in a false "infeasible".

## Known gaps against the specification

- **The CP-SAT row of §14.3 is met only with the LP propagator, and so the default of
  `CPSAT(lpPropagator:)` is not the specification's.** §14.3 gives every pure-integer
  instance of the MIPLIB 3 set 60 s under CP-SAT. There are seven. The subset of §10.2 on its
  own, `CPSAT(lpPropagator: false)`, proves five optimal (`p0033`, `stein27`, `stein45`,
  `enigma`, `lseu`); on `mod008` — which §14.2 lists for CP-SAT — and on `p0201` — which it
  lists for branch and bound only — it finds solutions but neither reaches nor proves the
  optimum inside the limit (across the runs made, `mod008` ended on 316 to 330 against 307,
  `p0201` on 7675 to 7725 against 7615). `mod008` is six covering rows over 319 binaries
  whose costs lie between 56 and 87, so a solution takes four or five columns; proving that
  none costs 306 or less needs a bound on what a budget can cover across the rows, and bounds
  propagation row by row with clause learning does not produce one — it enumerates subsets.
  This is the weakness the risk table of §15 anticipates ("weak on hard combinatorial
  instances"). The LP propagator supplies that bound, and with it, which is the default, all
  seven are proven optimal inside the limit: `mod008` in 0.26 s, `p0201` in 0.79 s, the
  slowest, `stein45`, in 19 s (decision 15, and the benchmark table). The corpus tests cover
  both settings: the default has to close all seven, and the subset of §10.2 records the
  missing proof on `mod008` as a known issue.
- **The LP propagator does not open CP-SAT to continuous columns.** §10 mentions the hook as
  what would let CP-SAT take a MILP with continuous columns. That part is not implemented:
  such a model is rejected with `SolverError.unsupported` with or without the flag, and
  belongs to branch and bound.

## Not verified

- **Swift 6.0.** The package was built and tested with Swift 6.4 only. `Package.swift` enables the
  `SuppressedAssociatedTypes` experimental feature for older compilers, which
  `associatedtype Worker: ~Copyable` (§9.1) needs there; that path has not been compiled.
- **Devices.** Everything ran on an Apple M3 Mac. The iOS and Mac Catalyst builds are verified
  (`xcodebuild`, targets `arm64-apple-ios15.0` and `ios15.0-macabi` for arm64 and x86_64);
  nothing was executed on an iPhone, a simulator or an Intel Mac, and the manual check of rule
  L8 on an iPhone 13 was not done (an automated stand-in runs on the Mac). The benchmark
  acceptance of §14.3 is stated for an M1, which was not available either.
- **Precompiled Metal library.** This Mac has no Metal Toolchain component, so only the
  `makeLibrary(source:)` path was exercised.
- **HiGHS read-back of an LP export** (§14.2, a manual check) was not done.

## Post-v1

As listed in §15: a sparse LU with Forrest–Tomlin updates, Gomory mixed-integer cuts,
feasibility pump and RINS, dense-column handling and a homogeneous self-dual embedding in the
interior point, full crossover, continuous columns, automatic bounding, global constraints
and core-based search in CP-SAT, duplicate-row and dominated-column presolve, a Linux build
of the core.

## Baseline for v0.2

Output of `swift run -c release ZTronLPBenchmarks` (full run, development machine).

```text
# ZTronLPOptimizer benchmarks (specification §14.3)
machine: arm64, 8 cores, 24 GB; build: release

## Netlib set
acceptance for v1: primal ≤ 2 s, dual ≤ 2 s, IPM + crossover-lite ≤ 3 s in total on M1
instance  primal it  s        dual it  s        IPM it  xover it  s        max rel. error
afiro     16         0.000    14       0.000    10      1         0.000    6.1e-12
sc50a     49         0.000    49       0.000    9       0         0.000    6.7e-12
sc50b     49         0.000    49       0.000    8       0         0.000    2.0e-16
sc105     99         0.001    99       0.001    10      6         0.001    5.6e-12
kb2       58         0.001    57       0.001    12      0         0.001    3.5e-12
adlittle  109        0.001    68       0.001    12      6         0.001    1.1e-11
blend     89         0.001    89       0.001    13      4         0.001    5.6e-12
share2b   107        0.002    110      0.002    16      14        0.002    3.4e-12
stocfor1  88         0.001    107      0.002    12      10        0.001    1.1e-11
scagr7    164        0.002    154      0.002    14      0         0.001    1.3e-11
beaconfd  98         0.002    95       0.002    12      4         0.003    6.0e-12
israel    123        0.003    108      0.003    17      3         0.005    3.4e-12
degen2    1011       0.097    539      0.073    13      127       0.022    7.9e-16
total seconds: primal 0.113, dual 0.089, IPM + crossover-lite 0.039
(netlib: 0.272 s wall, peak memory so far 24 MB)

## Random transport LP, 2,000 × 20,000
acceptance for v1: DenseLUBasis and SparseQRBasis both ≤ 10 s on M1; the faster becomes the automatic choice at that size
rows 2000, columns 20000, nonzeros 40000
basis         method   status      iterations  refactors  seconds   objective
DenseLUBasis  dual     optimal     1000        11         1.773     162355.0000
DenseLUBasis  primal   optimal     1942        21         3.115     162355.0000
SparseQRBasis dual     optimal     1000        21         0.627     162355.0000
SparseQRBasis primal   optimal     1942        40         1.022     162355.0000
(interior point)       optimal     12          -          0.133     162355.0000
(transport: 6.674 s wall, peak memory so far 129 MB)

## Random transport LP, large, 10,000 × 100,000
acceptance for v0.2: SparseLUBasis ≥ 3× faster than SparseQRBasis (specification §11.1; no SparseLUBasis row yet, baseline only)
10000 x 100000, nonzeros 200000
basis         method   status      iterations  refactors  seconds   objective
(interior point)       optimal     13          -          7.985     826409.0000
SparseQRBasis dual     optimal     5000        101        15.528    826409.0000
SparseQRBasis dual: optimal within the 180 s limit
(transport-large: 23.527 s wall, peak memory so far 496 MB)

## MIPLIB 3 set, branch and bound, primal vs dual node strategy
acceptance for v1: both solve every instance in ≤ 60 s on M1; the table reports the ratio
instance primal: status  nodes   LP it    s       dual: status  nodes   LP it    s       it ratio objective (reference)
p0033    optimal         1017    3359     0.01    optimal       840     2038     0.01    1.65     3089.0000 (3089.0)
stein27  optimal         4173    24691    0.21    optimal       4323    16661    0.18    1.48     18.0000 (18.0)
stein45  optimal         57793   581672   18.21   optimal       51918   333290   13.57   1.75     30.0000 (30.0)
enigma   optimal         5042    146327   0.15    optimal       4945    146388   0.15    1.00     0.0000 (0.0)
lseu     optimal         31006   120972   0.39    optimal       26070   59903    0.31    2.02     1120.0000 (1120.0)
mod008   optimal         5077    27058    0.11    optimal       6833    20029    0.13    1.35     307.0000 (307.0)
flugpl   optimal         2822    2368     0.02    optimal       3106    2310     0.03    1.03     1201500.0000 (1201500.0)
egout    optimal         5574    29203    0.38    optimal       5719    10520    0.33    2.78     568.1007 (568.1007)
misc03   optimal         767     43883    0.21    optimal       643     34251    0.18    1.28     3360.0000 (3360.0)
p0201    optimal         542     31791    0.25    optimal       512     21066    0.23    1.51     7615.0000 (7615.0)
(mip: 35.088 s wall, peak memory so far 1096 MB)

## MIPLIB 3 set, CP-SAT
acceptance for v1: every pure-integer instance ≤ 60 s on M1
instance configuration              status              conflicts  decisions  LP solves  s        objective (reference)
p0033    CPSAT()                    optimal             1497       2009       398        0.00     3089.0000 (3089.0)
p0033    CPSAT(lpPropagator: false) optimal             2709       3299       0          0.00     3089.0000 (3089.0)
stein27  CPSAT()                    optimal             91170      96695      2959       0.09     18.0000 (18.0)
stein27  CPSAT(lpPropagator: false) optimal             89868      95341      0          0.08     18.0000 (18.0)
stein45  CPSAT()                    optimal             10245844   10871015   9582       16.56    30.0000 (30.0)
stein45  CPSAT(lpPropagator: false) optimal             10980856   11643889   0          17.94    30.0000 (30.0)
enigma   CPSAT()                    optimal             955        1291       188        0.00     0.0000 (0.0)
enigma   CPSAT(lpPropagator: false) optimal             1253       1810       0          0.00     0.0000 (0.0)
lseu     CPSAT()                    optimal             71137      117799     23806      0.27     1120.0000 (1120.0)
lseu     CPSAT(lpPropagator: false) optimal             685568     1153298    0          1.52     1120.0000 (1120.0)
mod008   CPSAT()                    optimal             14537      35044      13951      0.30     307.0000 (307.0)
mod008   CPSAT(lpPropagator: false) feasible/timeLimit  3317333    17442213   0          60.00    323.0000 (307.0)
p0201    CPSAT()                    optimal             131046     161848     7647       0.73     7615.0000 (7615.0)
p0201    CPSAT(lpPropagator: false) feasible/timeLimit  25243100   30042542   0          60.00    7675.0000 (7615.0)
proven optimal within the limit: 7 of 7 by default, 5 of 7 without the LP propagator
(cpsat: 157.516 s wall, peak memory so far 1096 MB)

## reducedCostScan, Metal vs CPU
acceptance for v1: Metal ≥ 1.5× faster on a 5,000 × 200,000 LP, or the threshold is raised
rows    columns    nonzeros   CPU ms    Metal ms  speedup  candidates agreeing with fp64
5000    200000     400000     0.482     0.884     0.55×    64 of 64
10000   1000000    2000000    2.663     1.518     1.75×    64 of 64
20000   3000000    6000000    8.408     5.212     1.61×    64 of 64
automatic thresholds in force: n ≥ 3000000 and nnz ≥ 6000000
(metal: 0.886 s wall, peak memory so far 1299 MB)

## Cancellation latency
acceptance for v1: p99 ≤ 50 ms across engines
engine                      solves  measured  interrupted  p50 ms   p99 ms   max ms
Simplex(.primal)            40      37        33           0.49     5.31     5.31
Simplex(.dual)              40      38        37           0.63     1.91     1.91
InteriorPoint               40      29        10           1.61     7.85     7.85
BranchAndBound              40      34        34           0.98     2.09     2.09
CPSAT                       40      40        39           0.67     1.52     1.52
CPSAT(lpPropagator: false)  40      40        40           2.09     3.48     3.48
all engines: p99 6.07 ms, max 7.85 ms over 218 measured of 240 solves
(latency: 138.195 s wall, peak memory so far 1299 MB)
```

## Tolerance sensitivity of the stability class (§13.14, DEF-14)

The stability class of the full panel (8 instances, `dual`, `bbdual`, `auto`, 30 s each),
run with the feasibility tolerances (`primalFeasibility`, `dualFeasibility`, `harris`) at 0.1
and at 10 times their defaults. In the run below `bbdual` got them for its node LPs only: the
search's own feasibility test (the incumbent check and the rounding check) stayed at the default
1e-7, although its records say `toleranceScaleApplied: true` (the review's finding F1). Since
the repair of F1 the search reads the engine's tolerances. The run was not repeated, except for
the `neos-3421095-cinca` `bbdual` row at 10, which ends the same way (`tol-10-f1`).

```bash
python3 -I Scripts/miplib/run-panel.py full --only-class stability --tolerance-scale 0.1 --label tol-0.1
python3 -I Scripts/miplib/run-panel.py full --only-class stability --tolerance-scale 10 --label tol-10
python3 -I Scripts/miplib/compare.py --same-answers tol-0.1 tol-10
```

Two answers differ when their statuses differ, when one has an objective and the other none,
or when the objectives differ by more than 1e-6·max(1, |a|, |b|) (absolute below 1, and
relative to the larger of the two above it). A status is compared up to its first `(`, so a
stop reason (`feasible(stoppedBy: …)`) or a failure's message is not compared, and two `error`
records count as the same whatever their errors. G6 and G12 want the list below empty. `auto` takes no tolerances: its two runs are the same configuration, and a
difference there is run-to-run variation (a 30-second limit reached at a different point),
not sensitivity.

Run on 2026-12-09 (tree of DEF-14.7, release runner, 5.5 and 5.2 minutes):
`compare.py --same-answers tol-0.1 tol-10` exits 1, **6 of 24 answers differ**, all six in the
strategies the scale reaches; `auto` gives the same answer at both scales on all 8 instances.
`optimal` from `dual` is the relaxation's (these models have integer columns) and counts as a
bound. Records: `.corpora/miplib2017/panel/tol-0.1.jsonl`, `tol-10.jsonl`; the comparison is kept in
`verification/implementation/handoff/redgreen-def14/def14.7-same-answers.txt`.

| Instance | Strategy | At 0.1 | At 10 | Kind |
|---|---|---|---|---|
| `control20-5-10-5` | dual | `optimal`, −3.26605e16 in 10.3 s; ✗ because the point returned as optimal misses rows by 0.196 (the verdict allows 1e-5). As a relaxation value it contradicts nothing (the minimum is 4.06206e14) | `noSolution` at the limit, its point missing rows by 2.1e8 | differs with the scale; whatever the cause, an optimal claim on a point that misses its rows is a finding for the engine |
| `neos-3421095-cinca` | dual | `optimal`, 36590350 (the relaxation; ✓ as a bound) in 0.4 s | `noSolution` at the limit, bound 2.27e7, its point missing rows by 96848 | differs with the scale (cause not shown) |
| `neos-3421095-cinca` | bbdual | `noSolution` at the limit, bound 3.65904e7 | `numericalFailure` at the root in 0.3 s ("a node LP solution is integral … but its integral point violates the problem as given") | differs with the scale; not F1: with F1 repaired, at 10 it ends the same way at the root in 0.21 s (the rounded root point misses its rows by more than 1e-6) |
| `supportcase35` | dual | `feasible` at the limit, −73812.9 | `optimal`, −76800 in 20.8 s | another pivot path, longer than 30 s at 0.1 |
| `ab67-40-100` | dual | `noSolution` at the limit | `optimal`, −1.15527e10 in 19.8 s | another pivot path, longer than 30 s at 0.1 |
| `ab67-40-100` | bbdual | `noSolution` at the limit | `feasible` at the limit, −1.21695e9, bound −1.15525e10 | the root LP unfinished at 0.1 (0 nodes); at 10, 4 nodes |

The last three rows claim nothing false. At 0.1 the dual simplex does not run the same pivots
more slowly: it takes a different and longer path. `supportcase35` had done 11,300 iterations
when the limit came, at 377 a second, against 5,829 in all to the optimum at 10, at 280 a
second; `ab67-40-100` had done 3,301 against 2,330. In `bbdual` on `ab67-40-100` the root LP
had not finished at 0.1.

The Kind column says what the records show, not what caused it. Without a run at the default
tolerances no row is shown to come from the scale: that run, on this tree, is not measured, and
it would say which of the six also differ from the default answer. The `control20-5-10-5` row is
a finding for the engine whatever its cause; the `neos-3421095-cinca` `bbdual` row does not come
from F1, since it is the same after F1's repair. None of the three first rows has a test yet.


## Cuts on the panel

Row CUT-18.5, run on 2026-12-18 (release runner, 2 threads, 4096 MB, 30 s limits, one run after
the other, 18 minutes each): `ZTRONLP_CUTS=off ... full --label cuts-off`, then
`ZTRONLP_CUTS=on ... full --label cuts-on`; the table is `compare.py cuts-off cuts-on`. A is
without cuts, B with `cuts: .default`. **Read the `dual` rows as noise:** `Simplex(.dual)` has no
cuts, so its ratios (and the `✗` of `control20-5-10-5`, an answer that differs between two runs of
an LP engine) measure the machine and the run, not the cuts. The rows of `bbdual` and `auto` are
the ones the cuts touch: with cuts, `app3` (both) ends `numericalFailure` (the failure of §13.17 item 48,
an integral node point that misses a row), `control20-5-10-5` (both) ends `numericalFailure` in
its root LP, before the loop runs (so not the cuts; the same instance stopped at the limit without
them; `auto` without cuts fails there too), `a2c1s1` (`bbdual` and `auto`) and
`ab71-20-100` (`auto`) lose the incumbent they had, `ab67-40-100` (`auto`) gains one, `gt2` (`auto`)
is proved in 0.48 s instead of stopping at 30 s, and nodes per second fall on most rows. Same
direction as the benchmark `mip-cuts` of CUT-18.3, whose verdict is `.none`.

| Instance | Strategy | Status A | Status B | Seconds A | Seconds B | B/A | it/s A | it/s B | nodes/s A | nodes/s B |
|---|---|---|---|---|---|---|---|---|---|---|
| `10teams` | dual | optimal | optimal | 1.02 | 1.65 | 1.62 | 5403 | 3342 |  |  |
| `10teams` | bbdual | noSolution | noSolution | 30.00 | 30.00 | 1.00 |  |  | 2.5 | 3.6 |
| `10teams` | auto | noSolution | noSolution | 30.01 | 30.00 | 1.00 |  |  | 7.4 | 7.3 |
| `22433` | dual | optimal | optimal | 0.01 | 0.01 | 1.38 | 23368 | 17108 |  |  |
| `22433` | bbdual | optimal | optimal | 0.32 | 0.50 | 1.55 |  |  | 65 | 42 |
| `22433` | auto | optimal | optimal | 0.26 | 0.45 | 1.70 |  |  | 54 | 38 |
| `23588` | dual | optimal | optimal | 0.00 | 0.01 | 1.24 | 28305 | 23311 |  |  |
| `23588` | bbdual | optimal | optimal | 0.61 | 0.79 | 1.29 |  |  | 1688 | 1038 |
| `23588` | auto | optimal | optimal | 0.80 | 1.00 | 1.25 |  |  | 1082 | 900 |
| `30_70_45_05_100` | dual | noSolution | noSolution | 30.01 | 30.01 | 1.00 | 150 | 144 |  |  |
| `30_70_45_05_100` | bbdual | noSolution | noSolution | 30.01 | 30.01 | 1.00 |  |  | 0.0 | 0.0 |
| `30_70_45_05_100` | auto | noSolution | noSolution | 30.01 | 30.00 | 1.00 |  |  | 0.0 | 0.0 |
| `30n20b8` | dual | optimal | optimal | 0.47 | 0.58 | 1.23 | 2472 | 2011 |  |  |
| `30n20b8` | bbdual | noSolution | noSolution | 30.00 | 30.05 | 1.00 |  |  | 3.1 | 0.0 |
| `30n20b8` | auto | noSolution | noSolution | 30.32 | 30.01 | 0.99 |  |  | 4.6 | 0.6 |
| `50v-10` | dual | optimal | optimal | 0.03 | 0.06 | 2.14 | 10241 | 4839 |  |  |
| `50v-10` | bbdual | feasible | feasible | 30.04 | 30.01 | 1.00 |  |  | 397 | 68 |
| `50v-10` | auto | feasible | feasible | 30.04 | 30.07 | 1.00 |  |  | 486 | 156 |
| `a1c1s1` | dual | optimal | optimal | 2.35 | 2.36 | 1.01 | 753 | 749 |  |  |
| `a1c1s1` | bbdual | noSolution | noSolution | 30.01 | 30.26 | 1.01 |  |  | 11 | 0.0 |
| `a1c1s1` | auto | noSolution | noSolution | 30.00 | 30.20 | 1.01 |  |  | 2.3 | 0.0 |
| `a2c1s1` | dual | optimal | optimal | 3.43 | 6.04 | 1.76 | 485 | 275 |  |  |
| `a2c1s1` | bbdual | feasible | noSolution | 30.03 | 30.30 | 1.01 |  |  | 2.3 | 0.0 |
| `a2c1s1` | auto | feasible | noSolution | 30.00 | 30.34 | 1.01 |  |  | 2.3 | 0.0 |
| `ab67-40-100` | dual | noSolution | noSolution | 30.59 | 30.02 | 0.98 | 71 | 77 |  |  |
| `ab67-40-100` | bbdual | noSolution | noSolution | 30.09 | 30.00 | 1.00 |  |  | 0.0 | 0.0 |
| `ab67-40-100` | auto | noSolution | feasible | 30.02 | 30.12 | 1.00 |  |  | 0.0 | 0.0 |
| `ab71-20-100` | dual | optimal | optimal | 6.38 | 10.10 | 1.58 | 271 | 171 |  |  |
| `ab71-20-100` | bbdual | feasible | feasible | 30.00 | 30.01 | 1.00 |  |  | 0.4 | 0.0 |
| `ab71-20-100` | auto | feasible | noSolution | 30.00 | 30.03 | 1.00 |  |  | 0.3 | 0.0 |
| `academictimetablesmall` | dual | noSolution | noSolution | 30.02 | 30.01 | 1.00 | 102 | 96 |  |  |
| `academictimetablesmall` | bbdual | noSolution | noSolution | 30.02 | 30.03 | 1.00 |  |  | 0.0 | 0.0 |
| `academictimetablesmall` | auto | noSolution | noSolution | 30.01 | 30.09 | 1.00 |  |  | 0.0 | 0.0 |
| `acc-tight2` | dual | noSolution | noSolution | 30.01 | 30.00 | 1.00 | 313 | 369 |  |  |
| `acc-tight2` | bbdual | noSolution | noSolution | 30.08 | 30.00 | 1.00 |  |  | 0.0 | 0.0 |
| `acc-tight2` | auto | noSolution | noSolution | 30.01 | 30.01 | 1.00 |  |  | 0.1 | 0.4 |
| `aflow30a` | dual | optimal | optimal | 0.06 | 0.13 | 2.08 | 6987 | 3358 |  |  |
| `aflow30a` | bbdual | noSolution | noSolution | 30.02 | 30.00 | 1.00 |  |  | 54 | 64 |
| `aflow30a` | auto | noSolution | noSolution | 30.01 | 30.00 | 1.00 |  |  | 102 | 16 |
| `aflow40b` | dual | optimal | optimal | 3.28 | 3.63 | 1.11 | 423 | 382 |  |  |
| `aflow40b` | bbdual | noSolution | noSolution | 30.02 | 30.10 | 1.00 |  |  | 0.5 | 0.3 |
| `aflow40b` | auto | noSolution | noSolution | 30.00 | 30.01 | 1.00 |  |  | 0.6 | 0.4 |
| `air03` | dual | optimal | optimal | 0.09 | 0.10 | 1.20 | 4097 | 3414 |  |  |
| `air03` | bbdual | optimal | optimal | 0.39 | 0.68 | 1.75 |  |  | 5.1 | 2.9 |
| `air03` | auto | optimal | optimal | 0.39 | 0.58 | 1.48 |  |  | 5.1 | 3.4 |
| `air04` | dual | optimal | optimal | 3.72 | 5.10 | 1.37 | 1105 | 806 |  |  |
| `air04` | bbdual | noSolution | noSolution | 30.00 | 30.00 | 1.00 |  |  | 1.2 | 1.2 |
| `air04` | auto | noSolution | noSolution | 30.00 | 30.00 | 1.00 |  |  | 0.3 | 0.1 |
| `air05` | dual | optimal | optimal | 0.65 | 1.33 | 2.04 | 2480 | 1217 |  |  |
| `air05` | bbdual | feasible | feasible | 30.00 | 30.01 | 1.00 |  |  | 5.2 | 3.1 |
| `air05` | auto | feasible | feasible | 30.00 | 30.00 | 1.00 |  |  | 4.6 | 1.7 |
| `allcolor10` | dual | noSolution | noSolution | 30.02 | 30.05 | 1.00 | 72 | 33 |  |  |
| `allcolor10` | bbdual | noSolution | noSolution | 30.03 | 30.04 | 1.00 |  |  | 0.0 | 0.0 |
| `allcolor10` | auto | noSolution | noSolution | 30.11 | 30.05 | 1.00 |  |  | 0.0 | 0.0 |
| `app1-2` | dual | noSolution | noSolution | 30.02 | 30.03 | 1.00 | 43 | 41 |  |  |
| `app1-2` | bbdual | noSolution | noSolution | 30.02 | 30.24 | 1.01 |  |  | 0.0 | 0.0 |
| `app1-2` | auto | noSolution | noSolution | 30.02 | 30.02 | 1.00 |  |  | 0.0 | 0.0 |
| `app2-2` | dual | optimal | optimal | 0.00 | 0.00 | 1.20 | 1890 | 1640 |  |  |
| `app2-2` | bbdual | optimal | optimal | 0.36 | 0.42 | 1.17 |  |  | 916 | 893 |
| `app2-2` | auto | optimal | optimal | 1.32 | 1.74 | 1.31 |  |  | 1370 | 1031 |
| `app3` | dual | optimal | optimal | 0.06 | 0.06 | 1.06 | 10733 | 10159 |  |  |
| `app3` | bbdual | optimal | numericalFailure | 7.10 | 6.55 | 0.92 |  |  | 53 | 6.6 |
| `app3` | auto | optimal | numericalFailure | 10.27 | 6.88 | 0.67 |  |  | 30 | 4.9 |
| `bley_xs1` | dual | noSolution | noSolution | 30.00 | 30.00 | 1.00 | 589 | 806 |  |  |
| `bley_xs1` | bbdual | noSolution | noSolution | 30.27 | 30.00 | 0.99 |  |  | 0.0 | 0.0 |
| `bley_xs1` | auto | noSolution | noSolution | 30.04 | 30.01 | 1.00 |  |  | 0.0 | 0.0 |
| `control20-5-10-5` | dual | noSolution | optimal | 30.00 | 14.42 | 0.48 | 192 | 563 |  |  |
| `control20-5-10-5` | bbdual | noSolution | numericalFailure | 30.02 | 10.77 | 0.36 |  |  | 0.0 | 0.0 |
| `control20-5-10-5` | auto | numericalFailure | numericalFailure | 21.12 | 10.82 | 0.51 |  |  | 0.0 | 0.0 |
| `dsbmip` | dual | optimal | optimal | 24.05 | 7.61 | 0.32 | 120 | 381 |  |  |
| `dsbmip` | bbdual | noSolution | noSolution | 30.02 | 30.03 | 1.00 |  |  | 0.3 | 0.5 |
| `dsbmip` | auto | noSolution | noSolution | 30.00 | 30.05 | 1.00 |  |  | 0.6 | 0.3 |
| `gt2` | dual | optimal | optimal | 0.00 | 0.00 | 1.48 | 76483 | 54014 |  |  |
| `gt2` | bbdual | optimal | optimal | 0.07 | 0.13 | 1.75 |  |  | 27064 | 2404 |
| `gt2` | auto | feasible | optimal | 30.36 | 0.48 | 0.02 |  |  | 29245 | 9761 |
| `neos-1396125` | dual | optimal | optimal | 1.97 | 6.48 | 3.29 | 509 | 155 |  |  |
| `neos-1396125` | bbdual | noSolution | noSolution | 30.00 | 30.01 | 1.00 |  |  | 0.4 | 0.0 |
| `neos-1396125` | auto | noSolution | noSolution | 30.01 | 30.60 | 1.02 |  |  | 0.2 | 0.0 |
| `neos-3083784-nive` | dual | optimal | optimal | 0.72 | 0.93 | 1.28 | 467 | 373 |  |  |
| `neos-3083784-nive` | bbdual | noSolution | noSolution | 30.02 | 30.01 | 1.00 |  |  | 1.1 | 2.3 |
| `neos-3083784-nive` | auto | noSolution | noSolution | 30.00 | 30.00 | 1.00 |  |  | 3.4 | 1.9 |
| `neos-3135526-osun` | dual | numericalFailure | numericalFailure | 12.68 | 8.60 | 0.68 | 132 | 195 |  |  |
| `neos-3135526-osun` | bbdual | noSolution | noSolution | 30.02 | 30.03 | 1.00 |  |  | 3.6 | 4.2 |
| `neos-3135526-osun` | auto | noSolution | noSolution | 30.00 | 30.00 | 1.00 |  |  | 6.3 | 5.3 |
| `neos-3421095-cinca` | dual | noSolution | noSolution | 30.02 | 30.07 | 1.00 | 336 | 814 |  |  |
| `neos-3421095-cinca` | bbdual | noSolution | noSolution | 30.02 | 30.00 | 1.00 |  |  | 2.0 | 1.4 |
| `neos-3421095-cinca` | auto | noSolution | noSolution | 30.07 | 30.01 | 1.00 |  |  | 0.6 | 1.3 |
| `neos-585467` | dual | optimal | optimal | 0.80 | 0.95 | 1.18 | 1256 | 1065 |  |  |
| `neos-585467` | bbdual | noSolution | noSolution | 30.00 | 30.02 | 1.00 |  |  | 1.4 | 1.4 |
| `neos-585467` | auto | noSolution | noSolution | 30.01 | 30.00 | 1.00 |  |  | 1.4 | 1.5 |
| `queens-30` | dual | optimal | optimal | 3.43 | 3.66 | 1.07 | 1482 | 1388 |  |  |
| `queens-30` | bbdual | feasible | feasible | 30.01 | 30.02 | 1.00 |  |  | 2.5 | 1.7 |
| `queens-30` | auto | feasible | feasible | 30.01 | 30.00 | 1.00 |  |  | 3.2 | 2.2 |
| `supportcase30` | dual | optimal | optimal | 12.33 | 13.10 | 1.06 | 1361 | 1281 |  |  |
| `supportcase30` | bbdual | noSolution | noSolution | 30.00 | 30.01 | 1.00 |  |  | 0.0 | 0.0 |
| `supportcase30` | auto | noSolution | noSolution | 30.01 | 30.01 | 1.00 |  |  | 1.0 | 1.2 |
| `supportcase35` | dual | optimal | optimal | 23.24 | 26.73 | 1.15 | 251 | 219 |  |  |
| `supportcase35` | bbdual | noSolution | noSolution | 30.00 | 30.00 | 1.00 |  |  | 0.0 | 0.1 |
| `supportcase35` | auto | noSolution | noSolution | 30.01 | 30.01 | 1.00 |  |  | 0.0 | 0.0 |
| `trento1` | dual | noSolution | noSolution | 30.00 | 30.00 | 1.00 | 593 | 557 |  |  |
| `trento1` | bbdual | noSolution | noSolution | 30.01 | 30.00 | 1.00 |  |  | 0.0 | 0.0 |
| `trento1` | auto | noSolution | noSolution | 30.00 | 30.00 | 1.00 |  |  | 0.0 | 0.0 |

### Regressions (7)

- 10teams dual: 1.62× slower (1.02 s to 1.65 s)
- a2c1s1 dual: 1.76× slower (3.43 s to 6.04 s)
- ab71-20-100 dual: 1.58× slower (6.38 s to 10.10 s)
- app3 bbdual: solved in A, not in B (numericalFailure)
- app3 auto: solved in A, not in B (numericalFailure)
- control20-5-10-5 dual: ✗ in B (-3.26605e+16 ✗ point 14.4s)
- neos-1396125 dual: 3.29× slower (1.97 s to 6.48 s)

## Gates of v0.2

### CUT-22.5: mixed-integer rounding cuts on the quick panel

Row CUT-22.5 of SPECIFICATION-v0.2.md was run on 2026-12-19 with two commands, `ZTRONLP_CUTS=gomory,cover python3 -I Scripts/miplib/run-panel.py quick --label cuts-base` and `ZTRONLP_CUTS=gomory,cover,mir python3 -I Scripts/miplib/run-panel.py quick --label cuts-mir`. Both used the release runner with 2 threads and limits of 10 s for `dual` and 15 s for `bbdual`. The runs were made one after the other, with two runners at a time inside a run. The strategy `dual` is an LP engine and has no cuts, so its rows measure the machine and not the cuts.

Root gap closed, for `bbdual`, as (root bound after minus root bound before) divided by (reference minus root bound before). The reference is the optimum in miplib2017-v37.solu. Both instances are minimizations. In all four records the status is noSolution(stoppedBy: timeLimit).

| Instance | Label | Reference | Root bound before | Root bound after | Gap closed | Bound at the end | Nodes |
|---|---|---|---|---|---|---|---|
| `aflow30a` | `cuts-base` | 1158 | 983.167425263364 | 1003.8490328852826 | 11.8% | 1083.7115675607279 | 2456 |
| `aflow30a` | `cuts-mir` | 1158 | 983.167425263364 | 1051.9797526150203 | 39.4% | 1071.3897645068205 | 546 |
| `a1c1s1` | `cuts-base` | 11503.444125 | 997.5295833333208 | 5510.526781118362 | 43.0% | 5510.526781118362 | 1 |
| `a1c1s1` | `cuts-mir` | 11503.444125 | 997.5295833333208 | 4757.481538382843 | 35.8% | 4757.481538382843 | 1 |

Output of `python3 -I Scripts/miplib/compare.py cuts-base cuts-mir` (exit code 0):

```
## Compare `cuts-base` (A) with `cuts-mir` (B)

| Instance | Strategy | Status A | Status B | Seconds A | Seconds B | B/A | it/s A | it/s B | nodes/s A | nodes/s B |
|---|---|---|---|---|---|---|---|---|---|---|
| `10teams` | dual | optimal | optimal | 0.59 | 0.57 | 0.98 | 9425 | 9658 |  |  |
| `10teams` | bbdual | noSolution | noSolution | 15.00 | 15.00 | 1.00 |  |  | 9.8 | 9.9 |
| `22433` | dual | optimal | optimal | 0.01 | 0.01 | 1.23 | 23041 | 18820 |  |  |
| `22433` | bbdual | optimal | optimal | 0.37 | 0.40 | 1.09 |  |  | 54 | 50 |
| `a1c1s1` | dual | optimal | optimal | 2.46 | 2.53 | 1.03 | 720 | 699 |  |  |
| `a1c1s1` | bbdual | noSolution | noSolution | 15.35 | 15.14 | 0.99 |  |  | 0.1 | 0.1 |
| `aflow30a` | dual | optimal | optimal | 0.07 | 0.06 | 0.83 | 6492 | 7782 |  |  |
| `aflow30a` | bbdual | noSolution | noSolution | 15.00 | 15.00 | 1.00 |  |  | 164 | 36 |
| `gt2` | dual | optimal | optimal | 0.00 | 0.00 | 1.06 | 79610 | 72975 |  |  |
| `gt2` | bbdual | optimal | optimal | 0.08 | 0.58 | 7.56 |  |  | 1915 | 8934 |
| `trento1` | dual | noSolution | noSolution | 10.01 | 10.00 | 1.00 | 640 | 649 |  |  |
| `trento1` | bbdual | noSolution | noSolution | 15.00 | 15.00 | 1.00 |  |  | 0.0 | 0.0 |

### Regressions (0)

(none)
```

On `aflow30a` the root bound after the cut round is higher with the mixed-integer rounding cuts (39.4% of the gap against 11.8%), while on `a1c1s1` it is lower (35.8% against 43.0%). On `aflow30a` the bound at the end of the run is lower with them (1071.3897645068205 against 1083.7115675607279) and the tree has 546 nodes against 2456, and `a1c1s1` stopped at its root in both runs. On `a1c1s1` both records have one node and the whole limit (15.35 s and 15.14 s), and its relaxation alone takes 2.5 s, so the bound "after" on that instance is most likely the bound of the rounds that fit in the limit and not of a cut loop that had ended; the record has no count of rounds, so this is read from the times and is not measured, and the two percentages of `a1c1s1` compare how far each run came in 15 s (found by the review of the group). The two runs of 15 s each on six instances show no change in a status, and they cannot show what the cuts do on other instances, over longer limits, or across repeated runs, nor can they separate the effect of the cuts from the load on the machine.
