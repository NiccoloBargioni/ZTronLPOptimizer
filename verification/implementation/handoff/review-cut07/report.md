# Review of group CUT-07 (Opus 5.5 · high, 2026-12-12; 182,665 tokens, 27 tool calls, 10.0 minutes): the reviewer's report

Recovered from the reviewer's hand-back. The brief is `brief.md` beside this file; the reviewer's programs are in `models/`.

REVIEW OF CUT-07 (gomoryCandidates, gomoryCuts and the three generated tests)

VERDICT
I found no invalid cut and no cut assigned to the wrong row. On 720 generated instances in four families, every cut holds at every enumerated feasible integer point; the worst violation was −1.0e-9 (−2.0e-8 in the family with larger upper bounds). The `.noTerm` path does establish the hypotheses of `N3_row_by_min`. Three things are wrong:
- A malformed basis makes the round trap, where the design says it should return two empty arrays.
- Row CUT-07.4's claim is false for instances its own wording allows. The test passes only because its instance family never reaches the gap.
- The suite misses real behaviour: 2 of 24 mutants that change behaviour survive, and the generated tests exercise no refusal path at all.

FINDINGS (most severe first)

1. Medium, leaning high · the code against the row. A basis whose `status` count is not n + m traps instead of returning `([], [])`.
   - **Where:** `gomoryCuts` calls `gomoryCandidates` first, and its `precondition(basis.status.count == lp.n + lp.m)` (GomorySeparation.swift:53) fires before `try? Tableau(...)` is reached.
   - **Why it matters:** `Tableau.init` throws `.factorizationFailed` for exactly this case. Its doc says it throws rather than traps "because the basis comes out of an engine's solve and the cut loop answers a failed tableau by separating nothing". Row 07.2 says "both empty when the tableau cannot be factored". The separator defeats that design.
   - **Instance:** `2·x₀ = 5`, x₀ integer in [0, 10], `Basis(status: [.basic], basic: [0])` (1 status for n + m = 2), x = [2.5], limit 5. The process exits with a failure.
   - **How I know:** ran. An exit test `#expect(processExitsWith: .failure)` passes.
   - **Test to add:** that same call expecting `cuts == []` and `refused == []`. It is red today.

2. Medium · specification and test. Row CUT-07.4 ("whenever the LP optimum is fractional on an integer column, at least one returned cut has violation > 0") is false of §6.5. Only rows with a fraction in [0.01, 0.99] are candidates. The test's own definition of "fractional" (more than 1e-6 from an integer) is not the specification's.
   - **Instance:** `randomMILP(rows: 3, columns: 7, seed: 7165, integerFraction: 1, upper: 2, integralData: false)`. This is pure integer, so it is inside the row's wording. The dual simplex optimum has x₆ = 0.9981047314342106. The round has no candidate, no cut and no refusal, so `aFractionalOptimumIsCutOff`'s check fails on it.
   - **Also:** with `integerFraction: 0.5`, k = 31 (5 rows, 8 columns, upper 2) has x₂ = 0.99686 and the same outcome.
   - **How I know:** ran.
   - **Fix:** the row should say "fractional within [minFraction, maxFraction]", and the test should define "fractional" by `gomoryFraction`. Add this instance as a pinned case.

3. Medium · specification. A failed factorization is silent, as the author observed: `try?` turns every `NumericalError` into two empty arrays, indistinguishable from a round with no candidate.
   - The row asks for exactly this, so the row is met. But §6.5 step 3 says failures are counted, and the doc's sentence "So `cuts.count + refused.count` is the number of rows tried" is then false: in the author's test there are 2 candidates, limit 5, and 0 + 0.
   - **What a §6.8 caller needs:** to tell "nothing to separate" from "the basis could not be factored", for example to count it, refactor, or stop the cut loop. That means a third field, such as `failure: NumericalError?` or `tried: Int`. A row-level refusal per candidate would misattribute it.

4. Medium · test gap. Mutant M02 survives. It reads the logical's value from the wrong activity (`activity[m − 1 − (j − n)]` instead of `activity[j − n]`).
   - **Why it survives:** the logicals model has only one integer basic logical, and `aCandidatesFractionIsTheOneOfItsTableauRow` recomputes the value itself instead of checking the order.
   - **Smallest killing test (ran; red on the mutant, green on the original):**
     - Rows `2x₀ + x₁` (free), `4x₀ = 13`, `x₀ + x₁` (free); both columns integer.
     - Status `[.basic, .atLower, .basic, .fixed, .basic]`, basic `[0, 2, 4]`, x = (3.25, 0).
     - Expect `gomoryCandidates == [2, 0, 4]`; the mutant gives `[4, 0, 2]`.

