# Review brief: group PRE-22 (rules P2, P3, P4 as bound changes in mode `.boundsOnly`, "M2" of §7.3)

You are the reviewer the specification's row names for the whole group (Opus 5.5 at high
effort). The package is a Swift 6 LP/MILP solver (tests in Swift Testing). The group was
built today in a scratch copy by two authors (Fable 5.2 · high: steps 22.1, 22.2, 22.3,
22.5; Sonnet 5.5 · high: step 22.4). Your job is to find what is wrong or untested, with
evidence. Praise is not wanted; a confirmation counts only with the test or the run that
shows it.

## Where things are

S = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22`.

- `S/review/pkg`: **your own copy** of the package with the whole group in it. Build and
  run tests here. `S/pkg` (the authors' copy), `S/base` (Sources and Tests before the
  group), `S/kits` and the repository `/Users/admin/Documents/ZTronLPOptimizer` are
  read-only for you.
- `S/review/sources.diff`: the group's whole change under `Sources` (base → final).
  `S/review/tests.diff`: the same under `Tests`. `S/kits/PRE-22.k`: the files as each step
  left them (PRE-22.5-part2 is the final state).
- `S/authors/`: the three briefs (the rows, the session's readings) and the authors'
  reports. Read `report-author-22.1-to-22.3-and-22.5-1.md` and `-2.md` in full: they list
  the authors' own decisions, the older tests they brought up to date (each with old and
  new expectation) and one answer of the default search that changed.
- `S/lean/BoundRulesAsBounds.lean` and `S/lean/REPORT.md`: the exact-arithmetic proofs the
  code cites (compiled clean; in the repository as
  `verification/lean/BoundRulesAsBounds.lean`). `verification/lean/DominatedColumns.lean`
  is older.
- `S/highs/highs-reading.md`: what HiGHS v1.16.1 does for the three rules; its source is at
  `S/HiGHS` and its binary at `/opt/homebrew/bin/highs` (`--presolve on|off model.lp`).
- `S/logs/`: every red and green log, the two targets after the group, the whole suite
  before the group (`whole-suite-baseline.log`, 281 names with a failure or an issue in
  `baseline-failing-names.txt`) and after (`whole-suite-after-22.5.log`,
  `after-22.5-new-names.txt`). Many tests fail on purpose (open findings kept red).
- The rows: `SPECIFICATION-v0.2.md` in the repository, "##### PRE-22" (search for it), and
  the design, §7.3 "M2".

## Rules of the work

- **Write only under `S/review`.** In `S/review/pkg` you may add test files and, for a
  mutant, change a source file and put it back exactly (keep a copy first, `cmp` after).
  Never write into the repository, `S/pkg`, `S/base`, `S/kits`. No git command that changes
  anything. No downloads. Do not call `lean`, `lake` or `elan`; if you need a Lean check,
  the binary is `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean <file>` on a file
  under `S/review`.
- Commands: `cd S/review/pkg && caffeinate -i swift test --filter <Target>.<Suite> 2>&1 | tail -40`.
  The first build of your copy is cold (2 to 3 minutes). Prefer new test code to source
  mutants (a mutant rebuilds the dependents, about a minute each). Do not run the whole
  suite.
- **Every finding gets a test** in `S/review/pkg/Tests/ZTronLPCoreTests/ReviewPRE22FindingTests.swift`
  (or `Tests/ZTronLPBranchAndBoundTests/ReviewPRE22SearchFindingTests.swift` when it needs
  the search): a bare test that fails on the code as it is and states what should hold, no
  `withKnownIssue`. **Every confirmation you rest on gets a green test** in
  `ReviewPRE22ConfirmationTests.swift` beside it. A test gap is shown by the mutant that
  survives the group's tests (say which line, and which new test kills it). A finding about
  a sentence (a doc comment, a row) is quoted with file and line. Keep the red and green
  output of your tests under `S/review/logs`.
- Redo arithmetic in exact fractions where a claim rests on it (`python3 -I` with
  `fractions.Fraction`, scripts kept under `S/review/scripts`).
- Repair nothing. Do not judge the authors' clock times.
- You cannot write a report file: your final message is the report.

## What to answer (each with evidence; "the smallest example in doubles" where you claim a defect)

**A. A freed row and the search's answer.** Branch and bound runs its root presolve in mode
`.boundsOnly` with the default rules and searches on the presolved problem
(`BranchAndBound.swift`, around line 262); it reports the incumbent's violation on the
problem as given. Since step 22.5 P2 frees redundant rows there, within
`removalTolerance(row:)`. Can a default search now return "optimal" with a point whose
violation of a freed row on the problem as given is above the feasibility tolerance (or
above what the incumbent rule admitted before the group)? Think of what moves a column
outside the box P2 judged: a continuous column the engine leaves a hair outside its bound;
M1's crossing within the tolerance (the column takes the row's value, outside its own
bound); the midpoint of `normalizeBounds`; the singleton-row rule's value; each times a
large coefficient in the freed row. Construct it or show why it cannot be.

**B. P3 through bounds.** `forcingSide(row:)` admits a distance of rounding size (σ, ρ, E:
the header of `PresolveRules+ForcingRows.swift`); the Lean proofs are for exact forcing,
and `forcing_within_slack_loses_optimum` shows what a slack costs. In mode `.boundsOnly`,
with integer columns: is there a model where the rule fixes a row's columns and an integer
point, or the optimum, is lost by more than the tolerances allow (think of bounds of
magnitude 1e10 and rows that sum to 1e12 times a coefficient)? Are the two guards (bounds
that cross; an integer column's forced bound that is not whole) right and complete? The
authors found that in a default run P3 never fires, because M1 tightens a forcing row's
columns first and P2 then frees the row: is anything lost or different that way (M1 rounds
and snaps; P3 does not)?

**C. P4 through bounds.** The locks are read on the working row bounds, after P2 has freed
sides within its tolerance (not exactly redundant ones). Can P2 and P4 feed one another so
that the final box holds no point the problem as given admits within the tolerance, or
loses the optimum by more than the tolerance times the costs involved? The authors' one
changed answer is such a chain (their report 2, "Kind 3": a model infeasible by 5e-8 that
the default search now answers "optimal" with a violation of 5e-8; before the group
"infeasible"): check the mechanism they describe, say whether the new answer is within
what the incumbent rule admits, run the model through HiGHS with and without its presolve,
and say whether a larger miss can be reached the same way. Also: the integer guard (a
bound that is not whole is left alone), the order inside the function (`dominance`, then
the equal-bounds skip, then the integer check), a maximisation model, and the record of a
column that improves forever (`unboundedColumn` now handed on by `assemble()` in this mode:
who reads it, can anything answer "unbounded" from it wrongly?).

**D. The passes end.** Each of the three functions sets `changed` only when a bound moved.
Is there a model on which the default `.boundsOnly` run oscillates or creeps to `maxPasses`
(the three rules with M1, the singleton rows and `normalizeBounds`)?

**E. Mode `.full` is what it was.** The judgement was moved into helpers both forms call
(`redundantSides(row:)`, `forcedColumns(row:atUpper:)`, `dominance(column:)`). Is each move
verbatim in effect (compare `sources.diff` with `S/base`)? Is any `.full` behaviour or
statistic different?

**F. The older tests brought up to date** (the lists in the authors' reports): is each
change honest, or was a test bent? In particular the tests where `.dominatedColumns` was
taken out of the rule set, and `boundsOnlyKeepsEveryRowAndColumn`: does each still test
what its name says, and is there one that passes only because both sides of a comparison
now do the same thing?

**G. Blind spots of the new tests.** For each of the group's claims (a row freed, one side
freed, columns fixed through bounds, the counts, the gates, "a second call fires nothing",
the enumeration tests of 22.4 and 22.5) name the mutant that survives, if there is one.

**H. Answers, measured.** `Tests/ZTronLPBranchAndBoundTests/BoundTighteningReviewProbeTests.swift`
(the probes of PRE-21's review) holds families of mixed models and of models with
fractional data. Adapt it in your copy: the default search with the three members against
the search without them (`BranchAndBound(presolveRules:)`), on at least 300 mixed models
and both node methods if the probe has them: status equal, objective equal to 1e-6, the
reported violation within the tolerance. Report every difference in full (seed, model,
both answers, which rule).

**I. Cost.** The root presolve's time with and without the three members on a large model
(PRE-21's review measured 3,000 rows in a debug build; use its probe if it is there).

**J. Sentences.** Doc comments and headers the group wrote or changed that say something
false or stale (file and line), and any sentence elsewhere the group made false (for
instance the doc of the test `whereTheColumnStandsInAnotherRowTheEnginesGiveOneAnswer`).

## The report (your final message)

Findings first, numbered, each with: severity (critical: a wrong answer by default; high:
a wrong answer off the default path, or a default answer outside the tolerances; medium;
low), what should hold and what happens, the smallest model, the test's name and its red
output's file, and what HiGHS does where it bears on it. Then confirmations with their
green tests. Then test gaps with their mutants. Then sentences. Then what you could not
check. Counts at the top: critical, high, medium, low. Plain words, numbers with what they
count.
