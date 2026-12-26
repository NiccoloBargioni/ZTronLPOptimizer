# rep-search5: G and E, the fifth repair pass of the search. Model id: claude-opus-5-6

State 03:10 UTC 24 Dec: both repaired, 5 of 5 builds used, last build (5) is the kit's tree without the probe.

## Cause
- G (trace, logs/probe/ge-before.jsonl): the presolve freed row 1 (P2) and then fixed x_2 at 0 (P4), which only that row kept off its bound.
  At x_1 = 3 the node LP ends on (-9e-8, 3, 0, 1.00000009); the rule for incumbents, asked of the searched problem, takes it; the final check
  refuses it on the model (9e-5 at a side of 0, limit 1e-6). The previous pass's reading holds, with one addition: the freed side given back alone
  is not enough, x_2 has to have its bounds back too.
- E (exact arithmetic, authors/scratch/py/ecert.py): the reduced root's ray certifies the model as given by 2.2e-8 and, with the sides moved out by
  4 units in the last place of the rows' terms, not at all (-2.2e-7).

## Repair
- TreeSearch.isFeasible: a point is judged with the freed sides given back; what only a freed side refuses is taken where the final check passes it.
- TreeSearch.solveWhole(withFreedSides:): a leaf whose point only a freed side refuses is solved whole on the problem with those sides.
- CompiledLP.givingBackFreedSides(of:) (IncumbentRule.swift): that problem.
- BranchAndBound.runSearch: the reduced root's "infeasible" is asked of the model (Simplex.reducedClaimIsWithinRounding, now also in a package form);
  within rounding: one search as with .boundsOnly, by the path that a reduced search without a point has since the third pass.

## Three variants of G, measured on 600 models built with freed rows (freed.jsonl; HiGHS in highs-freed.txt), default search, primal / dual
| variant | failures of 24 / 25 left | optima lost (now feasible or worse) | whole solves, all four runs |
| 1. the rule for incumbents at the freed side too (what the parent finding asks) | 0 / 0 | 58 / 53 of 543 | 753 |
| 2. the final check's rule there, every whole solve with the freed sides | 0 / 0 | 7 / 0 | 382 |
| 3. kept: as 2, whole solve with the freed sides only where such a side refuses the point | 0 / 0 | 0 / 0 | 385 |

## Counts
- 30,600 runs before and after (7 families, default and .reduce, primal and dual): 56 answers moved: 54 failures (49 now optimal, 5
  `.feasible(searchExhausted)`) and E's two. The other 30,544 are the same to the last bit, point and objective.
- logs/moved-answers.txt: each with HiGHS's.
- py/range.py: every .optimal of the freed family (2,052) lies between the optimum over the sides moved out by 1e-6*max(1,|side|) and the one over the
  sides as given, but for model 95, where HiGHS counts x_1 = 3.99999999991 as whole; ours, -6, is the exact optimum.
- E's question asked of the infeasible reduced roots of the families, 346 with the primal simplex and 349 with the dual: "within rounding" for 2 each: lpbig 66
  (E) and parallel 510, which the second search calls infeasible again, as the default search does (a second root and a warning, the only cost seen; HiGHS
  answers 5.0e-4 there with presolve and without: one of the nearly parallel models of the spec's item 80, not of this pass). Asked over the bounds as given,
  without those the presolve tightened, it would be 4 (logs/probe/gate-4.jsonl).
- 2 models (freed 49, 138) keep their answer and take 4 to 10 iterations more: a leaf of theirs is solved whole now.

## Tests
- green-after.log: G and E green, SearchRepair5Tests 13 of 13, RowSideRoundingTests 13 of 13. Red: the parent (as written, see above), the two known reds of
  the file, and the new finding (behind .reduce).
- bb-filter-after.log against bb-filter-before.log: 276 tests for 262; gone G and E; new the finding, and searchesWithAnUnresolvedLeafAgree (thread order;
  red in the session's own lists of the state before me; no presolve there, so nothing of this pass runs).
- neighbours-after.log: 258 tests of 56 suites round the changed code; 53 red, each in the session's whole-bb-after-tre03-spx2-names.txt.

## Not done, not checked
- release build, MIPLIB, the whole target, time on large models; an "infeasible" at a node inside a reduced tree is not asked;
  with .reduce the model of G still ends .feasible at -2 (new red test).
