# Group CUT-20, the run of 2026-12-18: records

The owner's message: "From specification-v0.2.md implement CUT-20, CUT-19 section in NOTES.md
has handover notes for this CUT". Six steps (MIR: the relaxation, the rounding, the divisors,
the best rounding, the complementation pass, the cut), each with its row's review; the group's
closing review at step 6. No review found a critical or high defect; no line of code was
changed after step 6. Nothing is committed but the Lean file.

## The order of the work

1. **Exact model first** (`model/`): the formula in fractions (`mir.py`), the directed rounding
   in doubles checked against it (`doubles.py`: 138,028 rows of 153,405 tried with every number
   on its safe side, the rest refused by the window), rows on which the formula to nearest is on
   the wrong side (`witness.py`, `search.py`, `search2.py`, `show.py`), ties of two divisors
   (`tie.py`, `tie2.py`).
2. **Lean before the code**: `verification/lean/MIRRounding.lean`, 41 claims, written by an
   Opus 5.5 · high sub-agent from `lean-brief.md`, compiled by the session with the 4.36.0 binary
   (`lean-MIRRounding-compile.txt`: no axiom beyond `propext`, `Classical.choice`,
   `Quot.sound`), the statements read against the brief, committed by path (a509d620).
3. **The six steps written in a scratch copy** of the package, tests first, as blocks
   (`kit/blocks/src1…6.swift`, `test1…6.swift`, the constants `const2…5.swift`, and a stub a
   step, `stub1…6.swift`, with the step's interface and empty answers). `kit/make_steps.py`
   cuts each step's own files from the blocks; `kit/rehearse.sh` ran every step there, stub
   then final (`rehearsal-summary.txt`).
4. **Applied step by step** in the checkout by `kit/apply_step.sh` (it refuses unless each file
   is what the step before left; `step.py start`, the stub and the red run, the files and the
   green run, `step.py done --no-build`), steps 3 to 6 by `kit/drive.sh`:

   | Step | Red run (stub) | Green run | Journal's clock |
   |---|---|---|---|
   | CUT-20.1 | 8 issues in 2 tests of 66 | 66 of 66 | 127 s |
   | CUT-20.2 | 1,012 issues in 6 tests of 72 | 72 of 72 | 69 s |
   | CUT-20.3 | 13 issues in 3 tests of 75 | 75 of 75 | 125 s |
   | CUT-20.4 | 10 issues in 5 tests of 80 | 80 of 80 | 211 s |
   | CUT-20.5 | 10 issues in 4 tests of 84 | 84 of 84 | 143 s |
   | CUT-20.6 | 11 issues in 8 tests of 93 | 93 of 93 | 158 s |

   Logs: `cut20.k-red.log`, `cut20.k-green.log`. Step 4's clock ran while a probe was building
   in the scratch copy. Release build of the suite in the checkout: 93 of 93
   (`cut20-release.log`), which is the check of the rows with "N (debug M)".
5. **The step reviews** ran on the step's own cut of the files (the same bytes as
   `refs/steps/CUT-20.k`) while the steps were being applied: `kit/make_review.py k` froze the
   files, the diff and the brief. Reports: `handoff/review-cut20.1/` to `review-cut20.5/`
   (report, brief, diff, the reviewer's own models under `scratch/`).
6. **Settlement** of their 23 findings, after step 6 was in, with no code line changed:
   `kit/settle.py` (12 passages of comments), `kit/settle_tests.py` (`kit/gaps.swift` into
   `MIRCutTests+ReviewGaps.swift`, `kit/findings.swift` into `MIRCutReviewFindingTests.swift`),
   and two tests added after that (the divisor tolerance; noise at a bound). What became of each
   finding: `handoff/review-cut20/SETTLED-steps.md`. The reviewers' cases were first run on the
   code by two throwaway probes (`kit/Probe20.swift`, `kit/Probe20b.swift`, outputs
   `kit/probe1.log`, `kit/probe2.log`), which is where the counts in the tests' comments come
   from. Numbers from exact fractions: `model/gaps.py`, `model/tolerance_side.py`.
7. **Mutants** for the closed test gaps, in the scratch copy only (`cut20-review-mutants.py`
   refuses the checkout): `cut20-review-mutants.tsv`, 16 mutants, each killed by its new test;
   13 pass every test there was before, 2 also fail a test of step 6, 1 (the gain of 1e-9)
   fails the row's own test, so that finding was no gap.
8. **Checks after the step reviews**: `cut20-settled-steps.log` and `cut20-settled-release.log`
   (`MIRCutTests` green with 101 tests, `MIRCutReviewFindingTests` red on purpose, in a debug and
   in a release build); `cut20-regress-cuts.log` (`CutTests`, `CutOptionsTests`: 432 of 432).
9. **The closing review of the group** (Fable 5.2 · xhigh, read-only, on the checkout after the
   settlement; `kit/make_review.py 6` froze the files): `handoff/review-cut20/report.md`, with
   its brief, the diff it read and the reviewer's port of the chain to Python under `scratch/`.
   9 findings, none critical or high; what became of each: `handoff/review-cut20/SETTLED.md`.
   Settled with no code line changed: seven passages of comments, 8 tests
   (`kit/group-gaps.swift` appended to `MIRCutTests+ReviewGaps.swift`), 6 mutants in the scratch
   copy (`cut20-group-mutants.py`, `cut20-group-mutants.tsv`).
10. **Checks at the end**: `cut20-settled-group.log` and `cut20-settled-group-release.log`
   (`MIRCutTests` 109 of 109 in a debug and in a release build; `MIRCutReviewFindingTests` red
   on purpose: 19 tests in a debug build, 18 in a release build, where one test of CUT-19 is
   not compiled); `cut20-regress-cuts-final.log` (`CutTests`, `CutOptionsTests`,
   `BranchAndBoundCutWiringTests`, `EngineStateTypeCutTests`, `ClosedAtTheCutoffTests`: 456 of
   456); `cut20-strict-build-scratch.log` (the build with warnings as errors, in the scratch
   copy, whose files of the group are the checkout's byte for byte: clean); `cut20-lint.log`
   (`Scripts/lint.sh` fails as before on four other files, C3, C6, D14; no line of it names a
   file of this group). The whole test suite was not run.

## To run again

- The group's filter: `swift test --filter ZTronLPBranchAndBoundTests.MIRCutTests` (and with
  `-c release` for the rows with "N (debug M)").
- The open findings: `swift test --filter ZTronLPBranchAndBoundTests.MIRCutReviewFindingTests`
  fails on purpose.
- The Lean file: `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean
  verification/lean/MIRRounding.lean` (never the `lean` launcher: it downloads).
- The models: `python3 -I gaps.py` and the others, from `model/`.
