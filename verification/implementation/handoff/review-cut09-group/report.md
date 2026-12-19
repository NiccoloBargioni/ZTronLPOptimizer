# The closing review of group CUT-09 (2026-12-17; Fable 5.2 · xhigh; 270,993 tokens, 43 tool calls, 29.7 minutes). The reviewer's report, as received; its paths into the scratch folder are gone with the session (MarginMax.lean is beside this file)

REVIEW OF GROUP CUT-09 (cover cuts, whole group). About 30 minutes, 12:23 to 12:52.

**Verdict**
On finite arithmetic I found no invalid cut: 2.0 million cuts, 3.8 million point checks, 0 violations. The repair follows its proof. Two corner cases give a cut that a point accepted by `IncumbentRule.admits` violates. One is an activity that overflows, and the fault there is in `IncumbentRule`, not in the cuts. The other is a feasibility tolerance just under 1. On strength, the extension can still lose a cut through the efficacy test, and the margin is up to twice what the oracle's rule needs. Five mutants that change behaviour survive, and one of them yields invalid cuts.

**FINDINGS**

**1. Critical by the rubric's letter; no real run reaches it · the code (`IncumbentRule.admits`) and a hypothesis not named.**
- **What:** when Σ|a_j·x_j| overflows, the slack is +∞, so `admits` accepts the row whatever its bound. D1 and D2, and N1 where the right-hand side overflows, are then false. The doc of `admittedKnapsackRow` does not name this condition.
- **Instance, ordinary coefficients:** `5x + 5y + 2w ≤ 8`, x and y binary, w ≥ 0 with no upper bound, f = 1e-7. `admits([1, 1, 1e308])` is true, and `coverCuts` at (1, 1, 0) gives x + y ≤ 1, violated by 1. At w = 5e307 the point is refused.
- **Also:** `1e308x + 1e308y ≤ 5` at (1, 1).
- **The oracle is safe:** it has `guard magnitude[i].isFinite`.
- **Test (ran, red):** `!IncumbentRule.admits([1, 1, 1e308], on: lp, feasibility: 1e-7)`.
- **Where to repair:** the same guard in `IncumbentRule`, not in the cuts.

**2. Critical by the letter, low in practice · the code (the guard in `Margin.init`).**
- **What:** the guard `columnTolerance(of: 1) < 1` is meant to exclude a binary at 2. At f = 0.9999999999977794 the tolerance is 1 − 2⁻⁵³. The search computes fl(1 + t) = 2 (tie to even) and admits 2.
- **Instance:** `3x + 4y ≤ 5.5`, binaries, that f. `admits([2, 0])` is true, K = 6.5000000065, and the cut x + y ≤ 1 is violated by 1. One double lower in f, the point is refused.
- **Test (ran, red):** at that f, either `admits([2, 0])` is false or `admittedKnapsackRow` is nil.
- **Suggested guard, not run:** `sumUpward(1, tolerance) < 2`.

**3. Medium (high by the letter, "a cut lost on ordinary data") · the code and §6.6(e).**
- **What:** the fallback to the cover alone looks at the count of terms only. The extension also lowers the efficacy by √(terms), so `clean` can reject the extended cut where it would keep the cover's own.
- **Instance:** 100 binaries, `6x0 + 5x1 + 7·(98 others) ≤ 10`, x = (0.5, 0.50005, 0, …), default minEfficacy 1e-5. The round returns nothing. On the same row with 100 more unit-weight binaries, the cover alone has efficacy 3.5e-5 and `clean` keeps it.
- **Reach:** at the default it needs a violation below 1e-5·√(terms). On 2,764 violated cuts at LP optima nothing was lost at minEfficacy 1e-5. At 0.05, 5 of 219 rejections would have been kept as the cover alone; at 0.1, 36 of 503.
- **Test (ran, red):** that instance expects 1 cut.

**4. Medium (high by the letter) · cost: the margin counts the oracle's tolerance twice.**
- **What:** `max3_le` replaces f₀·max(1, mag, |b|) by the sum f₀·max(1, |b|) + f₀·mag. For a cover near the side that is about 2·f₀·b.
- **Instance:** `600000001x + 200000000y ≤ 800000000`. (1, 1) exceeds the side by 1, and both rules refuse it. K is about 800000001.6, so there is no cover.
- **Test (ran, red):** at x = (1, 0.99) expect 1 cut.
- **Sharper margin:** K = the largest of three capacities, each with its own (ρ, α):
  - (γ, f₀′·max(1, |b|) + 3η)
  - (γ + f₀′(1 + γ), 3η)
  - (γ + r′(1 + γ), f·unit + 3η)
