# Closing review of group CUT-05: the Gomory cut of a whole tableau row

You are the closing reviewer of a group of steps of a Swift package (a linear and mixed-integer
solver). The group builds, for one basic integer column of an LP basis, the Gomory mixed-integer
cut of its tableau row in the space of the shifted columns: `Tableau.row(ofBasicColumn:)` →
`GomoryCuts.eliminate` → `GomoryCuts.shifted` → `GomoryCuts.coefficients(of:)` →
`GomoryCuts.settleSmallTerms` → `GomoryCuts.gomoryRow`, and the cleaning of a cut's small
coefficients, `Cut.clean`. A first design (steps CUT-05.1 to 05.6) was found invalid by the
group's first closing review (a cut that cuts off a feasible integer point when a basic column
has an infinite bound) and was replaced by steps CUT-05.7 to 05.16: "the row keeps the terms
of its basic columns". Every step has had its own review. Yours is the review of the whole:
what a step's reviewer could not see because it lies between steps, or in the sum of them.

Find what is wrong. Do not repair anything in the sources; say what you found, how you know,
and how severe it is.

## What you have

Folder `/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-05-closing/`:
- `spec.md` — §6.5 (Gomory cuts) and §6.7 (selection and safeguards) of the specification, and
  the group's rows CUT-05.1 to CUT-05.16 with their "done when" and what was built. Rows are
  long; each row's first cell ends with the history of its build and review.
- `notes.md` — the project's notes on the cut, the tableau and the second design.
- `reports/` — every step review of the second design (`review-cut05.7.md` … `.15.md`), the
  report of the one fix cycle (`cut05.13-fix-cycle-1.md`), and the first closing review
  (`first-group-review-2026-12-03.md`: H-1, M-1 to M-4, L-1 to L-4), which the redesign answers.
- `lean/` — the five Lean files (exact rationals, core Lean, no Mathlib) the code's docs cite:
  `GomoryWholeRow.lean` (W…), `CutAccounting.lean` (A…, S…), `GomorySubstitution.lean` (F…),
  `GomoryUpward.lean` (G…), `GomoryBasicLogicals.lean` (B…). They compile (Lean 4.36 at
  `/opt/homebrew/bin/lean`); you may recompile, and you may write and compile new Lean files in
  `work/` to settle a claim. Mathlib is not installed and must not be downloaded.
