63. **What group CUT-23 leaves open: the author's readings, its own finding, and the
    review's** (clique cuts, `CutFamily.clique`, off by default, built 2026-12-22 by
    Fable 5.2 · high, step 6 by Sonnet 5.5 · high, reviewed by Opus 5.5 · high; the owner
    was away and had said to go on without asking, so each reading below was taken by the
    author or the session and is told here once; no finding is repaired). Proofs first:
    `verification/lean/CliqueCuts.lean` (compiled, committed 707c5319; one claim refuted
    as worded: a clique's cut is safe with one or two columns that are not binary and
    breaks with three). **A search without the family is unchanged to the bit** (the
    author's 20 fingerprints, taken before step 1). Papers:
    `verification/implementation/handoff/redgreen-cut-23`, `handoff/review-cut-23`.
    (a) *Clique cuts are cleaned in the round:* `separate` puts each through `Cut.clean`
    with `options.minEfficacy` (§6.7), which sets the efficacy and drops a cut of more
    than max(100, n/2) terms; a `.clique` cut is not relaxed (entries ±1 and a whole
    right-hand side, like a cover). Other readings: row 4's letter alone (violation above
    1e-6, straight to the pool); relaxed by 1e-9·(1 + |lower|) like Gomory and MIR.
    (b) *`cliqueCuts` reads a literal only on an integer column of its `lp` with bounds
    inside 0 to 1* (`CliqueCuts.lean` K5); the row does not ask for it, a healthy table
    loses nothing. A grown clique of one member is passed over (its cut is a column
    bound). `limit` counts the cuts `cliqueCuts` returns, before the cleaning.
    (c) *"Built once" is once per `runCutLoop`*, from the problem handed in (in the search
    `pre.reduced`), without any cut row, before the first separating round; with
    `options.clique` false no table is built or read; the search passes
    `cuts.clique ? pre.cliqueTable : nil`.
    (d) *After `mergeEdges` a row's clique can be of origin `.merged` and is then not
    skipped* (the row's letter; item 61 (f), (l)): on the author's set-packing model with
    probing 17 of 33 cliques were `.merged`. The search cannot reach this today:
    `.probing` is in neither `Rules.all` nor `Rules.milp`.
    (e) *Shape:* the functions are static members of `enum CliqueCuts`; `cliques:` stands
    after `gate:` in `runCutLoop`; `Cuts.init` has `clique:` after `mir:`.
    (f) *Three existing tests were edited for what the rows change:*
    `MIRCutTests.mirIsAFamilyThatIsOffByDefault` (compares the first three cases),
    `BranchAndBoundTests.noneHasEveryFamilyOff` (excepts `.mir` and `.clique`),
    `RunnerCutsTests.anUnknownNameIsAnErrorThatNamesIt` (uses `gomory,zerohalf`, since
    `clique` is a name now).
    (g) **Finding of the author in its own separator, kept red (time, not a wrong
    answer):** every seed walks all literals above the floor, so a round costs the square
    of its literals: set packing of 500 / 1,000 / 2,000 binaries takes 0.30 / 1.25 / 4.8 s
    a call in debug; `cliqueCuts` takes no gate (the row's signature has none), so a
    deadline waits for the call, and the comment of `separate(…gate:)` no longer holds for
    this family
    (`CliqueCutFindingTests/theCliqueSeparatorsCostGrowsWithItsLiteralsNotWithTheirSquare`).
    Walking only the seed's table neighbours would give the same cuts.
    (h) **Finding outside the group's code, kept red:** the runner's manifest
    (`Scripts/miplib/Package.swift`) names the package by the checkout's folder, so it
    does not build in a copy under another folder name
    (`CliqueCutFindingTests/theRunnersManifestDoesNotDependOnTheNameOfTheCheckoutsFolder`).
    (i) *The table's cost in the loop (no new test: item 61 (i), (l) hold the tests):*
    `addRows` takes 24 ms on 2,000 binaries × 6,000 rows, and 75 / 252 / 914 ms on stars
    of 1,000 / 2,000 / 4,000 rows that share their lowest literal.
    (j) *Step 6, by enumeration (release, 200 seeded set-packing models of 7 to 12
    binaries: odd cycles with chords, K4 or K5 by pairwise rows, random rows; no model
    failed):* a fractional root on 170, a clique cut applied in the loop on 168 (241
    rounds); 694 cuts hold to 1e-7 at every feasible point (95,708 point checks); the
    search is `.optimal` at the enumerated optimum with `clique` on and with every family
    off (400 optima); twenty deterministic runs are identical on all 200. The cuts are
    read from `runCutLoop` on the unpresolved root LP; the search's own cuts (the
    presolved path) are covered by the optimum and the twenty runs only.
    (k) *The review (Opus 5.5 · high, the whole group; 300,456 tokens, 23.0 min): no cut
    that cuts off a feasible point, no wrong answer; 2 findings, both medium, both a
    false sentence in a doc comment, neither repaired:* `CutLoop.swift:258` says of
    `separate(…gate:)` that a stop "ends the separation of the family that is running",
    and `cliqueCuts` takes no gate: at 600 binaries in debug it ran 0.43 to 0.95 s past a
    20 ms deadline where the covers and MIR stopped within 0.0001 s (the sentence of (g),
    now with its own test: `theCommentOfSeparateSaysAStopEndsTheFamilyThatIsRunning`);
    `Cuts.swift:29` says "With it off no clique table is built or read", and under
    `presolve: .reduce` the presolve builds its table in every run whatever `clique` is
    (item 61 (i); `theCommentOfCutsCliqueSaysNoTableIsBuiltWithTheFamilyOff`). *Its
    judgements:* 5,000 seeded models (both presolves, clique alone and all four families,
    mixed models, complemented rows): 5,872 cuts from the search's own root path and
    22,034 from tables built by enumeration, checked against 115,610 points, and 5,000
    optima equal to the enumeration's: none failed; no default path reaches the family
    (`Cuts.default.clique` is false and nothing in `Sources` turns it on); no path mixes
    the index spaces (on 2,244 tables every literal is on a reduced column that is binary
    there); the readings (a) to (f) are sound (cleaning never changes a clique cut's
    coefficients or side, it only drops a cut: of 2,000 cliques 1,728 kept bit for bit,
    236 too long, 36 weak); with the family off a false table handed to the loop changes
    nothing, bit for bit; twenty runs identical. Two mutants got past the group's tests
    (the search handing in a table in the model's own column indices under `.reduce`: 42
    wrong answers in 1,000 models; the table rebuilt each round) and are caught by the
    review's 8 green confirmations. HiGHS gives its clique separation a work budget; this
    separator has none ((g)). *Not checked:* a release run; a model above 12 columns; a
    MIPLIB model; the runner.
    *Not checked:* a search with `clique` on beyond the test models; any MIPLIB or panel
    run; `clique` together with the other families in a search (the author: only
    `separate` on K5); the loop with probing or merged cliques through the search (not
    reachable; handmade tables only); the whole suite (the target after step 5: the names
    of before, the wall-clock tests of Feasibility Jump coming and going, plus the
    finding tests).
