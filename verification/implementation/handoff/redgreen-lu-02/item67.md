67. **What group LU-02 leaves open: the author's readings and the review's three findings**
    (the singleton pivots of the sparse LU factorization, built 2026-12-22 by Fable 5.2 ·
    high, step 6 by Sonnet 5.5 · high, reviewed by Opus 5.5 · high; the owner was away
    and had said to go on without asking, so each reading below was taken by the author
    and is told here once). Proofs first: `verification/lean/SparseLUElimination.lean`
    (5045906c; E3, E4, E8 (d)). Nothing uses the type yet. The factors are right on
    every matrix the review built (132: the active part is B exactly after every pivot,
    the U rows and multipliers equal B bit for bit, no pivot is 0 or below the floor);
    **nothing repaired**; the findings are failing tests in `ReviewLU02FindingTests`
    (3 tests), the confirmations green in `ReviewLU02ConfirmationTests` (6 tests).
    (a) **Finding, medium: row singletons are not "in O(nonzeros)" (§5.2).** Each
    multiplier costs a search and a shift of the other row: on a dense lower triangle
    with a 3-row border, m = 200, 400, 800: 1.42, 11.0, 86.6 million entries visited for
    20.7, 81.4, 322.8 thousand nonzeros; on an LP-like basis (two dense rows and d
    one-entry rows) about d² visits for 3d + 4 nonzeros (0.59 s in debug at d = 4,000).
    It does not show on short rows. The reviewer's repair: keep the values in the
    position lists too and drop row entries lazily (the other reading of (d) below)
    (`rowSingletonsCostTheSquareOfALongRow`). LU-10 moves the factors to flat storage.
    (b) **Finding, low, wording:** row LU-02.5 says "lower index first"; the queues are
    first in, first out, positions before rows at every turn (deterministic; the other
    reading needs a heap) (`rowLU025SaysLowerIndexFirstWhereTheQueuesAreFirstInFirstOut`).
    (c) **Finding, low, contract:** `runSingletons()` does not seed the queues, and row
    LU-04.5 does not name `seedSingletonQueues()`: an unseeded run takes no singleton
    and every pivot would go through the pivot search; the factors stay right
    (`aRunThatWasNotSeededTakesNothingAndRowLU045DoesNotSaySeed`). LU-04's author was
    told to seed in `factorize`.
    (d) *A singleton that cannot be a pivot:* an entry that is 0, NaN or strictly below
    `singularityTolerance·largest` (1e-11, a new constant) is not a pivot, stays active
    and is left for the pivot search; `DenseLUBasis` refuses at equality, this code
    accepts it (visible only at exact equality). *Rows lose their entries at once*; only
    `positionRows` is lazy. *A row singleton has no threshold* (row LU-02.4): a
    multiplier is bounded only by 1/tolerance; the review: no growth comes of it (E4),
    the `mixedBasis` family's worst is 0.219.
    (e) *Other readings, judged sound:* the primitives take `floor:` and return whether
    they pivoted; `uRows[t]` holds the pivot's own entry (the U solve of LU-05.3 passes
    over it); one eta per pivot, empty for a position singleton; a second row whose one
    entry is in an already pivoted position stays active with count 0 (the singular
    case, LU-06's to report); neither kind of pivot lowers the other kind's counts, so
    the order positions-first or rows-first finds the same pivots.
    (f) *Step 6* (36 matrices, three kinds of border, m up to 60): green on its first
    run, no repair. *Not run:* a release build; a real LP basis with a dense row.
