# Brief: a Lean file for one claim of the fix-and-propagate dive (row FPR-01.4)

The owner's rule for this repository: a mathematical claim that is an assumption, not a
standard theorem, is stated in exact arithmetic and proved in Lean. Row FPR-01.4 of the
specification asserts one in its test, and the author of the step added a second; both were
measured on generated models and neither is proved. You write the file. Nothing else: no
Swift, no change to the repository.

## Where and how

- Write `/private/tmp/claude-501/s/225754098142/scratchpad/heu/lean/FixPropagateCovering.lean`.
  Do not write into `/Users/admin/Documents/ZTronLPOptimizer`; you may read its
  `verification/lean/` for the style of earlier files (`LockCounts.lean`,
  `FeasibilityJump.lean`).
- Core Lean 4.36.0 only: **no Mathlib, no Batteries, no `import` that needs a download.**
  Compile with the binary itself, never the launcher:
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean <file>`
  **Do not call `lean`, `lake` or `elan`** (the launcher downloads another toolchain).
- No error, no `sorry`, no `admit`, no `native_decide`, no `axiom` of yours. End the file with
  `#print axioms` for each main theorem; only `propext`, `Classical.choice`, `Quot.sound` may
  appear.
- **Prove or refute, and never weaken a statement silently.** If a statement is false as
  written, prove a counterexample in the file, then state and prove the nearest true
  statement, and say in the report which hypothesis you added and why.

## The setting

A set-covering system: columns `0…n−1`, each a binary; rows `i`, each a non-empty set `S_i`
of columns, asking `Σ_{j ∈ S_i} x_j ≥ 1`. A *partial assignment* gives each column one of
three states: fixed at 0, fixed at 1, or free (bounds [0, 1]).

The propagator (bound propagation on each row): a row whose columns are all fixed at 0 is
*infeasible*; a row with exactly one column not fixed at 0, that column free, *forces* it to
1. A partial assignment is *closed* when no row is infeasible and no row forces anything
(every row has a column fixed at 1, or at least two free columns).

The dive: start from a closed assignment; repeatedly pick a free column, fix it at 0 or at 1
(either), then propagate to a closed assignment or to an infeasible row; stop when no column
is free.

## The statements

1. **A fixing never fails (the row's claim: `repairMode` stays false).** From a closed
   assignment, fixing any free column at 0 or at 1 and propagating (forcing columns to 1,
   one at a time, in any order, until nothing is forced) never makes a row infeasible, and
   ends closed. (The heart: fixing a free column at 1 changes no row for the worse; fixing
   it at 0 leaves every row that held it with a column at 1 or at least one free column, and
   forcing a free column to 1 can only help.) State propagation as a relation or a function
   with fuel, whichever is cleanest; say which, and what "any order" means in your statement.
2. **The dive ends at a point that satisfies every row (the author's added assertion).** A
   closed assignment with no free column has, in every row, a column fixed at 1; so the
   values satisfy `Σ_{j ∈ S_i} x_j ≥ 1` for every row.
3. **The start.** The all-free assignment is closed exactly when every row has at least two
   columns; with a singleton row `{j}` the first propagation forces `j` to 1 and the result
   is closed (statement 1's argument). So the dive of a covering model with non-empty rows
   never fails from the problem's own bounds. If the generated models can hold a row that
   names one column twice, say whether your statement covers it (a row is a set here).
4. **Where it stops being true (so the claim is not read too widely).** Give and prove one
   small counterexample each: (a) with an empty row the system is infeasible from the start;
   (b) with one packing row added (`x_a + x_b ≤ 1`) beside covering rows, a fixing can fail
   after propagation to a closed state (so the claim is about covering rows only).

## The report (your final message)

For each statement: proved, refuted or changed, the theorem's name, and the statement as it
stands in the file in one line; every hypothesis you added; the counterexamples in numbers;
the compile command and its output.
