# Brief: healthy programs that end without an answer in the default LP solve (row 22 of the open high findings; the default path)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. Hand back the pieces that are finished and proven; an unfinished piece is
  taken out of the kit and described. At most 5 builds, and one more for the proof run of the
  rules.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`, 1.16.1) only after `cd` into
  `S/authors/scratch`. No sub-agents. No downloads; never call `lean`, `lake` or `elan`
  (compile a Lean file you write into `S/lean` yourself, with the full path of the 4.36.0
  binary that the rules name; the session compiles it again; no Mathlib).

## What the owner has said that binds this repair

- "High findings must be fixed" and "And proven to prevent regression" (2026-12-24).
- A safety fix must not refuse a healthy case, and a repair of a lost answer must not turn
  a failure into a wrong answer: an answer that comes back where none did is checked against
  the planted optimum, every one.
- Non-standard mathematics is proved in Lean, in exact arithmetic, before it is built: look
  first in `R/verification/lean/*.lean` and cite a theorem by its real name; a new claim goes
  into `S/lean/<Name>.lean` and is compiled by you with the binary that the rules name
  before the code that rests on it is written. There is no way to send the session a message
  during a pass.
- HiGHS 1.16.1 is the reference where a choice of the domain is open (an iteration limit, a
  tolerance, what a solver does with a program over eight decades).

## Read first

`R/SPECIFICATION-v0.2.md` §13.17 item 117, part (e) (this finding) and items 84, 95 (finding
H1 of the same review and its repair), 107, 112, 115 and 116 (the steps at the end of a
solve as they are now: keep each); the report of the pass that found it,
`R/verification/implementation/handoff/run-2026-12-23/rep-def01h2/pass/authors/report.md`,
sections 7 and 9, its counting diagnostic
`…/rep-def01h2/pass/authors/scratch/ZZCountLostTests.swift.txt`, and the lines `ZZ LOST` of
`…/rep-def01h2/pass/logs/proof-without-the-fix.log`; `Sources/ZTronLPSimplex/Simplex.swift`,
`Simplex+UnscaledCheck.swift` (`certifiedAfterPostsolve`), `Simplex+UnboundedClaims.swift`;
`Tests/ZTronLPSimplexTests/SecondSolveLostAnswerFindingTests.swift` (the finding's test) and
`ReviewDEF01GroupTests.swift` (`ReviewDEF01Group.healthy(_:)`, which plants the optimum).

## The finding (do not edit its test)

`SecondSolveLostAnswerFindingTests/aHealthyAnswerIsNotLostToTheSecondSolveOnTwoMorePrograms`,
red in the list of the simplex target of 2026-12-28: seed 6541 with the primal method ends
"primal feasibility could not be maintained" after a second solve, and is right to 7.6e-16
without presolve; seed 6224 with the dual method ends at the iteration limit, with presolve
and without.

Counted by the pass of item 117, not taken again by the session: of 4,020 healthy programs
over 4, 6 and 8 decades (seeds 5,000 to 6,699 and 20,000 to 24,999; even seeds dual, odd
ones primal), default solve, no audit, 19 end without their optimum and none with a wrong
one; 18 of the 19 are over 8 decades. 12 are solved right without presolve (6121, 6541,
22424, 23146, 5372, 21595, 20374, 23421, 23774, 20895, 20022, 24722), and 9 of those 12
stop at the iteration limit on the presolved problem with no second solve. The other 7 fail
without presolve too: 20172, 21045, 24597 and 24997 with "an unbounded ray could not be
verified", 6224 and 23498 at the iteration limit, 20497 at the iteration limit and without
presolve with the ray.

**First, before any source line changes: take the count again and sort the 19 by cause,
with numbers.** For each: the method, how the first solve of the presolved problem ended
(status, iterations against the limit, what the limit is and where it is set), whether a
second solve ran and how it ended, how the solve without presolve ends, and what HiGHS
answers on the same program (write it as MPS into `S/authors/scratch`). Expect at least
three causes: a presolved problem that needs more iterations than the plain one is allowed;
a second solve that fails where the first answer was within reach; a claim "unbounded" on a
program that has an optimum, which the proof step then refuses. They are separate pieces.

**What should hold.** A healthy program whose planted optimum the solve without presolve
finds is answered "optimal" by the default solve, within 1e-6 of the planted objective
(relative, as the test measures). Repair the largest class first and prove it; a class that
you do not repair gets a bare failing test of its own on one or two of its seeds, with its
cause in the comment, and stays red. The 7 that fail without presolve too are the engine's
own: describe them, give each class a bare failing test, and repair one only if its cause
is the same as a class you repair.

## What must not move

- **No answer moves on a program that is answered today.** The same 4,020 programs and the
  review's own (`ReviewDEF01GroupTests`, the 1,800 of item 95), default solve and solve
  without presolve, both methods, before and after, one by one: a status that was "optimal"
  and is not, or an objective that moves beyond 1e-9 relative, is a finding against the
  repair. Count the answers that are new, and check each against its planted optimum.
- The steps at the end of a solve (items 107, 112, 115, 116, 117) are kept; say whether your
  change moves what any of them sees.
- Iterations and time: on the same programs and on the netlib models of the package's
  fixtures, the sum of iterations and the time of the default solve before and after; more
  than 5 % slower is said first in the report. A raised limit is not a repair by itself: say
  what the presolved problem needs and why.
- Before and after, each in its own hold, the filter
  `'SecondSolve|ReviewDEF01Group|CertifiedPostsolve|PresolveCertificate|netlibIsNotSolvedAgain|Unbounded'`
  of the simplex target; the whole lists of before are the start message's.
- Say first in your report which source files you changed and why each; no public
  declaration added, renamed or removed; nothing in `Sources/ZTronLPBranchAndBound`.

## Final message (at most 45 lines)

Your exact model id first; then the kit (`S/kits/REP-final`, made with `snap.sh`); then
every test that was green before and is red now, with the logs that show it, or "none";
the 19 sorted by cause with numbers; per class: repaired or not, the repair with file and
line ranges, red to green by test name, the new bare failing tests; the counts of "What must
not move" before and after; PROOF as the rules ask; the Lean files and what the compiler
said; what you did not check; decisions taken alone.
