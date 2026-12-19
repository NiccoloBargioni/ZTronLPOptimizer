# Author of PRE-17.3 (Sonnet 5.5, high): what it reported

Two tests, no source change.

`everyPlantAtOnceReachesAFixedPoint` (`PresolveTests`), seeds 0..<50 with the default rules:
a workspace run with `maxPasses: 20` returns no halt and `workspace.changed == false`
afterwards (the workspace has no pass counter: this is how "a fixed point within 20 passes"
is read); `Presolve.run` with 20 and with 40 passes give the same reduced problem; the
generator's known point, reduced and expanded, is feasible to 1e-9 with the known objective
to 1e-9; `hashingPasses <= 2`; every planted kind has a count above 0 over the 50.

`theExpandedOptimumOfEveryPlantAtOnceHasTheKnownObjective` (`EveryPlantAtOnceEngineTests`,
simplex target; the second round, asked by the session because the row says "the expanded
optimum of the reduced problem"): the instance built again by a copy of `plantingBase`
(a comment says the two must stay the same); the reduced problem solved by the dual simplex
without presolve and expanded: violation at most 2.8e-14, objective within 3.7e-15 relative
of the generator's; the default solve agrees.

Planted and gone from the reduced problem, over the 50: every row (duplicate 87, redundant
113, forcing 100); columns slack 96/96, freeSingleton 92/92, dominated 117/117,
impliedFreeSingleton 111/111, duplicateProportional 93/94, duplicateDominated 94/95 (49
instances carry it), boundedSingleton 27/95 (the kind planted to stay).

The author's doubts and what it did not do:
- It did not look into why one duplicate column of each kind stays.
- The instance of the engine test is a copy of a private helper: nothing but a comment
  keeps the two the same.
- "Removed" means the planted index is gone, by whatever rule.
- Not tested: the 50 instances in modes other than `.full`, or under fewer rules.
- Seen red: the first test with `maxPasses: 1` (95 issues). The engine test was not seen red.
