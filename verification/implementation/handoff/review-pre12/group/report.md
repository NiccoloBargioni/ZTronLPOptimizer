# Closing review of group PRE-12 — the reviewer's report, as received (2026-12-13)

Reviewer: Opus 5.5 at high effort (the row's reviewer, "the whole group"). By the harness:
212,438 tokens, 70 tool uses, 18.2 minutes (its aim was 25, its stop 35). The brief is
`brief.md` beside this file; its finding tests are in `findings/`, its mutants in
`mutants/`, its logs in `logs/reviewer-logs.tar.gz`.

What the reviewer reports is its own word. What the session ran itself is at the end.

---

**Findings: 1 critical, 0 high, 1 medium, 2 low.** The group cannot stand as it is,
because of the critical one. It can stand once a row-mate with crossed bounds is closed
off. Everything else I measured came out right, including matter A, the main risk.

## Findings

**1. Critical. `isImpliedFree` reads crossed bounds of a row-mate, and an infeasible model
comes back "optimal".** In `PresolveRules+Activity.swift`,
`isImpliedFree(column:row:coefficient:)` refuses crossed bounds only for the column
itself. `freeSingletonEntry` follows it.

- **Model:** min x0 + 2r·x1, with x0 + r·x1 = r, a row x1 ≥ 1+ε, x0 in [0, r] and x1 in
  [0, 1]. It is infeasible by ε.
- **What happens:** in one pass the singleton row gives x1 the crossed bounds [1+ε, 1]. P6
  then reads the crossed implied range [0, −rε] for x0 and takes it. x1 becomes an empty
  column fixed at 1+ε, and the postsolve gives x0 = −rε.
- **Measured at r = 1e6, ε = 1e-7:** all four engines answer "optimal" with
  x0 = −0.05000000016, no warning. That misses x0 ≥ 0 by 5e5 times the feasibility
  tolerance.
- **Before the group** (guard set back to free only,
  `mutants/M0-pre-group-guard-free-only.diff`): presolve found it infeasible, and with
  presolve off the simplex says infeasible.
- **Other runs:** r = 1000 and ε = 1.9e-7 gives a miss of 9.5e-5; r = 1e6 and ε = 1.9e-7
  gives 0.095.
- **This settles matter B:** the author's finding 3 can be built. The miss is |a_k/a_j|
  times the gap, or half the gap through the midpoint path. The gap may be up to
  1e-7·(1+|xl_k|), and nothing limits the ratio, so the tolerances put no ceiling on the
  miss.
- **Why critical:** the answer is wrong and returned as right. The model is built by hand
  and is infeasible only by about the tolerance.
- **Test:** `findings/ReviewPRE12GroupSimplexFindingTests.swift` (goes in
  ZTronLPSimplexTests). Red on both methods, 4 issues.

**2. Medium. Where one ulp of a bound exceeds τ, the test accepts a bound the row misses
by more than τ.** Model: x + y = 1e15, y in [0, 0.3], x ≥ fl(1e15 − 0.3) = 1e15 − 0.25.

- `isImpliedFree` answers true, yet in exact arithmetic x reaches 1e15 − 0.3, which is
  0.05 below its bound against τ = 1e-7.
- No engine answer was worse than with presolve off: presolve on gave y = 0.25, off gave
  y = 0.3, and the violation is 0 in doubles at 1e15, 1e12 and 1e9.
- This answers matter C: the one-ulp error in `PRE12FindingTests` reaches the test only
  for |bound| of about 1e9 or more.
- Test: `findings/ReviewPRE12GroupCoreFindingTests.swift` (ZTronLPCoreTests), red.

**3. Low. `PlantedColumnKind.allCases` lists 5 of the 7 cases** (matter E, the author's
open choice). It breaks the `CaseIterable` contract. The FixtureTests that walk `allCases`
(every kind planted, the subset masks, the tally using `firstIndex(of:) ?? 0`) now skip
the two new kinds without saying so. Test in the same core file, red.

**4. Low, wording.** The doc comment of the PRE-12.4 test says τ is "the feasibility
tolerance, 1e-9". τ is actually 1e-7 / max(1, |a|). Test in the same core file, red.

## Confirmations (all measured)

**Matter A, the main risk: the three removals are right.**

- **Trace:** the earlier rule that made the bound implied is always P3 (forcing row) or
  the singleton-row rule, and both are implied by the problem as given: seed 41, P3 fixed
  column 12; seed 44, a singleton row on column 6, plus P3 under the defaults; seed 95,
  P3 fixed column 18. The same holds for mixed-family seeds 2, 11, 56 and 69 (two
  columns), and for the unplanted bounded columns P6 takes (seeds 10, 56, 72, 83).
- **Adversarial check:** for those 13 cases I pushed the column toward each finite bound,
  with the cost alone and with the original objective plus 1× and 100× the push. That is
  192 runs across the four engines, presolve on and off.
- **Result:** every run optimal, objectives within 1e-6 between on and off, largest
  violation 1.8e-8 (`probe-matterA-push.txt`).
- P3 and singleton rows read no cost (read, not run), so P6 takes these columns under
  every pushed objective too.

**Item 4, through the engines.** I ran the 100 implied-family and 100 mixed seven-kind
instances on simplex dual and primal and on the interior point with `.lite` and `.none`,
presolve on and off.

- Every run is optimal.
- Objective error against the known optimum: at most 1.4e-14 relative, 7.4e-9 for the
  interior point with `.none`.
- Violation: at most 3.1e-14, 4.5e-8 for `.none`.
- Duals, checked on the 80 minimise instances only: sign and complementarity errors at
  most 1.2e-14, 1.5e-7 for `.none`. My dual check used the wrong sign convention for
  maximise models, so I left those 20 out.
- Presolve on and off agree throughout (`probe-sweep-after-duals-min.txt`).

**Matter D, second solves.**

- 4 of the 100 implied-family instances (seeds 21, 46, 72, 93) are now solved a second
  time on every engine: presolve records a column as improving forever, and the ray check
  refuses the record. 0 of 100 on the mixed family, and 0 with the guard set back to free
  only (`probe-sweep-M0-pregroup.txt`).
- Cause, on seed 93: after P6 takes column 22, column 11's reduced cost is −1.8e-16 in
  exact arithmetic over the doubles. That is the documented §13.17 item 28 (a) case, now
  reachable on this family. The answers are right.
- The G5 variant is the same finding: same feasible set, same ray (1,1,0,0), same "in no
  row" warning (run). The test as filed is green.

**Matter E.** The generator's output is bit for bit the same as `before/Generators.swift`.
I hashed 60 seeds × 4 kind lists (the default, `[.freeSingleton]`, three old kinds,
`allCases`) under both generators and got identical hashes (`matterE-*.txt`).

**Matter C.**

- The description is right: the function computes 0x1.ffffffffffffep+2, while the exact
  bound lies just above 0x1.fffffffffffffp+2. Checked with Fractions.
- The other reading (`Rounded.difference`/`quotient`, as `LinearPropagator.impliedBounds`
  does) is sound, by reading: on exact data it returns the same double, since it moves
  only when the remainder is not 0; it refuses the 1e15 case of finding 2 (outward bound
  1e15 − 0.375, refused by reading); its cost is refusing a healthy margin-0 bound where
  one ulp exceeds τ.

**Matter F: no test gap found.** No change I tried escaped the group's tests: all 8
mutants were caught (`mutants/` M1, M2, M5, M6, M7, M14, M15, M16; logs `mutant-*.txt`).
They cover τ ×2, ×10 and without the scaling by |a|, the crossed-bounds guard removed,
met bounds refused, an open end accepted, nearest residuals, and one infinite end counted
as free. M0 is the pre-group reference, not a gap.

## Item 1, read

- The named tests exist, and the PRE-12.3 departure is named in the row as it stands now.
- Not named: PRE-12.4's row says "m basic columns, on the 100 instances", but the basis is
  judged on only 42 and 43 of the 100 runs for the two larger rule sets.
- The file header's circularity paragraph cites a mode `.reduceMILP`, but `Presolve.Mode`
  has only `.boundsOnly` and `.full`. P6 therefore runs in `.full` on MILPs too.
- I did not file tests for these two notes and did not count them.

## Not checked

Rows that carry rounding (`rlRounding`); scaled models; integer row-mates inside branch
and bound; −0.0, stored zeros and NaN, beyond reading; the ray past a finite bound and the
four basis forms, beyond reading and the group's own test; the later-pass midpoint path as
such (I built the same-pass variant, which gives the full gap); the healthy-refusal rate
of the outward reading; recompiling the Lean proof; the whole suite, and the group's
filter on unmutated code (it ran green alongside each mutant run).

Time used: about 18 minutes by the clock.

---

## What the session ran itself

- The two finding files copied into the checkout unchanged
  (`Tests/ZTronLPSimplexTests/ReviewPRE12GroupSimplexFindingTests.swift`,
  `Tests/ZTronLPCoreTests/ReviewPRE12GroupCoreFindingTests.swift`) and run
  (`logs/findings-red-in-checkout.log`): the simplex test red with 4 issues on both
  methods ("presolve: optimal, without: infeasible"; x = [−0.05000000016298145,
  1.0000000500000001]); the three core tests red with one issue each (the bound "is missed
  by 0.04999999999999999 at y = 0.3"; `allCases` of five; τ = 1e-07).
- The critical test against the rule as it was before PRE-12.3, in the reviewer's scratch
  copy with its mutant M0 (the guard `free` only): passes
  (`logs/critical-test-on-the-rule-before-the-group.log`). The wrong answer came with
  step PRE-12.3. The scratch source was restored (compared).
- One number of the report read against the run: the reviewer writes x1 "fixed at 1+ε"
  and x0 = −rε; the measured point has x1 at the midpoint 1 + ε/2 and x0 = −rε/2 = −0.05.
  The measured numbers are the ones in the test's comment.
- The lint's output is unchanged with the two files.
- Not rerun by the session: the reviewer's 192 adversarial runs, its sweeps of the two
  families through the engines, its eight mutants, its generator hashes, the interior
  point on the critical model ("all four engines").
- The two unfiled notes (the basis judged on 42 and 43 runs; `.reduceMILP` named in the
  file header where no such mode exists): the first is now in row PRE-12.4; the second
  has no test yet.
