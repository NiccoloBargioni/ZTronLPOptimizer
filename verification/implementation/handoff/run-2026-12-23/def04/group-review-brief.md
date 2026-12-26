# Brief: review of the whole group DEF-04 (D4: the independent checker and the solution store)

You are the reviewer the specification names for the group (row DEF-04.10: "Fable 5.2 ·
xhigh, the whole group") of a Swift 6 LP/MILP solver package and its benchmark scripts.
**State your exact model id in the first line of your final message.** The owner is away;
these rules are fixed.

The group builds the one defense that shares nothing with the package: a Python checker
(`Scripts/miplib/check_solution.py`, the standard library only, every number a
`fractions.Fraction` read from its text) that judges a point against a model file in exact
arithmetic (steps 1 to 5); the runner and the panel scripts that write points, ask the
checker and take their verdicts through `verdict.py` (6, 7); a store of the best checked
point per instance, used as a reference (8); a final check inside the search before an
answer leaves it (9) and the same in the portfolio (10). **A wrong "✓" from this group is
believed by every later comparison, and a wrong "✗" or a refusal turns a healthy answer
into a failure: those are the two failures to look for.**

Nine step reviews are done (steps 1 to 9), and two repair passes followed them. **Step 10
has had no review, and neither repair has been reviewed: those are yours in full.**

## Where you read and work

`S` = `/private/tmp/claude-501/s/149215044765/scratchpad/def04`, `G` = `S/review/group`,
`TREE` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg`.

- `TREE`: the package and its scripts **as they are in the owner's checkout now**: the ten
  steps, both repairs, and everything else that is in the checkout today (other groups'
  work: the simplex, the search, the presolve). Built in debug; the runner
  (`Scripts/miplib/.build/release/Runner`) built in release from this state. Its
  `.corpora` is its own: `miplib2017/collection.zip`, the `.solu` file and `miplib3` are
  read-only links; `miplib2017/panel` and `miplib2017/solutions` are real folders that are
  yours (empty them as you like). One build at a time (`swift build --build-tests`, then
  `swift test --skip-build --filter …`; the machine is shared and a build can take several
  minutes); **filters only, never a whole test target**; do not build the runner again
  unless you change nothing but need it (you should not: `Sources/Runner/main.swift` is as
  built). Change sources or scripts only as mutants, restored afterwards (`cmp` against
  `G/ref`, a copy of `TREE/Sources`, `TREE/Tests` and `TREE/Scripts` as you got them; the
  build folder excepted). Panel runs: at most 3 instances at a time, limits of at most 10
  seconds, small instances (`gt2`, `p0033`, `egout`, `flugpl`, `22433`, `enigma` and the
  like). `python3 -I` for every Python run. HiGHS 1.16 is installed (`highs` on the
  path): the owner takes it as the reference where a model's truth is in doubt.
- `G/spec.md`: the ten rows, design §13.0 and §13.4. The whole specification may be read
  at `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (reading only);
  **its §13.17 item 80, points (a) to (g), is the record of what is known: read it
  first.** Proofs: `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/FinalCheckAcceptance.lean`.
- `G/step-reviews/step<k>/report.md` with each reviewer's test files; `G/authors/`:
  `report-def04.md` (the author; its open choices first), `report-rep-def04.md` (the
  scripts' repair), `report-rep-def04b.md` (the final check's repair), the three briefs.
  `S/kits/DEF-04.1` … `.10` (cumulative), `S/base`;
  `/private/tmp/claude-501/s/149215044765/scratchpad/rep-def04/kits/REP-final-2` and
  `…/rep-def04b/kits/REP-final` (what each repair changed, against its `base`).
- **Known and not to be reported again:** every finding of the nine step reviews that is
  still red (30 Python tests in `TREE/Scripts/miplib/selftest/test_review_def04_step*_findings.py`,
  listed in item 80 (d) and (g)); the three new findings of the final check's repair
  (`FinalCheckRepairFindingTests.swift`: a leaf the tree's own guard refuses twice ends
  the search, 4 of 1,000 random mixed models; the reported plain sum with cancelling
  costs of 1e10; the older guard under `.reduce`); the four older open choices of the
  author. Their open ends are yours.
- Do not write to, or run any command in, `/Users/admin/Documents/ZTronLPOptimizer`.
  Write only under `G` and your test files in `TREE`. No git command that changes
  anything, no downloads, no sub-agent, no background job left, no `lean`/`lake`/`elan`.

## Grades

- **critical**: a false "✓": the checker, a verdict or the store accepts a point that is
  not a point of the model as its file states it, or an objective that is not the
  point's; the final check (as repaired) lets an answer leave the search or the portfolio
  as `.optimal` or `.feasible` whose point the independent checker rejects; a stored
  reference that is wrong and then judges later runs.
- **high**: a false "✗" or a refusal on healthy input (a healthy answer of the search
  turned into a failure; a real model of MIPLIB 2017 or MIPLIB 3 read differently by the
  checker than its text says; a verdict silently wrong or missing in a record); a test or
  selftest that stays green with the thing it names broken, where the thing matters; the
  two repairs disagreeing with each other or with the checker about the same tolerance.
- **medium**: false sentences; a row's "Done when" not met as written; costs.
- **low**: the rest.
Say RAN or read for each, with the command and its output.

## What is yours

1. **Step 10 in full** (`Portfolio.swift`: the final check on the portfolio's answer; row
   DEF-04.10; `PortfolioFinalCheckTests`): the row against the code clause by clause;
   which member's answer is checked and against which problem (as given, not a member's
   reduced copy); what a caller gets when the winner's point is refused (the next
   member's answer? a failure?); a maximization, an objective constant, a member that
   answers infeasible or unbounded (nothing to check), a stopped race; the author's open
   choice "the portfolio's check uses exact integrality": judge it against the repaired
   rule of step 9 (are the two rules the same after the repair? should they be?).
