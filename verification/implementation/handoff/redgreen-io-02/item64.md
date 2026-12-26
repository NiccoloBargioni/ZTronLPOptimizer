64. **What group IO-02 leaves open: the author's readings and the review's findings**
    (indicator constraints of an MPS file as big-M rows, built 2026-12-22 by Fable 5.2 ·
    high, reviewed by Opus 5.5 · high; the owner was away and had said to go on without
    asking, so each reading below was taken by the author or the session and is told
    here once; no finding is repaired). Proofs first: `verification/lean/IndicatorRows.lean`
    (compiled, committed 05d0bd4e; one claim refuted as the rows word it: the binary in
    its own row with value 0 needs the M taken with the binary at its off value). **A
    file without the section reads exactly as before** (fingerprints of 14 files, taken
    before the group).
    (a) *Fixed binaries are accepted, against row IO-02.2's letter:* 9 of the 39 MIPLIB
    files with the section have indicators on integer columns that BOUNDS fix at 0 or 1;
    the letter (bounds [0, 1]) refuses all 9 as invalid models. Built: an integer column
    whose bounds are each 0 or 1 passes (the proofs ask only z = 0 or z = 1); fixed at
    the off value the row is kept and holds on the whole box, fixed at the on value it
    is the row. *The other reading:* the letter, and 9 files stay unread.
    (b) *M is rounded upward, `b + M` upward and the binary's coefficient downward*
    (mirrored for `≥`): the activity comes from `RowActivity`, each sum goes through an
    error-free two-sum with `nextUp`; exact when the sums are doubles (16 and 4 on the
    row's examples). No point of the row is cut off; with value 1 a point that misses
    the row by less than one unit in the last place of `b + M` (1.2e-7 at 1e9) passes;
    with value 0 the side is b exactly. Not proved in Lean: argued from the two-sum and
    checked by the review on 2,792 rows in exact arithmetic.
    (c) *The binary in its own row gets the proved M* (`x + z ≤ 4`, value 0: 7, not 6).
    *The other reading:* refuse such a row.
    (d) *A ranged row is read as an equality's two halves* (the `≤` half in place, the
    `≥` half as `<name>_ge`, each with its own M); no corpus file has RANGES. A name
    that collides gets `_` appended until it is free; no file is refused for it.
    (e) *Errors are `.invalidModel` with the kind `.syntax(line:message:)`* at the
    indicator's line, naming the row; a row of type N under an indicator is refused; the
    value is read as a number (`1.0`, `1D0`, `0x1` pass); `IF` in any case.
    (f) *One existing test changed in step 1, not step 6:*
    `MPSFormatTests.sectionsOutsideLinearProgrammingAreUnsupported` (its INDICATORS line
    became a syntax error by row 1).
    (g) *Two repairs by the author before the review, as kits 6b and 7b:* the fixed
    binaries of (a) (without `binaryBounds` handed to `RowActivity`, `x − z ≤ 4` with z
    fixed at 1 gave M = 5 where 6 is needed), and a side `b − M = 0` that came out as −0.
    (h) *The corpus (39 files, 682,631 indicators, debug, no solve):* 39 read, none
    unsupported; on the 25 files under 11 MB the problem read was compared with an exact
    rational rewrite by a script: 145,563 indicators, 0 differences.
    (i) *The review (Opus 5.5 · high, the whole group; 282,280 tokens, 34.2 min): no
    point cut off, nothing critical or high; 3 findings, none repaired:* **medium:** a
    row whose activity bound is finite and above the summed limit of 1e15 is refused and
    the message calls the bound "not finite" (`x + z ≤ 4` with x in [0, 2e15] has the
    exact M = 2e15 − 4): the refusal is `RowActivity`'s rule, the sentence is wrong
    (`IndicatorRows.swift` 57, 63; `MPSFormat.swift` 46, 671;
    `aFiniteActivityBoundAboveTheSummedLimitIsNotCalledInfinite`); **medium, wording:**
    `README.md` lines 236 and 566 still say the reader refuses indicators
    (`theReadmeNoLongerSaysTheReaderRefusesIndicators`); **low:** the older `try?` of
    the fallback to fixed columns (`MPSFormat.swift:64`) now also hides an indicator's
    error: a fixed-format file with blanks in its names gets the free reading's syntax
    error on a line that is fine (`anIndicatorErrorOfAFixedFormatFileNamesTheRow`).
    *Its judgements:* 2,792 indicator rows in 40 files (every row type, ranges, both
    values, the binary in its own row, fixed binaries, data as 0.1, 1/3, 1e15, 2^60)
    compared with the original in exact arithmetic over the box and at 34,658 vertex
    cases: nothing cut off; M never below the exact value; HiGHS on the golden file as
    read gives the hand optimum; 3,000 mutated sections: no crash, every error names its
    line or row. Two mutants got past the group's tests (the reader not passing
    `binaryBounds` on; the check that the row is not the objective removed) and are
    caught by the review's 12 green confirmations. *Not checked:* a solve of an
    indicator model in this package; a release build; rows with more than 4 other
    columns in the review's fuzz.
