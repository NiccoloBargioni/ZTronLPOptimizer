# Second cycle of rep-tre01f: the narrower reading (written by the session at 18:24 UTC on 2026-12-25)

You are the agent of the pass rep-tre01f, continued. Everything of your first brief
(`briefs/rep-tre01f.md`) and of `RULES-repair.md` holds, with these changes.

## The decision

The reading of your first brief is narrowed, by the session, on the owner's standing word of
2026-12-14 ("we make the same pick" as HiGHS) and because item 92 was repaired as critical
and stays repaired: **`.optimal` promises the optimum among the points that the rule for
incumbents admits on the problem as given and that lie at most 1e-6, absolute, in the
column's own units, beyond the ends that rule M1 shows at the root on the model as given**
(M1 run on until nothing moves, whole columns between their bounds and not rounded, the
ends rounded outward): section 10 of your report, the line that HiGHS's defaults draw.
The owner is told; it is theirs to overrule, and it is not yours to widen or to move.

## What to build

The five additions of section 11 of your report, on top of `kits/REP-held` (PKG still
holds its six files), and nothing else. The threshold is one named constant with its
measurement in its doc (the margins of section 10: 6.6e-7 on the one side, 9.95e-4 on the
other; that models can be made for any distance between is said there too).

## What has to hold

- Both finding tests green, unedited.
- Green again, unedited: `theSiblingsOfSeed1305` (2,184 of 2,184), `theSiblingsOfSeed1305InTheFacade`,
  `seed1305`, `theModelBesideSeed1305`, `LargeSidesRepairOrderTests.seed1305IsAnsweredInEveryOrderOfItsColumns`,
  `aSearchThatHadNoProofHasOne` (29680), `aBoundThatDecidesInItsLastPlaceHasOneOfItsTwoOptima` (62572).
  If one of them is not, there is no kit: REP-held stays held, and you describe the case.
- The families as on build 6: planted (2,000), without the presolve's rules (2,000), the
  review's own (600), healthy (2,600): no answer that is right today moves; the healthy ones
  the same in everything. Say for each moved answer of build 6 whether it still moves.
- A seeded test of the line itself that stays in the kit: the siblings beside the planted
  models, with the count of points within 1e-6 and of points beyond it, both ways green,
  and one small model on each side of the line (0.99e-6 taken, 1.01e-6 refused).
- The four tests of the first table of your section 5 that the reading supersedes: say for each whether it
  is still red under the narrower reading, with its twin. `theRowReadingOfM1IsNotReadByTheReducingRun`
  lies inside the line (4e-7): it stays red, with HiGHS's answer in the twin's doc.
- The Optimizer suites you asked by filter on build 6 (75 tests): asked again, every name.

## The by-catch of your section 12: a test, not a repair

Write the bare failing test for it (a file of its own, `Tests/ZTronLPOptimizerTests/` or the
search's target, a suite name ending in `FindingTests`, no repair): the siblings with the
lower bound of x4 at 16 times its size, asked for by a row only where x0 = 0; the count of
`.optimal` answers below the exact optimum must be 0 (build 6: 230 of 2,184; HiGHS's
defaults 114 of those 230). Put HiGHS's three counts in its doc. It is not part of the
repair kit: put it into `S/kits/by-catch/` with a files.txt of its own. The session runs
it on the checkout without your kit. If the last build shows that the narrower reading
changes its count, give both counts.

## Limits

- **Hand back by 20:19 UTC**, a time that does not move. At most 4 builds. **No proof
  build**: instead give, for the session's mutants, the exact change that takes each piece
  out (file, the lines as they are, the replacement) and the names that have to turn red:
  (A) the ends of the narrower reading taken out (item 92's pins red), (B) the second search
  taken out (the finding's tests red), (C) the correction of build 6 taken out.
- No whole list: the session takes all twelve. Filters only.
- The machine is loaded by other projects (load average 58 at 18:24 UTC). If a build does
  not end within 20 minutes, say so in your report and do not start another after 20:00 UTC.
- The kit: `S/kits/REP-final2`, made with `snap.sh`, with files.txt. `lean/ClosedOnTheRule.lean`
  brought up to date if the mathematics changed (the session compiles it): what a point
  within the line proves and what it does not.
- Your report: `S/authors/report.md`, sections 13 on, the first twelve left as they are.

## Final message (at most 45 lines)

Your exact model id first; the kit folder, or "no kit" and why; the seven pins; the two
finding tests; the families; the four superseded tests; the by-catch test and its count; the
mutants (A), (B), (C); every test red now that was green before the first cycle; what was
not checked; decisions taken alone.
