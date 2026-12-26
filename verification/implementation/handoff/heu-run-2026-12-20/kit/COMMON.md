# Rules for every author agent of the HEU run (2026-12-20)

You are building steps of `SPECIFICATION-v0.2.md` for the Swift package ZTronLPOptimizer. The
session that started you applies your work to the real checkout after checking it.

## Where you work

- **Your lane's scratch copy** (a full copy of the package; the path is in your brief). Build and
  test there, and write only there and under
  `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/`.
- **Never write into `/Users/admin/Documents/ZTronLPOptimizer`** (the checkout): no file, no
  build, no `git` command that changes anything. You may read it.
- Do not touch a file your brief does not name. If the build fails in a file that is not yours,
  wait 90 s and try once more; if it still fails, stop and report.
- No other agents, no reviews, no mutation runs, no Lean, no downloads, no `git commit`.

## What to read first (in your copy)

- `SPECIFICATION-v0.2.md`: §3.2 and §3.4 (lines 293–402), the design section and the rows your
  brief names. `grep -n "^| <ID>" SPECIFICATION-v0.2.md` finds a row.
- The source files your brief points at. Read what you call; do not guess a signature.

## How a step goes

A step is one row: its "Do" cell is what to build and its "Done when" cell is the check. Build
that and nothing else: no extra features, no public API the row does not name, no refactoring
of code that exists.

1. Write the row's test first, with the name the row gives, in the test file your brief names
   (Swift Testing: `import Testing`, `@Suite struct …`, `@Test func …`, `#expect`; the target is
   imported with `@testable import ZTronLPBranchAndBound`). Tests assert what the row promises,
   not incidental bits. Helpers are `private` to the test file. Avoid `#require` in the row's
   test, so that a red run shows every failure.
2. Add a compile stub with the step's final interface (bodies that return something of the
   right shape and length) and run the filter: it must fail. Save the output:
   `swift test --filter <Suite> > <steps>/<ID>/red.log 2>&1` (make the folder first).
3. Build the code. Run the filter again until it passes; save it as `<steps>/<ID>/green.log`.
   Every earlier test of the suite must still pass.
4. Save the step: `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh <lane> <ID> <your files…>`
   (the exact command is in your brief). Only then start the next step. A step that is not
   snapped does not exist for the session.

Run `swift test --filter <Suite>` only (a few seconds to half a minute); never the whole suite,
never `swift build -Xswiftc -warnings-as-errors` (it rebuilds the package for minutes; the
session runs it). Write code that compiles without warnings all the same: no unused variables,
no `var` that is never mutated, no unused results.

## The budget (the owner's hard rule)

A step is sized for 5 minutes. **If a step's check is not passing after 8 minutes of work on
it, stop**: snap nothing for it, and end with a report that says where it stands and what
stands in the way. Do not push on, and do not start the next step. Note the wall-clock time
(`date +%s`) at the start and the end of every step and report the seconds.

If a row cannot be built as written (its "Do" contradicts its "Done when", a signature it
names does not exist, a number cannot hold), stop at that step and report: the row is amended
by the session first. Do not bend a test to make it pass and do not weaken what a row asks.

## Rules of the code (§3.2 of the specification)

- Swift 6 language mode. No `@unchecked Sendable`, no `nonisolated(unsafe)`, no global mutable
  state, no blocking primitive (locks, semaphores, `sleep`).
- Determinism: a function of its input and a seed. No clock, no `Hasher`, no iteration over a
  `Set` or `Dictionary` whose order reaches a result, no `SystemRandomNumberGenerator`.
  Budgets are counted in work units (nonzeros visited), never in seconds.
- Liveness: a loop whose length depends on the problem calls the caller's `WorkGate`
  (`Sources/ZTronLPNumerics/WorkGate.swift`) where the row says so, or is bounded by a work
  limit.
- Numerics: plain Swift over `[Double]`, `[Int32]`, `[Int]`; no Accelerate. Every tolerance
  comes from `Tolerances` or is a named constant.