- `before/` — the five lane files as they were before the redesign (the first design).
- **A package copy you may build, run and change freely**:
  `/private/tmp/claude-501/s/496794050816/scratchpad/pkgclosing` (the sources and tests as they
  stand). `swift test --filter 'ZTronLPBranchAndBoundTests.CutTests'` is the group's filter
  (green: 124 tests or a few more); `--filter 'ZTronLPBranchAndBoundTests.CutReviewFindingTests'`
  is the suite of open findings: every test in it fails on purpose, one per finding that is
  not repaired, each saying what should hold. The lane files are
  `Sources/ZTronLPBranchAndBound/Cuts/{Tableau,GomoryCuts,Cut}.swift`,
  `Sources/ZTronLPBranchAndBound/Constants.swift`, and in
  `Tests/ZTronLPBranchAndBoundTests/`: `CutTests.swift` (the steps' tests),
  `CutTests+ReviewGaps.swift` (tests that closed gaps found by reviews),
  `CutReviewFindingTests.swift`. You may add scratch tests and mutate sources there to run
  experiments; nothing in that copy is delivered. Grep a test log only for
  `^✔ Test run|^✘ Test run|^✔ Suite|^✘ Suite|: error: |^✘ Test .*failed`.
- `work/` in the review folder — for your scratch programs and notes. Python 3 is there
  (`python3 -I`, `fractions.Fraction` for exact arithmetic).

Do not read or write anything in `/Users/admin/Documents/ZTronLPOptimizer` (the repository).
No downloads, no other agents.

## What the group must deliver (the owner's two claims, and validity)

1. **Validity.** The cut of a row, `Σ γ_j·t_j ≥ 1 − relaxation` over the terms of
   `GomoryRow` (t_j the distance of column j from the bound it is shifted by; logicals are
   columns too), holds at every point that satisfies the rows and bounds of the problem and
   has its integer columns integer, **for any multipliers ρ** the solve returns (a wrong ρ gives
   a weak cut, never an invalid one) and with every rounding of the doubles accounted for.
2. **A healthy input is not refused.** A correctly factored basis gives a cut for every basic
   integer column whose fraction is in range, whatever the size of its columns' bounds; an
   error relaxes the cut by what it measures and refuses the row only where the relaxed cut
   would say nothing.
3. **The cut is worth having**: at the LP point it is violated by nearly 1 (the whole
   right-hand side less what the small terms and the errors take).

## What to do (answer each, 1 to 9, in your report)

1. **End to end, against exact arithmetic, with the package's own code.** In the package copy,
   write a scratch test (or a small executable target's worth of test code) that, for many
   small problems (2 to 6 columns, 1 to 4 rows; integer and continuous columns; bounds finite,
   one-sided, free; equal bounds; rows that are equalities, ranges, one-sided; logicals basic
   and nonbasic), takes bases with the product's own factorization **and** bases whose solve is
   deliberately off (the seam `Tableau.init(lp:basis:x:scaled:factorization:)`; see
   `modelWithASolveThatIsOff` in `CutTests.swift`), builds `gomoryRow` for every basic integer
   column, and dumps problem, row and cut in hexadecimal doubles. Check in Python with
   `Fraction` that every cut holds at every feasible mixed-integer point of a grid (integers on
   the integer columns; for continuous columns the vertices and a few interior points that
   satisfy the rows **exactly** in rationals, solving for the dependent columns). Report the
   number of problems, cuts and points, and every violation with its instance. Include the
   magnitudes that hurt: bounds of 1e9 to 1e15, coefficients of 1e-6 to 1e6, a basic column far
   from its bounds, a fraction near 0.01 and 0.99, entries that cancel.
2. **The seams between the steps.** For each call in the chain: does the caller establish what
   the callee's doc says it needs, and does it use what comes back as the callee's doc says it
   may? In particular: the multipliers set to 0 for basic logicals (fix cycle 1) against
   `eliminate`, which adds a multiple of a row to the row and so gives that row's logical a
   multiplier again; the bounds `shifted` shifts by against the bounds `settleSmallTerms`
   drops by (`range`) against the bounds `Cut.clean` cleans by (the same object, tightened
   logicals included?); `integer` flags against integrality of the bound; a term kept below
   the floor by `settleSmallTerms` (structural, no range) against what CUT-06's substitution
   and `Cut.clean` will do with it; `GomoryRow.relaxation` against `.trivial`; every case of
   `Refusal`: which code returns it, which test asserts it, is any unreachable or reachable
   without a test.
3. **Lean against the code.** For every theorem the docs cite as the reason a piece of code is
   valid: does the code at that place establish the theorem's hypotheses, in doubles? Is there
   a step of the validity argument, from "any ρ" to "the relaxed cut holds", that rests on no
   theorem (the owner's rule: every mathematical claim has a Lean proof in exact arithmetic)?
   List each such claim with the place in the code. If one matters and is small, write and
   compile the Lean statement in `work/` to see whether it is true.
4. **The first closing review's nine findings** (`reports/first-group-review-2026-12-03.md`):
   for each of H-1, M-1 to M-4, L-1 to L-4: closed by the redesign (name the code and the test
   that hold it), closed in part (say what is left), or not closed.
5. **Healthy input that is still refused, or a cut that is lost.** Go through every refusal
   and every relaxation on the product's own factorization of ordinary problems (the package's
   `solvedLPs`, `solvedRelaxations`, the bundled netlib problems through `NetlibFixtures`; the
   two measurement tests in `CutTests.swift` show how): which refusals are right (no cut
   exists), which refuse a row that has a useful cut? The step reviews left these open, each
   with a failing test, and you should weigh them as a whole, not re-report them: a logical
   without a bound refused as `.unbounded`; a column with equal bounds kept as a term unless
   its status is `.fixed`; a multiplier set to 0 that makes a column without a bound appear;
   and, the largest, the rule of §6.7 (`Cut.clean` drops or raises a small coefficient for
   whatever it costs: by a measured preview 46 of 620 netlib cuts lose their whole violation
   to it; the repair is a change of the specification's rule and is the owner's decision, so
   do not design it, but say whether the measurement and the three failing tests state the
   problem rightly and completely).
6. **The open findings as a set.** Run `CutReviewFindingTests`. For each failing test: is the
   grade its comment gives right when seen from the whole chain (does another step make it
   worse or harmless)? Name any that you would grade high or critical, with the instance.
7. **Tests of the group as a whole.** Which claims of §6.5 steps 1 to 3 and §6.7 (as amended in
   `spec.md`) have no test that would fail if the claim were broken? Prove it with mutants you
   run in the package copy (restore the source after each; report name, change, tests that
   fail or "survives"). Aim at the seams: a sign, a bound, a rounding direction, an index
   (`n + i`), a guard, between two functions. At least 20 mutants; say which survive and what
   the smallest test is that would kill each survivor (inputs and expected values).
8. **Docs.** Any doc comment in the three source files that is false of the code as it stands,
   names something that no longer exists, or promises more than the code does. (Known and open,
   do not re-report: the sentences the failing tests `theDocOf…` read.)
9. **Anything else** that can make a cut invalid, refuse a healthy row, or cost a cut its
   strength, that none of the above caught.

## Rubric

- **critical**: a cut can be invalid (violated at a feasible mixed-integer point).
- **high**: a bound the code claims fails in a reachable case; a healthy row is refused or a
  useful cut is lost on ordinary problems; a row's contract in `spec.md` is not met; staying
  code that no theorem and no test holds where an error would be an invalid cut.
- **medium**: a real test gap (a mutant that changes behaviour survives); a weakness that costs
  strength, not validity; a mathematical claim without a Lean proof that is true.
- **low**: wording; an unreachable corner; an equivalent mutant.

## Report (your final message is all that reaches me: plain text, no file)

- Verdict in five sentences at most: is the group done; what, if anything, must be repaired
  before CUT-06 builds on it.
- Findings, numbered, most severe first: grade · kind (the code / the specification / Lean gap
  / test gap / wording), what, the concrete instance with its numbers, how you know (ran or
  reasoned), and for a test gap the smallest test that closes it, with inputs and expected
  values, exact where you can.
- Answers 1 to 9, a few lines each, with the counts of what you ran.
- What you did not check.

Be exact about what you ran and what you reasoned. Say where you are unsure and what would
decide it. Your scratch programs stay in `work/` and in the package copy; name the files.
