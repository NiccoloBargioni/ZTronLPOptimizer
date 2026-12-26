# Addendum to `brief-repair.md` (2026-12-22, the restart)

Read `brief-repair.md` first; this page only says what has changed since it was written on
2026-12-20. Where the two differ, this page holds.

1. **The proofs are done and compiled** (Lean 4.36.0, exit 0, no `sorry`; committed):
   `R/lean/BoundRulesAsBounds.lean`, sections E and F; read `R/lean/REPORT-repair.md` before
   you write code. Two statements of the Lean brief were refuted, and the true forms carry one
   more hypothesis each. For the code they mean two guards, which must be there; check each by
   reading and by a test, and report what you find:
   - **E3** (`fixing_forced_needs_consistent_bounds`): fixing the forced integer columns is
     only right where the value each column is fixed at lies within that column's own bounds.
     Part A's "existing guard (crossed bounds)" is that hypothesis. Confirm with a test that a
     forcing row over a column whose bounds cross is not fixed by `forcingRowsAsBounds()`
     (green before and after, if the guard is there; if it is red, that is a finding: stop
     part A's repair there and report before going on).
   - **F2** (`dominated_fix_needs_l_le_u`): P4 fixing a column at its bound u keeps the
     optimum only where xl_j ≤ u_j. Confirm by reading `dominatedColumnsAsBounds()` and by a
     test that a column whose bounds cross is not fixed by it (same rule: green is a
     confirmation, red is a finding in a bare failing test in
     `PresolveM2FindingTests.swift`, no repair).
   - **`end_check_keeps_opt`** is the theorem behind part B's end check: a run that keeps the
     optimum with sides freed, and whose freed sides are all still redundant over the final
     box, keeps it with the sides given back. `restoring_alone_is_not_enough` (F3) is why a
     side that fails the check is not simply given back.
2. **`S/pkg` and `R/base` were brought up to the owner's checkout on 2026-12-22** (other
   groups were built since: Feasibility Jump, fix-and-propagate, the simplex hot start, a
   check in the propagator's `undo(to:)`). `S/pkg` builds (debug, warm).
3. **The lists of names failing before the repair were made again on 2026-12-22**:
   `R/logs/core-names-before.txt` (69 names; log `R/logs/core-before.log`) and
   `R/logs/bb-names-before.txt` (176 names; log `R/logs/bb-before.log`). They now CONTAIN
   the reviewer's four tests (the files are in the package), so the expectation of part D
   is: gone from the branch-and-bound list, the reviewer's two search tests
   (`p3KeepsAnIntegerPointThatTheRowsRoundingSizeSlackAdmits`,
   `aRowFreedByP2StaysHeldWhenALaterRuleMovesAColumnOutOfTheBox`); new, nothing; the Core
   list unchanged but for names of your own findings, if any. The lists of 2026-12-20 are in
   `R/logs/old-2026-12-20/`.
4. The Core target runs in about half a minute and the branch-and-bound target in under two
   minutes, once built: part D is cheap, run it.
5. Save as you go: after each part, write its section of `R/authors/report-repair.md`, so
   that a stop loses nothing.