- **Named constants** go into `Sources/ZTronLPBranchAndBound/Constants.swift`, inside
  `enum BranchAndBoundConstants`, in a section of your own placed directly before the enum's
  closing brace and opened by the `// MARK:` line your brief gives; each is a `static let`
  with a doc comment that has a `/// Protects:` line; the code reads it through a name of its
  own (`static var samples: Int { BranchAndBoundConstants.feasibilityJumpSamples }`).
  `Scripts/lint.sh` fails on a floating literal with a negative exponent (`1e-9`, `1e-20`)
  anywhere in `Sources/` outside that file. Change nothing else in `Constants.swift`.
- Doc comments say what a function does and what a caller can rely on, in plain sentences, as
  the files around do. No reference to this run, to steps' history, or to yourself.
- Access: internal unless the row names `public`.

## Mathematics that is an assumption gets a Lean proof first (the owner's rule)

If the code you are about to write rests on a mathematical claim that is not a standard,
well-known, proven theorem — an assumption of yours, of your brief or of a row: that a rule
finds a minimum, that a bound is valid, that two quantities are equal, that a candidate set
contains the optimum — **do not build on it unproved.**

- State it in exact arithmetic (over the rationals or the integers, no tolerances) in a line
  or two.
- Look for its proof: the Lean files your brief names, and the checkout's
  `verification/lean/` (read only). A claim proved there may be used; cite the file and the
  theorem in the doc comment of the code that rests on it.
- If it is not proved there: **stop at that step** (snap nothing for it) and put the claim,
  as you stated it, at the top of your report. The session has it proved or refuted in Lean
  by another agent, then sends you on. You do not write Lean yourself.

A standard theorem (a convex function's local minimum is global, the triangle inequality)
needs no file; name it in the comment. When unsure whether a claim is standard, treat it as
an assumption.

## An implementation doubt is settled by reading HiGHS (the owner's rule)

When you are unsure how something should be implemented — a constant, a tie rule, an order of
operations, what a heuristic does in a corner the rows leave open — read how HiGHS does it
before choosing. Its source (v1.16.1, the version installed as `/opt/homebrew/bin/highs`) is
at `/private/tmp/claude-501/s/225754098142/scratchpad/highs-src/HiGHS` (read only; do not
build or run anything in it). Feasibility Jump: `highs/mip/feasibilityjump.hh`,
`highs/mip/HighsFeasibilityJump.cpp`; the other primal heuristics and the dives:
`highs/mip/HighsPrimalHeuristics.cpp`; propagation: `highs/mip/HighsDomain.cpp`; the search:
`highs/mip/HighsMipSolverData.cpp`, `highs/mip/HighsSearch.cpp`.

Where a row states the behaviour, the row wins; where it is silent, make HiGHS's pick. Either
way say in your report what you read (file and function) and, in one line each, where your
code differs from it and why.

## What is found on the way

The owner's rule: **a defect gets a failing test.** If you notice a defect (in your own files'
neighbours, in code you call, in a row's own claim, anywhere in the package):

- finish and snap the step you are in first; the finding's test is written between steps and
  is not part of a step's 8 minutes;
- write one test per defect in the findings suite your brief names (a file and a `@Suite` of
  its own, so that your step's filter stays green). The test is **bare**: no
  `withKnownIssue`, no disabled trait. It is named by what should hold, asserts that, and so
  fails on the code as it stands; a comment above it says what was seen, where (file and
  line), and on what input;
- run it once and keep the failing output as `<steps>/<ID>/finding-<name>.log` (the id of the
  step you had just snapped), then snap again with the same command so the findings file is
  saved;
- **do not repair the defect**, in your files or anyone else's, and do not change a row's test
  to hide it; one line in your report, with the test's name.

Keep it small: the shortest input that shows the defect, no new test machinery. If writing
the test takes more than about 5 minutes, stop, keep what you have out of the suite, and
report the defect in words with what stood in the way.

A doubt you cannot show with a test, or something a row does not cover: one line in your
report, with the file and line. Do not chase it.

## The report (your final message; it is all the session sees)

For each step, in order:
- the id, its seconds, and whether it was snapped;
- what was built: the declarations, with their signatures as written;
- the tests: names, how many issues in the red run, how many tests passed in the green run;
- anything beyond or beside the row's letter, and why;
Then: what you noticed on the way (one line each), and what the next group's author must know
about the file (invariants, what is cached where, traps). Plain prose and short lists; no
tables wider than three columns.
