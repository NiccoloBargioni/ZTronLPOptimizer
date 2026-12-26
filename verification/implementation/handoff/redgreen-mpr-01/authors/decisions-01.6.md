# Step MPR-01.6 (the session, 2026-12-22)

Steps 3, 4 and 5 are applied to the owner's checkout; the package holds kit `MPR-01.5`
(step 5 added one test, `theReducedOptimumExpandsToAnOptimum`; the filter has 81 tests).
Build step 6 now, as the brief's row and reading 6 say, with the brief's rules (tests first
and seen red, 8 minutes hard stop, kit `zsh S/snap.sh MPR-01.6`).

1. `Presolve.hasDualPostsolve` (public, documented): false for a result of mode
   `.reduceMILP`, true otherwise. The three tests of the row: `reduceMILPHasNoDualPostsolve`,
   `anInfeasibleMILPIsCaughtByPresolve`, `anUnboundedColumnIsRecordedInReduceMILP`
   (`.infeasible` and `unboundedColumn` reported as in `.full`: same reason text, same
   column, on a model where both modes meet the same case).
2. Find out by a test what `expandDual` and `expandBasis` do on a `.reduceMILP` result
   (MPR-02.5 will call `expandBasis` for `finalBasis`). Do not change them. If one returns
   something wrong silently (for instance duals for rows whose columns M1 tightened, with
   no step to undo it), that is a finding test in `ReduceMILPFindingTests`, not a repair;
   say what MPR-02 can rely on.
3. One more thing in this kit, outside the row, because step 4 settled it:
   `anIntegerColumnIsNotFixedAtABoundThatIsNotWhole` in
   `Tests/ZTronLPCoreTests/PresolveReviewFindingTests.swift` (PRE-09 finding 5) passes
   since step 4. Move it, its assertions unchanged, into `PresolveMILPTests.swift` (an
   extension `// MARK: - PRE-09 finding 5, settled by MPR-01.4`), bring its comment up to
   date ("Before MPR-01.4 …"), and correct the finding suite's header if it counts its
   tests. Run that finding suite before and after to see that nothing else moved.
4. After the kit: the Core target once (names against before), lint, and the filter in a
   release build.
5. **Your final message: at most 40 lines** (the clock, tests with red and green counts,
   what was built, the answer to point 2, names against before, what you did not check);
   the full text goes into `S/authors/report-01.md` (section "Run 3").
