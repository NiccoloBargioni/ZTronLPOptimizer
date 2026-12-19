# Review of step CUT-09.1 (Opus 5.5 · high, 2026-12-12; 150,133 tokens, 41 tool calls, 10.2 minutes)

The reviewer's report, as it came back.

REVIEW OF CUT-09.1 (`sumDownward`, `greedyCover`)

VERDICT
On my exact check, every list `greedyCover` returned is a cover of the stored row: 23,065 lists on 30,000 generated rows, none failing. The serious finding is in the rule the row asks for, not in how the code follows it. The rule decides "exceeds" exactly on the stored doubles, so on ordinary decimal rows it certifies a cover that exists only through decimal-to-binary representation error. One example is 0.8x + 1.1y ≤ 1.9. The package's own feasibility oracle counts (1,1) as feasible there, and the cover cut x + y ≤ 1 removes that point. `sumDownward` is not "never above the exact sum, for operands of either sign": it can be half an ulp above near overflow. `greedyCover` never reaches that case. The tests leave the weight in the key untested: two mutants of the key survive.

FINDINGS

1. critical (by the package's own feasibility oracle; under the exact reading of §6.6 the cut is valid) · the specification / the code
   - What: "the weights exceed the capacity" is decided exactly on the stored doubles, so decimal data that ties on paper is called a cover.
   - Instance: the problem row 0.8x + 1.1y ≤ 1.9, x and y binary.
     - `knapsackRow` returns weights 0.8 and 1.1, capacity 1.9 (ran in pkgr91).
     - `greedyCover` returns [0, 1] at (1, 1) and [1, 0] at (0.9, 1) (ran).
     - In doubles 0.8 + 1.1 = 0x1.e666666666667p+0, one ulp (2^-52) above 1.9 = 0x1.e666666666666p+0. The sum is exact, so the downward sum certifies it. On paper 0.8 + 1.1 = 1.9 exactly. I checked both facts in Lean (work/R91.lean, `r91_decimal`, exit 0).
     - `IntegerEnumeration.feasiblePoints` of that LP lists [1.0, 1.0] (ran). That is the oracle CUT-09.6 tests cuts against.
   - Consequence (reasoned, since steps 2 to 5 are not in this copy): `minimalCover` drops neither item, `extended` adds none, and `coverCut`'s own downward sum certifies again. The cut is x + y ≤ 1. With max x + y, the LP point (1, 1) is feasible to tolerance and violates the cut by 1, so it would be kept. The search would then answer 1 where the paper problem, and a solver with tolerances, answers 2.
   - Frequency: 92 of 83,574 covers on 100,000 random decimal rows (2 to 6 items, 1 or 2 decimals, capacity the decimal sum of a subset). 117 cases in the exhaustive search of 2 to 3 items over tenths and hundredths (136,720 rows).
   - The same rule answers `nil` on 0.1x + 0.2y ≤ 0.3 (see 3), so the outcome on a paper tie depends on the sign of the representation errors.
   - How I know: ran in Swift and checked exactly in Python fractions and Lean.
   - Direction, not built: certify a cover only when the downward sum exceeds the capacity by the feasibility tolerance (1e-9·max(1, |cap|, sum)). The specification has to choose this; the row as written forbids it.

2. medium · test gap
   - What: the weight in the key is never tested. Mutants M4, key = (1 − x̂)·weight, and M5, key = (1 − x̂) without the weight, both survive all 9 tests of the step. Ran in pkgr91; M14, key = −x̂/weight, is killed only by the V4 lines.
   - Smallest killing test: weights [1, 4], capacity 3, x = [0.75, 0.5], no complement. The keys are 0.25 and 0.125, so the expected answer is [1]. M4 and M5 give [0, 1] (emulated in Python).

3. low (no ordinary harm: the covers lost are none on paper) · the specification / wording — the author's A
   - What: the row says "Any order gives a cover where one exists (V6_grow_is_cover)", and the doc says "growing in any order gives a cover where the test can be passed at all". Both are false of the downward chain. V6 is about exact sums.
   - Instance: weights [1, 2^-53, 2^-53], capacity 1. At (1, 1, 1) the answer is `nil`; at (0.5, 1, 1) it is [1, 2, 0]. The author's tests already pin this.
   - Generated rows: 1,095 `nil` answers where the exact weights exceed the capacity, always by less than 4 ulps of the capacity (median 0.25).
     - Another order of the additions would find 156 of them.
     - The tightest lower bound, the largest double not above the exact total, would find 229.
   - Ordinary data: 6,552 of 100,000 decimal rows, smallest 0.1x + 0.2y ≤ 0.3. In doubles the weights exceed the capacity by 2.8e-17, and no order finds it.
   - All of these are paper ties. Finding them would make the cuts of finding 1, so losing them does no harm.

4. low · proof gap / wording (unreachable from `greedyCover`)
   - What: `sumDownward` can be above the exact sum.
   - Instance: sumDownward(−(2^1022 + 3·2^970), MAX) returns 3·2^1022 − 4·2^970. The exact sum is 3·2^1022 − 5·2^970 (Lean `r91_above`, exit 0).
   - Cause: inside `Tableau.sumUpward`, s − x overflows to −∞ in the two-sum. The remainder is then NaN and the sum to nearest is returned.
   - Count: of 190,623 finite pairs run in Swift, 5 finite results were above the exact sum, all with opposite signs near overflow. A further 2,401 results were +∞, every one with an exact sum above MAX; +∞ is also above the exact sum.
   - Proof gap: UpwardRounding.lean's hypothesis (R), "the TwoSum remainder, always exact", is false there.
   - `greedyCover` adds only weights ≥ 0. There the spurious overflow cannot occur, and +∞ arises only when every finite capacity is exceeded, so every cover stays true.
   - Another step: `Tableau.sumUpward` is used with mixed signs for the capacity in `knapsackRow` (CUT-08.3, 08.4) and in Gomory. It can be half an ulp low there near 1e308.

5. low · the code — the author's F
   - What: the key of a complemented item is 1 − (1 − x) to nearest. This can turn a strict order on paper into a tie decided by column.
   - Instance: a complemented item on column 0 with x = 1e-20 has key 0 (paper: 1e-20/w), and a plain item on column 1 at x̂ = 1 has key 0, so column 0 is taken first.
   - For x̂ in [0.5, 1] with equal weights this can only create ties, never strict inversions: both keys lie on the 2^-53 grid. With different weights a strict inversion is possible (reasoned).
   - It affects the order only. Taking x/weight as the key would be exact.

QUESTIONS
1. Every answer a cover: my own generator (work/gen.py: integer, tenths, thirds, ulp-edge, huge, subnormal, random and hundredths weights; capacities 0, at the edge of the total and of subsets, ±ulps, decimal; 35% complemented; columns held twice; points in, on and a little outside [0, 1]). 30,000 rows run through the Swift function; 54 with an infinite weight or capacity skipped. Results: 23,065 lists, 0 not a cover, 0 duplicate or out-of-range positions; 6,881 `nil`, 1,095 of them with exact weights above the capacity. My Python emulation matched Swift on all 30,000.
2. `sumDownward`: 200,000 pairs (either sign, ±0, subnormal, near MAX, ±∞) run in Swift and checked in fractions. 5 finite results above the exact sum and 2,401 +∞ results (finding 4); 71 NaN results, from ±∞ operands. Every other finite result is the largest double not above the exact sum. A zero of either sign compares equal, so it does no harm.
3. The rule of the row:
   - The order, the tie by column then position, the stop with `>` on the downward sum, and `nil` when the items run out are as written.
   - An infinite key (subnormal weight) gives a total order. A NaN key gives `nil`; with an infinite weight, ∞/∞ refuses a row that has a cover, hand-built rows only.
   - A key of −0 ties with +0 and is decided by column.
   - A point shorter than the columns traps, as the documented precondition says.
   - The list comes back in the order taken, as the author chose (choice 1).
   - The key's own rounding: finding 5.
4. Covers lost: finding 3.

Tests and mutants
- Ran in pkgr91 (M1 and M2 on the lane filter `CutTests`; M3 to M5 on the step's 9 tests):
  - M1, `sumDownward` to nearest: killed by theDownwardSum…, aSumToNearest….
  - M2, `sumDownward` upward: killed by aSumToNearest…, aSumUpward…, theDownwardSum….
  - M3, one more `nextDown`: killed (4 tests).
  - M4: survives. M5: survives.
- Emulated in Python against all expectations of the 9 tests; the Swift runs were stopped at the time limit:
  - M6, keys descending: killed.
  - M7, tie by the higher column: killed.
  - M8, tie by the higher position: killed (the column-twice line).
  - M9, `>=`: killed.
  - M10, no NaN guard: killed.
  - M11, no complement: killed.
  - M12, list sorted: killed.
  - M13, last item never taken: killed.
  - M14, −x̂/w: killed (V4 lines).
  - M15, `isFinite` guard: killed (subnormal test).
  - M16, operands commuted in `sumDownward`: survives. It is equivalent except at a spurious overflow; low.
  - M17, stop against `capacity.nextDown`: killed by reasoning (the 3 + 4 against 7 line).
  - M18, ties ignore the column: killed.
- "Done when": theGreedyCoverExceedsTheCapacity states the row's example ([0, 1, 2]). The amendment's downward decision is tested by the two V4 tests. Its "any order gives a cover where one exists" is not met, and the tests pin the opposite (finding 3).

Docs and proof
- `greedyCover`: citing V6 for "where the test can be passed at all" is false (finding 3).
- `sumDownward`: "never above the exact sum, for operands of either sign" is false near overflow, and the proof's hypothesis (R) does not hold there (finding 4).
- The rest of the two doc comments is true of the code.

NOT CHECKED
- Steps 2 to 5 do not exist in this copy, so the end-to-end cut of finding 1 is reasoned, not run.
- M6 to M18 were not run in Swift.
- I did not check whether the branch-and-bound's own incumbent test uses the same tolerance as `IntegerEnumeration`.
- I did not recompile the group's Lean files; I compiled only my own work/R91.lean.

Files, all in /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.1/work/:
- gen.py, pairs.py (generators); check.py, emu.py (checkers); ordinary.py (the decimal-row search)
- mutate.py; mutants.log and mutants2.log (the Swift mutant runs)
- R91.lean (the two Lean checks)

The scratch suite is /private/tmp/claude-501/s/496794050816/scratchpad/pkgr91/Tests/ZTronLPBranchAndBoundTests/ReviewScratch91Tests.swift. The source in pkgr91 is restored to the step's state.
