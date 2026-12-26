# What group FPR-01 left for the next author (from its authors' reports and its review, 2026-12-20)

`struct FixPropagateRepair` in `Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift`;
tests in `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift` (6 green) and the
reviewer's `FixPropagateRepairTests+ReviewGaps.swift` (3 green; do not edit it).

## What it is
- `enum FixStrategy { case locks, objective, domain }` (top level, internal).
- `init(lp: CompiledLP, tolerances: Tolerances = .default)`; stores the problem, the lock
  counts and one `LinearPropagator` that is never propagated.
- `preferredDown(column:strategy:) -> Bool`, `order(strategy:attempt:seed:) -> [Int32]`,
  `dive(strategy:attempt:seed:workLimit:) -> (assignment: [Double], repairMode: Bool)`.
- **Purity.** The value is immutable after `init`, and `dive` is a pure function of its
  arguments: it copies the stored propagator, so every dive starts from the problem's bounds
  and pays its own root propagation inside its limit. Two calls on one value are independent.

## What a dive returns
- A complete assignment, every entry finite. Integer entries are the propagator's integer
  bounds (2.9999995 is read as 3). Continuous entries hold the working lower bound at the end
  of the dive (else the upper, else 0): a start value, not a solution.
- `repairMode` has three causes: a double failure of one column, the work limit (a
  propagation that ends `.limit`, or nothing left), and a root propagation that is not
  `.consistent`. A caller cannot tell a root-infeasible problem from the others.
- Out of repair mode is not a proof of feasibility; `IncumbentRule.admits` decides.
- With a work limit of 1 the root propagation ends `.limit`, every integer column gets its
  preferred bound, and `repairMode` is true.
- Attempt 1 can repeat attempt 0: when a strategy's keys are all distinct the two orders are
  equal. `seed` is not read at attempt 0.
- The 100 of 100·nnz is passed by the caller: FPR-02.4 needs it as a named constant under
  `// MARK: - Fix, propagate, repair (§8.4)` in `Constants.swift`.
- The dive takes no `WorkGate` (its loops are bounded by n and its limit) and cannot be
  cancelled partway: tick the gate between dives.

## Open findings (failing tests; do not repair them, do not change those tests)
`FixPropagateRepairFindingTests` (1) and `FixPropagateRepairReviewFindingTests` (3), all low:
a dive on a problem without rows returns in repair mode (100·nnz is 0); after a root
propagation that crosses a column the assignment can lie outside the problem's bounds (only
on problems the propagator proves infeasible; `FeasibilityJump.init` clamps a start point);
the domain strategy decides its direction before propagation; the dive can pass its work
limit by the undo of a failed propagation.

## Proved
`/Users/admin/Documents/ZTronLPOptimizer/verification/lean/FixPropagateCovering.lean`: on
covering rows over binaries a fixing never fails and the dive ends at a point that satisfies
every row; it stops being true with one packing row beside covering rows.

## Test helpers (private to `FixPropagateRepairTests.swift`; append your tests to that suite)
`Row`, `model(rows:cost:lower:upper:integer:)`, `coveringModel(seed:)`,
`integerColumnsAreInside(_:of:)`, `mixedModel(seed:)`. The file imports `ZTronLPTestSupport`
for `SeededGenerator`.
