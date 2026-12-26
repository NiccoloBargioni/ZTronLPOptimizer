# rep-tre01f: finding F1 of the group review of TRE-01 (repair agent, claude-opus-5-6)

"One model, one optimum; and no "optimal" that is worse than a point the search's own rule admits." Tests
`anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits` (red on 63, 85, 406, 793, 980) and
`oneModelHasOneOptimumWhicheverEngineSolvesItsNodes` (red on 85, 155, 778) of `ReviewTRE01GroupTests.swift`.

## The mechanism, as measured

The rule for incumbents takes a point up to 1e-7 of a row's unit beyond a side. Three places close a part of the search by the
side as written, and by less than that:

1. Rule M1 (`boundTightening`) of the root presolve, with the rounding of an integer column's end behind it: 63 (x5 is read
   [2, 2], and [1, 3] on the sides as the rule reads them), 155 (x5), 406 (x1), 772 (x3), 980 (x3). Rules one at a time, on
   the five: without `boundTightening` no end is lost; `boundTightening` with `integerRounding` alone loses each of them; no
   other rule matters (63: rules P2 and P4 take the upper end too, once M1 has moved the bounds).
2. A node LP, or the LP of a strong-branching probe, that the engine calls infeasible: 778 primal (node 8: a certificate worth
   1.13e-8 as written and -1.14e-8 on the sides as read; the dual simplex finds the leaf's point there, 4.69263909), 793, and
   without the presolve's rules 63, 155, 772, 778, 980.
3. A leaf whose LP point the rule refuses and whose own whole solve says "infeasible": 85 primal (the dual one has a point there
   that the final check's rule takes, -16.7012332).

A fourth, on none of the finding's models: a bound at the cutoff that the same multipliers do not give on the sides as read (six
models of the review's families `cancel` and `wide`, with terms of 1e5 to 1e9 that cancel).

## Counts before anything was built (brief, point 1)

Searches that ended `.optimal` with at least one part closed by less than the rule allows, deterministic, both engines:

| family | `.optimal` searches | open by an end, a node, a probe or a leaf | with a bound as well |
|---|---|---|---|
| planted mixed 1...1000, every default | 1,258 | 108 (55 models): 64 ends, 40 probes, 3 leaves, 1 node | 125 |
| the same without the presolve's rules | 1,295 | 82 (42 models): 73 probes, 7 leaves, 2 nodes | 82 |
| 1,300 healthy models | 2,200 | 2 (one model, `pureint-166`) | 11 (seven models) |
| the review's own family, 300 models | 480 | 11 (six models) | 13 |

Every `.optimal` that was worse than the own rule's optimum had a mark (planted 54, without rules 46, the review's hostile families
74, twelve of these by a bound alone).

## What was built

`Sources/ZTronLPBranchAndBound/RuleReading.swift` (new), and edits of `TreeSearch.swift`, `BranchAndBound.swift`, `Constants.swift`
of that target. No presolve file changed, no public declaration, no new event.

- `CompiledLP.withSidesAsAdmitted`: the problem with its sides where the rule reads them (the sides of `ownrule.py`).
- `RuleReading`: the search asks the same evidence on that problem as it closes a part (the certificate, the multipliers of the
  bound, the ends of the root presolve). Where all of it holds the answer is what it was, and nothing else is run.
- `BranchAndBound.bestAdmitted`: where a part is open, or where the point was of the wider rule and refuted (model 52), one more
  search, on the problem with its sides moved out, with the answer in hand as the objective to beat and every point judged on
  the problem as given. Better point: that is the answer. Nothing better: the answer stands. Neither:
  `.feasible(stoppedBy: .searchExhausted)` with the best point, and a warning.
- `TreeSearch.offerFromInside`: a leaf of that search whose point the engine put beyond the rule (its own 1e-7 comes on top) is
  solved again with its integers fixed, its sides at 0.95 (then 0.5) of the allowance, in units 128 times finer.

## Measured and not built

- The part for rounding of the rule (2.2e-12 of the size of the terms) in the moved sides: 14 models of `cancel` and 4 of
  `wide` then left values on which the reference and HiGHS agree.
- A second search after every answer: the same answers on every family (hostile 4,400 searches, planted 2,000 and 2,000, healthy 2,600,
  own 600), for 70 % more time on the healthy models.
- Parts that the tree drops by the bound of their parent, by the largest loss of a branched node's bound: marked 18 more healthy
  searches and every model of MIPLIB 3 that has an incumbent, and found nothing.
- One tolerance of 1e-6 for node LPs and incumbents: rejected before this pass, not tried again.
