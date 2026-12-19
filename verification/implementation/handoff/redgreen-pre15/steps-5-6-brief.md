# Group PRE-15, steps 5 and 6: two test-only steps (duplicate columns, rule P8)

You are the agent the rows name for steps PRE-15.5 and PRE-15.6 (Sonnet 5.5 at high
effort). Both steps add tests and nothing else: **no source file changes**. Steps 1 to 4
(the detection and the rule) are built and are in the copy you work in.

## Where you work

Only in `/private/tmp/claude-501/s/665872153694/scratchpad/pre15`. `pkg/` is the package
with steps 1 to 4 in it, built. Never write into `/Users/admin/Documents/ZTronLPOptimizer`.
No network, no downloads, no sub-agents, no git command that changes anything.

- The rule: `pkg/Sources/ZTronLPCore/Model/PresolveRules+DuplicateColumns.swift` (read its
  header first: the four cases and the residual test are there).
- The steps' tests so far: the end of `pkg/Tests/ZTronLPCoreTests/PresolveTests.swift`,
  under `// MARK: - PRE-15.1` to `PRE-15.4`. Your tests go after them, one
  `// MARK: - PRE-15.5: …` and one `// MARK: - PRE-15.6: …`, with the names the rows give.
- `brief/spec.md` has the rows; `brief/notes.md` what the planted columns are
  ("Planted columns", "Duplicates") and how P4's postsolve works ("Dominated columns").
- The author's report of steps 1 to 4: `brief/author-report-1-4.md`.

After each step: `swift test --filter ZTronLPCoreTests.PresolveTests` green in `pkg`, then
`bash /private/tmp/claude-501/s/665872153694/scratchpad/pre15/snap.sh PRE-15.<k>` (once,
right after it is green), and note the minutes. **A step is a 5-minute package with an
8-minute stop**: when a step is not green at 8 minutes, stop there and report where it
stands; do not run past it, and do not start the next step. Keep each test to what its
row claims: no extra families, no extra sweeps.

## PRE-15.5 — the postsolve is PRE-09's

Row: `dominatedDuplicatesPostsolve`: on the 100 instances the reduced cost of each fixed
column has the right sign to 1e-9, duals are feasible and complementary, and the basis has
m basic columns.

- The 100 instances are those of step 2 and step 4 (`duplicateColumnInstance(seed)`), with
  explicit `rules` as step 4's test uses them. The model for how such a test is written in
  this suite is P4's: `dominatedColumnsNeedNoDualRepair` and
  `aDominatedColumnIsNonbasicAtTheBoundItTook` (under `// MARK: Dominated columns (PRE-09)`):
  do as they do to get the reduced problem's optimum, its duals and its basis, and to
  expand them.
- "The right sign": a column fixed at its lower bound has a reduced cost ≥ −1e-9, one
  fixed at its upper bound ≤ 1e-9, the reduced cost computed on the **original** problem
  from the expanded duals.
- Not on nothing: count the columns the rule fixed over the 100 instances and assert the
  count is positive; print the count and the worst reduced cost, the worst dual
  infeasibility and the worst complementarity.

## PRE-15.6 — what must be left alone

Row: `aCheaperColumnWithABoundDoesNotDominate` (both columns stay) and
`integerDuplicatesAreLeftAlone`.

- `aCheaperColumnWithABoundDoesNotDominate`: hand-built pairs, one for each of the four
  cases of the rule's table, with the cheaper column given a finite bound on the side
  that grows its share of z. With `rules: [.duplicateColumns]`: both columns are still
  active after the presolve and no step is recorded. Beside each, the same pair with that
  bound removed is fixed (so the test cannot pass on a rule that never fires).
- `integerDuplicatesAreLeftAlone`: two proportional columns with different cost per unit,
  bounds under which the rule would fix one if both were continuous. With one of them an
  integer column, and with both: no pair in `duplicateColumnPairs()`, both columns stay,
  no step. With both continuous the rule fixes one (the same guard against a rule that
  never fires).

## Rules

- No source file is edited; no existing test is edited. If a test you were asked for
  cannot pass on the code as it is, do not change the code and do not bend the test:
  leave the test stating what should hold, and report it as a finding with the numbers.
- Tests state what should hold, with the measured number in the failure message. No
  locks, no `Thread.sleep`, no `@unchecked Sendable`.

## What to hand back

Your final message is the report (do not write a report file): per step, each test with
its result and what it measured, the minutes; every decision you took that this brief did
not; what you found; what you did not check. The kits are the deliverable: `kits/PRE-15.5`
and `kits/PRE-15.6`, each made by `snap.sh` right after its step was green.
