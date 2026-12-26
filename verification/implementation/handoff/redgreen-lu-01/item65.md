65. **What group LU-01 leaves open: the author's readings and the review's finding** (the
    active matrix of the sparse LU factorization, `SparseLU.Workspace`, built 2026-12-22
    by Fable 5.2 · high, reviewed by Opus 5.5 · high; the owner was away and had said to
    go on without asking, so each reading below was taken by the author and is told
    here once). No new mathematical claim (a matrix is copied into another layout);
    nothing uses the type yet; two new files and no other change.
    (a) *A zero stored in `lp.a` is not an entry*, against row LU-01.2's letter ("every
    entry") and with row LU-01.4's ("nonzeros of `basisMatrix`"): as an entry it would
    become the pivot of a position singleton in LU-02.3, and a pivot of value 0
    eliminates nothing (`SparseLUElimination.lean`, E8 (d)). **The review's one finding,
    low, is the row's wording, kept red and not changed:**
    `ReviewLU01FindingTests/rowLU012SaysEveryEntryWhereTheCodeTakesTheNonzeros` (the
    repair is two words in row LU-01.2: "every nonzero entry").
    (b) *Layout:* `SparseLU.Workspace` and `SparseLU.Workspace.Entry` are nested (row
    LU-12.1's `[[Entry]]` inside `SparseLU` becomes `[[Workspace.Entry]]`); `rows[i]` by
    ascending position and `positionRows[p]` by ascending row at the build (the init's
    comment says "ascending": false once LU-04.3 appends fill-in, a sentence for that
    group); `Int32` positions and rows, `[Int]` counts; the suite reaches the internals
    with `@testable import`, as 266 test files of other targets do.
    (c) *A column named twice* is copied into both positions (no crash, no repair);
    `precondition(basic.count == lp.m)` as `DenseLUBasis.refactor` has it (not in the
    rows); an index out of range stops the process.
    (d) *`largest`* is the largest magnitude as it stands: 0 with no entry, a logical
    column brings 1; a NaN is passed over, an infinity makes it infinite (LU-03.5 would
    then refuse every finite position); the readers and `compile` refuse non-finite
    coefficients, so neither reaches a basis.
    (e) *`denseMatrix()`* reads every row (no active flag before LU-02.1) and adds
    entries that share a place; `SparseCSC.init` checks neither row order nor uniqueness,
    and no part of the package produces such a matrix.
    (f) *For LU-02 and LU-03 (the review's note):* the singleton phase has no magnitude
    test against `largest`, so a lone entry of 1e-20 would be pivoted there.
    (g) *The review (Opus 5.5 · high, the whole group; 154,484 tokens, 22.0 min):* the
    workspace equals `basisMatrix` entry for entry on 54 random bases of its own (m from
    1 to 60, stored zeros of either sign, empty columns, a column named twice); the
    nine readings are sound; building is linear (all-logical m = 40,000 in 0.04 s;
    1.2 million entries in 0.3 to 1.1 s, debug, loaded machine); 15 mutants run, 13
    caught by the group's tests, 2 by the review's 9 green confirmations (the
    precondition removed; a NaN that sticks in `largest`). *Not checked:* a release
    build; memory at large m.
