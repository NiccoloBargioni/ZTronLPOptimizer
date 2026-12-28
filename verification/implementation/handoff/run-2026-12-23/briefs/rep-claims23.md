# Brief: what the default LP solve takes from its run without scaling without a proof (rows 23 and 24 of the open high findings; the default path)

Read `/private/tmp/claude-501/s/523035753280/scratchpad/run/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. Hand back the pieces that are
  finished and proven; an unfinished piece is taken out of the kit and described. At most 5
  builds, and one more for the proof run of the rules. Plan them before the first one, and
  keep one for a run that you do not expect to need: two passes of this run had none left
  for it.
- **Every `swift` and `swiftc` command goes between
  `zsh /private/tmp/claude-501/s/523035753280/scratchpad/run/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`, 1.16.1) only after `cd` into
  `S/authors/scratch`. No sub-agents. No downloads; never call `lean`, `lake` or `elan`
  (compile a Lean file you write into `S/lean` yourself, with the full path of the 4.36.0
  binary that the rules name; the session compiles it again; no Mathlib).

## What the owner has said that binds this repair

- "High findings must be fixed" and "And proven to prevent regression" (2026-12-24).
- A safety fix must not refuse a healthy case. **No answer that is right today is another
  one afterwards, and no solve that ends with an answer today ends without one.** A repair
  of row 21 was refused on 2026-12-28 for exactly this: it lost two right answers, and only
  on seeds that nobody had run before. So this pass runs a sample that nobody has run, and
  shows the count on it first in its report.
- A repair of a wrong answer must not make another wrong answer: every answer that is new
  or that moves is checked against the planted optimum, every one.
- Non-standard mathematics is proved in Lean, in exact arithmetic, before it is built: look
  first in `R/verification/lean/*.lean` (`UnscaledResolve.lean`, `RoundedRowDuals.lean` and
  the files that item 95 and item 119 name) and cite a theorem by its real name; a new claim
  goes into `S/lean/<Name>.lean` and is compiled by you with the binary that the rules name
  before the code that rests on it is written. There is no way to send the session a
  message during a pass.
- HiGHS 1.16.1 is the reference where a choice of the domain is open. On these programs it
  is no guide: the pass that found them saw it find the optimum of seed 24773 without its
  presolve, say "Infeasible" with it, and end in "Solve error" on seed 5748. The planted
  optimum is the measure.
- The owner on the cost of the last step of item 119 (a failed default solve is made once
  more without presolve): "That's a massive increase", then "No leave it documented". So
  that step stays as it is, and nothing of this pass may make a solve that ends with an
  answer today slower by more than the limit below without saying so first.

## Read first

`R/SPECIFICATION-v0.2.md`: §4.2 (the run without scaling, its table, and the paragraph
"Where the run without scaling leaves no answer"), §13.17 item 119 whole (the repair that
this pass continues: (b) what was built, (e) 1 and 2 which are these two findings, (f) what
it left), items 84 and 95 (`holdsByTheCheck`: an optimum that its own duals prove), and
items 107, 112, 115, 116 and 117 (the steps at the end of a solve as they are now: keep
each). The report of the pass that found the two,
`R/verification/implementation/handoff/run-2026-12-23/rep-lost22/pass/authors/report.md`,
sections 1, 3, 5, 7 and 9, and its diagnostics in `…/rep-lost22/pass/authors/scratch/`
(`ZZLost22Tests.swift.txt` is the count over the families, `compare-final.py` and
`counts.py` compare two runs of it model by model; use them, do not write them again).
Sources: `Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift` (the table),
`Simplex+ProvedAnswers.swift` (`secondRunOrProvedAnswer`, `provedAnswer`, `furtherRuns`,
`isProved`, `leavesNoAnswer`), `Simplex.swift`, `Simplex+UnboundedClaims.swift`. Tests:
`Tests/ZTronLPSimplexTests/LostAnswersFindingTests.swift`, `ProvedAnswersTests.swift`,
`ReviewDEF01GroupTests.swift` (`ReviewDEF01Group.healthy(_:)` plants the optimum).

## The findings (do not edit their tests)

In `LostAnswersFindingTests`, red in the list of the simplex target of 2026-12-28:

1. `aHealthyProgramIsNotCalledInfeasible` (row 23): seed 5748 by the primal method with
   everything else at its default, and seed 24773 by the dual method without presolve, end
   "infeasible" although both have their planted optimum. The scaled run ends at the
   planted optimum, which misses the problem before scaling by more than ten tolerances;
   the run without scaling after it loses the way and claims "infeasible" with a
   certificate that passes the check; the table of §4.2 takes such a claim over the
   answer. A wrong answer returned as right. 2 of 23,280 solves.
2. `anAnswerOfTheRunWithoutScalingIsNotOffByMoreThanTheCheckAllows` (row 24): seed 110,648
   by the primal method ends "optimal" 3.7e-6 off; the scaled answer was right to 1e-12;
   the run without scaling ends at another point that holds by the measure, and nothing
   asks whether its duals prove it.

The other three tests of that file are not this pass's (two programs that the engine calls
unbounded at the optimum, the circle of 50,000 iterations, the mixed model 58): change
nothing for them; if your change turns one of them green or moves what it prints, say so
and why.

**First, before any source line changes, with numbers (a diagnostic file `ZZ…` in the
lane, taken out again before the kit):**

- For each of the three solves: how the scaled run ended (status, iterations, objective
  against the planted one, by how much its point misses the problem before scaling, whether
  its own duals prove it: `holdsByTheCheck`); what the run without scaling returned (status,
  iterations, its point or its certificate); which line of the table takes it; which of the
  later steps of the solve see it and what each does.
- Why a certificate of infeasibility passes the check on a program that has a point. What
  the check measures and by how much the certificate passes; and the same certificate in
  exact fractions (Python `fractions`, on the program as stored), against the planted
  point: by how much does it fail there? A certificate that holds exactly and a point of
  the program exclude each other; cite the theorem that says so or prove it.
- The count that the repair stands on, over the samples of "What must not move": how many
  solves reach the run without scaling at all; of those, how many return a claim
  ("infeasible", "unbounded") where the scaled run had ended optimal, and how many return
  an optimum that its own duals do not prove; for each such solve, what the further runs
  of item 119 would answer and how far that is from the planted optimum; and how many of
  the answers that the table takes today in these two ways are right (within 1e-6 of the
  planted optimum, or a right claim on a program that has no optimum).

**What should hold.** A healthy program is not called infeasible or unbounded where a run
of the solve has an optimum that the checker of §13.4 accepts on the problem before
scaling and that its own duals prove; and an optimum of the run without scaling is not
returned more than 1e-6 off where such a proved optimum is to be had.

**A form to start from, not a prescription:** the table of §4.2 is not changed, and what
it returns stands wherever nothing better is proved. Where the scaled run had ended
optimal and the run without scaling returns a claim, or returns an optimum that its own
duals do not prove, the further runs of item 119 are asked (the same runs, the same
limits); the first that ends at an optimum that passes both tests (the checker on the
problem before scaling, `holdsByTheCheck`) is the answer, with a warning that names the
run; where none does, the answer is today's, bit for bit. Say what you built instead if the
numbers ask for something else, and why. What no form may do: turn a right "infeasible" or
"unbounded" into an "optimal" (a program without a point can have points within the
tolerances: count them), take an optimum without the proof, or change the answer of a
solve whose run without scaling returns a proved optimum.

## What must not move

- **Two samples, and the second is one that nobody has run.** Sample 1: the 5,820 healthy
  programs of the count of item 119, as `ZZLost22Tests.swift.txt` takes them (4,020 among
  the seeds 5,000 to 6,699 and 20,000 to 24,999 over 4, 6 and 8 decades, and the 1,800 of
  item 95), both methods, with presolve and without: 23,280 solves, one by one, before
  and after. Sample 2: as many healthy
  programs on seeds that no pass has run (take 200,000 to 205,819 if the generator takes
  them, and say what you took), the same four solves each; run it BEFORE your last build,
  not after it. On both: a status that was "optimal" and is not, or an objective that
  moves by more than 1e-9 relative on a solve that was within 1e-6 of its planted optimum,
  is a finding against the repair and is said first. Every answer that is new or that
  moved is listed with its distance from the planted optimum before and after.
- **Programs without an optimum.** The planted infeasible and unbounded programs that the
  tests of the simplex target hold (find them: the families of `ReviewDEF01GroupTests`, of
  the tests named `…Unbounded…` and of items 107, 112 and 115), before and after: none
  that is called infeasible or unbounded today and is so is "optimal" afterwards. If the
  target has no such family that reaches the run without scaling, make one in a diagnostic
  file (a healthy program of sample 1 with one row turned so that no point is left) and say
  how many of its solves reach your change.
- The steps at the end of a solve (items 107, 112, 115, 116, 117 and the two steps of item
  119) are kept; say whether your change moves what any of them sees. The crossover of the
  interior point calls the same second run (`InteriorPoint.swift`; item 119 (f) 6): say
  whether your change reaches it, and if it does, count its answers before and after on the
  programs of sample 1 over 8 decades.
- Iterations and time: on both samples and on the netlib models of the package's fixtures,
  the sum of iterations and the instructions or the time of the default solve before and
  after; more than 5 % more is said first in the report.
- Before and after, each in its own hold, the filter
  `'SecondSolve|ReviewDEF01Group|CertifiedPostsolve|PresolveCertificate|netlibIsNotSolvedAgain|Unbounded|ProvedAnswers|LostAnswers|GivenUpSlack|WithinTheCheck|BeyondTheCheckSwitch|NearMultipleMeasureNote|DefaultLeavesNearMultiples'`
  of the simplex target; the whole lists of before are the start message's.
- Say first in your report which source files you changed and why each. Only files of
  `Sources/ZTronLPSimplex/`; no public declaration added, renamed or removed; nothing in
  `Sources/ZTronLPBranchAndBound` or `Sources/ZTronLPCore`.

## The tests that the kit carries

- The two findings turn green unedited (three cases). A case that you do not repair stays
  red and is described with its numbers.
- Tests of your own for every line and every condition that you add: each guard has a test
  that is red without it. Hold what is right today as well: a healthy program whose run
  without scaling returns a proved optimum has that answer, bit for bit; a program without
  a point that reaches your change is still called so.
- Mutants: at most eight and `fix-out`, each a folder `S/authors/mutants/<name>/` that
  holds only the changed files under their package paths, with `prove-names.zsh` beside
  them in the form of
  `R/verification/implementation/handoff/run-2026-12-23/rep-reduce21b/pass/authors/mutants/prove-names.zsh`
  (MUTANTS, MUTANT_FILES, MUTANT_NAMES, F). At least: the further runs asked after a proved
  optimum of the run without scaling; an optimum taken without the checker; without the
  duals; a claim replaced where the scaled run had not ended optimal; the warning missing.
  **A guard that has no mutant, or whose mutant you did not see red, is said first in the
  final message**: the session then builds one itself.
- A defect that you meet and do not repair gets a bare failing test in a file of its own
  named `…FindingTests.swift`, with its cause and its numbers in the comment.

## Final message (at most 45 lines)

Your exact model id first; then the kit (`S/kits/REP-final`, made with `snap.sh`); then
every test that was green before and is red now, with the logs that show it, or "none";
then the counts of "What must not move" on both samples, before and after, the answers
that moved first; the three cases, red to green by test name, or what is left of them; the
repair with file and line ranges; what the certificate of row 23 is in exact fractions;
iterations and time before and after; PROOF as the rules ask, the mutants and which of
them you saw red and how; the Lean files and what the compiler said; what you did not
check; decisions taken alone.
