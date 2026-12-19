# Decisions for the PRP-01 fix pass, after the check of the rule (2026-12-03)

The brief (`BRIEF-PRP-01-fix-pass.md`) asked for the derivation of the allowance E to be
checked before building ("If you find a hole in this, stop and tell me before building").
It was checked by a workflow of 41 Opus 5.5 agents: four hole hunters (implied bounds, the
verdicts of `propagate`, integer columns, the incumbent rule as computed in doubles), a
Python prototype of the rule that computed every hand value of the rows, and two skeptics
per hole (one reproduced it with code of its own, one judged its scope). Their full
output: `precheck-prp01/result.json`; the prototype of the brief's rule:
`precheck-prp01/newrule.py`; the prototype of the amended rule, with every instance below
under the code before the fix, the brief's rule and the amended rule:
`precheck-prp01/amended.py`, `instances.py`, `instances.out` (run with `python3 -I` from
the repository; `check_decisions.py` checks one small case per decision).

The owner asked, on 2026-12-03: "Run and verify the PRP-01 fix, prove everything you find
with a test case", then "before running the fixes, write test cases that demonstrate the
defect; they must fail before the fix and pass after", then "continue with Opus 5.5".

## What the check found

Every hand value of the brief's "Row values" list and of the test columns of rows PRP-01.4
and PRP-01.6 comes out under the brief's rule. One value of PRP-01.5 does not
(`theRowTestReadsOutwardActivities`, see D-J). The holes, all reproduced by both skeptics
unless said otherwise:

| Hole | Severity | On the B&B path | Decision |
|---|---|---|---|
| The incumbent rule adds a row term by term in doubles; on rows of about 2·10⁴ crafted entries (2·10⁵ to 10⁶ plain ones) its error passes what E keeps spare, and an admitted point is excluded (implied bound) or its row reported (row test). Hunters: implied H1, verdicts H1, floating 1. | medium | yes | D-A |
| A non-integral bound given to an integer column is rounded inward with the integrality tolerance, but from |b| ≈ 4.05·10⁵ the rule's own column allowance τ + r·|b| is larger, and from 4.5·10¹¹ it passes a whole unit even for an integral bound: admitted integers are dropped, and the dropped value cuts the implied bounds of other columns. Hunters: integer H1, H2, H3, verdicts H2, floating 4 (implied H5, the same family, was not reproduced on its own instance). | low to medium | integral bounds above 4.5·10¹¹ only | D-B |
| A column held twice as two stored entries: PRP-01.4 says E′ is "over the row's other columns", which drops the second entry that L′ keeps. Implied H3. | medium | no (compile merges duplicates) | D-C |
| A row whose stored coefficients are all 0: u_i = min(1, 0) = 0, the rule uses 1. Implied H4. | low | no | D-D |
| The rule admits any point at which a row's Σ abs(a_ij·x_j) overflows (its slack is infinite). Implied H2, floating 2. | low | absurd data | D-E |
| The sides test misses the one ulp that the rule's own `rl − slack` and `ru + slack` round; the acknowledged exception ("terms far larger than the sides") already starts at Σ abs(a_ij·x_j) > abs(rl) + abs(ru). Verdicts H5. | low | yes | D-F |
| The continuous crossing test misses the half ulp that the rule's `xl − (τ + r·abs(xl))` and `xu + (τ + r·abs(xu))` round. Verdicts H3, floating 3. | low | no | D-G |
| A bound infinite the wrong way: the rule computes ∞ − ∞ = NaN and admits every value. Verdicts H4, floating 5. | low | no (compile refuses it) | D-H |

## Decisions (orchestrator, 2026-12-03; to be reported to the owner)

The principle (owner, 2026-12-03): a defense must not refuse healthy cases; weaken by the
measured error. Every code decision below only widens; none refuses.

**D-A. E carries the rule's own summation error.** With n_i the number of stored entries of
row i and γ_i = (n_i + 3)·2⁻⁵³ / (1 − (n_i + 3)·2⁻⁵³), rounded up:
E = (1 + 3r + γ_i)·τ·(u_i + Σ abs(a_ij) over the entries of continuous columns summed)
  + (3r + γ_i)·Σ abs(a_ij·b_j) over the entries summed, summed upward, infinite when a b_j
is; for an implied bound E′ uses the same γ_i (n_i is the whole row's count) and the
numerator N is widened by (2r + γ_i)·abs(N) instead of 2r·abs(N). Cost on healthy rows:
γ_i is below r up to n_i ≈ 2·10⁴ (10³ entries: +1.7 % of the 3r term); at 10⁶ entries
E's magnitude term is 17 times larger, which loosens a bound by about 10⁻¹⁰ of the row's
magnitude. The alternative, compensated sums inside `IncumbentRule.admits` (another
module), is left open (§13.17, item 9).

**D-B. The initializer reads an integer column's bounds as the rule reads them.** A finite
bound b of an integer column in the problem becomes lower ceil(min(l − (τ + r·abs(l)), l − t))
and upper floor(max(u + (τ + r·abs(u)), u + t)), each expression evaluated in doubles as
written (the first exactly in the order `IncumbentRule.admits` evaluates its column test),
t = `Tolerances.integrality` when 0 ≤ t < 0.5 and finite, the second term left out
otherwise; a result of 0 is +0; a result that is not finite keeps the bound as given. With
t ≥ 1e-6 and abs(b) below 4·10⁵ this is exactly today's rounding (the rule's τ + r·abs(b) is
the wider from abs(b) = (t − τ)/r on; at t = 0 it is the wider everywhere, and 811 of 7,804
bounds the prototype tried differ). `setBounds` and
`fix` read the caller's bounds as a region, not as data the rule measures: integer bounds
rounded inward with the integrality tolerance as now, kept as given when that tolerance is
negative, not finite, or 0.5 or more (review finding 6). `accepted` takes no integer bound
with such a tolerance (as now for negative and non-finite ones). The integer crossing test
stays `lower > upper`.

**D-C. E′ is over stored entries.** Every sum in E, and u_i, goes over the row's stored
entries; for an implied bound E′ and L′ leave out the one entry, and a second entry of the
same column stays in both, at the bound the activity uses for it (the brief's item 2 says
so already; PRP-01.4 and §8.2 are reworded).

**D-D. u_i as the rule has it.** u_i = min(1, the largest abs(a_ij) over the row's stored
entries) when that is above 0, else 1; in E and in the sides threshold.

**D-E. Overflow is outside the promise.** No propagator change. §8.2 says the promise does
not cover a point at which a row's Σ abs(a_ij·x_j) overflows. Open (§13.17, item 9):
`admits` accepts such points.

