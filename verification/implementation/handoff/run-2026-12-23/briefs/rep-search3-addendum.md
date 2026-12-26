# Addendum to the brief of the third search repair pass (15:05 UTC): finding G

The group review of DEF-04 (Fable 5.2 · xhigh) came back while you were starting. One of
its findings is in your files and is yours, as **finding G**; do it after A and B, as its
own kit `REP-cancel`, and take it into `REP-final3`.

- The review: `/private/tmp/claude-501/s/149215044765/scratchpad/def04/review/group/report.md`,
  section 1, **F1** (every number below is its measurement; its generator and probes in
  `…/group/tools/` (`gprobe.swift`, `gcheck.swift`, `judge.py`), its output in
  `…/group/review.log` section 7).
- Its tests: copy
  `/private/tmp/claude-501/s/149215044765/scratchpad/def04/review/group/tests/ZTronLPBranchAndBoundTests/ReviewDEF04GroupTests.swift`
  into `PKG/Tests/ZTronLPBranchAndBoundTests/` (the repository holds the same file since
  15:00; changing no expectation). Red there, of this finding:
  `anOptimumOfAnLPWhoseTermsCancelIsWithinTheCheckersLimitOnEveryRow`,
  `anOptimumOfAMixedModelWhoseTermsCancelIsWithinTheCheckersLimitOnEveryRow`,
  `theSearchOfAPureLPReturnsAPointAboutAsCloseAsItsEngineAlone`. (The other red tests of
  that file belong to no one yet or to another agent: leave them.)

## Finding G (critical by the review's letter)

The final check passes a point when `IncumbentRule.admits` passes it, and that rule
allows a row `feasibility · unit + 2.2e-12 · Σ|a_ij x_j|`; the checker of §13.4 allows
`1e-6 · max(1, |side|)`. Where a row's terms are more than about 4.5e5 times its side
the first is the wider. On the review's two families with such rows (`cancel`, 500 LPs;
`cancelmip`, 300 mixed models; pairs of coefficients of 1e5 to 1e10 against a side of
ordinary size) the checker rejects 770 of 3,107 returned answers, all with
`admits == true`; on the other nine families none of 12,456. The largest misses are 5.74
(an LP) and 1.02 (a mixed model; `Automatic()` returns it too). **Not every such row can
be held to 1e-6 in doubles: HiGHS 1.16.1's printed point is rejected on 346 of 485
`cancel` models too. But the search's point is far from the best a double can do: on
`cancel` 12 `Simplex(.dual)` alone misses the row by 2.9e-5 and the search with the same
engine by 5.74.**

**The session's decision, taken alone (the owner's standing rule: a defense must not
refuse a healthy case; whether to refuse such answers instead is kept for the owner):**
the check stays as wide as it is. What changes:

1. **The cause of the gap first.** Why is the search's point of a pure LP five orders
   further from the row than its engine's alone on the same LP (`cancel` 12: what the
   search does to the problem or to the point between the engine's answer and the
   returned one: the copy with tightened bounds, the expansion, a rounding of the point,
   a cleaning step)? Say it with the numbers, then repair it where it is caused, so that
   `theSearchOfAPureLPReturnsAPointAboutAsCloseAsItsEngineAlone` is green by the search
   returning what its engine gives, not by a second solve that hides the cause.
2. **Where an answer still passes by `admits` alone and not by
   `FinalCheck.isAcceptedByTheChecker`:** (a) on a pure LP the problem as given is solved
   whole once (the engine alone, the answer's own basis as the start where there is one)
   and the closer of the two points is kept, the objective of the kept point reported;
   for a mixed model the same with the integer columns fixed at the point's values, if
   it is the same few lines and never returns a point with a worse objective (say what
   you measured; if it is more than that, leave it and say so); (b) the answer carries a
   warning and an event in the record of defenses with the row, the measured miss and
   the checker's limit, so that no such answer leaves silently and a "✗ point" of the
   panel has a line in the record that explains it.
3. The two tests `anOptimumOf…IsWithinTheCheckersLimitOnEveryRow` ask for the checker's
   limit on every row. Where a double cannot hold the row to it they cannot turn green
   without refusing: leave them as they are and say per test what the returned point
   misses now and what the best point you could find misses (HiGHS's, the engine's
   alone); do not edit them, and write no twin that hides the question: they stay red
   for the owner if that is the case.

What must hold after it: on the two families, the number of returned answers the
checker rejects before and after (770 of 3,107 before), the largest miss before and
after, and how many answers carry the new warning; on the other nine families and on
your own healthy searches no answer, no count and no warning changes (bit for bit where
no answer passes by `admits` alone); the time of the extra solve on the answers that
take it.
