# PRE-14.1 — the author's report of the step (its own word; 1 min 51 s by its clock)

Built: `MergedRange` (lower, upper, lowerFromRemoved, upperFromRemoved, gap),
`movedOntoTheKeptEnd()`, `mergedRange(kept:removed:ratio:)` in
`PresolveRules+DuplicateRows.swift`. Changes nothing in the workspace.

Test `theMergedRangeIsTheIntersection`: passed. λ = 2 gives [2, 10], lower from removed;
λ = −1 gives [3, 8], both from removed; one end each gives [1, 8]; a tie gives no flag;
infinite ends; two equalities `x+y = 0.1`, `3x+3y = fl(0.3)` cross by
1.3877787807814457e-17 (2⁻⁵⁶) and move onto [0.1, 0.1].

Decisions: `movedOntoTheKeptEnd()` built here as a pure function; a crossing whose two
ends belong to one row is returned unchanged; `gap` is the double difference.

Rule broken: one change to its own new test was made with a shell heredoc.

Not checked: overflow or underflow of the quotient, a row crossed in itself, NaN ends.
