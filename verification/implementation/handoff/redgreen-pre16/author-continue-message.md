# The session's answer to the author's stop at step 2 (2026-12-14; the session's decisions, not the owner's words)

1. `attainingColumn(ofStep:in:lp:duals:)` gets `case .mergedColumn: break`, as PRE-14.2
   added `.duplicateRow`: a new case of the step enumeration may be added to an exhaustive
   switch of a test helper; nothing else of the helper changes.
2. `plantedDominatedDuplicatesAreFixed` (PRE-15.4) pinned two things that were true only
   while the merge was not built. Exactly these change, each under a comment "changed at
   PRE-16.2: the merge is built": the P8-alone counts (firings, removed columns, recorded
   steps) equal the dominations plus the merges; the expectation that a
   `.duplicateProportional` column is kept is dropped (the test of 16.2 asserts that it is
   merged). The expectation on the sources stays unless it is false, and then is reported
   before it is touched.
3. `dominatedDuplicatesPostsolve` (PRE-15.5) may be red after step 2 and after step 3, for
   the one reason given (the planted point goes through `reducePrimal` and `expandPrimal`,
   steps 4 and 3). The test is not changed. Kits 16.2 and 16.3 are snapped with that one
   test red, every other test of `PresolveTests` passing, no warning. After step 4 the
   filter is green again without a change to that test, or the author stops and reports.
   The session applies steps 2 to 4 one after the other and names the red test in the
   journal.

Further: a test (or a stated reason) for `impliedFreePromisesHold()` with a merge;
`splitMergedColumn` tested directly at step 3; the stale doc comments repaired (the rule's
option at step 2, the rest at step 6); the order 2, 4, 3, 1 of the four tests stated in the
merge's doc. Step 2's clock goes on from 375 s.
