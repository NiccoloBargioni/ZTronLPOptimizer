# Brief: with `nodePropagation` and `dualProofs` together a search loses a point (finding 1 of the group review of TRE-02)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started.

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you (`S/base` = PKG then).
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** The mechanism established with its evidence and one failing
  test green is a good hand-back. Read the clock with `date -u`. At most 5 builds in all.
  The machine is slow (another project runs simulators on it; a build takes 10 to 25
  minutes): plan each build.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only). HiGHS (`/opt/homebrew/bin/highs`) only after `cd` into
  `S/authors/scratch`. No sub-agents. No downloads; never call `lean`, `lake` or `elan`.

## The finding

Both options are off by default. `nodePropagation` (group TRE-01) propagates bounds at the
nodes; `dualProofs` (groups TRE-02 and TRE-03) keeps rows made from the rays of infeasible
nodes and from nodes closed by their bound in a pool, and reads them at later nodes. The
rows promise that an option changes no answer. The review of the whole group TRE-02
(2026-12-24; `R/verification/implementation/handoff/run-2026-12-23/grp-tre02/report.md`,
finding 1; `R/SPECIFICATION-v0.2.md` §13.17 item 79, last paragraph) found that the two
together do, on models built where the engine's tolerance, the rule for incumbents
(`IncumbentRule`, 1e-7 in the row's unit) and the independent checker of §13.4 (1e-6)
disagree: its family `edgeCycle` (300 models; in `Tests/ZTronLPBranchAndBoundTests/ReviewTRE02GroupTests.swift`).
Of 600 pairs "both options" against "`nodePropagation` alone": the kind of answer changes
in 12 (dual node engine) and 18 (primal), a point is lost in 4 and 7, an optimum is worse
in 1. With `dualProofs` alone against no option: 0 of 600.

| model | `nodePropagation` | both options | HiGHS 1.16.1 defaults | HiGHS at 1e-9 |
|---|---|---|---|---|
| cycle 81, both engines | `.optimal` −20.9 | `.infeasible` | Optimal −20.8999993272 | Infeasible |
| cycle 26, dual | `.optimal` −26.4 | `.optimal` −24.1 | Optimal −26.3999999984 | Optimal −24.1 |
| cycle 51, primal | `.feasible` −15.7 | `.numericalFailure` | Optimal −15.8999995429 | not run |
| cycles 171, 297 | `.feasible` | `.infeasible` | Infeasible | Infeasible |

The models as MPS with HiGHS's answers:
`/private/tmp/claude-501/s/149215044765/scratchpad/grp/tre02/scratch/models/cycle-*.mps`
(read only; copy what you need into `S/authors/scratch`).

The failing tests (suite `ReviewTRE02GroupFindingTests`):
`besideNodePropagationTheOptionLosesNoPointTheFinalCheckAccepts(method:)` and
`twoModelsThatHiGHSSolvesKeepTheirAnswerWithBothOptions`. Green beside them and to stay
green: `onTheEdgeFamilyTheOptionAloneChangesNoAnswer` and the 17 tests of
`ReviewTRE02GroupConfirmationTests`.

## The mechanism is not known: establish it first, with evidence

What the reviewer measured and could not explain (it had no build left): on cycle 81 the
pool holds one row (from 2 rays); the lost point satisfies that row with a slack of 2.3e-8
of its largest coefficient (4.3e-8 on cycle 26); `tightenExtra` on the box of the point's
integers does not close it; no node is closed before its LP in either run. Read, not run:
what the pool pass tightens is handed to the node's LP only with `nodePropagation`
(`propagateNode`: "`dualProofs` alone: the node goes to its LP as it came"), which fits
the option alone changing nothing. The point that is lost is one that only the checker's
rule admits: the tree takes such a leaf since the third and fourth pass of the search
(§13.17 items 75 and 80 (f) to (i): the leaf's point is kept where its integer columns are
whole and the final check accepts it on the problem as given).

So before any change: on cycles 81 (both engines), 26 (dual) and 51 (primal) find the
first node at which the two runs part (deterministic searches, one worker), and say with
numbers what differs there: which bound of which column the pool pass moved and by how
much against the tolerance, what the node's LP answers with and without it, and what the
leaf rule then sees. Write that down in `S/authors/report.md` before you repair. Do not
take the sentence above for the mechanism: it is one candidate. Cycle 51 ends in a
numerical failure and may be another mechanism than 81 and 26.

## What the repair must reach

- The two failing tests green; on the family, with both options: no point lost that the
  search with `nodePropagation` alone returns, no `.optimal` value worse, no numerical
  failure where that search ends (cycle 51 is a healthy case lost: the owner's rule).
- **The owner's rule decides the direction: a defense must not refuse a healthy case; it is
  weakened by the measured error instead.** A device that saves work (a pooled row, a
  tightened bound) may not remove a point that the same search accepts at a leaf. Where
  the cause is that such a device is made for the points of one rule while the tree
  accepts by a wider one, it is weakened to the wider one, by what that rule admits and no
  more; state the claim in exact arithmetic first (`R/verification/lean/RowTolerance.lean`
  has the sums of rows and their allowance: look there before you write a new file).
- **Measure what the weakening costs**: on the review's healthy families (its confirmation
  suite prints the counts) nodes closed before their LP and rows that close a box, before
  and after. A loss under 2 % needs no word; a larger one is reported first in your final
  message with the number.
- Which rule `.optimal` promises on such models (the narrow one, as HiGHS at 1e-9 answers,
  or the wide one, as HiGHS at its defaults does on cycles 81 and 26) is the owner's
  question and is not yours to settle: your repair makes the options answer as the search
  without them does, whichever that is.

## What must not move

- `swift test --skip-build --filter 'ReviewTRE02Group|DualProof|CutoffProof|CutoffRowRounding|ReviewTRE02Step|ReviewTRE03Step|NodePropagation|ReviewTRE01'`
  before and after (your own lists); every name that is new or gone is yours to explain.
- The whole branch-and-bound target of this state was run by the session an hour ago:
  `R/verification/implementation/handoff/run-2026-12-23/whole-bb-after-tre03-spx2-names.txt`
  (293 red names, without the suites `ReviewSPX01GroupSearch` and `SimplexOlderFinding`;
  the tests of `ReviewTRE02GroupTests.swift` came after it). Run it once after your last
  change, in parts if a part would hold the lock for more than 20 minutes; a test that
  reads a clock is rerun alone before it is counted.
- With both options off the search is bit for bit what it was (the rows promise it):
  say how you checked.
- No public declaration added, renamed or removed. Do not change `Sources/ZTronLPCPSAT`,
  `Sources/ZTronLPOptimizer` or `Sources/ZTronLPSimplex`: other passes work there.

## Final message (at most 40 lines)

Your exact model id first; the mechanism with its numbers; the repair with file and line
ranges; red to green by test name; what it costs (the counts before and after); the kit
(`S/kits/REP-final`, made with `snap.sh`); every test red now that was green before, with
its twin; what you did not check; decisions taken alone.
