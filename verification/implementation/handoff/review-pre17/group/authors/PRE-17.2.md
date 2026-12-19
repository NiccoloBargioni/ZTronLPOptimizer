# Author of PRE-17.2 (Fable 5.2, high): what it reported

Built: `var hashingPasses = 0` and `static let hashingPassLimit = 2` on the workspace; in
`runPasses(stop:)` P7 and P8 sit in one block at the end of a pass, run while
`hashingPasses < hashingPassLimit`, one count for the two rules. A pass counts when at
least one of the two rules is on, whether or not a rule found anything.

Test `hashingRulesRunAtMostTwice`: 10 columns (y0 y1 y2, t1..t4, s3, s4, r4), 14 rows. Pair
k is `1 ≤ y0 + 2y1 + (k+2)y2 + t_k ≤ 20` and `4 ≤ 2y0 + 4y1 + 2(k+2)y2 + 3t_k ≤ 60`: multiples
only once t_k has left. A chain of singleton rows takes t_k out in pass k. Rules v0.1 plus P7
and P8 for the exact claims; the default rules for the weaker ones.

The author did not see the test red. The session did, with the limit set to 100: 5 hashing
passes, 4 merges, rows [0, 2, 4, 6].

The author's doubts:
- The count went up in a mode that keeps rows and columns, where neither rule hashes. The
  session added `removing &&` to the condition after the kit.
- "At most two passes of a solve" holds per workspace, not per `Presolve.run`: where
  `impliedFreePromisesHold()` fails, `Presolve.run` builds a second workspace with a fresh
  count. Not tested.
- A duplicate that appears from pass 3 on stays in the reduced problem. Shown for rows only.
- Not tested: the limit on P8; an infeasible return from P7 or P8 in passes 1 and 2; tests
  elsewhere that count firings of P7 or P8 on models that need three or more passes.
