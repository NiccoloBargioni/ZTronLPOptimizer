# Review of group LU-06 (singular bases of the sparse LU factorization), the whole group

Reviewer: `claude-opus-5-6` (the row names Opus 5.5 · high).
Tests: `tree/Tests/ZTronLPNumericsTests/ReviewLU06Tests.swift`: 12 tests, 2 red (the findings),
10 green. Output: `review.log`.

The sparse report is right: no high finding, and nothing in `unpivoted()` or in the throw needs a
repair. Finding 1 is in existing code (today's dense path with the engine's repair); finding 2 is
one sentence of the group's.

## Findings

**1. Medium. Today's repair loop can lose a whole basis that is one short of full rank.**
`Sources/ZTronLPSimplex/SimplexEngine.swift`, `repairBasis` (about line 601), the branch "take any
nonbasic logical instead", fed by `Dense.swift:204` (`deficientPivots`).
- How it happens: the dense report names healthy positions beside the deficient ones (H1). The
  logical of a row it names is then often basic already; the engine takes the first nonbasic
  logical, whatever its row; the basis is singular again; after four repairs the engine
  falls back to the all-logical basis.
- Ran it in the real engine (`loadBasis`, `refactorize`, `DenseLUBasis`; a temporary test, removed)
  on 1,500 singular bases with a condition number below 1e6 before the rank was lowered by k = 1 to 5:

  | | dense report (today) | sparse report, same `repairBasis` |
  |---|---|---|
  | exactly k columns put out | 596 | 1,500 |
  | more than k put out | 904 (up to 32 more) | 0 |
  | ends all-logical | 19 | 0 |

- Smallest case found: order 8, small whole numbers, one short; all 5 structural columns are lost
  where 1 had to go. Such a small case is rare (1 of 1,500 draws at order 8).
- Medium, not high: the loop ends, and no wrong answer follows. What is lost is the start.
- Smallest repair: LU-08's switch removes it wherever the sparse path is used. For the dense
  path: in `repairBasis`, leave out a pair whose logical is already basic, and let the next round
  report again. Not built, not measured.
- Test: `theRepairWithTheDenseReportPutsOutOneColumnOfABasisOneShort` (red: 0 of 5 structural
  columns left, 4 expected). It runs on my copy of the loop, as the engine is not reachable
  from the Numerics target.

**2. Medium by the brief's rule for a false sentence, small in effect.** `SparseLU.swift`, doc of
`init(basic:lp:…)`: "`DenseLUBasis` reports the same basis in its own order". It is not only the
order: on 1,004 of the 1,500 bases the dense report names more positions than the rank is short
(1,750 healthy positions in all). The author's own H1 is one such case.
- Smallest repair: "`DenseLUBasis` can also name positions that are not deficient, and pairs other
  rows".
- Test: `theDocOfTheThrowDoesNotCallTheDenseReportTheSameInAnotherOrder` (red while it stands).

## The seven points

### 1. The report is what the repair needs: sound

My families: orders 6 to 40, three kinds of values, 10 to 60 % logicals, five ways of being
singular (a column equal or proportional to another; a combination of two; zero columns; zero rows
among the structurals; a mix), k = 1 to 5.

| family | bases | bad list or pivoted index | count equal to k | rounds |
|---|---|---|---|---|
| condition below 1e6 before | 1,500 | 0 | 1,500 | one, always |
| rows and columns times 10^±2 | 600 | 0 | 596 | one, always |
| rows and columns times 10^±4 | 600 | 0 | 381 | one on 589, two on 11, never three |

- **(a)** holds on all 2,700.
- **(b)** Second rounds exist, only where the magnitudes are spread wide. The smallest case, by
  hand: 1e-12 · [[2, 1], [1, 2]] beside a copy of its first column. The −1 that repairs it is the new
  largest entry, the floor rises to 1e-11, and round two puts the two healthy columns out as well.
  Pinned. Every second round seen ended there. I have no proof that rounds always progress near the
  floor; in exact arithmetic one round is enough (S6), and the engine stops at four.
- **(c)** Decided. If row r is active at the end and its logical sits in q, then q holds one entry,
  −1 in row r. No step can change it, because no pivot row holds an entry in q. So q was a
  singleton in the seeded queue and was refused, and only the floor refuses a −1. Hence q is
  reported too, and `singularityTolerance · largest` is above 1. Tested: 0 such rows on the 2,700
  bases; on 200 bases with one column times 1e13, 197 have such rows, each with its logical's
  position reported too. G2 is therefore one of many cases, all by the floor. **The same happens at
  ordinary entries if a caller raises `singularityTolerance`** (public from LU-07.1).
- Not said by the authors: a reported POSITION can hold a logical at ordinary magnitudes (236 of
  1,500), when a structural column is parallel to it. Smallest case: (2, 0) beside the logical of
  row 0. The repair is right, but it puts a logical out, so "a round removes structural columns" is
  not true in general. Pinned.

### 2. The pairing by rank: any pairing is as good

- **By argument:** another pairing puts the same set of columns into the basis, in other positions.
  The two matrices differ by a permutation of columns, so rank and condition are the same. This holds
  while no reported row has its logical in the basis (point 1 (c)); otherwise the engine's
  fallback branch makes the pairing matter.
- **Ran:** 6,000 other pairings on the 1,500 bases and 2,400 on the ±2 family: all repair at once.
  On the ±4 family 44 of 2,400 need a second round, as many as four pairings of each of the 11
  two-round bases would give. No basis found where rank pairing and another differ.
- **Determinism:** the same basis twice gives the same report. With the stored entries of each
  column shuffled, the positions never changed (0 of 2,700); the rows changed on 73. That is F3
  of LU-04, not reported again; `CompiledLP` keeps columns sorted.