2. **The final check's repair** (`FinalCheck.swift`, the pure-LP path of
   `BranchAndBound.swift`, `Constants.swift`; kit `REP-final` of `rep-def04b`; its proofs).
   The decision behind it was taken without the owner: a point `IncumbentRule.admits`
   refuses is still returned when it is within what the independent checker accepts
   (bounds and rows to 1e-6·max(1, |bound|), integrality to 1e-6), with a margin for the
   package's own rounding; a refused root point of a pure LP is solved once more whole,
   and **an "infeasible" from that whole solve is taken as the answer**. Attack both ways:
   (a) a point the package's test accepts and `check_solution.py` rejects: run the real
   checker on at least 2,000 answers of seeded LPs and mixed models built to sit at the
   edge (wide rows, sides of 1e4 to 1e9, cancelling terms, tiny coefficients, integer
   columns a hair off), dual and primal engine, `.boundsOnly` and `.reduce`: any ✗ on an
   answer the search returned is critical; (b) a point the checker accepts and the search
   refuses or fails on (high): count them on the same sets; (c) the Lean file's
   hypotheses against the Swift code: is the margin the code uses the one
   `margin_covers_the_sum` proves, is the sum compensated where the proof needs it, what
   happens beyond 2^25 entries, with an infinite or NaN value, with a side of 0; (d) the
   whole solve of the root: can it replace a right answer by a wrong one (an LP that is
   feasible only within tolerance and that the whole solve calls infeasible, where HiGHS
   says optimal: is "infeasible" then a wrong claim? give the numbers of the repair's
   own 2,400 barely infeasible LPs a second look with HiGHS and the exact checker on
   the first answer's point); its cost (a pure LP checked twice, solved twice).
3. **The scripts' repair** (kit `REP-final-2` of `rep-def04`: `check_solution.py`,
   `verdict.py`, `run-panel.py`, `selftest-check.sh`, the selftest files): (a) each
   verdict rule as repaired, against records and points as a run writes them and against
   hand-made ones: a point file missing, cut, of another instance, with a `# objective`
   line that cannot be read; a record whose objective differs from the checker's by the
   tolerance's edge both ways; the reference line `=inf=`, `=unbd=`, `=opt=`, `=best=`
   with each claimed status: **no "✓" without the checker's own accept, and no healthy
   answer that loses its "✓"**; (b) the store: only the default collection writes it; a
   stored point is checked before it is used; a worse, an equal and a better point; two
   runs racing; a stored file spoiled afterwards; (c) the reader's new refusals (a
   section line with a field; two bound sets; two right-hand-side sets; a number of more
   than 500 characters): run `--dump` or the checker on at least 150 instances of
   `collection.zip` chosen across sizes and on all of `miplib3`, and say that none is
   refused that was read before (the repair's author stopped its own scan before the 16
   largest files); judge the choice "two right-hand-side sets are refused" against the
   format's convention and against what HiGHS reads; (d) the selftest: 40 cases now; plant
   five more deliberately broken checkers of your own invention and say which of the 40
   notice.
