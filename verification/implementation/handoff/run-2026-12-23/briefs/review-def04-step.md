# Brief: review of ONE step of group DEF-04 (D4: the independent checker and the solution store)

You are the reviewer the specification names for one step ("Opus 5.5 · high, this step";
the run uses the current Opus) of a Swift 6 LP/MILP solver package and its benchmark
scripts. Your step number `k` is in the message that sent you here. **State your exact
model id in the first line of your final message.**

The group builds the one defense that shares nothing with the package: a Python checker
(`Scripts/miplib/check_solution.py`, the standard library only, every number a
`fractions.Fraction` read from its text) that reads a model file and a solution file and
judges the point in exact arithmetic (steps 1 to 5); the runner and the panel scripts
that write points, ask the checker and take their verdicts through `verdict.py` (6, 7);
a store of the best checked point per instance used as a reference (8); and a final check
inside the search before an answer leaves it (9). A wrong "✓" from this group is believed
by every later comparison: that is the failure to look for.

## Where you read and work

`S` = `/private/tmp/claude-501/s/149215044765/scratchpad/def04`, `G` = `S/review/step<k>`.

- `S/kits/DEF-04.<k>` (cumulative whole files after your step), `S/kits/DEF-04.<k-1>`
  (before it; for k = 1: `S/base`): **your step is the difference of the two.** Earlier
  steps have their own reviewers: a defect that is wholly in an earlier step's lines is one
  line in your report ("seen in step j"), not a finding of yours, unless your step makes
  it reachable or relies on it.
