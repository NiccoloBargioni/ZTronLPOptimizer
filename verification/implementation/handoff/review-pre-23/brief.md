# Brief: code review of group PRE-23 (presolve rule M3: all-integer rows are rounded), the whole group

You are the reviewer the specification names for this group (Opus 5.5 · high). The group
is built and applied; **you repair nothing**: every finding becomes a failing test, every
confirmation a passing one. The owner is away: do not stop to ask.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/pre23/review`.

- `REVIEW/tree/`: your frozen copy of the package after the group, with a warm debug
  build. Read and build only here (`cd REVIEW/tree && swift test --filter
  ZTronLPCoreTests.PresolveMILPTests`). Other agents build other copies on this machine:
  one build at a time, prefer reading where reading settles it. A mutant: edit a file
  under `tree/Sources`, put it back byte for byte (originals in `REVIEW/scratch/`, `cmp`
  at the end). The repository `/Users/admin/Documents/ZTronLPOptimizer` is read only.
- `REVIEW/group.diff` (the group against the files of before), `REVIEW/step4b.diff` (the
  snap, see below), `REVIEW/step5b.diff` (edits of other groups' tests).
- `REVIEW/spec.md`: rows PRE-23.1 to .5 and the design's lines on M3.
- `REVIEW/authors/`: the author's brief and report (`report-pre23.md`: open choices 1 to
  9 at its head, findings, and the section "Follow-up of 2026-12-22").
- `REVIEW/lean/IntegerRows.lean` (compiled) and `REPORT.md`: what is proved (R1 to R7).
- HiGHS source, the owner's reference for numerical picks:
  `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS` (`HPresolve.cpp`
  l. 2976–2983, 3088–3251); `/opt/homebrew/bin/highs` runs models.

## What was built

`integerScale(row:)`, `rowDivisor(row:scale:)`, `integerRows()` in
`Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`, called from
`PresolveWorkspace.runPasses`; `.integerRows` is in `PresolveRules.all` (step 5), so
**every default run on an integer model goes through it**.

## Judge first, in this order

1. **Does the rule ever lose an integer point, or call a feasible model infeasible?**
   Build your own oracle (enumeration over small boxes; rows with scales 1, 10, 64,
   divisors above and below 1, sides at, just inside and just outside a multiple, fixed
   columns, shifted rows, ranges, equations, singleton rows, large values near 2^53) and
   compare the points before and after, in `.boundsOnly`, `.reduceMILP`, and through
   `BranchAndBound()` and `Automatic()`. A lost point or a false `.infeasible` is high.
2. **The snap** (open choice 9; `step4b.diff`). Row PRE-23.3 says 1e-9; the author found
   that this calls `x ≥ 3 + 1.6e-9`, x integer in [2, 3], infeasible, and built
   max(1e-9, feasibility tolerance / g), leaving a row alone when that is ≥ 1. HiGHS
   uses its tolerance on the quotient. Is the built reading sound against the proofs
   (R4, R5)? Where do the two readings differ on a model (g = 0.01, g = 100), and which
   answer is the healthy one within the solver's 1e-7? Run HiGHS on two or three such
   models and say what it answers. Does the snap ever make an answer the rest of the
   solver contradicts (a point feasible at 1e-7 before, cut off after; or kept by M3
   and refused by `IncumbentRule`)?
3. **Open choice 1, exact integrality:** 0.1, 0.3, 0.07 give no scale (they are not a
   tenth in doubles). How often does the rule then fire on rows with decimal
   coefficients (make 200 random rows with one or two decimals)? Is refusing them sound
   and is it what HiGHS does (`integralScale` with a tolerance)? A missed chance is
   medium or low, never high; say which.
4. **The edits of other groups' tests** (`step5b.diff`, 12 edits listed in the report):
   for each, does the test still prove its sentence? Name any test that lost its purpose
   (the author names `theLastBoundEventIsNotAboveTheAnswersBound`, whose model M3 now
   changes, and optimizer `theRowThreeModelsAreWhatTheAuthorSays`, left red). Run
   `--filter ZTronLPBranchAndBoundTests.ReviewUNB01`: finding tests of group UNB-01 use
   `2x − 2y = 1`; say which of them M3 turned green without the defect being repaired
   (before the group: 15 issues in those suites), and give each a twin model M3 does not
   decide if you can do it in ten minutes (a test in your file, red for the old reason).
5. **Termination and cost:** can M3 and M1 or the singleton-row rule take turns forever
   (`theSingletonRowAndTheRoundingDoNotTakeTurnsForever` has 2 issues, as before the
   group)? Is the rule O(nonzeros) per pass? Overflow at scaled entries near 2^53?
6. **The rows' done-whens**, each as worded; step 5's 200 models (the author enumerated
   40 in debug: run more if a release build is cheap for you).
7. Mutants: at least 8 on the rule (floor/ceil swapped, min/max dropped, the snap sign,
   the divisor off by a factor, the t ≥ 1 guard off, a continuous column admitted, the
   infeasible verdict off, the write threshold off); say which survive the group's suite.

## What you hand back

- `REVIEW/report.md`: findings first (severity, file:line, the smallest model, the
  repair you would name), then the seven points, mutants, what you did not check.
- `REVIEW/tree/Tests/ZTronLPCoreTests/ReviewPRE23Tests.swift`: `ReviewPRE23FindingTests`
  (one bare failing test per finding; a wording finding reads the file and fails while
  the sentence stands) and `ReviewPRE23ConfirmationTests` (green). Run it and give the
  counts. Tests that need the branch-and-bound target go into
  `tree/Tests/ZTronLPBranchAndBoundTests/ReviewPRE23SearchTests.swift`, same two suites
  with `Search` in their names.
- Final message: at most 45 lines, findings first. No sub-agent, no git command that
  writes, no lean/lake/elan, nothing in /tmp, no background job left, the tree's sources
  byte for byte as you found them.
