# PRE-12.4 — the test author's report, as received (2026-12-13)

Agent: Sonnet 5.5 at high effort (the row's author). By the harness: 106,021 tokens, 13
tool uses, 2.4 minutes; its own count about 5 minutes: inside the 8-minute budget. The
brief is `step4-brief.md` beside this file; the test's diff is `kits/PRE-12.4.diff`.
What the agent reports is its own word. The session read the diff, applied it through
the journal and ran it in the checkout (`kits/PRE-12.4-checkout-green.log.gz`): green,
with the same counts.

The test `impliedFreeSingletonsPostsolveInsideTheirBounds` is in
`Tests/ZTronLPCoreTests/PresolveTests.swift` under `// MARK: PRE-12.4`. It passes on all
three rule sets; nothing fails.

It runs the 100 instances (`impliedInstance(seed)`, four planted columns each) under P6
alone, v0.1 + P6 and the default rules, and sends the known optimal pair down to the
reduced problem and back.

| Rule set | Runs | Removed, planted implied | Removed, planted bounded | Removed, planted neither | Runs with a basis checked | Left out (not a vertex) |
|---|---|---|---|---|---|---|
| P6 alone | 100 | 216 | 0 | 11 | 100 | 0 |
| v0.1 + P6 | 100 | 216 | 1 | 11 | 42 | 58 |
| default | 100 | 215 | 3 | 14 | 43 | 57 |

What each assertion checks:

1. The point, for every column P6 removed, whatever it was planted as: the expanded x_j
   within its bounds as given to 1e-9 (measured worst overshoot 0.0 on all three sets);
   the whole point with `maxViolation` of bounds and rows ≤ 1e-9.
2. The duals: feasible (a reduced cost above 1e-9 needs a finite lower bound, one below
   −1e-9 a finite upper bound; the same for row duals), complementary
   (`optimalityViolation ≤ 1e-7`, the helper and threshold of PRE-11.4), every removed
   column's own reduced cost within 1e-9 of 0 (worst measured 4.4e-16), the planted pair
   itself optimal.
3. The basis, in the four forms of `expandBasis`, from the vertex basis of the known
   point: exactly m basic columns, no repeats; every column P6 removed basic and its row's
   logical `.fixed`. With P6 alone all 100 instances are judged; beside other rules a run
   whose point is not a vertex is left out and counted.
4. Not on nothing: at least 100 planted implied columns, counted from `plantedColumns`;
   under P6 alone the removed implied columns equal the planted ones per instance; at
   least 100 removed implied columns per rule set; at least 100 of the 300 runs get a
   basis; the tallies are printed.

Not checked by the agent: the basis on 58 and 57 of the 100 runs of the two larger rule
sets (the known point is no vertex of the reduced problem; the same in
`freeSingletonsComeBackBasic`); the engines on these instances; that the expanded basis
can be factored; the thresholds "≥ 100" are PRE-11's, not derived from this family; the
author's finding 3 (the collapse of crossed bounds after P6 took a column); the objective
at the expanded point; scaled models; integer columns among a row's others.

The session's note: the test sends the *known* point down and back. That point lies
inside the cut bound of every `.boundedSingleton` by construction, so "worst overshoot
0.0" on the three bounded singletons P6 takes under the defaults says nothing about
another optimum of the reduced problem. Whether those removals are sound is put to the
group's review.