### 3. The changed LU-05.1 test: nothing weakened

Four of the five expectations are still an exact error, now with the lists. The fifth, the column
named twice, asks for one position (3 or 7) and one row, without saying which row; it was exact
equality with the empty error. It says more than before but leaves the row open:
`theRowReportedForAColumnNamedTwiceRepairs` closes that. The name `…ThrowsAnEmptySingularWhenShort`
is false; the doc comment right above it says so and why, and that is enough for me. Rename it when
the file is next edited.

### 4. The two tables: the same numbers

Recomputed with my own scaling, counting and loop:
- 1e+12: 40 / 40 singular, 3,240 / 3,238 positions, 1,689 / 1,690 lost of 1,690, 39 / 40 scaled
  column out, 33 / 40 fall back. 1e-12: 40 everywhere, no fall back. All four added rows: the same
  reports and the same ends.
- "The two paths never disagree on this family" is true as measured on the two rows I ran. The
  reason in the authors' report ("the same number") is loose: the largest pivot is 0.986 to 1.034 of the
  largest entry.
- **The copy of the engine's loop is faithful.** Read both, and ran the test's `engineRefactorize`
  against the real `refactorize` on 2,000 random bases with scripted reports: 0 differ (668 of
  them through the fall back). The two columns stand.

### 5. H1 and I1: both confirmed

- **H1**, ran: dense positions [9, 11], rows [12, 3]; sparse [9], [9]. The engine's
  repair puts the healthy column of position 11 out as well. That column is the logical of row 11
  (n = 28, column 39), **not a structural one: the author's "puts a healthy structural column out"
  is wrong for this case**; other bases do lose structural ones. One repair, and the basis factors. H1 alone is low, as
  graded; what it does together with `repairBasis` is finding 1, medium.
- **I1**, ran: diag(1e12, −1) is refused, positions [1], rows [1]; so are all 40 bases at 1e12 and
  at 1e-12. Grade as the author's (high by the owner's rule on healthy cases; rare).

### 6. No false alarm: sound

1,000 LP-like bases with logicals (9,558 of them), magnitudes 0.01 to 100, orders 10 to 50, condition
below 1e6 (median 1.6e5, by an inverse from `dgesv`): none thrown, by either path. 200 are kept as a
test, which also checks that they solve.

### 7. Mutants: no survivor of the whole suite, one held by a thread

See the table below.

## What LU-07 and LU-08 inherit

- `repairBasis` can take the sparse report as it is: ascending, equal lengths, never empty.
- The rows, and so the logicals that enter, differ from today's. Fewer columns are put out.
- **"Any nonbasic logical" is reached with the sparse report only when the floor is above 1.** There
  it does harm: G2 becomes singular by the repair, and all 200 bases with a column times 1e13 end
  all-logical (115 with the dense report). LU-08 should take the pairs whose position already holds
  the logical of a reported row out of both lists first. If nothing is left, more repairs cannot
  help: the floor is what refuses.
- A repair can raise the floor (the −1 becomes the largest entry of a basis of small entries).
- A reported position can hold a logical: the engine must accept a logical that leaves.
- Keep room for a second round. Four are allowed; I never saw three.
- LU-07.1: `singularityTolerance` becomes public. With 1e-3, any entry above 1e3 refuses a logical.
  Check the range there, with `pivotThreshold` (review of LU-05.1).
- `loadBasis` drops a column named twice, so in the engine the "repeated column" is two equal
  columns with different indices. My families use those.

## Mutants

A switch in one build of `SparseLU.swift`, then put back: `cmp` with `scratch/SparseLU.swift` and
`scratch/Constants.swift` is clean, and the final run is a rebuild of the restored source.
"In `unpivoted()`" was run against 12 tests (those of LU-06.1 to 06.4 without the scaling table, and
the LU-05.1 test); "in the throw alone" against the 9 of them that go through the initializer.

| Mutant | in `unpivoted()` | in the throw alone | my confirmations |
|---|---|---|---|
| rows for positions | killed | killed | killed |
| first position one too low | killed | killed | killed |
| last row one too high | killed | killed | killed |
| both lists descending | killed | killed | killed |
| rows reversed | killed | killed | killed |
| a pivoted row reported | killed | killed | killed |
| only the first pair | killed | killed | killed |
| rows rotated by one | killed | killed | killed |
| positions reversed | killed | killed | killed |
| the last pair missing when there are more than three | killed | **survives these 9; killed by the scaling table alone** | killed |
| the lists of before the last singleton phase | – | killed | killed |
| empty lists | – | killed | killed |

The one held by a thread: only `howOftenABasisWithOneScaledColumnIsCalledSingular` sees it, a pinned
record that is to be rewritten when a rule changes. No other test of the group throws more than
three positions. `fourPositionsAndFourRowsAreNamedInOrder` pins it directly.

## What I did not check

- No release build, no timing, no real model; every basis is generated. Orders above 40 only through
  the group's family (up to 160).
- The other rows of the scaling table (1e±6, 1e±9, 1e±15): only two factors and the added rows.
- Finding 1 in a whole solve: only `refactorize` on a loaded basis. How often a singular basis
  arrives in practice, and the repair I suggest: not measured.
- That rounds always progress near the floor: not proved. The arguments of points 1 (c) and 2 are on
  paper, not in Lean.
- Bases with a NaN or an infinity, and unusual arguments of the initializer: earlier reviews.
- The whole Numerics target was not run again with my file; HiGHS was not consulted.

I did not read or change the owner's checkout (the frozen tree's `.corpora` is a link into it; I did
not use it). In the frozen tree one test file is added; a temporary test in `ZTronLPSimplexTests` was
removed. No sub-agent, no `git` command, nothing downloaded.
