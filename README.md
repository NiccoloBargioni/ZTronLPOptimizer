# ZTronLPOptimizer

Linear programming (LP) and mixed-integer linear programming (MILP) for Apple platforms,
written in Swift on top of Accelerate.

This page is the view from outside: what the package is for, every public declaration and what
it costs, what can go wrong, and what was measured. How it is built — the design decisions,
the target layout, the test strategy, the complete benchmark output and the list of deviations
from the specification — is in [HANDBOOK.md](HANDBOOK.md).

| | |
|---|---|
| Version | No tagged release yet; implements *ZTronLPOptimizer — Technical Specification v0.1* (the scope that document calls v1) |
| Platforms | iOS 15, macOS 12, Mac Catalyst 15 |
| Toolchain | Swift tools 6.0, Swift 6 language mode. Built and tested with Swift 6.4 only |
| Dependencies | `swift-atomics`, `swift-collections`; Accelerate and, optionally, Metal from the SDK |
| Verified on | One machine: Apple M3, macOS 27. Built, but not run, for iOS and Mac Catalyst |

1. [Intent](#1-intent)
2. [Public API](#2-public-api)
3. [Risk assessment](#3-risk-assessment)
4. [Known defects and limits](#4-known-defects-and-limits)
5. [Measured performance](#5-measured-performance)

## 1. Intent

**What it is for.** An app that has to make an optimal decision on the device — a plan, a
schedule, an assignment, a blend — states it as a linear model in Swift and gets back the
optimum, or a clear statement of why there is none. There is no server, no solver binary to
ship and no C++: the package is Swift on Accelerate (BLAS, LAPACK, vDSP, Sparse Solvers), with
an optional Metal tier.

**What goes in.** A model declared with the typed DSL (`LPModel`), an MPS or LP file, or a
`CompiledLP` built by hand: minimize or maximize a linear objective subject to linear
constraints and bounds, over continuous, integer and binary variables.

**What comes out.** Always a status first (`SolveStatus`). Then, as far as the status allows:
the objective value, a proven bound, the variable values, duals and reduced costs, a
certificate when the model is infeasible or unbounded, and the facts of the engine that ran
(iterations, final basis, nodes, conflicts).

**What it promises.**

1. *A nonlinear model does not compile.* Expressions are linear by construction; there is no
   product of two expressions.
2. *One algorithm, one value.* Each solver is a `SolverStrategy` configured in its
   initializer: `Simplex`, `InteriorPoint`, `BranchAndBound`, `CPSAT`. `Automatic` chooses
   one, `Portfolio` races several, `Conditioned` adds a numerical report. Run-level resources
   — time, threads, memory, progress — travel separately, in `SolveContext`.
3. *Stopping is a result, never an error.* A time limit, an iteration or node limit, the
   memory budget and task cancellation all return what exists so far. `solve` throws only
   `SolverError`, and only for a model that is invalid or outside what the engine accepts.
4. *Double precision decides.* Feasibility and optimality are decided in IEEE double on the
   CPU. The GPU tier only proposes candidates, which the CPU checks again.
5. *A solve is a good citizen.* It does not block a thread of the cooperative pool, answers
   cancellation within milliseconds (4.4 ms at worst over 240 solves on a quiet machine),
   bounds the memory of its search, and delivers `.finished` as the last progress event exactly once.
6. *Reproducible on request.* `BranchAndBound(deterministic: true)` and
   `CPSAT(deterministic: true)` give the same result and the same event sequence every run.

**What it is not.** Not a replacement for HiGHS, Gurobi or CPLEX on large or hard models:
there is no sparse LU, there are no cutting planes, and the presolve is small
([Known defects and limits](#4-known-defects-and-limits)). Not for quadratic or nonlinear
models. Not for Linux: every engine needs Accelerate.

### Adding it to a project

There is no tagged release yet, so a dependency names the branch, or a local checkout:

```swift
// Package.swift of the app or package that uses it
dependencies: [
    .package(url: "https://github.com/NiccoloBargioni/ZTronLPOptimizer.git", branch: "main"),
    // or, from a checkout next to the project: .package(path: "../ZTronLPOptimizer"),
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "ZTronLPOptimizer", package: "ZTronLPOptimizer"),
    ]),
]
```

`import ZTronLPOptimizer` brings in everything section 2 lists. Each layer is also a product
of its own (`ZTronLPCore`, `ZTronLPSimplex`, …) for a client that wants less.

### What using it looks like

```swift
import ZTronLPOptimizer

enum Product: CaseIterable, Sendable { case chair, table, desk }

enum Plan: LPVariable {
    case make(Product)      // units to build
    case overtime           // whether to open the extra shift

    var domain: VariableDomain {
        switch self {
        case .make: return .integer     // whole units, x ≥ 0
        case .overtime: return .binary
        }
    }
}

let profit: [Product: Double] = [.chair: 45, .table: 80, .desk: 110]
let hours:  [Product: Double] = [.chair: 5,  .table: 20, .desk: 15]
let wood:   [Product: Double] = [.chair: 10, .table: 15, .desk: 25]

let model = LPModel<Plan>()
    .maximizing(sum(over: Product.allCases) { profit[$0]! * Plan.make($0) } - 400 * Plan.overtime)
    .subjectTo {
        (sum(over: Product.allCases) { hours[$0]! * Plan.make($0) } <= 250 + 150 * Plan.overtime)
            .named("hours")
        (sum(over: Product.allCases) { wood[$0]! * Plan.make($0) } <= 650)
            .named("wood")
    }

var context = SolveContext()
context.timeLimit = 5                               // seconds; reaching it is a result, not an error

let solution = try await Automatic().solve(model, context: context)

switch solution.status {
case .optimal:                                      // proven, within the MIP gap
    print(solution.objectiveValue!)                 // 2600.0
    print(solution.value(of: .make(.chair)))        // 56.0
    print(solution.value(of: .overtime))            // 1.0
case .feasible(let reason):                         // an incumbent; `reason` says what stopped the search
    print("stopped by \(reason)")
case .infeasible, .unbounded, .infeasibleOrUnbounded, .noSolution, .numericalFailure:
    print("nothing to read: \(solution.status)")
}

// The same model as a plain LP, for its shadow prices.
let relaxed = model.continuous(forEach: Product.allCases, Plan.make).continuous(.overtime)
let lp = try await Simplex(.dual).solve(relaxed)
print(lp.objectiveValue!)                           // 2725.0: the relaxation opens half a shift
print(lp.dual(ofConstraintNamed: "wood")!)          // 3.1666…: what one more unit of wood is worth
print(lp.analysis.iterations)                       // engine facts, typed per engine
```

The declarations, the model and the numbers of this example are compiled and checked by
`Tests/ZTronLPOptimizerTests/ReadmeExampleTests.swift`. A SwiftUI app that runs each strategy
on a few small problems — well conditioned, badly conditioned, without an optimum — is in
[demo/](demo/README.md).

## 2. Public API

Everything `import ZTronLPOptimizer` makes visible: the declarations of the facade target and
of the eight library targets it re-exports (`ZTronLPCore`, `ZTronLPNumerics`, `ZTronLPSimplex`,
`ZTronLPInteriorPoint`, `ZTronLPBranchAndBound`, `ZTronLPCPSAT`, `ZTronLPMetal`,
`ZTronLPConditioning`). `ZTronLPTestSupport` and the `ZTronLPBenchmarks` executable are not
part of it. That is 117 top-level declarations and 22 nested types, with about 700 public
members and enum cases between them.

Most apps touch a small part of this surface: the modelling types of 2.1, a strategy of 2.5,
`SolveContext` and `SolveStatus` of 2.3 and `Solution` of 2.4. The rest is there for a caller
who reads files, builds problems by hand, writes a strategy of their own, or wants the
numerical blocks the engines are made of.

### Reading the tables

Each row is one public declaration, or one group of members of a larger type that share a
cost; nested types are named in the row of their parent. **Related** names the declarations it
is used with. **Time** and **Space** are worst-case bounds in the symbols below unless the
cell says otherwise. On a plain value type, O(1) means a fixed number of fields.

| Symbol | Meaning |
|---|---|
| `m`, `n`, `z` | Rows, columns and stored nonzeros of the constraint matrix A |
| `t`, `T` | Terms of one expression; terms of the whole model (objective plus every constraint) |
| `L` | Characters of a text that is read or written |
| `I` | Simplex pivots of a solve; capped at max(50,000, 100·(m + n)), counted on the presolved problem, unless `maxIterations` is given. The refinement pass may add up to 500; the clean-up after a perturbation runs within the cap (it had a limit of 500 of its own, past the cap, until specification v0.2, STB-06.4) |
| `K` | Interior-point iterations; at most `maxIterations`, 200 by default |
| `N`, `C` | Branch-and-bound nodes processed; CP-SAT conflicts |
| `F` | One basis factorization. Dense LU: ⅔·m³ flops, 8·m² bytes held and as much again while it is rebuilt. Sparse QR: depends on fill-in |
| `S` | One solve with a factored basis. Dense LU: 2·m² flops plus the update file (at most 100 updates of at most m entries). Sparse QR: one sparse solve plus the update file (at most 50 updates) |
| `W` | Worker tasks of a solve: `SolveContext.resolvedThreads`, the active processor count by default |
| exp. | Expected, not worst-case: the bound relies on hashing |

Three things to know before reading the bounds:

- **Search has no polynomial bound.** The number of simplex pivots `I`, of nodes `N` and of
  conflicts `C` can grow exponentially with the size of the model. The tables give the cost
  per pivot, node or conflict and the limit that ends the run; section 5 has what was measured.
- **Initializers and stored options** are named where their parameters matter; every options
  type also has the memberwise initializer its fields suggest, and every analysis its `base`.
- **Sparse factorizations have no closed form.** The cost of Accelerate's sparse QR and
  Cholesky depends on the fill-in, which depends on the pattern of the matrix.
- **Memory is budgeted, partly.** `SolveContext.memoryBudgetBytes` (a quarter of the available
  memory by default) bounds what a search accumulates — open nodes, learned clauses — and
  not the working storage of one LP solve. (Two places do weigh that storage against it:
  CP-SAT drops its LP propagator when an engine would take more than half a worker's share,
  and the conditioning analyzer skips its dense factorization.)

### 2.1 Modelling

| API | What it is | Related | Time | Space |
|---|---|---|---|---|
| `LPVariable` | Protocol of a variable family: usually an enum, with an indexed variable as a case with associated values. Both requirements have defaults: `domain` (`.continuous`) and `name` (derived from the case's description). | `VariableDomain`, `LPName`, `LinearExpressible`, `LPModel` | `domain` O(1); default `name` O(length of the description) | O(1) |
| `VariableKind` | `.continuous`, `.integer`, `.binary`. | `VariableDomain`, `LPModel` | O(1) | O(1) |
| `Bounds` | Interval `[lower, upper]`, either end may be infinite. Presets `.nonNegative`, `.free`, `.unit`; `fixed(_:)`, `range(_:)`, `atLeast(_:)`, `atMost(_:)`; `intersection(_:)`, `isFixed`. | `VariableDomain`, `LPModel`, `BoundChange` | O(1) | O(1) |
| `VariableDomain` | A kind plus bounds. Presets `.continuous` (x ≥ 0), `.free`, `.integer` (x ≥ 0), `.binary`; `continuous(_:)` and `integer(_:)` take `Bounds`. | `LPVariable`, `VariableKind`, `Bounds` | O(1) | O(1) |
| `LPName` | Name helpers for export and diagnostics: `derived(fromDescription:)`, `sanitized(_:)`, `uniqued(_:)`. | `LPVariable`, `LPNames`, `LPFormat`, `MPSFormat` | O(characters); `uniqued` exp. | O(characters) |
| `LinearExpressible` | Anything usable where an expression is expected: a variable or a `LinearExpr`. `linearExpr` converts; `within(_:)` and `equal(to:)` build constraints. `_accumulate(into:scale:)` is the requirement the operators are built on, not something to call. | `LinearExpr`, `LPVariable`, `LinearConstraint` | O(t) exp. | O(t) |
| `LinearExpr` | Canonical linear form Σ aᵢ·xᵢ + k: each variable once, no zero coefficient, insertion order kept. `constant`, `variables`, `coefficients`, `count`, `isConstant`, `subscript`, `add(_:_:)`, `add(constant:)`, `reserveCapacity(_:)`, `evaluated(_:)`, `description`; `Hashable` regardless of term order. | `LinearExpressible`, `LinearConstraint`, `LPModel`, `sum(over:_:)` | Lookup and `add` O(1) exp. (a scan up to 8 terms; removing a term that cancels is O(t)); `evaluated`, `hash`, `description` O(t); `==` O(t) exp. | O(t), plus a hash index above 8 terms |
| `+`, `-`, `*`, `/`, unary `-`, `+=`, `-=`, `*=`, `/=` | Arithmetic between expressions, variables and `Double`. No product of two expressions exists. | `LinearExpr`, `LinearExpressible` | O(terms of the operands) exp., plus O(t) for each term that cancels to zero | O(terms of the result) |
| `sum(over:_:)`, `LinearExpr.sum(over:_:)` | The sum of a closure over a sequence, accumulated in place; nests to any depth. | `LinearExpr` | O(terms produced) exp. — linear, not quadratic — plus O(t) for each term that cancels to zero | O(distinct variables) |
| `LinearConstraint` | `lower ≤ expr ≤ upper`, optionally named: `expr`, `lower`, `upper`, `name`, `named(_:)`, `description`. | `LinearExpr`, `Constraints`, `LPModel`, `LoweredConstraint` | O(t) to build; `named(_:)` O(1) | O(t) |
| `<=`, `>=`, `==` | Build a `LinearConstraint` from two expressions, or from an expression and a `Double` on either side. | `LinearConstraint`, `LinearExpressible` | O(t) exp., plus O(t) for each term the two sides cancel | O(t) |
| `Constraints` | The result builder behind `subjectTo { … }` and `add { … }`: single constraints, arrays, `for`, `if`/`else`. Its `buildExpression`, `buildBlock`, `buildArray`, `buildOptional` and `buildEither` are what the compiler calls. | `LPModel`, `LinearConstraint` | O(constraints collected) | O(constraints collected) |
| `ObjectiveSense` | `.minimize`, `.maximize`. | `LPModel`, `CompiledLP` | O(1) | O(1) |
| `LPModel` — building | The model as declared: `objective`, `sense`, `constraints`, `boundOverrides`, `kindOverrides`. Chainable `minimizing`, `maximizing`, `subjectTo` (one constraint, a builder, or `forEach:`), `bounding` (one variable, or `forEach:` over one to three sequences), `integer`, `binary`, `continuous` (each for one variable or `forEach:`); mutating `setObjective`, `add` (the same three shapes as `subjectTo`), `setBounds`, `setKind`. The `forEach:` forms of `subjectTo` and `add` take an optional `name:` closure. | `LinearExpr`, `LinearConstraint`, `Constraints`, `Bounds`, `VariableKind` | O(1) amortized exp. per constraint or override, plus building its expression | O(T) |
| `LPModel.compile(options:)` | Validates the model and lowers it to a `CompiledModel`. Throws `SolverError.invalidModel`. | `CompileOptions`, `CompiledModel`, `ModelDiagnostic`, `SolverStrategy` | O(T·log(longest row) + n + e·log e) exp., with e the variables that only carry a bound or kind override (they are ordered by name) | O(z + m + n) |
| `LPModel.lpString()`, `LPModel.mpsString(free:)` | Compile, then write the problem as text. | `LPFormat`, `MPSFormat` | One `compile` plus O(z + m + n) | O(L) |
| `CompileOptions` | `lowerSingletonConstraints` (a one-variable constraint becomes a bound; on by default; one that contradicts the variable's bounds or an earlier one-variable constraint stays a row, so the solve reports `.infeasible` instead of `compile` throwing), `dropTolerance` (1e-14), `diagnostics` (a callback for warnings). | `LPModel`, `LoweredConstraint`, `ModelDiagnostic` | O(1) | O(1) |

### 2.2 The compiled problem, presolve, scaling, files

| API | What it is | Related | Time | Space |
|---|---|---|---|---|
| `CompiledModel` | What `compile` returns: the problem (`lp`) and the maps back to the DSL — `column`, `variableAt`, `rowNamed`, `lowered`, `diagnostics`. | `LPModel`, `CompiledLP`, `Solution`, `LoweredConstraint` | Lookups O(1) exp. | O(n + constraints) beside `lp` |
| `LoweredConstraint` | Record of a named one-variable constraint that became a bound (`column`, `coefficient`, `lower`, `upper`), kept so that its dual can still be reported. `column` is −1 for a named constraint with no variable at all. | `CompiledModel`, `Solution`, `CompileOptions` | O(1) | O(1) |
| `CompiledLP` — data | The problem every strategy solves: `min` or `max` of cᵀx + c0 with rl ≤ Ax ≤ ru and xl ≤ x ≤ xu. `m`, `n`, `a`, `aT`, `c`, `c0`, `sense`, `xl`, `xu`, `rl`, `ru`, `integerColumns`, `names`, `scaling`, `nnz`, `hasIntegerColumns`, `integerMask()`. Immutable; its initializer builds one by hand. `c` and `c0` are stored for minimization, `sense` records what the model asked for. | `SparseCSC`, `LPNames`, `Scaling`, `SolverStrategy`, `MPSFormat`, `LPFormat` | Initializer O(z + m + n), O(1) when the transpose is passed in; `integerMask()` O(n) | About 24·z + 32·n + 24·m bytes (A, its transpose, costs, bounds) plus the names |
| `CompiledLP` — evaluation | `objective(at:)`, `internalObjective(at:)`, `reportedObjective(_:)`, `rowActivity(_:)`, `maxViolation(at:)`, `reducedCosts(forDuals:)`: check a point or a dual vector against the problem. `firstCrossedBound(tolerance:)` and the static `boundsCross(lower:upper:tolerance:)` find a lower bound above its upper bound (`CrossedBound`); the engines answer `.infeasible` for such a problem. `farkasCheck(_:)` and the static `farkasCheck(_:matrix:lower:upper:)` say whether a dual ray is a Farkas certificate of infeasibility (`FarkasCheck`); the sum is evaluated without rounding error. | `SolutionAnalysis`, `Solution` | Objective O(n); the others O(z + m + n) | O(m + n) |
| `CompiledLP` — derivation | `withColumnBounds(xl:xu:)`, `withRowBounds(rl:ru:)`, `withObjective(_:constant:)`, `relaxed()`, `applying(_:)`: a copy with other bounds, another objective, no integrality, or a list of `BoundChange` applied. The matrix is shared, not copied. | `BoundChange`, `WarmStart` | O(n) or O(m) for the arrays replaced; `relaxed()` O(1) | O(n) or O(m) |
| `LPNames` | Column and row names: `columns`, `rows`, `column(_:)`, `row(_:)`, `default(columns:rows:)`. Produced on first use, then cached. | `CompiledLP`, `LPName` | First use O(m + n) names; O(1) afterwards | O(characters) |
| `SparseCSC` — storage | Immutable compressed-sparse-column matrix with 32-bit row indices: `rows`, `cols`, `colStart`, `rowIndex`, `values`, `nnz`, `range(ofColumn:)`, `count(inColumn:)`, `subscript`, `density`. | `CompiledLP`, `DenseMatrix` | O(1); an element lookup is O(log(column length)) | 12·z + 8·(n + 1) bytes |
| `SparseCSC.fromTriplets(rows:cols:_:)`, `SparseCSC.transposed()` | Assembly from coordinate entries (duplicates summed, zeros dropped), and the transpose. | `CompiledLP` | Triplets O(z·log(longest column) + n); transpose O(z + m + n) | O(z + m + n) |
| `SparseCSC` — products; `sparseMultiplyThreshold` | `multiply(_:)`, `multiplyTranspose(_:)` and their `into:` forms, `multiplyTranspose(_:columns:)`, and the per-column kernels `dot(column:_:)`, `axpy(column:_:into:)`, `scatter(column:into:)`, `maxAbs(inColumn:)`. The `into:` form of `multiply` takes `accumulate:` and, from `sparseMultiplyThreshold` (100,000) nonzeros, goes through Accelerate (`SparseMultiplyAdd`); every other product is a loop of the package at any size. | `Vec`, `CompiledLP` | Products O(z + m + n); per-column kernels O(column length) | O(m) or O(n) for the result |
| `Presolve` — running | `run(_:tolerances:mode:)`, `identity(_:)`: removes fixed columns, singleton rows, empty rows and columns, and rounds integer bounds. `outcome`, `original`, `reduced`, `columnOrigin`, `rowOrigin`, `removedRows`, `removedColumns`, `isIdentityMapping`, `unboundedColumn`, `unboundedDirection`. Nested `Presolve.Outcome` (`.reduced`, `.solved`, `.infeasible`) and `Presolve.Mode` (`.off`, `.boundsOnly`, `.full`). | `CompiledLP`, `Tolerances`, `Simplex`, `InteriorPoint` | At most 10 passes of O(z + m + n) | O(z + m + n): the reduced copy and the undo steps |
| `Presolve` — postsolve | `expandPrimal(_:)`, `expandPrimalRay(_:)`, `reducePrimal(_:)`, `expandDual(_:objective:)`, `expandBasis(_:)`, `expandBasis(_:duals:)`, `reduceBasis(_:)`: map a solution, a ray or a basis between the reduced and the original problem. `expandBasis(_:duals:)` maps an optimal basis to an optimal basis (it agrees with `expandDual`); `expandBasis(_:)` has only the statuses and can return a basis of the same vertex that is not dual feasible. The engines use the form with duals for an optimal answer. | `Basis`, `SolutionAnalysis` | O(m + n); `expandDual` and `expandBasis(_:duals:)` also pass over one column of A per removed singleton row | O(m + n) |
| `Scaler` | `factors(for:mode:)`, `apply(_:to:)`, `scale(_:mode:)`, `powerOfTwo(nearest:)`: row and column scale factors, each a power of two, and the scaled copy of a problem. | `ScalingMode`, `Scaling`, `CompiledLP` | At most 20 geometric passes and one equilibration pass, each O(z + m + n); `apply` O(z + m + n) | O(m + n) factors; O(z + m + n) for a scaled copy |
| `Scaling` | The factors applied to a scaled problem: `rows`, `columns`, `isIdentity`, and `unscalePrimal(_:)`, `scalePrimal(_:)`, `unscaleDual(_:)`, `unscaleReducedCosts(_:)`, `unscaleRowActivity(_:)`. | `Scaler`, `CompiledLP` | O(m + n) | O(m + n) |
| `ScalingMode` | `.none`, `.equilibration`, `.geometricEquilibration` (the LP engines' default). | `Scaler`, `Simplex`, `InteriorPoint` | O(1) | O(1) |
| `MPSFormat` | `read(_:options:)`, `read(contentsOf:options:)`, `write(_:free:name:)`; free and fixed MPS. Nested `MPSFormat.ReadOptions` (`keepFreeRows`, `fixedColumns`). A malformed file throws `SolverError.invalidModel` (`.syntax`, `.nonFiniteValue`, `.nonFiniteCoefficient`, `.inconsistentVariableBounds`, `.sizeLimitExceeded`): NaN, an infinite coefficient or objective constant, +∞ as a lower bound and −∞ as an upper bound are refused, as `compile()` refuses them; quadratic terms, SOS sets, indicators, general constraints, cones, lazy constraints, user cuts and semi-continuous bounds throw `.unsupported`. A document must end with `ENDATA`; RHS, RANGES and BOUNDS are read in any order, a `BOUNDS` line with more than four fields is refused, and so is a second value for one row in `RHS` or in `RANGES`. `write` in free format keeps every name that is one field of a line (a blank, a tab or a line break in a name becomes `_`, and so does the empty name) and every number, except that a range row whose bounds MPS cannot hold exactly reads back with its bound of smaller magnitude exact and the other within 2⁻⁵¹ of its magnitude. `read(contentsOf:)` lets Foundation's file errors through as they are. | `CompiledLP`, `LPFormat`, `ModelDiagnostic` | Read O(L + z·log(longest column)) exp.; write O(z + m + n) | O(L + z + m + n) |
| `LPFormat` | `write(_:)`, `read(_:)`, `read(contentsOf:)`: the CPLEX LP text format. Reading throws `SolverError.invalidModel` (`.syntax`, `.nonFiniteValue`, `.nonFiniteCoefficient`, `.inconsistentVariableBounds`; values are refused as by `MPSFormat`) and `.unsupported` for quadratic terms; A file must end with `End`; a second objective section and text after a bound are refused. A second constraint with the label of an earlier one is refused too (`.syntax`, "duplicate row"). `write` adds one `Rg…` column per range row (with underscores appended while a column has that name) and declares a column that no line would name by a zero objective term; a file reads back with its columns in order of first appearance, so match columns by name. `read(contentsOf:)` lets file errors through. | `CompiledLP`, `MPSFormat`, `LPName` | As `MPSFormat` | O(L + z + m + n) |

### 2.3 The solve contract

| API | What it is | Related | Time | Space |
|---|---|---|---|---|
| `SolverStrategy` | Protocol of every solver: an `Analysis` type, `solve(_:context:)` on a `CompiledLP`, and `engineName` (defaulted to the type's name). Extensions add `solve(_:)` with a default context and `solve(_:context:)` on an `LPModel` (compile, solve, return a `Solution`); when the model does not compile, that form reports `.started` (with zero sizes) and `.finished` before it throws the compile error. | `SolveContext`, `SolutionAnalysis`, `Solution`, `SolverError` | The strategy's; the `LPModel` form adds one `compile` | The strategy's |
| `SolveContext` | Run-level resources: `timeLimit`, `threads`, `memoryBudgetBytes`, `metal`, `warmStart`, `progress`, `accelerator`, `beyondTheCheck` (what an optimum whose point the checker refuses is called; `.optimalWithWarning` unless it is set). `resolvedThreads`; `makeEventStream()` (an `AsyncStream` of events); `nested()` and `silenced()` for a solve inside a solve; `candidateKernels`, `attachMetal(_:)`, `attachingMetal(_:)` for the GPU tier. | `SolverStrategy`, `WarmStart`, `MetalPolicy`, `SolverEvent`, `MemoryBudget`, `MetalAccelerator`, `BeyondTheCheck` | O(1) | O(1); the event stream keeps the newest 256 events |
| `Tolerances` | `primalFeasibility` 1e-7, `dualFeasibility` 1e-7, `pivot` 1e-7, `harris` 1e-9, `dropZero` 1e-14, `integrality` 1e-6, `mipRelativeGap` 1e-4, `mipAbsoluteGap` 1e-6, `ipmResidual` 1e-8; `.default`. The simplex keeps `pivot` no larger than the smaller feasibility tolerance and `harris` no larger than a hundredth of it, so lowering the feasibility tolerances alone is enough. | `Simplex`, `InteriorPoint`, `Presolve`, `Gap` | O(1) | O(1) |
| `WarmStart` | `.none`, `.basis(_:)`, `.incremental(parent:changes:)`, `.primalPoint(_:)`, `.crash(_:)`. `Simplex` reads every kind; `CPSAT` reads `.primalPoint` as a hint for its first decisions; `InteriorPoint` and `BranchAndBound` ignore it. | `SolveContext`, `Basis`, `BoundChange`, `CrashKind` | O(1) | O(m + n) for a basis or a point |
| `Basis` | A simplex basis of the logical form [A −I]: `status` (n + m entries), `basic` (m columns); `allLogical(for:)`, `nonbasicStatus(lower:upper:)`, `approximateBytes`. | `BasisStatus`, `WarmStart`, `BasisProviding`, `SimplexAnalysis`, `NodeStateSizing` | O(m + n) to build or copy | n + 5·m bytes |
| `BasisStatus` | `.basic`, `.atLower`, `.atUpper`, `.free`, `.fixed`. | `Basis` | O(1) | 1 byte |
| `BoundChange` | New bounds for one column: `column`, `lower`, `upper`. | `WarmStart`, `CompiledLP`, `SimplexEngine`, `NodeLPStrategy` | O(1) | 24 bytes |
| `CrashKind` | Cold-start bases: `.slack` (all logical), `.triangular` (a triangular basis of structural columns). | `WarmStart` | O(1) to name; the triangular crash itself is O(z + m + n) | O(1) |
| `MetalPolicy` | `.off`, `.automatic` (the default: only above the size thresholds, with a provider attached), `.forced` (for tests). | `SolveContext`, `KernelThresholds`, `MetalAccelerator` | O(1) | O(1) |
| `SolveAccelerator` | Marker protocol for what `SolveContext.accelerator` carries. | `SolveContext`, `CandidateKernelProvider` | O(1): it has no requirements | O(1) |
| `SolveStatus` | `.optimal`, `.infeasible`, `.unbounded`, `.infeasibleOrUnbounded`, `.feasible(stoppedBy:)`, `.noSolution(stoppedBy:)`, `.numericalFailure(_:)`; `isOptimal`, `hasSolution`, `stopReason`. | `StopReason`, `SolutionAnalysis`, `Solution` | O(1) | O(1) |
| `StopReason` | `.timeLimit`, `.iterationLimit`, `.nodeLimit`, `.cancelled`, `.gapReached`, `.memoryBudget`, `.searchExhausted` (a branch-and-bound search ran out of nodes with its proven bound outside the gap of its incumbent), `.pointBeyondTheCheck` (the solve ended at an optimum by its own rules, at a point that the independent checker refuses, and was asked by `SolveContext.beyondTheCheck` not to call that optimal). | `SolveStatus`, `SolveContext`, `BeyondTheCheck` | O(1) | O(1) |
| `BeyondTheCheck` | What a solve calls an answer that it has proven optimal by its own rules and whose point the independent checker refuses (a row whose terms are large and cancel can be missed by more than the checker allows, while the solve has no nearer point): `.optimalWithWarning`, the default (`.optimal`, and the record says that the checker refuses the point and by how much), or `.statusOfItsOwn` (`.feasible(stoppedBy: .pointBeyondTheCheck)`). Only the status differs: the point, the objective, the bound, the duals and the warnings are the same. It is asked of the solve that the caller starts; what runs inside a solve is asked for the default. Asked for a status of its own, a search, a portfolio and `Automatic` on a model with integer columns answer `.optimal` only with a point that the checker accepts. | `SolveContext`, `StopReason`, `SolveStatus` | O(1) by default; one pass over the problem where a status of its own is asked for and the answer is `.optimal` | O(1) |
| `SolverError` | The only errors `solve` and `compile` throw: `.invalidModel(_:)`, `.unsupported(_:)`, `.internalInconsistency(_:)`. | `ModelDiagnostic`, `SolverStrategy`, `LPModel` | O(1) | O(1) |
| `ModelDiagnostic` | A problem found while compiling or reading: `severity`, `kind`, `message`. Nested `ModelDiagnostic.Severity` (`.warning`, `.error`) and `ModelDiagnostic.Kind` (`.nonFiniteCoefficient`, `.nonFiniteValue`, `.infeasibleConstantConstraint`, `.inconsistentVariableBounds`, `.inconsistentRowBounds`, `.duplicateConstraintName`, `.nonIntegralFixedBound`, `.sizeLimitExceeded`, `.droppedSmallCoefficient`, `.syntax`). | `SolverError`, `CompileOptions`, `CompiledModel` | O(1) | O(message) |
| `SolverEvent` | Progress: `.started`, `.presolved`, `.simplexIteration`, `.ipmIteration`, `.newIncumbent`, `.boundImproved`, `.nodes`, `.warning`, `.finished`; `isFinished`. Simplex iterations are reported at most every 100, nodes at most every 100 ms (every 100 nodes with `deterministic: true`); `.finished` is last and unique. Order: the listener is called for one event at a time and every listener of a context sees the same sequence; the events of one search arrive in the order it produced them; a `Portfolio` interleaves its strategies' events, each strategy's in its own order. | `SolveContext`, `EventSink` | O(1) | O(1) |
| `EventSink` | Actor that serializes the events of one solve and enforces their order; for the author of a strategy. `emit(_:)`, `warn(_:)`, `finish(status:seconds:)`, `warnings`, `isFinished`, `hasListener`. | `SolverEvent`, `SolveContext`, `SolverStrategy` | O(1) per event, one actor hop | O(warnings) |

### 2.4 Results

| API | What it is | Related | Time | Space |
|---|---|---|---|---|
| `SolutionAnalysis` | What every result has: `status`, `objectiveValue`, `bound`, `primal` (n values), `dual` (m row duals; `nil` for MILP results), `reducedCosts` (n + m), `seconds`, `warnings`, `violation` (the largest absolute excess of `primal` over a column bound and over a row bound of the problem as given; integrality is not measured; `nil` when the answer has no point). Values are unscaled and in the model's own sense. | `SolveStatus`, `SolveRecord`, `AnalysisDecorator`, `Solution` | O(1) access | 16·(n + m) bytes when every array is present |
| `SolveRecord` | The concrete record of those nine fields that every engine fills. | `SolutionAnalysis`, `AnalysisDecorator` | O(1) | As `SolutionAnalysis` |
| `AnalysisDecorator` | Protocol of an analysis that wraps another one (`base`) and forwards the nine fields; how each engine adds its own facts. | `SolveRecord`, `SimplexAnalysis`, `ConditionedAnalysis` | O(1) | Its `base` plus its own fields |
| `BasisProviding` | Protocol of an analysis that carries a final basis: `finalBasis`. | `Basis`, `SimplexAnalysis`, `ConditioningAnalyzer` | O(1) | O(m + n) |
| `AnySolutionAnalysis` | Type-erased analysis, what `Automatic` returns and what a `PortfolioAnalysis` wraps: `engine`, `unwrap(as:)`, `finalBasis`. | `Automatic`, `PortfolioAnalysis`, `SolutionAnalysis` | O(1) | The wrapped analysis |
| `Solution` | A result keyed by the model's variables: `analysis`, `compiled`, `status`, `objectiveValue`, `value(of:)`, `values(where:)`, `dual(ofConstraintNamed:)`, `reducedCost(of:)`. `value(of:)` and `reducedCost(of:)` return 0 for a variable the model does not contain or when the analysis has no such array; they do not look at the status. | `SolverStrategy`, `CompiledModel`, `SolutionAnalysis`, `LoweredConstraint` | O(1) exp. per lookup; `values(where:)` O(n) exp. | The analysis plus the compiled model |

### 2.5 Strategies and their analyses

What one solve costs, per engine:

- **Simplex.** I × (O(z + (m + n)·log(m + n)) + at most 4·S), plus one F every 100 pivots
  (50 with sparse QR). The logarithm is the sort of the ratio test's candidates; four solves
  is a dual pivot with bound flips, two a primal pivot with Devex pricing. Before that,
  presolve and scaling: at most 31 passes of O(z + m + n). A whole solve ends with a
  refinement pass: a second look at the optimal basis at tolerances near 1e-10, which costs
  one O(z) check when the basis passes — the usual case — and at most
  min(500, max(50, 2·m)) further pivots when it does not. Beside the caller's problem the
  engine holds the presolved and the scaled copy, a dozen work vectors of length m + n and
  the factor: 8·m² bytes with the dense basis — 18 MB at its 1,500-row limit — and
  fill-dependent with sparse QR. Pricing and the pivot row run in parallel only from 20,000
  columns and 200,000 nonzeros, and only in a solve of its own, not at a node.
- **Interior point.** K × (O(Σⱼ zⱼ²) to form AΘAᵀ, with zⱼ the nonzeros of column j, plus one
  Cholesky or LDLᵀ factorization of that m × m matrix, plus O(z) for the residuals). The
  factorization is dense when m ≤ 300 or the matrix is at least 25 % dense — ⅓·m³ flops
  (⅔·m³ when it falls back from Cholesky to LU), 8·m² bytes held and two to three times
  that while it is rebuilt — and Accelerate's sparse one otherwise, whose storage includes
  the pattern of AΘAᵀ, up to Σⱼ zⱼ² entries. `crossover: .lite` adds a simplex run that
  starts from the interior point.
- **Branch and bound.** The root LP, then N node LPs, each a warm-started simplex run of at
  most max(1,000, 10·(m + n)) pivots (retried once with four times as many, then once more
  from the root's basis), plus strong-branching probes of at most 50 pivots and the
  heuristics. A node or a probe that starts from a basis other than the one its engine
  holds also pays one F. Every worker owns one engine. An open node holds its path of bound changes (24 bytes per changed column) and
  shares its parent's saved state (about 17·n + 5·m bytes); the open nodes together stay
  under the memory budget.
- **CP-SAT.** C conflicts, each a unit propagation over the clauses and linear rows touched,
  plus one conflict analysis. An LP worker adds a dual simplex run of at most
  max(1,000, 4·rows) pivots each time propagation reaches a fixed point. Each worker holds
  its own trail and learned clauses, kept under its share of the memory budget — (budget −
  model) ÷ workers; an LP worker's simplex engine on the relaxation is counted in that share.

| API | What it is | Related | Time | Space |
|---|---|---|---|---|
| `Simplex` | Bounded-variable revised simplex. `Simplex(_:pricing:factorization:perturbation:maxIterations:presolve:scaling:tolerances:)`, `.dual` by default. Nested `Simplex.Method` (`.primal`, `.dual`), `Simplex.Pricing` (`.dantzig`, `.devex`, `.steepestEdge`, `.partial(sections:)`), `Simplex.Factorization` (`.automatic`, `.denseLU`, `.sparseQR`), `Simplex.Perturbation` (`.off`, `.always`, `.onStall`, `.automatic`, the default: the dual method perturbs its costs before it starts when more than 30% of the nonbasic reduced costs of its start basis are zero, and otherwise does as `.onStall`; not at a node of branch and bound, not in a run with a cutoff). Also `denseBasisLimit` (1,500), `makeFactorization(rows:)`, `iterationCap(rows:columns:)`. `Simplex.Pricing` applies to the primal method. Returns a vertex with its basis, and a ray when the answer is `.infeasible` or `.unbounded`; warns when the optimal basis is ill-conditioned or was optimal only within the tolerances. | `SimplexAnalysis`, `SimplexEngine`, `BasisFactorization`, `WarmStart`, `Tolerances`, `NodeLPStrategy` | I × (O(z + (m + n)·log(m + n)) + 4·S) + F per 100 pivots; I ≤ max(50,000, 100·(m + n)), then `.iterationLimit` | O(z + m + n) + F's storage |
| `SimplexAnalysis` | `method`, `basis`, `iterations`, `phase1Iterations`, `refactorizations`, `degeneracy`, `primalRay`, `dualRay`, `finalBasis`, over a `SolveRecord`. | `Simplex`, `Basis`, `BasisProviding`, `InteriorPointAnalysis` | O(1) | O(m + n) |
| `SimplexEngine` | The engine itself, non-copyable and owned by one task, for solving a sequence of related problems without rebuilding: `init(lp:strategy:factorization:)`, `solve(method:warmStart:cutoff:gate:)`, `applyBoundChanges(_:)`, `basis`. No presolve. | `Simplex`, `WorkGate`, `BoundChange`, `NodeLPStrategy` | Initializer O(z + m + n); `solve` as `Simplex` without presolve and scaling; `applyBoundChanges` O(changes) | As `Simplex` |
| `InteriorPoint` | Mehrotra predictor–corrector on the normal equations, then crossover to a vertex. `InteriorPoint(crossover:maxIterations:regularization:presolve:scaling:tolerances:)`. Nested `InteriorPoint.Crossover` (`.none`, `.lite`, the default) and `InteriorPoint.Regularization` (`primal` 1e-8, `dual` 1e-10). Its iterations never answer `.infeasible` or `.unbounded` and never produce a certificate (defect 7). When they do not converge they cannot tell an infeasible, an unbounded and an ill-conditioned model apart, and they do not run at all on magnitudes of the order of 1e12 (right-hand sides, costs, finite bounds): the simplex then decides from the last iterate (`crossover: .lite`; the answer is a vertex, a certified `.infeasible` or `.unbounded`, with the ray in `analysis.crossover`) or the result is `.numericalFailure` (`.none`). `.infeasible` and `.unbounded` otherwise come from presolve, without a ray. When its residuals stall close to a solution — an ill-conditioned problem — the simplex finishes from the last iterate (`crossover: .lite`) or the result is `.numericalFailure` (`.none`). With `.none` the point is checked on the model as given before it is called optimal (defect 10). It never returns `.feasible`: a limit or a cancellation gives `.noSolution`, also when `maxIterations` is reached (the simplex is not asked) and when the simplex that finishes the run is stopped at a feasible vertex (that vertex is in `analysis.crossover`). | `InteriorPointAnalysis`, `SparseSymmetricSolver`, `Simplex`, `NodeLPStrategy` | K × (O(Σⱼ zⱼ²) + one m × m factorization + O(z)), K ≤ 200; plus the crossover's pivots | O(z + pattern of AΘAᵀ + fill), or 8·m² bytes held when the normal equations are dense; plus the crossover's engine |
| `InteriorPointAnalysis` | `iterations`, `finalMu`, `primalResidual`, `dualResidual`, `crossover` (the `SimplexAnalysis` of the crossover, when one ran), `finalBasis`. | `InteriorPoint`, `SimplexAnalysis`, `BasisProviding` | O(1) | O(m + n) |
| `BranchAndBound` | Parallel branch and bound for models with integer columns. `BranchAndBound(engine:branching:nodeSelection:heuristics:gap:nodeLimit:deterministic:seed:)`; without `engine:` the node LPs use `Simplex(.primal)`. `.optimal` means that the proven bound is within `gap` of the incumbent; a search that runs out of nodes with its bound outside it ends `.feasible(stoppedBy: .searchExhausted)`. `deterministic: true` searches depth-first whatever `nodeSelection` says. A root LP that hits its iteration cap, a node LP that fails three times, or an answer that the final check refuses (its point misses a bound or a row of the model as given by more than the tolerances, or its objective is not the point's) ends the solve with `.numericalFailure`. | `NodeLPStrategy`, `BranchingRule`, `NodeSelection`, `Heuristics`, `Gap`, `BranchAndBoundAnalysis` | Root LP + N × node LP; N is exponential in the integer columns at worst and ends at `nodeLimit`, the time limit or the memory budget | W engines + open nodes, held under the memory budget |
| `BranchingRule` | `.mostFractional`, `.pseudocost(reliability:)` (the default, reliability 4), `.strong(candidates:)`. | `BranchAndBound` | Per node: a pass over all n columns' pseudocosts, plus two probes of at most 50 pivots for each candidate that is strong-branched (at most 8 per node under `.pseudocost`) | 32 bytes per column |
| `NodeSelection` | `.bestBound`, `.bestBoundWithPlunging(maxDepth:)` (the default, depth 32), `.depthFirst`. | `BranchAndBound` | O(log(open nodes)) per node; O(open nodes) for `.depthFirst` and deterministic runs, which scan the open list for the bound | O(1) |
| `Heuristics` | `rounding`, `diving`, `divingInterval` (100 nodes), `divingMaxDepth` (50), `divingIterationLimit` (500), `roundingBatch` (128); `.default`, `.none`. | `BranchAndBound`, `BatchedActivityEvaluating` | Rounding O(z) per point; a dive at most 500 pivots | O(n) per point |
| `Gap` | `relative` (1e-4) and `absolute` (1e-6): when the search may stop and call the incumbent optimal. | `BranchAndBound`, `Tolerances` | O(1) | O(1) |
| `IncumbentEvent` | One improvement of the incumbent: `objective`, `node`, `seconds`, `source`. | `BranchAndBoundAnalysis`, `SolverEvent` | O(1) | O(1) |
| `BranchAndBoundAnalysis` | `root` (the node engine's own analysis of the root LP), `gap`, `nodesProcessed`, `nodesOpen`, `lpIterations`, `incumbents`, `incumbentHistory`, `finalBasis`. | `BranchAndBound`, `IncumbentEvent`, `SimplexAnalysis` | O(1) | O(n + m + incumbents) |
| `NodeLPStrategy` | Protocol of an LP engine that can solve the nodes of a tree: `State`, a non-copyable `Worker`, `makeWorker(lp:context:)`, `solveRoot(_:gate:)`, `solveNode(_:changes:parent:cutoff:iterationLimit:gate:)`, `probe(_:changes:parent:iterationLimit:gate:)`, `rootAnalysis(_:worker:)`. Two conformers ship: `Simplex` (`Simplex.State` is `Basis`, `Simplex.Worker` is `SimplexEngine`) and `InteriorPoint` (`InteriorPoint.State` is `Basis`, `InteriorPoint.Worker` is `InteriorPointNodeWorker`). | `BranchAndBound`, `NodeLPResult`, `NodeStateSizing`, `WorkGate` | The conformer's | One worker per search task; one `State` per processed node that still has open children |
| `NodeLPResult` | What a node LP produced: `outcome`, `state`, `iterations`, `dualBound` (the engine's checked bound, `nil` without one; a search proves only what these bounds give). Nested `NodeLPResult.Outcome`: `.optimal(objective:x:reducedCosts:)`, `.infeasible`, `.cutoff`, `.unbounded`, `.limit`. | `NodeLPStrategy` | O(1) | O(n + m) |
| `NodeStateSizing` | Protocol: `approximateBytes`, so that the tree can count a custom warm-start state against the memory budget. `Basis` conforms. | `NodeLPStrategy`, `Basis`, `MemoryBudget` | O(1) | O(1) |
| `InteriorPointNodeWorker` | The non-copyable worker `InteriorPoint` uses as a node engine: interior point at the root, dual simplex at the nodes. | `InteriorPoint`, `NodeLPStrategy` | As `InteriorPoint`, then as `SimplexEngine` | As `InteriorPoint`, then as `SimplexEngine` |
| `CPSAT` | Conflict-driven clause learning with lazy bound literals, linear propagation and, by default, the linear relaxation as a propagator, for pure integer and binary models. `CPSAT(workers:restarts:clauseSharing:lpPropagator:seed:deterministic:)`. Throws `.unsupported` for a continuous column, an integer column without finite bounds, data that no power of 10 up to 1e6 makes integral, bounds or scaled coefficients of magnitude 2⁵³ or more, or row activities beyond ±2⁶¹. | `CPSATAnalysis`, `RestartPolicy`, `SolveContext`, `Simplex` | C conflicts, exponential in the columns at worst; ends at the time limit or the memory budget | The model, plus per worker a trail, learned clauses and, for an LP worker, its simplex engine, together under (budget − model) ÷ workers |
| `RestartPolicy` | `.luby(unit:)` (the default, unit 100 conflicts), `.geometric(first:factor:)`, `.never`; `lubyTerm(_:)`. | `CPSAT` | `lubyTerm` O(log i) | O(1) |
| `CPSATAnalysis` | `conflicts`, `decisions`, `propagations`, `restarts`, `learnedClauses`, `workers`, `winningWorker`, `lpSolves`. | `CPSAT` | O(1) | O(n) |
| `Automatic` | Picks an engine from the shape of the problem: integer columns → `BranchAndBound`; at most 4,000 rows → `Simplex(.dual)`; more than 10,000 rows with a column over 30 % dense → `Simplex(.dual)` on sparse QR; otherwise `InteriorPoint`. Nested `Automatic.Choice` (`.branchAndBound`, `.dualSimplex`, `.sparseSimplex`, `.interiorPoint`); `choice(for:)`, `hasDenseColumn(_:)`, `interiorPointRows`, `denseColumnRows`, `denseColumnFraction`. | `AnySolutionAnalysis`, `BranchAndBound`, `Simplex`, `InteriorPoint` | O(n) to choose, then the chosen engine's | The chosen engine's |
| `Portfolio` | Runs several strategies at once on the same problem and returns the first that reaches `.optimal`, `.infeasible` or `.unbounded`, cancelling the rest; `strategies`. If none concludes, the best of what came back is returned: feasible before undecided before no solution before failure, of two feasible results the better objective, and of equal ones the strategy listed first; an empty list throws `.unsupported`. | `PortfolioAnalysis`, `SolverStrategy`, `SolveContext` | Wall time: the first conclusive strategy's, with threads ÷ k each, plus the cancellation latency of the others. With fewer threads than strategies, as many run at a time as there are threads and the rest wait their turn | The sum over k strategies, each with budget ÷ k |
| `PortfolioAnalysis` | `winner`, `others` (name and status of every other strategy, in list order), over the winner's `AnySolutionAnalysis`. | `Portfolio`, `AnySolutionAnalysis` | O(1) | O(n + m + k) |
| `Conditioned` | Wraps a strategy: runs `inner`, then analyzes the problem with the solution and basis it produced. The analysis runs inside what is left of `timeLimit` and stops on cancellation: after a solve that was cancelled or ran out of time nothing is analyzed and `report.stoppedBy` says why. A stop that arrives while the dense LU of the basis runs (m ≤ 4,000, ⅔·m³ flops) waits for it. | `ConditionedAnalysis`, `ConditioningAnalyzer`, `SolverStrategy` | `inner`'s plus one `ConditioningAnalyzer.analyze` | `inner`'s plus the analyzer's |

### 2.6 Conditioning analysis

| API | What it is | Related | Time | Space |
|---|---|---|---|---|
| `ConditioningAnalyzer` | `analyze(_:basis:primal:context:options:budget:)` and `analyze(_:after:context:options:budget:)`: why a model is slow or numerically fragile. Nested `ConditioningAnalyzer.Options` (`maxFindingsPerKind` 100, `parallelRowThreshold` 4,096, `boundTolerance`); thresholds `wideRangeWarning`, `wideRangeSevere`, `bigMRatio`, `parallelCosine`, `denseColumnDensity`, `degenerateBasisFraction`, `illConditionedWarning`, `illConditionedSevere`, `maxRowsForConditionEstimate`. | `ConditioningReport`, `Conditioned`, `Basis`, `ConcurrencyBudget` | O(z·log(longest row) + m + n) exp., in parallel over row blocks from 4,096 rows; with a basis and m ≤ 4,000, one dense LU and condition estimate, O(m³) | O(z + m + n); 16·m² bytes for the condition estimate, skipped if that exceeds the memory budget |
| `ConditioningReport` | `coefficientRange` (matrix, objective, right-hand sides, bounds), `suggestedScaling`, `basisConditionEstimate`, `findings`, `omittedFindings`, `basisAnalysis`, `dimensions`, `scalingIsApplied`, `stoppedBy`, `worstSeverity`, `findings(of:)`, `ratio(_:)`, `summary`, `markdown`. `stoppedBy` is `nil` for a complete report; `.cancelled` or `.timeLimit` when the analyzer's task was cancelled or its context's `timeLimit` passed, and the report then holds only `dimensions`. | `ConditioningAnalyzer`, `Finding`, `BasisAnalysisOutcome` | `summary`, `markdown` O(findings) | O(m + n + findings) |
| `Finding` | One observation: `severity`, `kind`, `message`. Nested `Finding.Severity` (`.info`, `.warning`, `.severe`) and `Finding.Kind` (`.wideCoefficientRange`, `.bigM`, `.emptyRow`, `.emptyColumn`, `.singletonRow`, `.nearParallelRows`, `.freeColumn`, `.fixedColumn`, `.denseColumn`, `.degenerateBasis`, `.illConditionedBasis`). | `ConditioningReport` | O(1) | O(message) |
| `BasisAnalysisOutcome` | What became of the basis part of the analysis: `.noBasis`, `.invalidBasis`, `.tooManyRows(_:)`, `.overMemoryBudget`, `.analyzed`. | `ConditioningReport` | O(1) | O(1) |
| `ConditionedAnalysis` | The analysis `Conditioned` returns: the inner one (`base`) plus `report`; `finalBasis`. | `Conditioned`, `ConditioningReport`, `AnalysisDecorator` | O(1) | `base` plus the report |

### 2.7 Numerical building blocks

Public because the engines live in separate modules. Most are the engines' own tools; a few
(`IndexedVector`, `DenseQR`, `denseSolve`, `triangularSolve`, `basisDensity`) serve the tests
and the analyzer and no engine. All are usable on their own, on the engines' terms:
dimension mismatches are preconditions, not errors.

| API | What it is | Related | Time | Space |
|---|---|---|---|---|
| `DenseVector` | Alias of `[Double]`. | `Vec` | As `[Double]` | 8 bytes per entry |
| `Vec` | vDSP and BLAS kernels on `[Double]`: `dot`, `axpy`, `scale`, `norm2`, `maxAbs`, `add`, `subtract`, `multiply`, `divide`, `scaledAdd`, `addScaled`, `clip`, `abs`, `minimum`, `sum`, `toSingle`, `toDouble`. | `DenseVector`, `SparseCSC`, `DenseMatrix` | O(length) | In place; the two conversions allocate their result |
| `IndexedVector` | Dense values plus the list of their nonzero positions, for results that are mostly zero (the engines use only its density constant today): `values`, `indices`, `isSparse`, `sparseDensity` (0.10), `count`, `reindex(dropTolerance:)`, `clear()`. | `Vec` | `reindex` O(length); `clear` O(nonzeros) while the list is valid | 12 bytes per entry at most |
| `DenseMatrix` | Column-major dense matrix: `rows`, `cols`, `storage`, `identity(_:)`, `subscript`, a conversion from `SparseCSC`, `multiply(_:)`, `multiplyTranspose(_:)`, `multiplied(by:)`, `weightedGram(_:)`, `oneNorm()`, `transposed()`. | `DenseLU`, `DenseCholesky`, `DenseQR`, `SparseCSC` | Matrix–vector O(rows·cols); `multiplied(by:)` O(rows·cols·k); `weightedGram` O(rows²·cols) | 8·rows·cols bytes |
| `DenseLU` | LAPACK `dgetrf` with partial pivoting: `solve(_:transpose:)`, `deficientPivots(relativeTolerance:)`, `reciprocalCondition()`, `conditionEstimate()`, `factors`, `pivots`, `oneNorm`, `smallestPivot`, `largestPivot`. | `DenseMatrix`, `DenseLUBasis`, `NumericalError` | Factor ⅔·n³; solve 2·n²; condition estimate O(n²) | 8·n² bytes |
| `DenseCholesky` | LAPACK `dpotrf`: `init(lowerTriangleOf:)`, `solve(_:)`, `factor`. Throws `.notPositiveDefinite`. | `DenseMatrix`, `InteriorPoint`, `NumericalError` | Factor ⅓·n³; solve 2·n² | 8·n² bytes |
| `DenseQR` | LAPACK `dgeqrf`: `rank(relativeTolerance:)`, `solveLeastSquares(_:)`, `factors`, `tau`. | `DenseMatrix`, `NumericalError` | O(rows·cols²) | 8·rows·cols bytes |
| `denseSolve(_:_:)` | One linear system by LU; `nil` when the matrix is singular. | `DenseLU`, `DenseMatrix` | O(n³) | O(n²) |
| `triangularSolve(_:_:upper:transpose:unitDiagonal:)` | One triangular system, in place. | `DenseMatrix` | O(n²) | O(1) extra |
| `NumericalError` | `.singular(positions:rows:)`, `.notPositiveDefinite(_:)`, `.unstableUpdate(pivot:)`, `.factorizationFailed(_:)`. Never reaches the caller of `solve` as such: an engine turns it into a recovery step or a status (a failed symbolic analysis of the normal equations is thrown as `SolverError.internalInconsistency`). | `BasisFactorization`, `DenseLU`, `SparseSymmetricSolver` | O(1) | O(1) |
| `SparseSymmetricSolver` | Accelerate's sparse Cholesky or LDLᵀ with the symbolic analysis reused across factorizations; non-copyable. `init(n:lowerColStart:lowerRowIndex:kind:)`, `factor(values:)`, `switchKind(to:)`, `solve(_:)`, `n`, `nnz`, `kind`, `factorizations`. Nested `SparseSymmetricSolver.Kind` (`.cholesky`, `.ldlt`). | `InteriorPoint`, `NumericalError` | Symbolic analysis once; each numeric factorization and solve depends on fill-in | O(nonzeros + fill) |
| `BasisFactorization` | Protocol of a basis factorization: `refactor(basic:lp:)`, `ftran(_:)`, `btran(_:)`, `update(alpha:leaving:)`, `updatesSinceRefactor`, `needsRefactor`, `conditionEstimate()`. | `DenseLUBasis`, `SparseQRBasis`, `Simplex`, `SimplexEngine` | `refactor` F; `ftran` and `btran` S; `update` O(m) | The conformer's |
| `DenseLUBasis` | Dense LU with product-form updates; `refactorInterval` (100), `dropTolerance`, `singularityTolerance`. What `Simplex` uses up to 1,500 rows. | `BasisFactorization`, `DenseLU`, `Simplex` | Refactor ⅔·m³; solve 2·m² plus the updates | 8·m² bytes, twice that while refactoring, plus the update file |
| `SparseQRBasis` | Accelerate's sparse QR with product-form updates; `refactorInterval` (50), `dropTolerance`. What `Simplex` uses above 1,500 rows. Has no condition estimate, and cannot say which columns make a basis singular. | `BasisFactorization`, `Simplex` | Fill-dependent | Fill-dependent |
| `basisDensity(basic:lp:)` | Stored entries of the basic columns over m². | `BasisFactorization`, `CompiledLP` | O(m) | O(1) |
| `KernelThresholds` | The sizes from which the GPU kernels are used under `.automatic`: `reducedCostScanColumns` (3,000,000), `reducedCostScanNonzeros` (6,000,000), `reducedCostCandidates` (64), `batchedActivityPoints` (64), `batchedActivityNonzeros` (100,000), `batchedActivityMaxBatch` (1,024), `disagreementFraction` (0.05); `allowsReducedCostScan(columns:nonzeros:policy:)`, `allowsBatchedActivity(points:nonzeros:policy:)`. | `MetalPolicy`, `MetalAccelerator` | O(1) | O(1) |
| `PricingEligibility` | Codes for the scan kernel: `none`, `increase`, `decrease`, `either`. | `ReducedCostScanning` | O(1) | 1 byte per column |
| `ReducedCostScanning` | Protocol of a pricing kernel: `scan(costs:duals:weights:eligibility:limit:)` returns candidate columns, or `nil` when it could not run. | `MetalReducedCostScan`, `CandidateKernelProvider`, `Simplex` | The conformer's | The conformer's |
| `BatchedActivityEvaluating` | Protocol of a feasibility screen: `evaluate(points:count:tolerance:)` returns one flag per point, or `nil`. | `MetalBatchedActivity`, `PolicyBoundActivityEvaluator`, `Heuristics` | The conformer's | The conformer's |
| `CandidateKernelProvider` | Protocol of what supplies those kernels for a problem: `reducedCostScanner(for:policy:)`, `activityEvaluator(for:policy:)`. | `SolveAccelerator`, `MetalAccelerator`, `SolveContext` | The conformer's | The conformer's |
| `KernelDisagreementGuard` | Counts how often the double-precision check contradicts a kernel and switches the kernel off above 5 %: `record(candidates:disagreements:)`, `disagreementRate`, `candidates`, `disagreements`, `isDisabled`, `minimumSample`. | `KernelThresholds`, `ReducedCostScanning` | O(1) | O(1) |

### 2.8 Time, cancellation and budgets

| API | What it is | Related | Time | Space |
|---|---|---|---|---|
| `Deadline` | A point in time, or none: `uptimeNanoseconds`, `.none`, `after(seconds:)`, `now`, `hasPassed`, `remainingSeconds`, `earlier(_:)`. | `WorkGate`, `SolveContext` | O(1) | O(1) |
| `StopSignal` | What a `WorkGate` throws: `.cancelled`, `.deadline`; `stopReason` maps it. Engines turn it into a `StopReason`; it never reaches the caller of `solve`. | `WorkGate`, `StopReason` | O(1) | O(1) |
| `StopFlag` | One-way atomic flag that stops every worker of a solve: `set()`, `isSet`. | `WorkGate`, `BranchAndBound`, `CPSAT` | O(1), lock-free | O(1) |
| Stop-aware kernels | For work that cannot tick. `WorkGate.pendingStop`: what `check()` would throw, without suspending or counting. `DenseCholesky.interruptible(lowerTriangleOf:gate:)`: checks the gate every `DenseCholesky.flopsPerCheck` (1e9) flops. `Presolve.run(_:tolerances:mode:stop:)`, `Scaler.factors(for:mode:stop:)`, `Scaler.scale(_:mode:stop:)`: ask `stop` between passes and return `nil` when it says yes. | `WorkGate`, `Simplex`, `InteriorPoint` | A question is O(1) | O(1) |
| `WorkGate` | The check every long loop calls: `tick()`, `check()`, `stopFlag`, `checks`, `yields`, `elapsedNanoseconds`, `elapsedSeconds`, `currentDeadline`; `init(deadline:checkEvery:yieldEvery:)`, whose defaults are the 64 ticks and 10 ms below. `tick()` is a counter decrement; a full check of cancellation, flag and deadline happens at least every 64 ticks and about every millisecond when iterations are slow; the task yields at most every 10 ms. | `Deadline`, `StopFlag`, `StopSignal`, `SimplexEngine`, `NodeLPStrategy` | O(1) | O(1) |
| `ConcurrencyBudget` | Actor holding the CPU slots of one solve, so that nested parallel regions never exceed `threads`: `capacity`, `borrow(upTo:)`, `giveBack(_:)`, `slotsInUse`, `peakInUse`. A borrow never waits: it returns what is free. | `parallelBlocks(count:blocks:budget:_:)`, `SolveContext` | O(1), one actor hop | O(1) |
| `parallelBlocks(count:blocks:budget:_:)` | Runs a closure over contiguous blocks of a range on the calling task plus the slots the budget grants; results come back in block order. | `ConcurrencyBudget` | The closure's work plus O(blocks) | O(blocks) results |
| `MemoryBudget` | `availableBytes()` — the physical memory on macOS; elsewhere what `os_proc_available_memory()` reports, or the physical memory when that is 0 (Mac Catalyst, a process that is not an app) — and `resolve(_:)`: the context's budget, or a quarter of that. | `SolveContext`, `NodeStateSizing` | O(1) | O(1) |
| `secondsSince(_:)` | Wall-clock seconds since an uptime taken from `Deadline.now`. | `Deadline` | O(1) | O(1) |

### 2.9 The Metal tier

Optional single-precision candidate generation. Nothing it computes is trusted: a pricing
candidate is checked against the reduced cost the simplex holds in double precision, and a
point it flags as feasible is evaluated again in double precision, before either is used.

| API | What it is | Related | Time | Space |
|---|---|---|---|---|
| `MetalAccelerator` | The kernel provider that ships: `shared`, `init()`, `init(device:)`, `reducedCostScanner(for:policy:)`, `activityEvaluator(for:policy:)`, `status()`, `isAvailable`, `context()`. `Automatic`, `Portfolio` and `Conditioned` attach it themselves; a direct engine call opts in with `SolveContext.attachMetal(_:)`. Returns `nil`, leaving the engine on the CPU, when the policy is `.off`, the problem is under the thresholds, or there is no usable device. | `CandidateKernelProvider`, `SolveContext`, `MetalPolicy`, `KernelThresholds` | First request loads or compiles the shaders, once; a new kernel copies A in single precision, O(z) | 8·z + 4·(n + 1) bytes per scan kernel, 8·z + 12·m bytes per activity kernel; refused above a quarter of the available memory |
| `MetalContext` | The device and the compiled kernels: `device`, `librarySource`. Nested `MetalContext.LibrarySource` (`.precompiled`, `.compiledFromSource`). | `MetalAccelerator`, `MetalTierStatus` | O(1) | O(1) |
| `MetalTierStatus` | `.ready(device:library:)`, `.noDevice`, `.libraryUnavailable(_:)`; `isReady`. | `MetalAccelerator` | O(1) | O(1) |
| `MetalReducedCostScan` | Actor; the pricing kernel. `scan(costs:duals:weights:eligibility:limit:)` scores every column on the GPU and returns the best `limit`; `scores(costs:duals:weights:eligibility:)` returns the raw scores; `matrix`, `rows`, `columns`, `dispatches`. | `ReducedCostScanning`, `PricingEligibility`, `Simplex` | One GPU pass over the z nonzeros, plus O(m + n·log(limit)) on the CPU to convert the inputs and pick the candidates | The static copy, plus O(m + n) per call in flight |
| `MetalBatchedActivity` | Actor; the feasibility screen. `evaluate(points:count:tolerance:)` flags the points whose row activities stay within the bounds; `activities(points:count:)` returns the activities; `matrix`, `rowLower`, `rowUpper`, `columnLower`, `columnUpper`, `rows`, `columns`, `dispatches`. Never rejects a point that is feasible in exact arithmetic: where single precision cannot hold the computation (magnitudes of 1e30 or more) a point is let through unscreened, and a row bound beyond ±3e38 is never the reason for a rejection. | `BatchedActivityEvaluating`, `Heuristics`, `BranchAndBound` | O(points·z) on the GPU plus O(points·n) packing; at most 1,024 points per dispatch | The static copy, plus at most 64 MB of scratch per dispatch |
| `PolicyBoundActivityEvaluator` | The activity kernel behind the size thresholds, checked on every call: `kernel`, `policy`, `nonzeros`, `evaluate(points:count:tolerance:)`. | `MetalBatchedActivity`, `KernelThresholds`, `MetalPolicy` | As the kernel, or O(1) when under the threshold | As the kernel |

## 3. Risk assessment

For someone deciding whether to put this package in an app. Likelihood and impact are
judgements; the evidence column says what they rest on.

| # | Risk | Likelihood | Impact | Evidence | What limits it, what to do |
|---|---|---|---|---|---|
| 1 | **A wrong or failed answer on a model unlike the tested ones.** Simplex and interior point are floating-point algorithms with tolerances. | Medium | High | Correctness was checked on 13 netlib LPs (at most 444 × 534), 10 MIPLIB 3 instances (at most 331 rows, 319 columns), instances built with a known optimum, by enumeration on small integer models, and on ill-conditioned LPs built on the Hilbert matrix. That last family already found one wrong answer class in this version (defect 8, fixed) and marks the edge: up to a condition number of about 1e10 the solution is recovered; beyond it the point is not, and the objective is right only when the optimal duals are moderate, as they are in that family and not in general (defect 9). Nothing larger than the corpus was checked. | Read the status before the values, and the warnings after: an ill-conditioned optimal basis is reported. An `.infeasible` or `.unbounded` result of `Simplex` carries a ray that can be checked independently; `CompiledLP.maxViolation(at:)` checks a point; `Conditioned` reports scaling and conditioning problems; solving once more with a different engine (`InteriorPoint` after `Simplex`, or the reverse) cross-checks the answer. |
| 2 | **The model outgrows the engines.** | High above a few thousand rows | Medium: time limit reached, or memory | The basis is a dense LU up to 1,500 rows (O(m²) memory, O(m³) per refactorization) and Accelerate's sparse QR above; there is no sparse LU. The largest LP solved end to end is 2,000 × 20,000 (0.14 s to 3.6 s by engine). | Always set `timeLimit`. Measure on a model of production size before committing. `Automatic` switches to the interior point above 4,000 rows. |
| 3 | **A hard integer model does not close.** | High on hard instances | Medium: `.feasible` with a gap, or `.noSolution` | Branch and bound has no cutting planes and a small presolve; CP-SAT improves the objective one incumbent at a time. Measured only on ten small MIPLIB 3 instances; `stein45` (331 × 45) already takes 16 to 20 s. | Set `timeLimit` or `nodeLimit`, and read `bound` and `BranchAndBoundAnalysis.gap` to know how far the incumbent may be from the optimum. Try both `BranchAndBound` and `CPSAT` on pure integer models. |
| 4 | **Memory pressure on a phone.** iOS ends a process that exceeds its allowance; that is not an error the app can catch. | Medium for integer models | High: the app is terminated | The benchmark run peaked at 1.16 GB resident after the branch-and-bound section on a 24 GB Mac. The budget counts open nodes and learned clauses, not the working storage of an LP solve, and nothing was run on an iPhone. | Set `memoryBudgetBytes` explicitly on iOS instead of relying on the default quarter of the remaining allowance; set `nodeLimit`; test on the smallest supported device. |
| 5 | **Platform and toolchain gaps.** | Medium | Medium: a build failure or a behaviour difference found late | Built and run with Swift 6.4 on an M3 only. iOS and Mac Catalyst are compiled but were never executed, on a device or in a simulator; Intel was never run; the Swift 6.0 to 6.3 path, which needs an experimental feature flag, was never compiled. | Run the test suite on the target device and toolchain before relying on it. |
| 6 | **Deprecated Accelerate entry points.** | Low in the near term | Medium: one target to port | The package calls the legacy CLAPACK and CBLAS symbols, which Apple has marked deprecated since iOS 16.4, because its floor is iOS 15. | All such calls sit in one C target, `CLAPACKShim`. Raising the floor to iOS 16.4 allows the new interface. |
| 7 | **Slow solves when the app is busy.** | Medium | Medium: latency | Workers are tasks on Swift's cooperative pool. In a debug build, branch and bound on `flugpl` took 0.07 s on its own and 34 to 50 s while the rest of the test suite ran in parallel. With other builds loading the machine five to eight times over, the release benchmark's cancellation latency rose from a worst case of 4.4 ms to a p99 of 57 ms and a worst case of 124 ms. | Run one solve at a time, or give each its share with `SolveContext.threads`; keep long CPU-bound work off the pool while a solve runs. |
| 8 | **Results differ between runs.** Parallel search explores in a different order each time. | Certain for parallel search | Low, unless a test compares solutions or timings | Node counts, timings and, when there are several optima, the solution returned vary; the objective agrees within the gap. | `deterministic: true` on `BranchAndBound` and `CPSAT` runs a single worker with a fixed seed. Compare objectives, not solutions. |
| 9 | **A value read from a solve that has none.** | Medium | Medium: a number that means nothing flows on | `Solution.value(of:)` does not look at the status. It returns 0 when the analysis has no primal array or the variable is not in the model, and otherwise whatever the array holds — and a `Simplex` result that is infeasible, unbounded or stopped still carries its last iterate there. | `status.hasSolution` is the only guard; check it before reading any value. |
| 10 | **"Optimal" taken as exact for an integer model.** | Medium on large objective values | Low to medium | `.optimal` means incumbent − bound ≤ max(1e-6, 1e-4·max(1, abs(incumbent))): the larger of the two gaps, so an incumbent of 1,000 with a bound of 999.95 is optimal. CP-SAT's gap cannot be changed and is the relative one alone, incumbent − bound ≤ 1e-4·abs(incumbent): its objective moves in whole steps (1 for integral costs, 10⁻ᵈ for costs with d decimals), so its proof is exact while the objective stays below 10⁴ steps, however small the costs. | Pass a tighter `Gap` to `BranchAndBound` when the exact optimum matters; for CP-SAT, keep objective values below 10⁴ steps (10⁴ for integral costs) or use `BranchAndBound`. |
| 11 | **The API changes.** | High until a release is tagged | Low to medium: source breaks | No tagged release; a large public surface, much of it building blocks; two defaults already differ from the specification (the CP-SAT LP propagator, the Metal thresholds). | Depend on the types of sections 2.1 to 2.5 rather than on the building blocks, pin a revision rather than the branch, and expect renames until a release is tagged. |
| 12 | **A file from an untrusted source.** | Low to medium | Medium: the process stops | The MPS and LP readers are tested on the corpus files, golden files and malformed inputs, which yield `SolverError.invalidModel`. They were not fuzzed, and a violated precondition in Swift traps. | Validate or sandbox files that come from outside. |
| 13 | **A debug build mistaken for the real speed.** | High during development | Low | A package builds with the app's configuration. Search is about two orders of magnitude slower unoptimized: CP-SAT on `mod008` took about 50 s in the debug test suite against 0.26 s in release. | Judge performance in a release build only. |
| 14 | **The GPU tier adds risk without a return.** | Low | Low | The pricing kernel's speed-up over the CPU ranged from 0.35× to 2.30× over eleven runs, and its automatic threshold (3,000,000 columns) is 150 times the largest problem solved end to end here. The feasibility screen has a much lower one — batches of 64 points on 100,000 nonzeros — so a MILP of that size solved through `Automatic`, `Portfolio` or `Conditioned`, which attach the tier, sends its rounding batches to the GPU at every node; that path was never measured. When the shader library is not precompiled, the first use compiles it. | `MetalPolicy.off` keeps the tier off; `.automatic` does so only below those sizes. Correctness does not depend on it. |
| 15 | **An interleaving the tests never produced.** Parallel search has logic that depends on the order in which workers reach the shared tree. | Low | Unknown by nature; wasted work in the one case found | Thread Sanitizer finds data races, not ordering mistakes. One was found while this page was being written: a node whose LP had failed three times could be handed to a second worker before the tree closed, and that worker repeated the attempt. The result was not affected, and it is fixed. What stands against others: 10,000 random trees with random cancellation, twenty identical deterministic runs, and the published optima reached with both node engines. | Set `timeLimit`, which ends a search whatever state it is in; use `deterministic: true` where one worker is fast enough. |

## 4. Known defects and limits

### Defects

Behaviour that falls short of what the specification or common sense expects.

1. **CP-SAT needs its LP propagator to close two of the seven pure-integer MIPLIB 3
   instances.** `CPSAT(lpPropagator: false)`, the configuration the specification defaults to,
   stops at the 60 s limit on `mod008` (329 against an optimum of 307) and on `p0201` (7675
   against 7615). The default here is `lpPropagator: true`, which closes all seven; that
   default is itself a deviation from the specification.
2. **The Metal pricing kernel does not meet its acceptance criterion.** It was to be at least
   1.5× faster than the CPU at 200,000 columns; it is slower there (0.35× to 1.23× over eleven
   runs) and only sometimes faster at 1,000,000. The remedy the specification prescribes was
   applied: the automatic threshold is 3,000,000 columns and 6,000,000 nonzeros, not 50,000
   and 500,000.
3. **The memory budget does not cover a single LP solve.** `memoryBudgetBytes` bounds open
   nodes, learned clauses and the conditioning analyzer's factorization; the GPU buffers are
   held to a quarter of the available memory whatever the setting. A dense basis (8·m²
   bytes), a sparse QR factor or dense normal equations are allocated whatever the budget
   says, and `Simplex` and `InteriorPoint` never return `.memoryBudget`.
4. **Branch and bound slows down sharply on a busy cooperative pool** (risk 7). Every node
   crosses an actor; when other work occupies the pool those hops queue.
5. **Unoptimized builds are slow out of proportion** (risk 13).
6. **`Solution.value(of:)` cannot tell a value from the absence of one** (risk 9).
7. **The interior point never decides infeasible or unbounded by itself.** Its iterations
   return no `.infeasible`, no `.unbounded` and no certificate, for any model. Without a
   homogeneous self-dual embedding they can only notice that they do not converge, and a
   feasible, bounded model that is ill-conditioned or has very large magnitudes looks the same
   to them. With `crossover: .lite` (the default) the simplex then decides from the last
   iterate: the answer is a vertex, `.infeasible` with a certified dual ray, or `.unbounded`
   with a primal ray (both in `analysis.crossover`). `InteriorPoint(crossover: .none)` answers
   `.numericalFailure` ("the interior point did not converge …") in all three cases, and at
   iteration 0 when a right-hand side, a cost or a finite bound is of the order of 1e12 or
   more; a simplex solve of the same model decides it and returns the certificate. Only when
   no column can move and a row is violated does it answer `.infeasibleOrUnbounded`. A run
   that reaches `maxIterations` first is a limit, not a verdict: `.noSolution(stoppedBy:
   .iterationLimit)` with either setting, and the simplex is not asked. An `.infeasible` or
   `.unbounded` that presolve decides (a row that cannot hold, an empty column that improves
   forever) comes without a ray.
8. **Fixed in this version: ill-conditioned LPs answered wrongly.** On LPs built on the 8 × 8
   Hilbert matrix, whose only optimum is x = (1, …, 1), the first build returned `optimal`
   from every simplex configuration at a point up to 2.1 away from it — feasible and optimal
   within 1e-7, on a neighbouring basis — and `infeasibleOrUnbounded` from the interior
   point; with the feasibility tolerance lowered to 1e-10 the dual simplex even answered
   `infeasible`. The simplex now ends an unlimited run with a second look at tolerances near
   1e-10, takes a small pivot before it concludes "infeasible" or "unbounded", and keeps the
   tolerances in proportion; the interior point hands a stall to the simplex. Up to order 8
   every LP strategy returns the solution to about 1e-6 (section 5). A later check found
   the same wrong verdict on other inputs (an equality system of condition 1.5e9, unscaled
   Klee-Minty cubes): the simplex concluded "infeasible" when it could make no progress, and
   returned a dual ray that proved nothing. `Simplex` and `InteriorPoint` now answer
   `.infeasible` with a dual ray only when `CompiledLP.farkasCheck` certifies that ray on the
   problem as given. When it does not, the engine asks its other method, from the all-logical
   basis; if that cannot settle it either, the answer is `.numericalFailure` with a warning.
   A ray that certifies only within the last places the rows are stored to is no proof
   either: where it no longer certifies once the sides of every row are moved out by four
   units in the last place of the row's terms (and by no more than the feasibility
   tolerance), the method runs once more on those sides and that run's answer is the answer,
   with a warning.
9. **Beyond a condition number of about 1e11 the point cannot be trusted, and the objective
   only when the optimal duals are moderate.** From order 9 of the same family the answer is
   still `optimal` and feasible, and right in its objective to 1e-11, but that accuracy is the
   family's: its objective is c = Hᵀ·1, so the optimal duals are all 1, and the error of the
   objective is the duals times the row residuals (cᵀx̂ − cᵀx* = yᵀ(H·x̂ − b)). With a generic
   objective on the same matrix the duals grow with the condition number, and an answer that
   is `optimal` and feasible within the tolerances can be wrong in the leading digits of its
   objective. In both cases the point need not be the solution: the residual that tells the
   neighbouring bases apart is then below 1e-10, where the simplex cannot separate it from
   rounding. (A dense solve of the whole system, which never has to choose a basis, still
   gets five digits at order 9 and three at order 10; at order 12 nothing is left for
   anyone.) The answer carries a warning that the optimal basis is ill-conditioned. Going
   further needs residuals in extended precision.
10. **`InteriorPoint(crossover: .none)` returns an interior point, not the solution.** Its
    `.optimal` is a statement about tolerances only. The point is checked on the model as
    given: every row and bound holds to 1e-7, and its duals prove the objective to within
    1e-8 × (1 + |objective|), up to what the two 1e-7 feasibility tolerances are worth (1e-7
    times the size of the solution and of its duals). There is no vertex, no basis and no
    warning about conditioning. On an ill-conditioned model, or on one whose objective is
    small beside 1 (the gap tolerance is then an absolute 1e-8), such a point can lie far from
    the only optimal solution: 4.5e-3 away on the Hilbert system of order 5 (condition number
    9.4e5), and 0.2 to 0.4 away on its covering and packing forms of orders 5 to 7 with costs
    scaled by 1e-6 (examples from the verification of v0.2). When the residuals stall, as
    they do on a dense system from a condition number of about 1e6, when the iterations do
    not converge, or when the point does not pass that check (bounds of about 1e8 and more),
    the result is `.numericalFailure` and the message says which. The default, with
    crossover, ends at a vertex and is not affected.

### Open findings, not yet fixed

Found while the verification fixes were applied (26 November 2026); each is recorded, with
how to reproduce it, in `verification/implementation/PROGRESS.md` under its number.

- **N-1. The simplex answers `.unbounded` on a problem with a single feasible point.** On the
  Hilbert system `H·x = b` with free columns and a generic objective (not the c = Hᵀ·1 of
  section 5), every simplex configuration and `Automatic()` answer `.unbounded` at order 10,
  and the runs without presolve and scaling already at order 9, although no ray can exist.
  Older than the fixes. `IllConditionedGenericObjectiveTests` records both cases as known
  issues.
- **N-2. CP-SAT reads a row side wrongly when it passes 2⁶³ before the row's common divisor
  is removed.** The side saturates at the Int64 limit before the division, although the
  divided side fits. A binding `≥` side makes the model `.infeasible`, and a binding `≤` side
  is dropped: `2²³·x + 2²⁴·y ≥ 2⁶⁴ − 2²⁴` with x, y integer in [0, 2⁴⁰], which is feasible,
  is answered `.infeasible`. A regression of this version: the previous one solved it.
- **N-3. `MPSFormat.write` turns a crossed range row into a feasible one.** A row with finite
  lower bound above its upper bound, which `LPFormat.read` accepts (`5 <= x + y <= 3`), is
  written with a negative RANGES value, which the reader takes as its magnitude: the row
  reads back as [1, 3].
- **N-4. The MPS round trip loses more than its documentation says.** Besides the second
  bound of a range row, a free row is dropped by the default reader, and a finite bound or
  right-hand side of magnitude 1e20 or more comes back infinite.
- **N-5. A contradicting one-variable constraint is not always reported as infeasible.**
  `CompileOptions.lowerSingletonConstraints` keeps such a constraint as a row, but a crossing
  within the engines' feasibility tolerance is solved as `.optimal`, not `.infeasible` as its
  documentation says.
- **N-6. A stopped crossover can leave an `.optimal` interior point.** When the iterations
  converged and a limit or a cancellation then stops crossover-lite, `InteriorPoint()`
  returns the interior point as `.optimal`, with `crossover` saying `.feasible(stoppedBy:)`,
  when the point holds on the problem as given and its duals prove its objective there within
  the tolerance (the check `InteriorPoint(crossover: .none)` makes). A point that fails that
  check is not returned: the run ends as the crossover ended, in `.noSolution` when it was
  stopped. The `crossover` documentation and section 2.5 say such a run always ends in
  `.noSolution`.
- **N-7. The Hilbert table of section 5 cannot show a NaN.** `HilbertTable` folds its columns
  with `max`, which skips NaN, so an engine that returned a NaN component or objective would
  appear with a finite entry.
- **N-8. A liveness test's message names a limit it never ran.**
  `timeLimitsAreHonouredPromptly` halves its time limit from 0.25 s and stops at 3.9 ms, not
  at the 2 ms its documentation names, and on failure reports 1.95 ms as the last limit
  tried. Whether it passes or fails is not affected.
- **N-9. `InteriorPoint()` does not honour its time limit on large models.** In the MIPLIB
  2017 collection sweep (60 s limit, 2 threads), the interior point ran past 1,500 s on seven
  models of 130,000 to 190,000 rows (`opm2-z10-s4`, `neos-3209462-rhin`, `ns1904248`,
  `neos-4724674-aorere`, `ns1116954`, `sorrell3`, `neos-5081619-ganges`), on this version and
  on the previous one, until the sweep killed the process at 1,620 s. The time goes into one
  call of Accelerate's sparse Cholesky (`SparseSymmetricSolver.factor`, the first
  factorization, for the starting point), which cannot be interrupted: on `sorrell3`
  (169,162 × 1,024, 338,324 nonzeros) it was still in that call at 64 s, using 3.5 GB and
  growing. The "one numeric factorization" in *Cancellation latency* below is therefore not a
  bound in practice: nothing limits the size of that factorization before it starts. No column
  of `sorrell3` reaches the 30 % that triggers the dense-column warning (each holds about
  0.2 % of the rows), so the solve gives no warning either. Found 28 November 2026.

### Limits by design in v0.1

- **Model class.** Linear objective and constraints only. No quadratic terms, SOS sets,
  indicator constraints or semi-continuous variables; the MPS reader rejects those sections.
- **Size.** At most 2,147,483,647 rows, columns and nonzeros (32-bit indices). In practice the
  bound is risk 2, far below that.
- **Linear algebra.** No sparse LU and no Forrest–Tomlin update: the basis is a dense LU up to
  1,500 rows and a sparse QR above, both with product-form updates.
- **Cancellation latency is not constant in the size of the problem.** A cancellation or a
  time limit is seen at the next check of the solve's `WorkGate`. Inside the simplex, the tree
  search and CP-SAT that is about a millisecond. Elsewhere it is one stretch of work that is
  not cut: about four sweeps over the nonzeros while presolve and scaling run (they ask
  between passes), building an engine, one symbolic analysis or one numeric factorization of
  Accelerate's sparse Cholesky, and in the interior point's dense Cholesky 1e9 flops or one
  pass over the m × m matrix. A solve stopped before its engine exists returns
  `.noSolution(stoppedBy:)`. The latencies of §5 were measured on models up to 2,000 × 20,000.
- **Interior point.** No dense-column handling: a column with more than 30 % nonzeros makes
  the normal equations dense (a warning says so). Crossover is the light variant — a crash
  from the interior point, a dual push, then simplex — not a full crossover.
- **Branch and bound.** No cutting planes, no feasibility pump or RINS, and a presolve that
  only tightens bounds. Heuristics are rounding and diving. A model with integer columns
  whose LP relaxation is unbounded is decided, where the ray passes its check, by a search
  for one feasible point (specification v0.2 §9.5): `.unbounded` with that point,
  `.infeasible` where the search proves that there is none, and `.infeasibleOrUnbounded`
  where a limit ends the search first: the caller's, or on a model with an integer column
  that has no bounds the search's own limit on its nodes, which a second warning then names.
- **CP-SAT.** Pure integer and binary models with finite bounds, whose data becomes integral
  when multiplied by a power of 10 up to 10⁶, with bounds and integer coefficients below
  2⁵³, scaled decimal coefficients below 2⁵² and row activities within ±2⁶¹. An integer is
  taken exactly. A coefficient with decimals must be the Double nearest to a decimal with at
  most six places; a computed value such as `0.1 + 0.2` is taken as that decimal within four
  units in the last place while its scaled value is below 2³¹. Any other coefficient is
  rejected with `.unsupported`; none is rounded. A fractional bound of a column rounds
  inward, except that one within the feasibility tolerance of the next integer (1e-7, and
  up to 1e-6 with the rounding of a large value) is that integer. A fractional row side
  rounds inward to the last value that whole points can give the row, except that one
  within 1e-6 of the next such value is read as it (1e-6 times the largest coefficient
  where that is below 1; two units in the last place of the value where that is more;
  always less than half of the row's step). That is the tolerance within which HiGHS reads
  such a side, and branch and bound and the presolve read a row of integer columns the
  same way, so one model has one answer whichever of them gives it. If no integer is left
  between the bounds of a column, the result is `.infeasible`.
  No continuous columns, with or without the LP propagator. No global constraints.
  The objective is improved by linear search, and the optimality gap is fixed.
- **Presolve.** Fixed columns, singleton rows, empty rows and columns, integer bound rounding.
  No duplicate rows, dominated columns or doubleton equations.
- **Results.** "Optimal" is a statement about tolerances, not about the point: feasible and
  dual feasible to 1e-7 (and, after the simplex's refinement pass, to about 1e-10 where
  that can be reached). The simplex applies the tolerances to the scaled problem, where a
  scale factor can hide a violation of any size in the model's units. `Simplex` therefore
  measures an optimal answer on the unscaled problem: where a bound or a reduced-cost sign
  is violated by more than the tolerance times max(1, the sum of the magnitudes of the terms
  it is computed from), it solves the unscaled problem from the basis it reached, says so
  in a warning, and returns what that run concludes. The engines that `BranchAndBound`,
  CP-SAT's relaxation and the interior point's crossover build do not make this
  measurement. A MILP result has no duals. `.optimal` for a MILP means within the
  gap. A branch-and-bound incumbent has exactly integral integer columns, its objective is
  that of the point, and it meets every bound and row of the problem as given, unscaled,
  within 1e-7 in the model's units and in the row's own units (the row divided by its largest
  coefficient, when that is below 1), plus a rounding allowance of 2.2e-12 times the
  magnitudes summed. A row all of whose columns are integer columns is read within 1e-6
  instead, as CP-SAT reads it (see there). A node LP solution within 1e-6 of integrality whose rounded point fails
  this test is branched on; when nothing is left to branch on, the search ends
  `.numericalFailure`. The node LPs themselves are solved on the engine's scaled problem. An
  integer column handed to an LP engine is relaxed, with a warning and not an error.
- **Parallel search is not reproducible** unless `deterministic: true`, which uses one worker.
- **Threads.** `SolveContext.threads` counts the tasks of the package: search workers, the
  blocks of a parallel region, the strategies of a portfolio. Threads that Accelerate starts
  inside one call are outside it. One sparse Cholesky or LDLᵀ factorization of the interior
  point (and so of `Automatic` above 4,000 rows) used about ten times the CPU time of its
  calling thread on the 8-core M3, whatever `threads` said; dense LAPACK up to 3,000 rows,
  the sparse QR and `SparseMultiply` stayed on the calling thread. Apple documents one
  control, the environment variable `VECLIB_MAXIMUM_THREADS`; it is process-wide and is read
  before the first Accelerate call, so it is the app's to set, not the package's.
- **Progress.** `SolveContext.makeEventStream()` keeps the newest 256 events; a consumer that
  falls further behind loses the older ones, never `.finished`. A `progress` callback gets
  every event, one at a time; `Portfolio` queues what its strategies report, so a callback
  slower than they are delays the return of the solve, not the strategies.
- **File formats.** The LP reader needs each section keyword on a line of its own. A range
  row is written to LP format as an equality against an extra `Rg…` column. LP format has no
  list of columns and identifies them by name: an LP file reads back with its columns in
  order of first appearance (objective, constraints, bounds, integer sections), not in the
  model's order, so match columns by name; MPS keeps the order. Fixed-format MPS
  is lossy by nature (eight-character names, twelve-character numbers); free format is the
  default. A free-format file reads back with every number as it was, except in a range row
  whose bounds MPS cannot hold exactly (it stores one bound and the width): there the bound of
  smaller magnitude is exact and the other reads back within 2⁻⁵¹ of its magnitude.
- **Misuse of the building blocks traps.** A `CompiledLP`, `SparseCSC` or `DenseMatrix` built
  with inconsistent dimensions, or a kernel called with mismatched lengths, is a precondition
  failure, not a thrown error.
- **A lower bound above its upper bound is an infeasible problem, not an error.** A
  `CompiledLP` built by hand, derived with `withColumnBounds`, `withRowBounds` or `applying`,
  changed by a `BoundChange`, or read from an LP file (`5 <= x + y <= 3`) may hold `xl > xu` or
  `rl > ru`. `Simplex`, `InteriorPoint` and `BranchAndBound` answer `.infeasible`, with a
  warning that names the column or row; `CompiledLP.firstCrossedBound(tolerance:)` returns it.
  Such a result of `Simplex` has no `dualRay`: no combination of rows proves it, the pair of
  bounds is the proof. A crossing of at most `primalFeasibility · (1 + |lower|)` counts as
  rounding noise and is not reported. `compile()` and the readers still reject crossed
  variable bounds as an invalid model.
- **Platforms.** Apple platforms only.

### Not verified

- **Swift 6.0 to 6.3.** Only Swift 6.4 was used.
- **Any device other than one M3 Mac.** No iPhone, iPad, simulator or Intel Mac ran the code.
  The acceptance criteria of the specification are stated for an M1 MacBook Air, an iPhone 13
  and an iPhone 15 Pro; none was available.
- **The precompiled Metal library.** Only the compile-at-first-use path was exercised.
- **Memory behaviour under an iOS allowance.** The check on a device was not done; an
  automated stand-in runs on the Mac.
- **Exported files in another solver.** LP and MPS exports are read back by this package's
  own readers in the tests (MPS column for column; LP by name, see "File formats"); they were
  not read back by HiGHS or another solver.
- **Models larger than the ones measured**, and solves that run for hours.

## 5. Measured performance

One machine: MacBook with an Apple M3 (8 cores, 24 GB), macOS 27, Swift 6.4, release build.
The tables hold one run of the benchmark on a quiet machine, unless a range over several
runs is given.

```bash
swift run -c release ZTronLPBenchmarks
```

Times are wall-clock seconds. The acceptance column quotes the specification, which states its
limits for an M1; an M3 is faster, so "met" below means met on this machine. The complete
output of the run is in [HANDBOOK.md](HANDBOOK.md#benchmarks).

**How current the tables are.** That run predates the engine changes that fixed defect 8.
After them the benchmark was run twice more, both times while other builds were loading the
machine (load averages of 40 to 60 on 8 cores), so only part of it could be compared:

- *Linear programs:* unchanged. Netlib totals 0.113 s, 0.088 s and 0.038 s against 0.112 s,
  0.087 s and 0.038 s, with identical pivot counts on every instance; the transport LP
  2.07 s, 3.62 s, 0.64 s, 1.06 s and 0.145 s against 2.04 s, 3.62 s, 0.64 s, 1.03 s and
  0.141 s.
- *Search:* not comparable by time — under that load even pure CP-SAT, which the changes do
  not touch, ran up to 40 % slower. By work, which load does not affect: in deterministic
  mode the nine MIPLIB 3 instances other than `stein45` reach the same optima, with LP
  pivots summed over the set within 1 % of what they are with the changes switched off
  (−0.7 % with the primal node engine, +0.1 % with the dual), and CP-SAT's conflicts
  identical on five of the six pure-integer ones.
- *Cancellation latency:* not comparable; the figures measured under load are in risk 7.

### Summary

| Workload | Measured | Acceptance | Result |
|---|---|---|---|
| 13 netlib LPs, primal simplex, cold start | 0.106 s in total | ≤ 2 s | met |
| 13 netlib LPs, dual simplex | 0.088 s in total | ≤ 2 s | met |
| 13 netlib LPs, interior point with crossover | 0.037 s in total | ≤ 3 s | met |
| Transport LP, 2,000 × 20,000, simplex | 0.59 s to 2.78 s by basis and method | ≤ 10 s with both bases | met |
| 10 MIPLIB 3 instances, branch and bound | All optimal; slowest 19.6 s (primal node engine), 15.9 s (dual) | each ≤ 60 s with both | met |
| 7 pure-integer MIPLIB 3 instances, `CPSAT()` | 7 of 7 optimal; slowest 15.0 s | each ≤ 60 s | met |
| The same, `CPSAT(lpPropagator: false)` | 5 of 7 optimal; 2 stop at the 60 s limit | each ≤ 60 s | **not met** |
| Metal pricing kernel against the CPU | 0.99× at 200,000 columns, 2.36× at 3,000,000 | ≥ 1.5× at 200,000 columns, or raise the threshold | not met; threshold raised |
| Cancellation latency, 240 solves | p99 4.42 ms, worst 5.51 ms on a quiet machine; p99 57 ms, worst 124 ms with the machine loaded five to eight times over | p99 ≤ 50 ms | met on a quiet machine, not under that load |

### Linear programs: the netlib set

Pivots and seconds for a cold primal simplex and a dual simplex; iterations, crossover pivots
and seconds for the interior point. Every optimum agrees with the published value to a relative
error of at most 1.3e-11.

| Instance | Rows × columns | Nonzeros | Primal pivots | s | Dual pivots | s | IPM iterations | Crossover pivots | s |
|---|---|---|---|---|---|---|---|---|---|
| `afiro` | 27 × 32 | 83 | 16 | 0.001 | 14 | 0.000 | 10 | 1 | 0.000 |
| `sc50a` | 50 × 48 | 130 | 49 | 0.001 | 49 | 0.000 | 9 | 0 | 0.001 |
| `sc50b` | 50 × 48 | 118 | 49 | 0.000 | 49 | 0.000 | 8 | 0 | 0.001 |
| `sc105` | 105 × 103 | 280 | 99 | 0.002 | 99 | 0.002 | 10 | 6 | 0.001 |
| `kb2` | 43 × 41 | 286 | 58 | 0.001 | 57 | 0.001 | 12 | 0 | 0.001 |
| `adlittle` | 56 × 97 | 383 | 109 | 0.001 | 68 | 0.001 | 12 | 6 | 0.001 |
| `blend` | 74 × 83 | 491 | 89 | 0.001 | 89 | 0.001 | 13 | 4 | 0.001 |
| `share2b` | 96 × 79 | 694 | 107 | 0.002 | 110 | 0.002 | 16 | 14 | 0.002 |
| `stocfor1` | 117 × 111 | 447 | 88 | 0.001 | 107 | 0.001 | 12 | 10 | 0.001 |
| `scagr7` | 129 × 140 | 420 | 164 | 0.002 | 154 | 0.002 | 14 | 0 | 0.001 |
| `beaconfd` | 173 × 262 | 3,375 | 98 | 0.002 | 95 | 0.001 | 12 | 4 | 0.003 |
| `israel` | 174 × 142 | 2,269 | 123 | 0.003 | 108 | 0.003 | 17 | 3 | 0.004 |
| `degen2` | 444 × 534 | 3,978 | 1,011 | 0.091 | 539 | 0.073 | 13 | 127 | 0.021 |
| **Total** | | | | **0.106** | | **0.088** | | | **0.037** |

### Linear programs: a larger one

A random transport problem with 2,000 rows, 20,000 columns and 40,000 nonzeros; every
configuration reaches the same optimum.

| Engine | Pivots or iterations | Refactorizations | Seconds |
|---|---|---|---|
| `Simplex(.dual)`, dense LU basis | 1,000 | 11 | 1.515 |
| `Simplex(.primal)`, dense LU basis | 1,942 | 21 | 2.776 |
| `Simplex(.dual)`, sparse QR basis | 1,000 | 21 | 0.591 |
| `Simplex(.primal)`, sparse QR basis | 1,942 | 40 | 0.949 |
| `InteriorPoint()` | 12 | — | 0.120 |

At this size the sparse QR basis is three times faster than the dense one, which is why it is
the automatic choice above 1,500 rows, and the interior point is faster than either.

### Linear programs: ill-conditioned ones

LPs on the n × n Hilbert matrix, whose only optimum is x = (1, …, 1), in four formulations
(equalities with nonnegative or free columns, covering, packing). The entries are the
largest distance of a returned component from 1 over the four; "dense solve" is what LAPACK
gets from the equation system itself, the best double precision can do without choosing a
basis. Every solve at every order ends `optimal`. The cost vector is c = Hᵀ·1, and
`InteriorPoint()` is the default configuration, with crossover. The last column counts, of
the twelve answers of a row (three engines, four formulations), those whose `warnings` list
is not empty, whatever the warning says: the ill-conditioning warning of defect 9, the
simplex's notice that it solved again without scaling, and the interior point's notices, that
its normal equations stalled and that the columns are dense (§4, "Limits"); on matrices this
dense it attaches the latter to every answer once the order is large enough for the notice
to apply. The table is computed by `HilbertTable` (`ZTronLPTestSupport`), and
`ReadmeHilbertTableTests` compares this page with it on every test run: the last column
exactly, the others to a factor of ten, because their digits depend on the machine.

| Order | Condition estimate | Dense solve | `Simplex(.dual)` | `Simplex(.primal)` | `InteriorPoint()` | Objective, worst relative error | Answers with a warning |
|---|---|---|---|---|---|---|---|
| 3 | 7e2 | 1e-15 | 7e-15 | 9e-15 | 9e-15 | 1e-16 | 0 of 12 |
| 4 | 3e4 | 5e-13 | 5e-13 | 6e-13 | 5e-13 | 3e-16 | 4 of 12 |
| 5 | 9e5 | 6e-12 | 6e-12 | 8e-12 | 6e-12 | 1e-16 | 4 of 12 |
| 6 | 3e7 | 5e-10 | 6e-10 | 6e-10 | 4e-10 | 2e-16 | 4 of 12 |
| 7 | 1e9 | 5e-9 | 2e-8 | 3e-8 | 4e-8 | 2e-16 | 12 of 12 |
| 8 | 3e10 | 1e-6 | 4e-7 | 9e-7 | 8e-7 | 3e-16 | 12 of 12 |
| 9 | 1e12 | 3e-5 | 1 | 1 | 1 | 8e-13 | 12 of 12 |
| 10 | 4e13 | 9e-4 | 1 | 1 | 1 | 8e-12 | 12 of 12 |
| 11 | 1e15 | 3e-2 | 1 | 1 | 1 | 2e-13 | 12 of 12 |
| 12 | 4e16 | 6e-1 | 2 | 2 | 3 | 6e-13 | 12 of 12 |

Where an engine's entry is of the size of the dense solve's, the engine is as accurate as
double precision allows. Where it is of order 1, the engine has returned a point that
satisfies every constraint and has the right objective but is not the solution, and says so
(defect 9); the objective is right because of this family's cost vector and need not be for
another one. A count in the last column above what the distances explain is the notices
described above; they do not say that the answer is inaccurate. With
`InteriorPoint(crossover: .none)`, which is not in this table, the point is checked on the
model as given and may be far from (1, …, 1) even at an order where these columns are exact
(defect 10). Before the fix of defect 8 the
simplex columns read 1 from order 7 on, and at order 8 the interior point answered
`infeasibleOrUnbounded`.

### Mixed-integer programs: branch and bound

The MIPLIB 3 set with the default search and both simplex methods at the nodes. All twenty runs
prove the published optimum.

| Instance | Rows × columns | `Simplex(.primal)` nodes | LP pivots | s | `Simplex(.dual)` nodes | LP pivots | s |
|---|---|---|---|---|---|---|---|
| `p0033` | 16 × 33 | 915 | 8,005 | 0.02 | 733 | 5,538 | 0.01 |
| `stein27` | 118 × 27 | 4,383 | 27,247 | 0.19 | 4,149 | 18,430 | 0.16 |
| `stein45` | 331 × 45 | 55,254 | 555,548 | 19.63 | 54,744 | 343,009 | 15.92 |
| `enigma` | 21 × 100 | 2,674 | 93,600 | 0.09 | 5,001 | 157,026 | 0.15 |
| `lseu` | 28 × 89 | 31,697 | 127,732 | 0.39 | 30,930 | 77,318 | 0.36 |
| `mod008` | 6 × 319 | 5,229 | 37,547 | 0.11 | 6,630 | 30,111 | 0.13 |
| `flugpl` | 18 × 18 | 3,066 | 3,693 | 0.02 | 2,938 | 3,390 | 0.02 |
| `egout` | 98 × 141 | 5,784 | 60,903 | 0.49 | 5,602 | 41,026 | 0.43 |
| `misc03` | 96 × 160 | 667 | 35,409 | 0.27 | 1,214 | 34,441 | 0.27 |
| `p0201` | 133 × 201 | 550 | 36,101 | 0.30 | 503 | 23,647 | 0.27 |

The primal node engine, the default, takes between 0.60 and 1.65 times the LP pivots of the
dual one. Node counts and times of a parallel search change from run to run (risk 8).

The LP pivot counts above, and that ratio, were measured when `lpIterations` counted 25
pivots for every strong-branched candidate, whatever its two probes took. It now counts the
probes' own pivots, so these two columns are too high by an amount that is the same for both
engines, and they are to be measured again. Node counts and times are not affected.

### Pure integer programs: CP-SAT

The seven pure-integer instances of the same set, with a 60 s limit.

| Instance | `CPSAT()` conflicts | LP solves | s | `CPSAT(lpPropagator: false)` conflicts | s |
|---|---|---|---|---|---|
| `p0033` | 1,354 | 390 | 0.00 | 2,108 | 0.00 |
| `stein27` | 88,896 | 2,977 | 0.08 | 85,589 | 0.07 |
| `stein45` | 10,880,368 | 9,947 | 15.02 | 10,746,972 | 14.98 |
| `enigma` | 923 | 184 | 0.00 | 1,317 | 0.00 |
| `lseu` | 71,226 | 24,517 | 0.23 | 644,452 | 1.19 |
| `mod008` | 15,252 | 12,019 | 0.22 | 4,096,690 | 60.00, stopped at 327 (optimum 307) |
| `p0201` | 124,426 | 7,231 | 0.56 | 28,562,236 | 60.00, stopped at 7675 (optimum 7615) |

### The Metal pricing kernel

One pricing scan — reduced costs of every column and the 64 best candidates — on the GPU
against the CPU. In every run the 64 candidates were the ones double precision picks.

| Rows × columns | Nonzeros | CPU ms | Metal ms | Speed-up, this run | Over eleven runs |
|---|---|---|---|---|---|
| 5,000 × 200,000 | 400,000 | 0.409 | 0.413 | 0.99× | 0.35× to 1.23× |
| 10,000 × 1,000,000 | 2,000,000 | 2.373 | 1.353 | 1.75× | 1.08× to 1.89× |
| 20,000 × 3,000,000 | 6,000,000 | 7.876 | 3.336 | 2.36× | 1.17× to 2.30× |

The kernel's time depends on the state of the GPU when it is called, hence the spread.

### Cancellation latency

Time from cancelling the task to `solve` returning, 40 solves per configuration. Only a solve
that was still running when it was cancelled has a latency ("Measured"); the quantiles are
over those.

| Configuration | Measured | Interrupted mid-solve | p50 ms | p99 ms | Worst ms |
|---|---|---|---|---|---|
| `Simplex(.primal)` | 34 | 34 | 0.40 | 1.03 | 1.03 |
| `Simplex(.dual)` | 35 | 34 | 0.48 | 1.93 | 1.93 |
| `InteriorPoint()` | 25 | 8 | 0.65 | 5.51 | 5.51 |
| `BranchAndBound()` | 37 | 37 | 0.67 | 1.25 | 1.25 |
| `CPSAT()` | 40 | 38 | 0.49 | 1.17 | 1.17 |
| `CPSAT(lpPropagator: false)` | 40 | 40 | 1.81 | 3.14 | 3.14 |
| All 211 measured of 240 | | | | 4.42 | 5.51 |

### Memory

Peak resident memory of the benchmark process, read after each section. It is cumulative: a
later figure includes whatever earlier sections left allocated.

| After | Peak resident memory |
|---|---|
| The netlib set | 28 MB |
| The 2,000 × 20,000 transport LP | 131 MB |
| Branch and bound on the MIPLIB 3 set | 1,162 MB |
| CP-SAT on the MIPLIB 3 set | 1,162 MB |
| The Metal section (problems up to 20,000 × 3,000,000) | 1,360 MB |

### Building and testing

| | Measured |
|---|---|
| Clean debug build of the package and its tests | about 22 s |
| The whole test suite, debug build | 4 to 5 minutes |
| Tests | 546 in 13 targets, debug build. The release run of eight targets (core, simplex, interior point, branch and bound, CP-SAT, facade, integration, liveness) passes with three recorded known issues: defect 1 (`CPSAT(lpPropagator: false)` stops at the limit on `mod008`) and two cases of a false `.unbounded` from the simplex on the Hilbert matrices of orders 9 and 10 with a generic objective (`IllConditionedGenericObjectiveTests`) |
| Thread Sanitizer | No reports on the simplex, interior-point, branch-and-bound, CP-SAT, facade, integration and liveness targets, in a debug build: the twelve slow MIPLIB cases of the integration target are skipped there (and reported as skipped), so the sanitizer has not seen them |
| Tests that measure wall-clock time | Several full debug runs were made while other builds saturated the machine (load averages from 35 to 250 on 8 cores). Two tests failed in them and pass on their own, three times out of three: a timer that must not fall more than 50 ms behind while every core solves (it fell 53 and 75 ms behind), and a CP-SAT run that must have started searching within 0.3 s. Every other test passed in those runs. A full debug run of the same sources on 18 November 2026 was green: all 546 tests, in 250 s |

### What these numbers do not say

They come from one machine and from small instances. They say nothing about an iPhone, about
an M1 — the device the acceptance criteria name — or about models larger than 2,000 × 20,000.
Section 3 treats each of those as a risk.