- `G/spec.md`: the ten rows, design §13.0 and §13.4. The whole specification may be read
  at `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (BEN-01's rows hold
  the verdict rules that step 7 takes over: grep `BEN-01.6`).
- `S/authors/report.md` (the author's sections per step and open choices: read your
  step's and the list of open choices first; an open choice is not a finding by itself:
  judge it), `S/logs/DEF-04.<k>-red.log`, `-green.log`.
- **Steps 1 to 8:** `G/pkg` is yours: `G/pkg/Scripts` is the scripts' folder after your
  step, `G/pkg/.corpora` a corpus folder of your own (`miplib2017/collection.zip`, the
  `.solu` file, `miplib3` are read-only links; `panel/` is yours). For k ≥ 6
  `G/pkg/Scripts/miplib/.build/release/Runner` is the built runner (built from the state
  after step 10; its source did not change after step 6). **Do not build the runner or
  the package** (the machine is heavily loaded); read `Sources/Runner/main.swift` in the
  kit and exercise the binary. Runs of the panel: at most 3 instances at a time, limits of
  at most 10 seconds, small instances (`gt2`, `p0033`, `egout`, `flugpl`, `22433` and the
  like).
- **Step 9:** your tree is
  `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg` (the author's lane, at the
  state after step 10: beside step 9 it holds step 10's `Portfolio.swift` and the final
  form of the hook in `FinalCheck.swift`; the kit of step 9 has the hook as a
  `@TaskLocal static var`; a warm debug build). One build at a time
  (`swift build --build-tests`, then `swift test --skip-build --filter …`; a build can
  take ten minutes or more on the loaded machine); filters only, never a whole test
  target; change sources only as mutants and restore them (`cmp` against
  `S/kits/DEF-04.10`); write your test file there.
- Do not write to, or run any command in, `/Users/admin/Documents/ZTronLPOptimizer`
  (reading is allowed). Write only under `G` (and, for step 9, the tree named above). No
  git command that changes anything, no downloads, no sub-agent, no background job left.
  `python3 -I` for every Python run.

## Grades

- **critical**: a false "✓": the checker, a verdict or the store accepts a point that is
  not a point of the model as the file states it, or an objective that is not the point's;
  the final check lets such an answer leave the search as `.optimal`; a stored reference
  that is wrong and then judges later runs.
- **high**: a false "✗" or a refusal on healthy input: a model file the package reads and
  that MIPLIB 2017 or MIPLIB 3 really contains is read differently by the checker than
  its text says (a default bound, a negative RANGES value on an E row, an objective
  constant, a marker, an `RHS` on the objective row, the fixed layout); a healthy answer
  of the search turned into a failure; a verdict that is silently wrong or missing in a
  record; a test or selftest that stays green with the thing it names broken, where the
  thing matters.
- **medium**: false sentences; a row's "Done when" not met as written; costs (time on a
  large instance); a crash where an exit code 2 with a line was promised.
- **low**: the rest.
Say RAN or read for each, with the command and its output.

## What to do

1. **The row against the code**: every clause of "Do" and "Done when" of row DEF-04.<k>,
   one line each: met, met differently (say how), not met. Run the row's command yourself.
2. **Independence** (steps 1 to 5): the checker imports nothing but the standard library,
   uses no float anywhere on the path from the file's text to the verdict (find every
   `float(`, `/` on non-Fractions, `math.`, `round(`), and shares no code with the package.
3. **Attack your step's own lines**, by cases you write: for the reader steps, real MPS
   texts in both layouts with the features your step reads, each compared with what the
   format says (and, where the brief of the author says the package's documented
   behaviour decides, with `Sources/ZTronLPCore/IO/MPSFormat.swift`'s doc comments, read
   only); at least 20 instances of `collection.zip` through `--dump` or the checker, to
   see that nothing real is refused or misread (say which features of real files your
   step's code meets: negative RANGES, `MI` bounds, `BV`, objective constants, `OBJSENSE`
   sections, names with special characters, a second RHS vector, `RANGES` on N rows);
   for the solution reader, points with exponents, signs, duplicate names, missing
   columns, very long decimals, `nan`/`inf` texts; for the runner and scripts, records and
   points as a run writes them, a hand-edited point, a point file that is missing,
   truncated or of another instance, a checker that times out or crashes: what verdict
   does the record carry then; for the store, two runs racing for one instance, a worse
   and an equal objective, a stored file that was spoiled afterwards; for step 9, the
   tolerance at its edge both ways, a maximization model, an objective constant, a search
   that ends by a limit, `presolve: .reduce`, an unbounded or infeasible answer (no
   point: nothing to check), and what a caller sees when the check refuses.
4. **The tests of the step**: for each, one mutant of the step's code that should turn it
   red; say which mutants survive.

## What you hand back

1. Findings as failing tests, confirmations as passing ones (the owner's rule: a test for
   everything found). Steps 1 to 8: `G/findings/test_review_def04_step<k>_findings.py`
   (`unittest`, class `ReviewDEF04Step<k>FindingTests`: one bare failing test per finding,
   red now, named by what should hold) and
   `G/findings/test_review_def04_step<k>_confirmations.py` (class
   `ReviewDEF04Step<k>ConfirmationTests`: green: what you checked and found right, the
   mutants you killed as far as a test can hold them). Both find the scripts through the
   environment variable `DEF04_SCRIPTS` (default: `G/pkg/Scripts/miplib`), carry their
   model and point texts inside the file (written to a temporary folder), and run with
   `python3 -I -m unittest <file>` in under 60 seconds. Step 9: a Swift file
   `Tests/ZTronLPBranchAndBoundTests/ReviewDEF04Step9Tests.swift` in the tree, suites
   `ReviewDEF04Step9FindingTests` and `ReviewDEF04Step9ConfirmationTests`, with a copy in
   `G/findings/`. The output of both runs in `G/review.log`.
2. `G/report.md`: findings by grade (file, line, test, RAN or read, the command and its
   output); the table of item 1; what is sound; mutants and which survived; the smallest
   repair seen for each finding (NOT built); what you did not check.
3. A final message of at most 30 lines: model id first; findings by grade with test
   names; the row's clauses that are not met; what you did not check.