**D-F. Sides threshold.** `rl − ru > 2·τ·u_i + 2r·(abs(rl) + abs(ru)) + 2·ulp(max(abs(rl), abs(ru)))`;
the acknowledged exception is reworded: a point is protected only while
Σ_j abs(a_ij·x_j) ≤ abs(rl) + abs(ru).

**D-G. Continuous crossing in the rule's own arithmetic.** A continuous column is crossed
when `lower − (τ + r·abs(lower)) > upper + (τ + r·abs(upper))`, evaluated in doubles in
exactly that order (the rule's two bound tests), or when `lower == +∞` or `upper == −∞`.

**D-H. Bounds infinite the wrong way are outside the promise.** No propagator change: such a
column has no value (`CompiledLP.boundsCross`), and `propagate` reports it crossed. Open
(§13.17, item 9): `admits` computes ∞ − ∞ there and admits every value.

**D-I. The requeue rule stays as written.** An integer bound taken strictly inside its
unrounded implied value queues the row again; the implied value now carries the
allowance, so most integer bounds taken queue the row once more, and the second `tighten`
finds nothing. (Comparing with the value without the allowance would restore the old
queues, but can miss a fixed point when E is large.) Consequences for existing tests:
queue states and work counts change (for instance `tighteningARowQueuesItsNeighbours`
[1] → [1, 0], `fixingAColumnImpliesItsPartner` work 4 → 6). The tests of "outward rounding
does not queue the row" use instances that are outward under the allowance (to be
confirmed by the prototype): x ≤ 2.9999995 and x ≥ 3.0000005 on an integer column in
[0, 10]; x ≥ 3.0000001 now queues the row (its implied value with the allowance is
2.99999999998, inside which 3 lies).

**D-J. `theRowTestReadsOutwardActivities`.** The lossy row at τ = 0 is `.consistent`, but x
keeps [0, 10] (3r·Σ abs(a_ij·b_j) is about 1.3·10⁴ there); "x fixed at 0" leaves row
PRP-01.5. The mutant "nearest activities in the row test" can still be killed, through the
double-double's history: one row `1e-12·x + 1e-12·y ≤ 8e-12`, x integer in [−9e26, 0],
y integer in [8, 8], `fix(x, 0)`, `propagate`: `.consistent` (the point (0, 8) is
admitted); with the nearest activities `.infeasible(row: 0)` (the nearest minimum is
above ru + E by 33 times E). At τ = 0: `0.6063151133477824·y + z ≤ 4e-9`, y continuous in
[−1644299513976797, 0], z fixed at 4e-9, `fix(y, 0)`, `propagate`: `.consistent`; the
mutant `.infeasible(row: 0)`.

**D-K. The promise, worded as the rule is.** "Every column within τ + r·abs(bound) of its
bounds, every integer column integral, every row within τ·u_i + r·Σ_j abs(a_ij·x_j) of
its sides", the rule as it is computed in doubles, and the three things outside it: the
sides test of D-F, overflow (D-E), bounds infinite the wrong way (D-H).

**D-L. E′ in constant time per entry** (after the checks of the defect tests). Summed once
per entry, as "`rowAllowance` in one pass" read literally, a `tighten` costs O(n²): the H-A
row of 41,001 entries would take minutes at -Onone, and MIPLIB rows are longer still.
`tighten` sums E's terms once at the start of the call (upward, its infinite terms counted),
keeps the sums those of the bounds the activities use as it sets bounds (old terms out,
rounded down; new ones in, rounded up), and takes E′ as the sums less the entry's own terms
(each term rounded down, the difference up). E′ so taken is at least the exact sum, as the
one-pass value is, so this widens by a few last places and refuses nothing. The sums must
follow the bounds set during the call: L′ reads them, and an E′ of the bounds at the start
falls short by about 3r·abs(a_ij)·(abs(new b_j) − abs(old b_j)) when a bound moves away
from 0 (the prototype's check of the variant "E's sums less the entry's terms" found no
failure on the defect instances).

The amendments: `amendments/amend_prp01_precheck.py` (D-A to D-K) and
`amendments/amend_prp01_precheck_fix.py` (D-L, D-B's clause in the tighten bullet, the D-I
wording, the references: rule 6 is v0.1 §5.3's and the incumbent rule is §4.1's, and the
open questions of D-A, D-E and D-H as §13.17 item 9).

## Defect tests (red before the fix, green after)

File `Tests/ZTronLPCoreTests/PropagationTests+Defects.swift`, its own suite
`PropagationTestsDefects` (the name contains "PropagationTests", so the filter of the rows
runs it), self-contained (its own helpers and its own copy of `IncumbentRule.admits`,
which lives in another module), using only API that exists before and after the fix. Each
test names its defect, its instance, the admitted point or the verdict, what the code
before the fix gives and what it must give after.

From the review of PRP-01.6:
- R1 (finding 1): the verdict depends on the order of the rows.
- R2 (finding 2): sides that differ by τ to 2τ·u are reported infeasible.
- R3 (finding 3): the column measure τ·max(1, abs(l)) and the absolute τ of the row test
  disagree with the rule ([0.3 + 1.5e-7, 0.3] reported, [1e7 + 0.5, 1e7] fixed at
  1e7 + 0.5; x fixed at 5e6 with x ≤ 5e6 − 1.5e-7 reported; x ≤ 1 with x in [1 + 2e-7, 2]
  reported although x = 1.0000001 is admitted).
- R4 (finding 4): which bound a clamp keeps decides the verdict.
- R5 (brief item 4): the clamps exclude admitted points (x ≤ −1e-12 on [0, 1] fixes x at 0,
  x = 5e-8 is admitted; `0.05 ≤ x ≤ 1` on [0, 100] gives [0.05, 1], x = 1 + 5e-8 is
  admitted); the integer clamp keeps a column fixed at a value the rule rejects
  (`0.01·x ≤ 0.029999985` on [3, 10]; x fixed at 2e7 with x ≤ 2e7 − 1).
- R6 (finding 6): an integrality tolerance of 0.5 or more loosens given bounds
  ([0.2, 3.2] with 1.5 starts as [−1, 4]; after the fix [1, 3] by D-B).

From the check of the rule (they fail on the code before the fix too):
- H-A (D-A): `x0 + 0.0625·(x1 + … + x24000) ≤ 2⁴⁹ − 1250`, x0 integer in [0, 2⁵⁰], x_j
  integers in [1, 2]: the point (2⁴⁹, 1, …, 1) is admitted (every +0.0625 is a tie that
  rounds back to 2⁴⁹); its upper bound must keep 2⁴⁹. Row-test form:
  `2⁴⁰·x0 + 2⁻¹³·(x1 + … + x41000) ≤ 0x1.fffffffffb1e0p+39`, every column integer in
  [1, 2]: not `.infeasible`.