5. Medium · test gap. Mutant M24 survives. It tries the first candidate twice when there are more than 3 candidates.
   - **Why it survives:** only the generated tests have more than 3 candidates, and they check validity and violation, never the count or uniqueness.
   - **Smallest killing test (ran green on the original; that it kills M24 is reasoned, since the mutant gives 5 entries):**
     - `separationFixed`-style model: rows `x_i = 2.5, 3.5, 4.5, 5.5`, columns in [0, 10], all integer, logicals fixed, limit 10.
     - Expect `cuts == []` and `refused == [.noTerm, .noTerm, .noTerm, .noTerm]`.
   - Generally, the generated tests should assert `cuts.count + refused.count == min(limit, candidates.count)` and that each cut equals `gomoryCut` of its own row.

6. Medium · test gap. The generated tests (07.3 to 07.5) do not exercise what they look like they do.
   - **Instances:** all integral data with bounds [0, 1..3]. There are no free or continuous columns, no `.fraction`, `.trivial`, `.unbounded`, `.noTerm` or `.cleaned`, and no non-integer logical.
   - **07.3 tolerance:** checks validity to 1e-7, while the worst measured violation is −1e-9, so it is loose by about 100×. It cannot see a dropped relaxation, because δ here is about 1e-16.
   - **07.5 determinism:** compares two calls in one process. That cannot detect anything that varies per process, such as Set or Dictionary order under seeded hashing.
   - **Families that would help, within the wording:** `integralData: false` (pure integer; gives non-integer logicals and the 0.998 case of finding 2), and larger `upper`. Neither produced a refusal in my runs either, so refusals still need constructed rows (bounds at ±1e15, free columns).

7. Low · the code. `Tableau(lp:basis:x:)` is built with the default `Simplex()` strategy (its scaling mode and factorization), not the one the basis came from. §6.5 step 1 says the factorization is "the matrix an engine factors". Validity is not affected (any ρ gives an identity), but the tableau can differ from, or fail where, the engine's would not. There is no `strategy:` parameter. Reasoned.

8. Low · wording.
   - The Cost line of `gomoryCuts` says "one factorization". `Tableau.init` also makes a `relaxed()` copy and runs `Scaler.scale` over the whole problem (by its own doc, about 65 sweeps over nnz) every round.
   - The doc's "(a node's bounds give cuts of that node, not of the tree)" contradicts the "global bounds, not a node's" assumption written in the docs of `bounds(of:)` and `shifted`. The code is valid for a node's bounds, so the other docs are the stale ones.
   - The `.noTerm` paragraph omits "or an exact 0 coefficient on any t", which is half of what the Lean covers.

ANSWERS 1 TO 8

1. **Contracts.**
   - Both functions do what their rows say, except finding 1, and the count sentence of finding 3.
   - Empty problem, no basic integer column, or `limit ≤ 0` (including `Int.min`): `[]` and `([], [])`, with no factorization.
   - Wrong number of basic statuses with the right count: the candidates are listed, Tableau throws, and the round returns empty.
   - Wrong status count: traps (finding 1).
   - `lp.scaling != nil`: traps in `integerFlags` before anything else, even at limit 0. This is documented.
   - Huge values (≥ 2⁵²) have fraction 0 and are no candidate. Negative values take the floor fraction. NaN and ±∞ give no candidate, a NaN activity included.
   - A point that is not the basis's only mis-ranks rows; validity rests on β from the bounds.
   - `Int(distance)` cannot overflow: at most about 4.9e8.

2. **Candidates.**
   - The key is a monotone coarsening of the distance, so it is a total order and never inverts two distances. It departs from "most fractional first" only for distances within about 1e-9 of each other, which are then ordered by column. That does not matter.
   - A logical's value comes from the same `lp.rowActivity` that `Tableau` uses, so the bits match. The flags are the ones handed to `gomoryCut`.
   - Measured (basic integer columns / candidates / cuts):
     - test family, 200 instances: 700 / 622 / 622
     - `integralData: false`, 200: 562 / 545 / 545
     - mixed (`integerFraction` 0.5), 200: 290 / 264 / 264
     - upper ×5, 120: 420 / 340 / 340
   - In all four families: 0 candidates refused (for `.fraction` or anything else), and 0 basic integer columns outside the candidates whose row gives a cut.
   - Netlib: none of the 13 has an integer column. `integerFlags` marks 1, 2 and 1 logicals in sc50a, sc50b and sc105 (empty or zero rows), and every problem has 0 candidates.

