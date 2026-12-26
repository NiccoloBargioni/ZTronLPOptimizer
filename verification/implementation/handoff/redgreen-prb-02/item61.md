61. **What group PRB-02 leaves open: the author's readings, one finding of its own, and
    the review's** (the clique table, `CliqueTable`, `Presolve.cliqueTable`, built
    2026-12-22 by Fable 5.2 · high, step 6 by Sonnet 5.5 · high, reviewed by Opus 5.5 ·
    high; the owner was away and had said to go on without asking, so each reading below
    was taken by the author or the session and is told here once; no finding is repaired).
    Proofs first: `verification/lean/CliqueTable.lean` (compiled, committed 9b1dda22; two
    claims were refuted as worded: a row with a continuous column or a column wider than 0
    to 1 gives no clique, and a clique may be removed only when it is contained in a
    DIFFERENT one). Nothing reads the table before group CUT-23, and **a run in a mode
    other than `.reduceMILP` is unchanged** (`cliqueTable` is `nil`; the author's hash over
    1600 runs of 320 models is the number read before step 1). Papers:
    `verification/implementation/handoff/redgreen-prb-02`, `handoff/review-prb-02`.
    (a) *`cliquesOf` is a function* over a private array indexed by 2·column +
    complemented, not a stored public list as row PRB-02.1 words it. Other reading: a
    stored public list per literal.
    (b) *What `add` takes:* a repeated literal is taken once and the clique stored; a
    clique with x and x̄ is stored as it is (valid: it says the others are 0), so a
    separator can meet one if a caller adds it (`mergeEdges` and `addRows` never make
    one); a clique with a literal on a column below 0 is skipped. Other readings: refuse,
    or shrink.
    (c) *The count test is exact in doubles:* `ru == Double(1 − |N|)` and
    `rl == Double(|P| − 1)`, not `ru + |N| == 1`: they differ only for a side within a
    rounding of the count (`x − y ≤ 1e-17` passes the row's letter, and
    `CliqueTable.lean` C1 does not cover it as written).
    (d) *"At most 32 tried"* (`CoreConstants.cliqueMergeLimit`): the literals tried on an
    edge are those that share a clique with its lowest member, ascending; one on a column
    the clique already holds is passed over and not counted. Other reading: every literal
    of the table counts, so only the 32 lowest of the whole table are ever tried.
    (e) *A clique never grows by a member's complement* (the brief left it to the author).
    (f) *`mergeEdges` removes contained cliques of every origin* (a row clique inside a
    larger one goes; ids change with the call), grows only two-literal `.probing` cliques,
    reads adjacency on the table as it was at the call, and orders the result: non-edges,
    grown, not grown. Other reading: only edge-derived cliques are removed.
    (g) *An infeasible `.reduceMILP` run carries the empty table*, not `nil`.
    (h) *Where the table is built:* in `assemble(withCliqueTable: true)`, asked by
    `Presolve.run` alone, so probing's own assembling builds none; an edge is dropped when
    a column of it has left or is no longer binary in the reduced problem. Files beyond
    the rows' list: `PresolveWorkspace.swift`, `Constants.swift`.
    (i) **Finding of the author, kept red (time, not a wrong answer):** the table is
    quadratic in the number of cliques that share their lowest literal (`add` scans every
    clique of the new clique's lowest literal for a duplicate; `mergeEdges` rebuilds
    through `add` twice). Rows `x_i − y ≤ 0` with y in a low column give such a table.
    Debug build, 5,000 / 10,000 / 20,000 cliques: `add` 1.4 / 5.5 / 22 s, `mergeEdges`
    3.2 / 12.6 / 74 s; 20,000 cliques with no shared literal take 0.07 and 0.12 s. It is
    on every `.reduceMILP` run (the search's `presolve: .reduce`; the default
    `.boundsOnly` builds no table) and stands after the last `stop` question of
    `Presolve.run`
    (`CliqueTableFindingTests/manyCliquesWithOneLowestLiteralCostAboutWhatAsManyApartCost`:
    about 100 times against a limit of 20). A repair would scan the shortest id list of
    the clique's literals.
    (j) *Checked by the author beyond the rows (scratch, not in the package):* 3000
    generated models under five rule sets, 9548 reduced problems enumerated, 9741 cliques
    (7727 row, 1770 probing, 244 merged), 65,772 adjacent pairs: no clique sums above 1
    and no adjacent pair is both at 1 at any feasible point.
    (k) *Step 6, by enumeration (release, 200 seeded models of 6 to 10 binary columns,
    rows of +1 and −1 only; no model failed):* 27 infeasible (the enumeration agrees), 173
    with points; the table is not empty on 156, holds a probing or merged clique on 107;
    751 cliques (433 row, 250 probing, 68 merged), each with every literal once and at
    least two; 2044 adjacent pairs against 76,788 points, none with both literals at 1;
    675 pairs inside packing rows, all adjacent. The test was seen red only against a
    deliberately wrong expectation, never against a wrong table.
    (l) *The review (Opus 5.5 · high, the whole group; 278,753 tokens, 26.7 min): no
    unsound clique, no wrong adjacency, no wrong index, no false sentence; 1 finding, low
    (time), kept red, not repaired.* When cliques share their HIGHEST literal (a hub in k
    cliques), `mergeEdges()` is quadratic in k: the containment test and the adjacency
    checks during growth step through the id lists one id at a time. Debug build, hub
    cliques as rows / as probing edges against the same count with no shared literal:
    4,000: 0.32 s / 0.77 s against 0.033 s / 0.066 s; 16,000: 8.8 s / 11.7 s against
    0.20 s / 0.21 s (44 and 56 times). The shape is a facility-location model with the
    customer columns first (`x_ij − y_j ≤ 0` plus assignment rows); it runs after the last
    `stop` question. It is not the author's finding (i) (shared lowest literal), and the
    repair named there would not remove it; the smallest repair is a galloping search from
    the short list into the long one
    (`ReviewPRB02FindingTests/manyCliquesSharingTheirHighestLiteralCostAboutWhatAsManyApartCost`).
    *Its judgements:* soundness by enumeration on 5,000 models of 5 families under 18 rule
    sets with and without probing (90,000 runs, 15,842 infeasible, all with the empty
    table): 138,751 cliques and 462,641 adjacent pairs against 949,182 feasible
    assignments of the reduced problems, 0 failures; every literal on a column that is
    binary in the reduced problem; probing edges go back to the given indices and through
    the final `columnOrigin`, an edge on a column that left or is no longer binary is
    dropped; the 9 readings are sound. On (c): the other reading (summing in doubles) is
    sound too, and the exact comparison loses cliques on rows whose side is off by noise
    (HiGHS compares with its feasibility tolerance). On (f), for CUT-23: a `.row` clique
    left in the table is always exactly a row of the reduced problem; a row clique
    swallowed by a merged one loses its origin, so the separator does not skip cliques
    inside it, which costs cuts that are never violated while the row holds and makes no
    cut invalid; and probing finds every two-entry packing row again as an edge, the row
    clique keeps its origin and is never grown, **so a model written with edge rows is
    never merged into larger cliques**. Adjacency does not depend on whether rows or edges
    were added first (the cliques do, as the doc says); removal never loses an adjacency;
    a second `mergeEdges()` changes nothing. *Mutants:* 9 run; three pass every group test
    and are caught by the review's 7 green confirmations; step 6's test catches four wrong
    tables and lets one through (entries read by sign only: its models have ±1 entries
    only; step 3's tests catch it).
    *Not checked:* any MIPLIB-size model (the costs of `addRows` and `mergeEdges` are
    unmeasured beyond the finding's table); order independence of `addRows` against
    `add(edges:)` (the first origin stays, by design); that a probing edge stays valid in
    the reduced problem rests on the expansion property of `MILPReduction.lean` and on
    rule P8 not merging integer columns (read, not tested); the whole suite (the Core
    target at step 5: 1127 tests, the same 75 failing names as before, 76 with the
    finding).