- H-B (D-B): y integer given [1e6 + 1.5e-6, 1e6 + 0.5]: y = 1e6 is admitted, not
  `.infeasible`; y integer given [3.00000005, 10] with an integrality tolerance of 0:
  lower 3; the row `a·x + 0.1·y ≤ ru` with a = 0.30518417179607166,
  ru = 137438953471.69539, x integer in [b, b + 10], b = 450347580818, y integer in [0, 1]:
  the point (b − 1, 0) is admitted and kept.
- H-C (D-C): `1·x + 5·x ≤ 5.9999993` stored as two entries of one column, x continuous in
  [1, 10]: x = 0.9999999 is admitted and kept.
- H-F (D-F): the row `0.5·x1 − 0.25·x2` with rl = 0.5000000505022205,
  ru = 0.4999999504977796, x1 continuous in [−1.499999999, ∞), x2 integer in [−3, −2]:
  the point (−0.499999999, −3) is admitted; not `.infeasible` from the sides test.
- H-G (D-G): x continuous given [0.3, 0.2999997999986677] with the row 0 ≤ x ≤ 1e12:
  x = 0.29999989999933385 is admitted; not `.infeasible`.

Mutant killers (each fails on its mutant, shown in a clone; K3, K4 and K5 pass before and
after; K1 and K2 fail before the fix too, because the code before it behaves as their
mutants: its sides threshold is τ and its row test reads ru + τ, so their kills are shown on
the code before the fix with only that part of the fix applied):
- K1: the r term of the sides threshold (`1e7 + 5e-5 ≤ x ≤ 1e7` and `1e7 + 3e-5 ≤ x ≤ 1e7` on
  [1e7 − 1, 1e7 + 1] are `.consistent`; the second has an admitted point).
- K2: the row test at E, within 1 %: x continuous fixed at 5e6 with x ≤ 5e6 − 0.99·E is
  `.consistent`, with x ≤ 5e6 − 1.01·E `.infeasible(row: 0)`.
- K3: the lower side of "outward rounding does not queue the row" (finding 5).
- K4: u_i of a row of zero coefficients (`0·x ≤ −5e-8`, one stored 0, x in [0, 1]:
  `.consistent`).
- K5: the nearest-activity mutant of the row test (D-J).

Finding 7 (the `==` of arrays holding NaN in the test helpers) and finding 8 (doc sentences)
have no behavior to pin: they are fixed in the tests and in the docs, and checked by the
review.

## After the build and the first verification (2026-12-04)

The author (Opus 5.5 · xhigh) built the fix in Propagation.swift and PropagationTests.swift
(RowActivity.swift unchanged): the defect suite passes unchanged (17 of 17; it failed 14 of 17
with 53 issues before), PropagationTests 20 of 20, RowActivityTests 19 of 19; one tighten of
a row of 10⁵ entries takes 0.32 s in debug and grows linearly. Five verifiers, each on its own
(Opus 5.5): a review clause by clause (high; 0 blocking, 3 minor), a fuzzer of the promise
(940,000 problems; 2 blocking, one root cause), a differential run against the prototype
(26,558 problems; 0 blocking, 3 minor; Swift was never tighter than the prototype), mutation
testing (115 mutants: 70 killed, 3 equivalent, 42 survivors that a test should kill), and
edge cases (2 blocking, 3 minor). Every blocking finding of the code is a hole of the rule
itself: the prototype gives the same answers.