4. **The whole chain, end to end, on real instances**: a panel run on five small
   instances with at least two strategies, then `--recheck`, then a second run that uses
   the store: every record, point file, verdict and stored file read by you against the
   model (and HiGHS's optimum): the objective a record shows is the checked point's; the
   verdict column says what happened; the store holds the best checked point. Then break
   one thing at a time (the checker not executable, the store folder read-only, a point
   edited by hand, the runner killed in the middle) and read the records again.
5. **Independence**: the checker imports nothing but the standard library, uses no float
   on the path from the file's text to the verdict, and shares no code and no constant
   with the package or with `verdict.py` beyond what §13.4 states; the final check in the
   package shares no code with the checker (it must not: two implementations of one rule).
   The two state the same tolerance: find every place the numbers 1e-6 and 1e-9 of §13.4
   are written (Python and Swift) and say whether they agree after both repairs.
6. **Step-review open ends**: read the nine reports' "not checked" sections and close the
   three you judge most dangerous.

## What you hand back

1. Findings as failing tests, confirmations as passing ones (the owner's rule: a test for
   everything found; a "cannot be tested" claim gets its test attempt too). Swift:
   `TREE/Tests/ZTronLPBranchAndBoundTests/ReviewDEF04GroupTests.swift` (and
   `TREE/Tests/ZTronLPOptimizerTests/ReviewDEF04GroupTests.swift` for the portfolio),
   suites `ReviewDEF04GroupFindingTests` (one bare failing test per finding, red now,
   named by what should hold, no `#require` before the expectation that must be seen
   red) and `ReviewDEF04GroupConfirmationTests` (green). Python:
   `TREE/Scripts/miplib/selftest/test_review_def04_group_findings.py` and
   `…_confirmations.py` (`unittest`, classes `ReviewDEF04GroupFindingTests` and
   `ReviewDEF04GroupConfirmationTests`, self-contained as the step reviewers' files are,
   run with `python3 -I <file>` in under 90 seconds). Copies of all in `G/tests/`; the
   output of your last runs in `G/review.log`.
2. `G/report.md`: findings by grade (file, line, test, RAN or read, the command and its
   output); the row of step 10 clause by clause; the counts of item 2 (a) and (b) as a
   table; what is sound; mutants and which survived; the smallest repair seen for each
   finding (NOT built); what you did not check.
3. Sources and scripts of `TREE` restored (`cmp` with `G/ref`), no job left: say so.
4. A final message of at most 40 lines: model id first; findings by grade with test
   names; the numbers the owner needs (answers the checker rejects among those the search
   returned; healthy answers refused; real instances newly refused by the reader); your
   judgment, in one line each, of the three decisions taken without the owner (the final
   check's wider rule; "infeasible" from the whole solve; two sets refused by the
   checker); what you did not check.