- **Proof status:** the oracle's split (`S1_oracle_split`) and the row for two pairs (`S2_row_holds`) compile on top of `KnapsackTolerance.lean` (exit 0, standard axioms): `/private/tmp/claude-501/s/759367450788/scratchpad/review/CUT-09-group/work/MarginMax.lean`. The three-way case is the same argument, not compiled.

**5. Medium · test gap: α's unit taken over the binaries only survives (296 of 296 pass), and its cuts are invalid.** My generator finds 6 violations with it in 15,000 instances.
- **Test (green on the code, red on the mutant):** `1e-4x + 1e-4y + w ≤ 2e-4 − 1.5e-7`, w continuous in [0, 1], f = 1e-7. `admits([1, 1, −1e-7])` is true, and `coverCuts` at (1, 1, 0) is empty.

**6. Medium · test gap: `unit = 1` always survives.** It loses covers of rows with small coefficients.
- **Test (green, red on the mutant):** `3e-8x + 4e-8y + 5e-8z ≤ 8e-8` at (1, 1, 0.2), f = 1e-7. Expect one cut, columns [1, 2], lower −1.

**7. Low · test gaps: three changes of the last bit survive.** Each test below is green on the code and red on its mutant.
- `quotientUpward` to nearest: expect `quotientUpward(1, 3) == 0x1.5555555555556p-2`.
- 1 − ρ′ to nearest: expect `Margin(feasibility: 1e-7, entries: 1)!.oneMinusRho == 0x1.fffffff768f9ep-1`.
- α added to nearest: expect K of `3x + 4y + 5z ≤ 8` at f = 1e-7 to be `0x1.00000039fb688p+3`.

**8. Low · wording.**
- `admittedKnapsackRow`: "The margin is the tolerance of the two rules as they compute it, and nothing more" is false (finding 4).
- The `nil` sentence on a binary at −1 or 2 is false at the f of finding 2.
- `coverCuts` provides for "a matrix that holds an entry of the row twice", while `knapsackRow` assumes there is none. Under that assumption the `termCount` clause of the fallback never decides.

**9. Low · strength.** On 659 of 8,928 sides whose cut the point satisfies, growing the cover by (1 − x̂) alone, without dividing by the weight, gives a violated cut. The key is the one §6.6 asks for, so this is a note, not a breach.

**ANSWERS**

**1. Validity.**
- My generator, release build, ran 100,000 instances: 76,536 pure integer, 23,464 with continuous columns, 29,899 with node bounds, 19,954 also at an LP optimum.
- It covers ten weight classes (whole, tenths, thousandths, thirds, 2⁻⁶⁰ to 2⁴⁰, units in the last place) and tolerances 1e-7, 1e-9, 0 and 1e-4. Sides are found by bisection on doubles at the exact edge of either rule, or a few doubles from it.
- Cuts: 2,014,298 straight from the steps and 317,672 from `coverCuts`.
- Points: 1,264,109 the search admits and 1,040,434 from the oracle. 3,782,973 checks, 0 violations.
- For continuous columns I enumerated the integers and put each continuous column at the last value the search's column test admits, then kept the points `admits` accepts.
- Power of the generator: the row without margin fails on 53,512 of the instances. Leaving out the (1 + ρ′) of a complement gives 538 violations in 15,000. Dropping the `roundoff` part of the column tolerance gave 0, so it does not see that one.

**2. Repair against proof.**
- Every operation is covered by T1 to T10, and the hypotheses hold except in findings 1 and 2.
- I reasoned D1, D2 and N1 to N5 from the code of both rules. They are true while nothing overflows, subnormals included.
- Known finding 4 of review 09.1 (`sumUpward` half a unit low next to the largest double) cannot make K too small: each term carries a margin of about 1e-9 of its own size.
- Ran without trouble: one entry, side 0, subnormal weights. Ranged and equality rows and lower sides are in the generator.

**3. Cost.** 4,000 rows of 10 binaries per class and kind of side.
- Random sides: 0 lost in every class. Whole numbers to 1e6 and 1 to 3 decimals: 0 lost even on tight sides.