3. **Separator.**
   - The limit counts rows tried; `cuts` and `refused` are each in the order tried.
   - Flags (from the problem) and bounds (possibly a node's) cannot combine into an invalid cut. `isInteger` needs both the flag and an integral bound, so a fractional bound only weakens a cut. Bounds from a stale `lp` with a different m trap on the counts in `shifted`.
   - `try?`: finding 3, medium.
   - Scaled `lp`: traps.

4. **Proof.** The hypotheses are established. `.noTerm` is reached only after `valueError < room`, with room ≤ min(f₀, 1 − f₀) and f₀ in [0.01 − 1e-9, 0.99 + 1e-9]. A term is skipped only when its γ is 0 and its error (|low| + error) is 0:
   - an integer t (flag plus integral bound) with an exact integer coefficient (`G5_int_zero`), or
   - an exact 0 on a continuous t.
   Columns that take no part are integer columns with an exact integer entry, so their t is x itself. Fixed columns are constants in β, valid while the bounds hold. Eliminations keep the row an identity. I found no reachable case where a hypothesis fails. The Lean compiles cleanly (ran; axioms propext, Classical.choice, Quot.sound; no sorry). `verification/lean` is not in the package copy, so the path cited in the doc could not be checked there.

5. **Tests.** 24 mutants, run against the 17 tests of CutTests+Separation (the only callers of the two functions); the source was restored after each and checked by diff.
   - **Killed (17):**

     | Mutant | Change | Failing tests |
     |---|---|---|
     | M01 | candidates drop the integer flag | 4 tests |
     | M03 | signed distance | 6 tests |
     | M04 | key `.rounded(.down)` | candidatesAreMostFractionalFirst, distancesThatChain… |
     | M05 | tie to the higher column | 7 tests |
     | M06 | farthest first | 6 tests |
     | M08 | key coarser ×1000 | distancesThatChain… |
     | M09 | key finer /1000 | distancesThatChain… |
     | M10 | limit floor 1 | theSeparatorRespectsItsLimit |
     | M11 | limit counts cuts | 3 tests |
     | M12 | bounds given ignored | theBoundsHandedIn… |
     | M14 | minEfficacy forced to 0 | 2 tests |
     | M15 | refusals reversed | refusalsAreCounted… |
     | M16 | cuts reversed | 3 tests |
     | M17 | refusals dropped when a cut exists | 2 tests |
     | M19 | failed tableau counted as `.notFinite` per row | aBasisThatCannotBeFactored… |
     | M20 | range checked without the slack | theEndsOfTheRange… |
     | M23 | last row dropped | 2 tests |

   - **Survived (7):**
     - M02, index reversal: behaviour changes; finding 4.
     - M24, duplicate row: behaviour changes; finding 5.
     - M07, sort without the column tie-break: equivalent only because Swift's sort is stable in practice and the input is in column order. Low; a test cannot tell.
     - M13, `integer: nil` passed to `gomoryCut`: equivalent (same flags, built again).
     - M18, no early return before factoring: the result is the same, only the cost differs.
     - M21, flags-count precondition removed: unreachable through `gomoryCuts`; low.
     - M22, status-count precondition replaced by a return: this is the fix for finding 1. The killing test is the one under finding 1.
   - The generated tests: see finding 6. The authors' "0 refusals, 199 of 200 fractional" matches my run (622 cuts, 0 refusals), and those tests reach no refusal path.

6. **Docs.** Finding 8; the false count sentence of finding 3. The numbers 0.9e-16 and 3.6e-16 for 3.4 − 3 and 7.6 − 7 are correct (worked by hand). `N3_row_by_min`, `N5_e_equal_f` and `aRowWithItsFractionInRangeAndNoTermHasNoIntegerPoint` all exist.

7. **Cost at n = 1e6 (reasoned).**
   - The group itself, per round:
     - `integerFlags`: O(n + m + nnz), n + m Bools.
     - `rowActivity`: O(nnz), m doubles.
     - The sort: O(k log k).
     - `bounds(of:)`: two (n + m) double arrays plus RowActivity's eight m-arrays.
     - `Tableau.init`: a `relaxed()` copy, `Scaler.scale` over the whole LP (about 65 nnz sweeps), a position array of n + m, and the factorization (dense LU up to `denseBasisLimit`, 16·m² bytes).
   - Per row tried, in the code it calls:
     - `row(ofBasicColumn:)`: O(n + nnz), with `reserveCapacity(n)` 32-byte tuples, about 32 MB per row whatever the row's density.
     - `Substitution`: two dense n-arrays, 16 MB.
     - `clean`: copies `Array(bounds.lower[..<n])` and `upper`, 16 MB.
     - `shifted`: recomputes each basic logical's activity per term.
   - At limit 100 that is about 6 GB of transient allocation per round. What does not scale: the dense per-row arrays, and rescaling the whole LP every round instead of reusing the engine's factorization.

8. **Anything else.** Finding 7 (the default strategy). Rows tried are ranked on the point's fraction while the cut uses β's; I measured no case where these disagree.

WHAT I DID NOT CHECK
- A release build, and the full 192-test CutTests filter after my scratch files were added. The scratch suites ReviewScratchCUT07*.swift remain in the package copy; the group's source is restored and diffed.
- Whether the M24 kill test is red on M24: reasoned, not run.
- Instances with free or continuous columns, or large bounds, that would make a round refuse.
- The internals of `gomoryCut` beyond the `.noTerm` path.
- The cost figures were reasoned, not measured.

Notes and programs are in `/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-07/work/`: `mutants.py`, `mutants.log`, `measure1.log` and `GomorySeparation.orig.swift`.
