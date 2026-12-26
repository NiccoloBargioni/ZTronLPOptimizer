
## After the last kit

**Finding tests** (`Tests/ZTronLPBranchAndBoundTests/DualProofFindingTests.swift`, suite
`DualProofFindingTests`, written after kit TRE-02.8 and in no kit; red output in
`logs/TRE-02-findings-red.log`: 4 tests, 4 issues, each premise holds and the one expectation
that states what should hold fails):

1. `aPooledRowKeepsEveryPointTheIncumbentRuleAdmits`: **in my own steps 5 and 7, not
   repaired: it needs a decision** (5b). A point the incumbent rule admits may miss each row
   by its tolerance; a row of a ray is a sum of rows and is then missed by up to Σ|y_i| times
   that, while `tightenExtra` allows one tolerance in the unit of the summed row and step 3's
   relaxation is 1e-9. On three rows `z_i − z_(i+1) − 0.002x ≥ −0.001` the rule admits
   x = 0.50004 and the pooled row puts x ≤ 0.5000003. Every exactly feasible point is kept
   (the proofs, and step 8's test); what can be lost with `dualProofs` on is a point that is
   feasible only within the tolerance. One way: `fromRay` lowers the constant by
   Σ|y_i|·τ·u_i (the tolerance has to reach it: a parameter more than the row gives it).
2. `aRowCleanedAtTheTreesGlobalBoundsHoldsAtEveryFeasiblePoint`: **row TRE-02.3 as worded**
   ("with the global bounds") gives a row that misses a feasible point by 5e-6 once the
   global bounds hold only below a cutoff (`R4d`). Not built so: step 6 cleans at the bounds
   of the problem (3e).
3. `withBothOptionsOnTheModelsOfTheRowsTestLeaveRowsToCheck`: **row TRE-02.8 as worded** looks
   at no row: 0 rows in the pools of the 25 debug models with both options on.
4. `theCommentOnTheDualProofsFlagSaysWhatTheFlagDoes`: **not the group's file**
   (`BranchAndBound.swift`): the comment on `SearchOptions.dualProofs` still says that no code
   stands behind the flag.

**Release run of row 8** (`logs/TRE-02.8-release.log`): RELEASELINE

**Lint** (`bash Scripts/lint.sh`, read only): 46 lines before and after, no difference
(`logs/lint-before.txt`, `logs/lint-after.txt`).

**The names against before.** Core: 88 before, 88 after step 5, 88 after step 7, the same
names each time. Branch and bound: 230 before; after step 7, 229 in the run that counts
(`logs/bb-after7b.log`), no new name, one name gone that moves with the machine's load. The
suites of this group add 22 tests to `DualProofTests` (all pass), 4 to `PropagationTests` (all
pass) and, after the last kit, 4 to `DualProofFindingTests` (all fail, by intent: the names
above are new failing names from here on).

**Open choices, in one list** (each is in its step's section): 1e `InteriorPoint` as node
engine reports no ray; 2 `fromRay` returns an optional (proofs' report); 3e cleaning at the
problem's bounds, not the tree's; 4a equality of rows up to a positive factor and against the
row's largest coefficient; 4d and 7a a mark does not raise `version`, activity goes by a row's
id; 5a the slack of an extra row; 5b the tolerance of a summed row (finding test 1); 6a the
counters are in `TreeSummary` and not in `BranchAndBoundAnalysis`; 7b `dualProofs` alone
closes nodes and hands no tightened bound to the LP; 7c one counter for nodes closed before
their LP; the clock of step 7.

**What I did not check.**
- No search with cut rows in the searched problem (`fromRay` on the problem with its cut rows
  is built and proved, `R3_with_cuts`, and reached by no test: the rig runs no cut loop, and
  `BranchAndBound`'s default is `cuts: .none`).
- No mixed model with `dualProofs` on. F1 of TRE-01 (`nodePropagation` ends some mixed
  models in a numerical failure; `small 27` in the fingerprint is one, recorded as it is) was
  not looked at and nothing of this group is pinned on such a model beyond that line.
- No run with several workers and `dualProofs`; no twenty deterministic runs with it
  (TRE-03.5's test); a deterministic search has one worker.
- The primal simplex as node engine in a whole search with `dualProofs` (its ray is tested
  at the engine, step 1; the searches of the tests use the dual simplex).
- The work limit of the pool pass, the eviction at capacity inside a search, and the
  skipping of `usesCutoff` rows are built and reached by no test (no pool here holds more
  than a handful of rows, and nothing makes a `usesCutoff` row yet).
- A ray that fails the check on the problem as given for a natural reason (1d): none found;
  the count is tested with a wrapper engine.
- The cost of the option on a large model: the copy of the pool per worker, the pass over up
  to 1,000 rows per node, and, with `dualProofs` alone, a queue of all rows that every undo
  writes back (O(m) a node).
- No review, no mutation run, no sub-agent (as the brief has it). Nothing was written
  outside `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`.
