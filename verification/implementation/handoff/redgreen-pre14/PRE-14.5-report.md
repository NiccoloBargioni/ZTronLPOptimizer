# PRE-14.5 — the author's report of the step (its own word; 1 min 29 s by its clock)

Built: test only; no source change was needed.

Test `threeCopiesOfARowLeaveOne`: passed. `x+y ∈ [1,10]`, `2x+2y ∈ [4,12]`,
`−x−y ∈ [−7,−3]` leave one row [3, 6], 2 firings, 2 rows removed, steps (0,1,2,true,true)
then (0,2,−1,true,false). `min x+2y`: duals [0, 0, −1] (the last copy supplies the end),
logical 2 at upper. `min −x−2y`: duals [0, −1, 0] (the first copy supplies it), logical 1
at upper. Both exact, factorable, and reduce back. On the 100 instances (P7 alone): 601
merges, 0 kept rows took more than one row, 15 planted duplicates and 1 other row supply
an end (all asserted).

Found and not repaired: no kept row on the 100 instances takes two rows, so the chain is
exercised only by the hand-built three rows.