| Tight side | Covers | Lost | Valid for the search | Valid for both rules | Lost with finding 4's margin | Lost with the search's rule alone |
|---|---|---|---|---|---|---|
| to 1e8, one unit under a subset sum | 3,740 | 54 | 54 | 54 | 0 | 0 |
| to 1e9, one unit under | 3,761 | 3,067 | 3,067 | 163 | 3,033 | 0 |
| mixed 1 to 1e9, one unit under | 2,291 | 494 | 494 | 396 | 215 | 0 |
| mixed, on a subset sum | 610 | 6 | 6 | 5 | 4 | 0 |

- Neither alternative certified an invalid cover.
- The factor 2 on r in r′ is looser than needed, but costs nothing while f₀′ is larger.
- Almost all of the loss is the oracle's tolerance, the open choice already written in §6.6(d).

**4. Term limit.**
- The count is right, and an extension is never kept where `clean` then rejects the cut for its terms. A cut is still lost to efficacy (finding 3).
- 3,200 wide rows (150 to 1,000 binaries, small sides): the extension passed the limit on 27. A shortened one fits on all 27; the violation at x grows on 5, the efficacy on 3. Little to gain.
- With larger sides, 149 of 1,200 covers alone pass the limit and give no cut, as §6.7 asks.

**5. Steps together.** 3,975 LP optima, whole and two-decimal data.

| Stage | Sides |
|---|---|
| All | 27,944 |
| No bound | 11,621 |
| No row (weights fit, or capacity below 0) | 3,604 |
| Row, then cover, then cut | 12,719 each |
| Cut not violated | 8,928 |
| Kept | 3,791 |

- Lost to the margin, to `greedyCover`, to `coverCut` or to `clean`: 0 each. On a further run with thirds, 4 sides were lost to the margin.

**6. Tests.** 40 mutants, 27 of them in the repair; 33 killed, 7 survive.
- Change behaviour: the five of findings 5 to 7.
- Equivalent: the fallback without `termCount` (see 8), and `clean` without the node's bounds (coefficients are ±1).
- Killed in the repair:
  - Constants and ρ: f₀′ = f₀; γ = 0; 3η = 0; ρ from r alone; r once.
  - Capacity: complement without (1 + ρ′); ρ′|a||β| left out; α without |b|; α without f·unit; largest = last entry; no division by 1 − ρ′.
  - Column tolerance: upper bound not moved; lower bound not moved; without the oracle; without `roundoff`; without f.
  - Limits: no guard on binaries; `termCount` counting cancelled columns; limit = 100; limit = n; no fallback.
- Killed elsewhere:
  - Grow and drop: `≥` in either; key without the weight; drop order reversed; kept sum to nearest.
  - Extension and cut: strictly heavier; cover not certified; complements counted over the cover only.
  - Round: node bounds ignored; exact row used; lower side first; row total to nearest.
- `coverCutsAreValidByEnumeration` states what its row asks, cannot pass empty (five floors), and reaches the repaired defect: it fails when `knapsackRow` replaces `admittedKnapsackRow`. That was the only repair change it caught. It checks the oracle's points only, not the search's, and has binaries only.

**7. Docs and proof.** See finding 8. Beyond it and the open findings I found no false sentence in §6.6 or in the rows I read; the figures 5e8, 2e11 and 4e-12 agree with my reckoning.

**INCIDENTS IN MY RUN**
- A redirect of mine wrote a file onto itself (`sharp.lean` and `Sharp.lean` are one file on this disk). It grew to about 125 GB in `work/` over 7.5 minutes. I stopped it and deleted the file; 167 GB were free afterwards.
- One mutant worker read its source while my probe copy was mutated, which spoiled two results. I reran both from a source compared byte for byte; the results above are the reruns.
- The first 11 mutants ran without the proof files, so 5 tests that read files failed there in any case. I counted as killed only those with further failures.
- The source in `pkgr9g` is unchanged and nothing of mine is running. I deleted the mutant copies; the probe stays in `work/probe`.

**NOT CHECKED**
- The release counts of `coverCutsAreValidByEnumeration`, and the open-findings suite.
- Recompiling the other four Lean files.
- Matrices that hold an entry twice.
- Real models (MIPLIB).
- The rows' figures on authors, tokens and times.
- The long rows of `spec.md` past about 2,600 characters, which I read cut off.
