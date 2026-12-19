# Fix cycle 1: two corner cases of the closing review of group CUT-09

Package copy, yours alone: `/private/tmp/claude-501/s/759367450788/scratchpad/pkgfix` (Swift 6,
Swift Testing). Deliver in `/private/tmp/claude-501/s/759367450788/scratchpad/kits/fix1-group09/`.
Do not read or write `/Users/admin/Documents/ZTronLPOptimizer`. No commits, no downloads, no
other agents. Two small repairs: nothing beyond them.

## The two defects, each with a failing test already written

Tests in `Tests/ZTronLPBranchAndBoundTests/CutTests+GroupReview.swift`; **do not change them**.

1. `aRowWhoseActivityOverflowsIsNotAdmitted` (4 issues red).
   `Sources/ZTronLPBranchAndBound/IncumbentRule.swift`, `admits`: where `Σ|a·x|` overflows the
   slack is +∞ and the row is accepted whatever its bound. To build: a row **with at least one
   finite bound** is accepted only where its `magnitude` is finite. A row without a bound keeps
   today's answer exactly (`aRowWithoutABoundAsksNothingOfItsActivity` must stay green).
2. `noKnapsackRowWhereTheRuleAdmitsABinaryAtTwo` (1 issue red).
   `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift`, `Margin.init`: the guard
   `columnTolerance(of: 1, …) < 1` is not enough, because the rule computes `fl(1 + tolerance)`.
   To build: the guard asks that 1 plus the tolerance, **rounded upward**
   (`Tableau.sumUpward`), be below 2.

## Order of work

(a) The proof first. A new core-Lean file `verification/lean/KnapsackGuards.lean` (no Mathlib, no
    `sorry`, exact `Rat`; the style and the hypotheses on rounding of section T10 of
    `verification/lean/KnapsackTolerance.lean`: rounding to nearest is monotone and not above
    rounding upward, whole numbers are doubles). To prove:
    - G1: with T at least the tolerance the search computes at the bound 1 and `up(1 + T) < 2`,
      every value v that the rule admits for a column with bounds 0 and 1 satisfies
      −1 < v < 2, so an integral one is 0 or 1; the same for the oracle's column test.
    - G2: the old guard `T < 1` does not give it: a concrete instance with the doubles
      (T = 1 − 2⁻⁵³ and rounding to nearest, ties to even).
    - G3: if the magnitude as computed is finite, so is the activity as computed, in whatever
      form is honest over `Rat` (for instance: with an overflow threshold Ω, every partial sum of
      the activity is at most the corresponding partial sum of the magnitudes in absolute value,
      so it does not pass Ω when that does not). If a statement is false as worded, say so and
      prove the true one.
    Compile with `/Users/admin/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean` (never the
    `lean` launcher): exit 0 and only `#print axioms` lines.
(b) The two repairs, then the doc comments they touch and no others: that of `admits` (the
    condition on a row's activity), the (B) comment of `Margin.init`, and in the doc of
    `admittedKnapsackRow` the sentence on when it is `nil` for a binary at −1 or 2, and the list
    of the facts about doubles (D1 and D2 hold where nothing overflows; the rule accepts no row
    with a bound whose magnitude overflows). Cite G1 and G3 for what they say and nothing more.
(c) Checks: `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'` (315 tests, 5 issues
    before your repair, all passing after); the whole target `swift test --filter
    ZTronLPBranchAndBoundTests` before and after your change (it has suites that fail on purpose:
    compare the lists of failing test names, and report any difference); `swift build
    --build-tests -Xswiftc -warnings-as-errors`. A test that reads a source's wording may need
    your attention: report it, do not edit a test.

## Report (final message, plain text)

What you changed (a unified diff in `change.diff`, and the changed files under `files/`), what is
proved and what is a hypothesis, the test counts before and after, every test whose result
changed, what it costs on healthy input (does either guard refuse a case that was rightly
accepted before? give the case), and anything you found wrong. Aim at 12 minutes; stop at 20.