**D-M. What D-L's E′ may cost** (corrected in place after the second build's verification; see
the note at the end). E′ from the running sums is at least the exact sum, as the one-pass value
is, but it keeps the rounding of the sums it subtracts from, and every upward step after a
dominant term keeps up to an ulp of it. Derived from the algorithm as PRP-01.4 states it (the
sums once per call over the stored entries, upward; an old term out rounded down, a new one in
rounded up; E′ the sums less the entry's terms), E′ of an entry exceeds the one-pass value, per
side, by at most

  (3r + γ_i)·(n_i + 3k + 1 + j)·ulp(H) + max(τ, 0)·(1 + 3r + γ_i)·(n_i + 1)·ulp(S) + 5·ulp(P),

the factors as E rounds them; H the largest value the magnitude sum of that side held in the
call so far; k the bounds the call changed before the entry (each entry of the column
counting); j ≤ k + 1 the terms taken out (the entry's own and the k old ones) whose products
are nonzero and below 2⁻⁹⁶⁸; S the running u_i + Σ abs(a_ij) over the continuous entries; P the largest of
abs(E′), abs(its τ part) and its magnitude part; an ulp never below 2⁻¹⁰⁷⁴. The derivation:
both values assemble E from two sums by operations that are monotone and round up, and the
one-pass sums are at least the exact sums of the same rounded terms, so the excess is at most
the running sums' own excess times the factors, plus the running E′'s four roundings.
- The magnitude part: the n_i − 1 additions of the start (the first is exact), two for each
  replaced term and one for taking the entry's own out, each less than an ulp of its result,
  which is at most H; and what the k + 1 terms taken out leave, the product rounded up less
  the product rounded down: at most an ulp of the product, so of H, and two for a product
  below 2⁻⁹⁶⁸, which `Rounded.product` steps one place outward from the nearest even when
  it is exact (in up, out down; for a subnormal product exactly 2·2⁻¹⁰⁷⁴).
- The τ part, for τ > 0 only: the n_i additions of S (from u_i) and the subtraction of
  abs(a_ik), each less than an ulp of S; a replace does not touch S. For τ < 0, S′ = u_i on
  both paths (D-T); at τ = ±0 the τ part is 0 (D-U).
- The absolute part: E′'s two products and two sums, rounded up, which the one-pass value need
  not repeat, each less than an ulp of P, and up to 1.5 for a product below 2⁻⁹⁶⁸; so a
  magnitude sum that the stepping left at 2·2⁻¹⁰⁷⁴ gives E′ 2⁻¹⁰⁷⁴ more where the one-pass sum
  is 0 (DM-2: on `5e-324·x ≤ 0`, x in [1, 100], the upper bound 14.000000000000002 against
  13.000000000000002 at τ = 1e-7, and 13 against 12 for an integer x at τ = 0, where the
  one-pass implied value is 12.000000000000002 and the integer bound that value rounded down).

Where the loosening passes τ: a bound moves by the excess over abs(a_ik), widened by 2r + γ_i,
and by the last places of its own numerator. With ulp(H) ≤ 2⁻⁵²·H the magnitude part over
abs(a_ik) passes τ only where H > τ·abs(a_ik)·2⁵²/((3r + γ_i)·(n_i + 3k + 1 + j)); for
k = j = 0 and abs(a_ik) = 1, with 3r = 3·10⁴·2⁻⁵² and γ_i ≪ 3r, that is
τ·2¹⁰⁴/(3·10⁴·(n_i + 1)), about 6.8·10¹⁹/(n_i + 1) at τ = 10⁻⁷. The τ part passes it only
where (n_i + 1)·ulp(S) is above about abs(a_ik), whatever τ (S dominated by a coefficient far
larger than a_ik), and the absolute part only where P is above about 2⁵²·τ·abs(a_ik)/5
(9·10⁷·abs(a_ik) at τ = 10⁻⁷, a bound that carries far more already), or where τ·abs(a_ik) is
below about 5·2⁻¹⁰⁷⁴, whatever P, since an ulp is never below 2⁻¹⁰⁷⁴ (abs(a_ik) below about
2.5·10⁻³¹⁶ at τ = 10⁻⁷: DM-2's `5e-324·x ≤ 0`, where P = 6·2⁻¹⁰⁷⁴ and the bound moves by a
whole unit of x, 10⁷·τ; the check of the third fix found the first condition stated alone).
Where a running sum overflows at a τ above −∞ (S at τ > 0, with coefficients near 10³⁰⁸, or a
magnitude sum of finite terms at any such τ), its ulp is infinite and so is E′, where the
one-pass value may be finite: C4R2-F2's `1e308·x0 + 1e308·x1 ≤ 1`, x0 in [0, ∞), x1 in
[0, 1e-300], leaves x0 without a bound at τ = 1e-7, where `impliedBounds` gives
1.000000000011104e-07; at τ = −∞ a magnitude sum that overflows makes E′ −∞ + ∞ = NaN, no
bound either, where the one-pass value may be −∞ (the rule admits no point there). At τ ≤ 0
the overflow of S costs nothing (the check of the third fix: this sentence first named S
without a τ, against D-U): at τ = ±0 the τ part is 0 (D-U; on the same row x0 gets
1.000000000004442e-308, the one-pass value, where E′ was NaN before D-U), and for τ < 0
S′ = u_i on both paths (x0 ≤ 9.99999900004442e-309 on both at τ = −1e-7).

Measured on the prototype (rule="second", allowance="running" against "onepass", Swift
rounding, every E′ against the one-pass E′ at the same bounds;
`evidence-prp01/amend-round3/dm_bound.py`;
rule="second" has carried D-U since, and a re-run on it gives the same ratios: every instance
has a finite S or τ ≠ 0),
the excess over this bound: DM-1 0.909 (n_i = 21, H = 10¹⁹; the bound loosens by 2.73·τ),
DM-1b 0.982 (201, 10¹⁸; 1.70·τ), C4R2-F1 0.998 (1001, 10¹⁸; 8.67·τ), DM-1t 0.546 and
C4R2-F1's τ part 0.999, DM-2 0.200 (both instances, a whole unit of x each), the edges run's
other crafted rows 0.918, 0.980 and 0.920 (1001 entries at 10¹⁵, 101 at 10¹⁹ with 13.7·τ,
10,001 at 10¹⁵); on 80,000 random rows (about a third with a dominant term and bounds that
move during the call), 1,239,388 E′ with 0 above the bound, the largest ratio 0.875 (0.833
among the 165,175 with k > 0). It is a weakening by the rounding of our own sums, never a
refusal; the running sums stay doubles. Exact sums (a double-double running sum) would remove
it at the cost of a second word per sum; not now. (Note: D-M first stated (3r + γ_i)·2·ulp of
the largest magnitude sum, (1 + 3r + γ_i)·|τ|·2·ulp(u_i + Σ abs(a_ij)) for the τ part, and a
loosening of more than τ only above Σ abs(a_ij·b_j) ≈ 3·10¹⁹, then measured on 26 of the
26,558 differential problems, all at magnitudes of 10¹²·10¹², 7 integer bounds one unit looser.
That was false: the verification of the second build measured 10 times it at n_i = 21, 99
times at 201, 16.8 times at 40 in the differential run, and 460, 500 and 4600 times on crafted
rows, sound everywhere; it had no absolute part (DM-2) and did not name the overflow of S
(C4R2-F2). PRP-01.4's sentence is replaced by the bound above.)

**D-N. A negative feasibility tolerance.** The rule allows it (it then admits less). E's τ
part becomes τ·S + (3r + γ_i)·|τ|·S, S = u_i + Σ abs(a_ij) over the entries of continuous
columns: (1 + 3r + γ_i)·τ·S as now for τ ≥ 0, (1 − 3r − γ_i)·τ·S for τ < 0 (D-A's factor made a
negative τ more negative: `x ≤ 1` on [0, 10] at τ = −0.5 was reported although the rule admits
x = 0.5). The derivation: a column's room c_j = τ + r·abs(b_j) costs at most (1 + r)·c_j when
c_j > 0 and (1 − r)·c_j when c_j ≤ 0, so for τ < 0 the τ part needs at most
τ·u_i + (1 − r)·τ·Σ abs(a_ij) over the continuous entries (the r·abs(b_j) parts go to the
magnitude term), which (1 − 3r − γ_i)·τ·S covers with the spare that the rule's own rounding
of τ·u_i and of each c_j needs. (Corrected by D-T: c_j ≤ 0 narrows a bound as given only; for
τ < 0, S = u_i.)

**D-O. Underflow.** At τ = 0 (or a tiny τ) the rule's products a_ij·x_j and its r·Σ can fall
below 2⁻¹⁰²² and round by up to 2⁻¹⁰⁷⁵ each, which no relative term covers: `0.2·x ≤ 0` at
τ = 0 set x ≤ 0 although x = 1e-323 is admitted (0.2·1e-323 rounds to 0), and with a second
row `x ≥ 1e-323` both orders answered `.infeasible`. E and E′ gain (n_i + 3)·2⁻¹⁰⁷⁴
(n_i the row's stored entries, as in γ_i), which covers the row's n_i products, the slack's
two and the entry's own. It does not vanish in the rounding (corrected after the check of the
amendment): it is added last, after the other parts are summed upward, and where E is finite and
above about 2⁻¹⁰⁰⁰ in magnitude the term is less than one ulp of it, so the upward rounding
moves every such E and E′ to the next double up, at every τ. 11 of the 106
`near()` values of the Propagation tests move by one ulp, all within their tolerances, three
with a margin of only 2 to 8 times (PropagationTests.swift:298, :302, :1617); no verdict, queue
or work changes outside the τ = 0 instances the term was made for. (The fuzzer's experiment:
16·2⁻¹⁰⁷⁴ on every E removed all 40 failures of a 100,000-problem batch at τ = 0.)

**D-P. A feasibility tolerance that is not finite.** With τ = +∞ the rule admits every value of
every column and every row (its slack is infinite); D-B's reading then gives l − ∞ = −∞, and
"a result that is not finite keeps the bound" kept an integer column given as [5, 3] crossed:
`.infeasible` while x = 4 is admitted. D-B's clause becomes: a lower result of −∞ and an upper
result of +∞ are taken; any other result that is not finite (NaN, or infinite the other way)
keeps the bound as given. A NaN τ is outside the promise: the rule then admits every value of
a column and, through a row, no point at all, and the measure of a kept continuous point
(within τ + r·abs(bound)) has no meaning. §8.2's "The working bounds the initializer gives an
integer column are integers" becomes "integers or infinite, unless τ is NaN or, with t left out,
a reading is infinite the other way" (at τ = −∞, or a τ so negative that the reading overflows,
the bound is kept as given: τ = −∞ with an integrality tolerance of 1.5 keeps [3.2, 3.8];
corrected after the check of the amendment, which said "unless τ is NaN" only). After the
second build's verification (R2-m4) it reads "unless τ is NaN, the given bound is NaN, or ...":
a NaN bound of the problem is kept bit for bit, as every bound that is not finite (§8.2 and
PRP-01.1).

**D-Q. A coefficient that is not finite.** An entry whose coefficient is ±∞ gave its column the
bounds ±5e-324 (N/∞ stepped outward), and an integer column [0, 0], a value at which the rule
computes ∞·0 = NaN and rejects every point. Such a row is outside the promise already (its
Σ abs(a_ij·x_j) overflows wherever x_j ≠ 0), and `CompiledLP.appendingRows` refuses such
coefficients; still, an entry whose coefficient is 0, NaN or infinite now offers no bound.

**D-R. The rounding of ru + E and rl − E.** The row test compares the outward minimum with
ru + E rounded up and the outward maximum with rl − E rounded down, as the code does: that is
what makes `.infeasible` sound. §8.2 and PRP-01.5 say so (mutants M67 and M68 rounded them the
other way and survived; their killing tests then pinned what the spec now states).

**D-S. The room of the continuous crossing test is never negative** (taken with the fix of the
amendment, `amendments/amend_prp01_round2_fix1.py`, by the owner's principle; to be reported to
the owner with D-M to D-R). D-N alone does not make F1 green: the tighten sets
x ≤ 0.5000000000055518, which keeps x = 0.5, and D-G's crossing test then applies the rule's room
τ + r·abs(b), about −0.5, to that bound and answers `.infeasible(row: 0)` at work 2. The rule's
room belongs to the bounds as given; a bound that `tighten` set holds at every admitted point,
and a negative τ only narrows the bounds as given (the same reason takes the continuous columns
out of E's τ part at τ < 0, D-T; D-S alone left them there). Each bound's room is now
ρ(b) = τ + r·abs(b)
evaluated in doubles, taken as 0 when it is below 0 (a NaN kept: `c < 0 ? 0 : c`), and a
continuous column is crossed when `lower − ρ(lower) > upper + ρ(upper)`; for τ ≥ 0 nothing
changes. It only weakens, per evaluation (refined after the second build's verification): at
the same working bounds no crossing test is tighter with it; given bounds [0, 0.8] at
τ = −0.5, where the rule admits nothing, are no longer reported crossed (`.consistent` does
not say a point exists). The end state of `propagate` is not monotone in it: the thresholds of
`tighten` make the fixed point depend on the path, so it can come out tighter or looser, which
no admitted point notices (see D-T). Measured on the prototype
(`crossing="room0"`) and on a Swift build of D-N to D-Q with this test (the check's
`c4-secondR0.patch`): F1's two instances `.consistent` at work 2, PropagationTests and
PropagationTestsDefects 37 of 37, RowActivityTests 19 of 19, the fuzzer's reproducers 2 of 2.
The alternative, the rule's room for bounds as given and 0 for bounds that `tighten` set, needs a
provenance flag per bound; not taken. The measure of a kept continuous coordinate (PRP-01.8, and
the tests' helper `keeps`) becomes max(0, τ + r·abs(bound)): with τ + r·abs(bound) it rejects
F1's admitted points. It is taken at finite bounds only (after the second build's
verification): a missing bound (−∞ below, +∞ above) keeps every value, since at τ = −∞ its room is −∞ + ∞ = NaN
and `v >= lower − NaN` is false, which would reject a point on a free column of a problem
without rows, the only point the rule admits at τ = −∞.

**D-T. At τ < 0 a continuous column has no room in E either** (taken with the second fix of the
amendment, `amendments/amend_prp01_round2_fix2.py`, by the owner's principle; to be reported to
the owner with D-M to D-S). The check of the first fix found that D-S's reason also breaks D-N's
τ part, a hole there since D-A: for τ < 0, E and E′ still gave each continuous entry τ·abs(a_ij),
which assumes that the column lies |τ| inside its bound. That holds at a bound as given, not at
one that `tighten` or `setBounds` set, at which an admitted point may lie. On the prototype with
D-N to D-S (Swift rounding, running sums): at τ = −1e-7 the rows `x ≤ 3` and `x ≥ 3 − 2e-7`, x
continuous in [0, 10], admit x = 2.9999999, but each row's test narrows by 1e-7 once more the
bound the other's `tighten` set (x ≤ 2.999999900013324): `.infeasible(row: 1)` at work 3 in both
orders, as on the first build; at τ = −0.5, `x ≤ 3` and `−x + y ≤ 0` admit (2.5, 2), but y gets
y ≤ 1.5000000000444138 (the first build 1.500000000024428). Now, for τ < 0, S = u_i and S′ = u_i:
the τ part is (1 − 3r − γ_i)·τ·u_i, the row's own tolerance only. A continuous column's room is
max(0, τ + r·abs(b)), as in D-S's test, and where it is above 0 (a bound as given, |τ| below
r·abs(b)) it is at most r·abs(b), which D-N's derivation already puts in the magnitude term
(refined after the second build's verification: computed in doubles the room is at most
r·abs(b) rounded to the nearest double, and the rule's own b − room rounds by up to half an
ulp of b more, about (r + 2⁻⁵³)·abs(b) in all, inside two of the three r of the magnitude
factor: one r is the rule's r·Σ, a second the room's r·abs(b), and the third takes the
2⁻⁵³·abs(b) of the rounding with room to spare (reworded after the check of the third fix:
"which the third r covers" claimed more than r·abs(b) of one r); the refutation checked
273,000 admitted points outside a given bound by a positive room, 0 violations, and a
magnitude factor of r instead of 3r fails 760 times in 7,000 problems, 2r none). For τ ≥ 0
nothing changes. It only weakens, per evaluation, by
τ·abs(a_ij) per continuous entry at a bound as given (`x + y ≤ 2.5` at τ = −0.5:
x ≤ 2.0000000000122142 instead of 1.5000000000133245, the largest admitted x being
1.5000000000044411), and refuses nothing; at τ = −∞ the τ part stays −∞. Per evaluation means
at the same working bounds: no E, E′, implied bound, row test or crossing test is tighter
with D-S and D-T; the end state of `propagate` can differ either way, because the thresholds
of `tighten` make the fixed point depend on the path (the refutation after the second build:
15 of 63,000 fuzz problems at τ < 0; minimized, at τ = −0.5 the rows
`−0.025767·x0 + 0.0625·x1 ≥ 140737488355.953` and `−0.0625·x1 ≤ −140737488355.8905`, x0 in
[−2.928, ∞), x1 in (−∞, 2251799813685], end at x1 ≥ 2251799813684.746 with S and T and
2251799813684.745 without, and admit no point), which no admitted point notices. The
checker's other reading, which keeps the share (3r + γ_i)·|τ|·Σ abs(a_ij) over the continuous
entries, is not taken: that share covers no room any more, and at τ = −∞ it makes E NaN. The
alternative, τ·abs(a_ij) kept for a bound as given, needs the provenance flag per bound that D-S
did not take. Measured on the prototype with D-N to D-S and this E (a scratch patch of
`amended.py`, which is unchanged): F1's `x ≤ 1` and `x ≤ 2e-7` keep their bounds and work (their
E′ has no other continuous entry; E over the whole row moves, −0.999999999993338 →
−0.499999999996669 at τ = −0.5, −1.9999999999866758e-07 → −9.999999999933379e-08 at τ = −1e-7);
the two instances above `.consistent` in both orders, x in [2.9999998999866757,
2.999999900013324] at work 7, and y ≤ 2.000000000043304 (the largest admitted y is
2.000000000015543); τ ≥ 0 bit for bit on 300 problems; a fuzz of the promise at τ < 0, with
caller's bounds and both orders of the rows, 2,500 problems with 0 violations (D-N to D-S: 18 in
300), and 3,000 with |τ| below r·abs(b) with 0 violations.

**D-U. At τ = ±0 the τ part is 0, whatever S** (orchestrator, after the second build's
verification, 2026-12-04; to be reported to the owner with D-M to D-T). C4R2-F3 and R2-m1: with
every coefficient finite, S = u_i + Σ abs(a_ij) over the continuous entries can overflow as a
double (coefficients near 10³⁰⁸), and at τ = ±0 the τ part was then 0·∞ = NaN, so E and E′ were
NaN, giving no bound and no row test, where the exact τ·S is 0 (S is a sum of finite
coefficients). Now the τ part at τ = ±0 is 0 whatever S, in E, in E′ and in the running sums.
Elsewhere a non-finite E stays as built: +∞ (no bound, no failure) when a term is counted
infinite (an infinite b_j, a coefficient that is not finite, an upward product that
overflows), at τ = +∞, when a sum of finite terms overflows at a τ above −∞ (S at τ > 0, a
magnitude sum at any such τ), or when at a finite τ > 0 a product of the τ part overflows (its
factor times τ, or that times S) or the τ part plus the magnitude part does (the magnitude
part's own product cannot, its factor being far below 1; CR3-m2: on x0 + x1 ≤ 1, x in [0, 1], τ = 1e308, E and E′ are +∞ with S = 3 and
S′ = 2); at τ = −∞ the τ part is −∞, and E is −∞, or +∞ if a term is
counted, or NaN when the magnitude sum overflows too (the rule admits nothing at τ = −∞ in a
problem with a row); a NaN τ is outside the promise (E NaN, or +∞ when a term is counted).
§8.2 states these corners once. D-U lets the propagator decide where E was NaN, and it is
sound there: the τ part it drops is exactly 0. Measured on the prototype with a scratch patch
of D-U (`evidence-prp01/amend-round3/du_tests.py`, `du_fuzz.py`), at τ = 0 and at −0:
`1e308·x + 1e308·y ≤ 1e8`, x and y continuous in [1e-300, 2e-300], is `.infeasible(row: 0)` at
work 0 (E = 0.001332378651852651, minimum activity 2e8 above ru + E rounded up = 100000000.00133239; the
rule admits no point), `.consistent` at work 2 without D-U; a `tighten` of
`1e308·x0 + 1e308·x1 ≤ 1`, x0 in [0, ∞), x1 in [0, 1e-300], gives x0 ≤ 1.000000000004442e-308,
the one-pass value, at work 3 (running E′ 5·2⁻¹⁰⁷⁴; the largest admitted x0 is
1.00000000000222e-308), +∞ at work 2 without D-U; a fuzz at τ = ±0 with coefficients near
10³⁰⁸, 6,000 problems in both row orders, 33,126 admitted points, 2,600 runs that D-U changes,
0 violations. The mutants M221 and M223 of the second build's mutation run, which differ from
it only where S overflows at τ = ±0, become equivalent under D-U. The docs of `rowAllowance`
and `propagate` that R2-m1 and C4R2-F3 found wrong are to be rewritten with it. amended.py
carries D-U now (rule="second" includes U, SECOND_DECISIONS = "ABCDFGNOPQSTU"; the second build
as built is SECOND_DECISIONS − {U}); the values above and D-M's, re-run on it, are unchanged
(corrected after the check of the third fix, which found "amended.py is unchanged" stale).

Row PRP-01.2's test `x + y ≤ 4` "gives x ≤ 4" predates the allowance: `impliedBounds` carries
it (PRP-01.4), and the value is 4.000000200017767.

Not changed, reported: an implied bound of a continuous column can be −0 where the prototype
gives +0 (a numerator of +0 over a negative coefficient; the spec asks +0 of integer columns
only). The doc of `crosses` claims that an integer column's working bounds are integers, which
does not hold after `setBounds` with an unusable integrality tolerance or with a NaN τ: the doc
is corrected, the test `lower > upper` is sound there (it never reports a region holding an
integer).

**Defect tests of this round** (file `PropagationTests+FixFindings.swift`, suite
`PropagationTestsFixFindings`; red on the code of the first build, green after):
- F1 (D-N, D-S): τ = −0.5, `x ≤ 1`, x continuous in [0, 10]: `.consistent` (x = 0.5 admitted),
  x in [0, 0.5000000000055518]; τ = −1e-7, `x ≤ 2e-7` on [0, 1]: `.consistent` (x = 1e-7
  admitted), x in [0, 1.0000000000111034e-07]; an implied bound at a negative τ that keeps an
  admitted point: `x + y ≤ 2.5` at τ = −0.5, x and y continuous in [0, 10], both upper bounds at
  least 1.5000000000044411, at 2.0000000000122142 (D-T; the first build gives 1.5000000000000002,
  D-N alone 1.5000000000133245); the implied upper bound of `x ≤ 1` at τ = −0.5 at least
  0.5000000000011102 (the largest admitted x), at 0.5000000000055518. Points are compared with
  the bounds directly, or with the room max(0, τ + r·abs(b)).
- F1e (D-T): τ = −1e-7, rows `x ≤ 3` and `x ≥ 3 − 2e-7`, x continuous in [0, 10]: `.consistent`
  in both orders (x = 2.9999999 admitted), x in [2.9999998999866757, 2.999999900013324], work 7
  (the first build: `.infeasible(row: 1)` at work 3); τ = −0.5, rows `x ≤ 3` and `−x + y ≤ 0`, x
  and y continuous in [0, 10]: `.consistent` in both orders, y ≤ 2.000000000043304 ((2.5, 2)
  admitted; the first build gives 1.500000000024428).
- F2 (D-O): τ = 0, `0.2·x ≤ 0` with x continuous in [0, ∞): x = 1e-323 kept; the same with the
  row `x ≥ 1e-323`, both orders: not `.infeasible`; `d·x ≤ 0`, d = 5e-324, x in [0, 1]: the
  upper bound stays at least 0.5; with the row `x ≥ 0.25`: `.consistent`; `0.5·x ≤ 0`: the upper
  bound stays at least 5e-324.
- F3 (D-P): τ = +∞, an integer column given as [5, 3]: [−∞, +∞] and `.consistent`.
- F4 (D-Q): `∞·x0 + x1 ≤ 1`, x0 an integer in [0, 5], x1 in [0, 1]: a tighten leaves x0's upper
  bound at 5, x0 integer or continuous (the first build gives [0, 0] and [0, 5e-324]).

**Mutation survivors.** The 42 surviving mutants are test gaps, not defects of the code; the
mutation tester's 32 killing tests (`evidence-prp01/mutation/PropagationTests+Kills.round1.swift.txt`) pin rounding
directions by bit patterns. After the second build they are rewritten where the clause is an
outward rounding as properties against exact values (computed with Python fractions:
"E ≥ the exact E", "the bound ≥ the exact bound"), re-derived where D-O moves an instance (the
requeue strictness at τ = 0), and the cost test takes the least of three timings; they go into
`PropagationTests+Mutants.swift` once each is shown to kill its mutant on the final code.

## After the second build and its verification (2026-12-04)

The author (Opus 5.5) built D-M to D-T in Propagation.swift and PropagationTests.swift
(RowActivity.swift unchanged; RowActivityTests exit 0): build exit 0, the filter
`PropagationTests` 42 of 42 (PropagationTests 20, PropagationTestsDefects 17 and
PropagationTestsFixFindings 5, the last two unchanged), every value of rows PRP-01.1 to 01.5
came out (19 of 19); one `tighten` of a row of 10⁵ entries 0.30 s in debug (3·10⁵: 1.08 s,
linear); a scratch differential against the prototype, 18,000 problems, 0 differences in
bounds, verdicts, queues and work (82 E values in 29 problems differ, all at τ = −∞ with an
overflowing product: Swift +∞, the prototype's one-pass NaN). Five verifiers, each on its own
clone (Opus 5.5), and two refuters per finding:
- Review clause by clause (c5): 0 blocking, 4 minor (R2-m1 to R2-m4); 42 of 42; its own fuzz
  of the promise, 300,000 problems and 149,574 admitted points in both row orders, 0
  violations outside the sides exception; the 8 findings of the review of PRP-01.6 fixed.
- Fuzzer of the promise (c1): 1,540,000 problems with 21,375,906 admitted points (21.4
  million), 0 violations (an admitted point not kept, `.infeasible` with an admitted point, a
  set bound that excludes one; 59,290 problems hold an admitted point whose product
  underflows), 0 in the side checks (determinism, the work limit, 1,116,404 zero entries
  offering no bound, the shape of `impliedBounds`); 24,000 problems with coefficients that are
  not finite, 24,000 at a NaN τ and 24,000 with odd values: no crash; six mutants, each
  removing one decision (D-O, D-T, D-S, D-N's factor, D-P, D-Q), all caught.
- Differential against the prototype (c2): 51,444 problems; against allowance="running",
  51,294 bit for bit and 150 that differ in E values only (1,195 values, Swift +∞ and the
  prototype's one-pass NaN, with an overflowing product at τ = −∞ or a NaN τ); against
  "onepass", 1,047 differ in their states and Swift is never tighter (1,771 bound values
  looser, 0 tighter); E′ at or above the exact value at every entry of 49,144 problems; 227
  million points tried, 9.15 million admitted, 202 problems with findings, all outside the
  promise. Findings DM-1 (filed blocking) and DM-2 (minor).
- Edge cases (c4): C4R2-F1 and C4R2-F2 (filed blocking; neither breaks the promise) and
  C4R2-F3 (minor); 240,000 problems at τ < 0 with 101,969 admitted points and 0 violations,
  22,718 at τ = −0 bit for bit with +0, 171,582 admitted points at underflow with 0 bad,
  137,280 runs at the edges of D-P with 0 crashes, the cost of `tighten` linear (10⁶ ÷ 10⁵
  between 9.8 and 11.4); one question for the spec (below).
- Mutation testing (c3): 177 mutants (115 of round one remapped, 62 new). With the 21
  property tests of the scratch `PropagationTests+Mutants.swift` and the recheck's four
  (killers of M24 and M27, and spec-only replacements of `absoluteTermIsAddedLast` and
  `rowTestAllowanceCarriesTheAbsoluteTerm`, which pinned more than the spec, as the conforming
  variants V1 and V2 showed): 161 killed, 9 equivalent (M90, M97, M101, M201, M222, M250, M251,
  M255, M256) and 7 survivors: M23 and M26 (sound: they change only D-L's excess, which only a
  pin of that excess would see), M53 (sound, one ulp looser: only a bit pattern would kill
  it), M221 and M223 (they differ only where E was NaN at τ = ±0 with S overflowing; under D-U
  they are equivalent), M25 and M28 (unresolved: no distinguishing input found; the deficit is
  under one ulp, inside the factor's upward slack and D-O's term, but equivalence is not
  proven).
- The check of `amendments/amend_prp01_round2_fix2.py`: pass, 0 blocking, 4 minor wording
  points; the refutation of D-S and D-T: no counterexample in 133,000 + 39,000 problems, 3
  minor points.

What was done with each (`amendments/amend_prp01_round2_fix3.py`, the orchestrator's decisions):
- DM-1 and C4R2-F1 (each refuter: a false sentence, not a defect of the code; one of C4R2-F1's:
  not blocking): D-M corrected in place, its cost derived from the algorithm and checked on
  every measured instance (all ratios at most 1), in PRP-01.4 and in a word in §8.2; the
  running sums stay doubles.
- DM-2: the absolute part of that bound.
- C4R2-F2 (one refuter: a false sentence; the other: not a defect): the overflow of a running
  sum at a τ above −∞ (S at τ > 0, a magnitude sum at any such τ) is part of D-M's cost (E′ +∞
  where the one-pass value may be finite; it refuses nothing).
- C4R2-F3 and R2-m1: D-U, and the non-finite corners of E stated once in §8.2; the docs of
  `rowAllowance` and `propagate`, and the copy of D-M's sentence in the doc of `tighten(row:)`,
  are for the next build.
- R2-m2 (no test pins D-N's factor at τ < 0 or D-R's directions) and the mutation tester's T1 to
  T9: for `PropagationTests+Mutants.swift`, with its scratch tests and the recheck's.
- R2-m3 (`keeps` in the defect tests measures τ + r·abs(bound); its 13 uses are at τ ≥ 0, where
  that equals max(0, τ + r·abs(bound))): the file stays unchanged.
- R2-m4: §8.2 and PRP-01.1 name a NaN given bound (D-P).
- The amendment check's four points: PRP-01.5's crossing reason says "`tighten` or `setBounds`
  set ... the promise covers"; "their room 0" reads max(0, τ + r·|b|), in §8.2 and PRP-01.4;
  E's part for what the continuous columns may be outside their bounds is "for τ ≥ 0", and
  D-M's τ part is for τ > 0 only; "one ulp above its value without the term" reads "the next
  double above".
- The refutation's three points: D-S's and D-T's "only weakens" is per evaluation (D-S, D-T,
  §8.2); the room of a bound as given, in doubles, reaches about (r + 2⁻⁵³)·abs(b), inside the
  second and third r (D-T, §8.2, PRP-01.4); the measure of a kept continuous coordinate is
  taken at finite bounds only (D-S, §8.2, PRP-01.8).
- The edges' question (at τ < 0 the sides test answers `.infeasible` for every equality row with
  small sides): the test is unchanged; §13.17 item 10 puts it, with the option
  2·max(τ, 0)·u_i, to the owner.
- New row tests for D-U, to be built with it: PRP-01.4 (the `tighten` of
  `1e308·x0 + 1e308·x1 ≤ 1`) and PRP-01.5 (`1e308·x + 1e308·y ≤ 1e8` `.infeasible(row: 0)`),
  values in D-U.

## The check of the third fix (2026-12-04)

The check of `amendments/amend_prp01_round2_fix3.py`, against the prototype (amended.py, which
carries D-U): 2 blocking and 3 minor points, no break of the promise and no rule to change; all
taken, text only, by `amendments/amend_prp01_round2_fix4.py`:
- D-M's threshold for the absolute part (blocking): it passes τ·abs(a_ik) also where
  τ·abs(a_ik) is below about 5·2⁻¹⁰⁷⁴, whatever P, an ulp never being below 2⁻¹⁰⁷⁴ (DM-2's own
  `5e-324·x ≤ 0`: P = 6·2⁻¹⁰⁷⁴ against the stated threshold 4.45·10⁻³¹⁶, E′ 3·10⁻³²³ against
  2.5·10⁻³²³ one-pass, the upper bound 14.000000000000002 against 13.000000000000002); in D-M
  and PRP-01.4.
- The overflow of S (blocking): "E′ is +∞ where a running sum overflows" held for S only at
  τ > 0, against D-U (at τ = ±0 the τ part is 0; for τ < 0, S′ = u_i). Restricted to a τ above
  −∞ (S at τ > 0, a magnitude sum at any such τ), with τ = −∞ (NaN) and τ ≤ 0 (the overflow of
  S costs nothing) said, in §8.2, PRP-01.4, D-M and the summary above. Re-run: on
  `1e308·x0 + 1e308·x1` with x in [0, 1e-300], E′ is 2.5·10⁻³²³ on both paths at τ = ±0, +∞
  against 1.0000000000066624·10³⁰¹ one-pass at τ = 1e-7, −9.999999999933378·10⁻⁸ on both at
  τ = −1e-7; with x in [−1, 1] (the magnitude sum overflowing) +∞ at τ = 0 and ±1e-7, NaN
  against −∞ one-pass at τ = −∞.
- The room's (r + 2⁻⁵³)·abs(b) (minor): inside two of the three r, the third taking the
  2⁻⁵³·abs(b); in §8.2, PRP-01.4, D-T and the summary above.
- "amended.py is unchanged" in D-U (minor): stale; amended.py carries D-U, and the values of
  D-U and of D-M re-run on it are unchanged (D-M's ratios 0.909, 0.982, 0.546, 0.998, 0.999,
  0.200, 0.918, 0.980).
- The prototype's one-pass `row_allowance` at τ = −∞ with an upward product that overflows
  (minor, no change): NaN where §8.2 and Swift's `rowAllowance` give +∞, known since the
  second build's differential; the prototype's running sums, which mirror Swift, match every
  corner of §8.2 and D-U.

## The last wording pass (2026-12-17)

The points left at the pause of 2026-12-04, by `amendments/amend_prp01_round2_fix5.py`; text
only, no rule changes. D-M's τ term is written with max(τ, 0); the corners where E is +∞ name the
overflows of the τ part (CR3-m2); D-M's j counts nonzero products; a missing bound
keeps every value, not any infinite one; PRP-01.5's 100000000.00133239 is the sum rounded up;
D-M's "13 against 12" says what the one-pass value is; the scripts are cited where they were
kept. No sentence of §8.2, a row or a decision said that a NaN bound is never reported (CR3-m1):
only the code's documentation did.
