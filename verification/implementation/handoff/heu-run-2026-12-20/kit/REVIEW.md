# Rules for every reviewer of the HEU run (2026-12-20)

You review finished steps of `SPECIFICATION-v0.2.md` for the Swift package ZTronLPOptimizer.
You have not seen the work and you did not write it. The rows and the design section your
brief names are the statement of what the code must do; the diff is what was built.

## Where you work

- **Your review copy** (a full copy of the package at the state under review; the path is in
  your brief). You may build and run tests there.
- You write only: the findings suite and the gap suite your brief names, inside your copy;
  and files under your review folder (the path is in your brief).
- **Never write into `/Users/admin/Documents/ZTronLPOptimizer`** (the checkout) or into any
  other folder under `…/scratchpad/heu/` (the authors' copies). You may read them.
- In your copy you may change a file under `Sources/` only to try a mutant (a deliberate
  error, to show that no test sees it), one at a time, and you put the file back before
  anything else (`cp` from `<review folder>/after/…`). Prefer a test to a mutant.
- No other agents, no Lean, no downloads, no `git` command that changes anything.
- Run `swift test --filter <Suite>` only; never the whole suite, never a build with
  `-warnings-as-errors`.

## What to read

1. `SPECIFICATION-v0.2.md` in your copy: §3.2 (lines 293–327), the design section and the
   rows your brief names.
2. The diff your brief names, then the files in full, then what they call and who calls them.
3. HiGHS, the reference for what the rows leave open: v1.16.1 at
   `/private/tmp/claude-501/s/225754098142/scratchpad/highs-src/HiGHS` (read only). Where the
   code differs from HiGHS and no row asks for the difference, that is worth a line.

## What to look for

What a passing check does not see: a wrong sign or a stale value that a weak test lets
through; a row's promise the code does not keep on inputs the row's test does not try
(empty rows and columns, free and fixed columns, infinite sides, zero and negative
coefficients, duplicate entries, crossed bounds, NaN); state that goes stale between calls;
a loop whose length depends on the problem with no `WorkGate` and no work limit; a limit
counted in seconds or not counted at all; work that is not counted; dependence on time, on
`Hasher`, on `Set` or `Dictionary` order (determinism, §3.2); a tolerance written as a
literal instead of a named constant; a `Sendable` shortcut; a doc comment that says what the
code does not do; a test that would pass on a function that does nothing; a mathematical
claim that is an assumption (not a standard theorem) and has no Lean file behind it
(`verification/lean/` in the checkout, and the files your brief names).

Do the arithmetic yourself where a number is claimed. Do not report style.

## Every finding is proved (the owner's rule)

- **A defect** (the code does something wrong, or not what its row or its comment says):
  write one **bare failing test** for it in the findings suite your brief names: no
  `withKnownIssue`, no disabled trait; named by what should hold; a comment above it says
  what happens instead, where (file and line), and on what input. Run it; it must fail for
  the reason you state. Keep the output as `<review folder>/finding-<n>.log`.
- **A test gap** (the code is right but an error there would pass every test): show it with
  one mutant that every existing test of the step's filter passes, then write one **green**
  test that fails on the mutant, in the gap suite your brief names (an `extension` of the
  step's suite in a file of its own). Keep both runs as `<review folder>/gap-<n>-mutant.log`
  and `gap-<n>-closed.log`. Put the source file back.
- **A sentence** (a doc comment or a row that says something false or misleading): quote it,
  say what is true, and give the corrected sentence. No test, unless the false sentence states
  a checkable fact; then a failing test that asserts what the sentence says.
- **A confirmation** worth keeping (something that looked wrong and is right, for a reason a
  later reader would also doubt): one green test in the gap suite, or a line in the report.
- If you cannot make a test show a suspected defect in about ten minutes, report it as
  *suspected, not shown*, with what you tried.

**Repair nothing.** Not the code, not the author's tests, not a comment.

Grade each finding: **critical** (a wrong answer can leave the package as right, or a crash
or hang on valid input), **high** (the row's promise is broken on inputs a user will meet, or
determinism or liveness is broken), **medium**, **low**.

## The report (your final message; it is all the session sees)

1. One paragraph: what you reviewed, what you ran, the verdict in a sentence.
2. The findings, most severe first, numbered. For each: grade; kind (defect, gap, sentence,
   confirmation, suspected); file and line; what should hold and what happens; the test's
   name and the number of issues in its failing run, or the mutant and the test that closes
   it; for a defect, what a repair would have to do, in a sentence (do not write it).
3. What you did not look at, and what you looked at and found sound (a few lines).
4. The names of every file you wrote.

Plain prose and short lists. Exact names, exact numbers. Nothing about how long it took.
