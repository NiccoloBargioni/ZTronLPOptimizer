# CUT-07.3 to CUT-07.5: the author's report (Sonnet 5.5 · high; 108,077 tokens, 21 tool calls, 11.1 minutes)

All three tests are written, shown red against a temporary source change, and green on the real source. No claim failed. They pass in a debug build with 40 instances. With 200 instances (temporary edit, restored) 07.3 and 07.4 also pass; 07.5 uses 50 in both builds.

**Where things are.** The tests are in `Tests/ZTronLPBranchAndBoundTests/CutTests+Separation.swift` in the scratch copy, inside `extension CutTests`, after the existing tests. The kits are `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-07.3/`, `.../CUT-07.4/` and `.../CUT-07.5/`. Each holds `files/Tests/ZTronLPBranchAndBoundTests/CutTests+Separation.swift` (cumulative), `red.log`, `stub.diff` and `green.log`. The last kit also has `findings.log`, `build.log`, `lint.log` and an extra `measure200.log`.

**Shared setup** (private helpers in the same extension):
- **Instances:** `randomMILP(rows:columns:seed:upper:)` with `integerFraction: 1`, solved by `Simplex(.dual, presolve: false)`. I `#require` that the status is optimal, that every column is integer, and that `IntegerEnumeration.feasiblePoints(of:)` returns a list.
- **Sizes, by index k:** rows = 2 + k%4 (2 to 5) and columns = 4 + k%9 (4 to 12). `upper` is 3 for up to 6 columns, 2 for 7 to 9, and 1 for 10 to 12. The boxes then hold at most 4096, 19683 and 4096 points, far under the 200 000 limit. The seed is 7000 + k. The sizes are explained in a comment.
- **Count:** 200 instances, 40 in a debug build (`#if DEBUG`).
- **Separation call:** `GomoryCuts.gomoryCuts(lp:basis:x:limit: n+m, minEfficacy: 0)` with the problem's own bounds. The LP optimum and basis come from the simplex result.
- **Measured totals:** printed as `MEASURED …` lines. The claims asserted as `#expect`s are instance count, and cuts > 0 and points > 0, so a test cannot pass vacuously.

**CUT-07.3, `gomoryCutsAreValidByEnumeration`.**
- **What it does:** every cut of every round is checked at every feasible integer point, and each cut gets its own `#expect(worst <= 1e-7)` with columns, coefficients, `lower` and the worst point in the message.
- **Measured at 40 (debug):** 40 instances, 40 with a fractional optimum, 128 cuts, 0 refusals, 39 160 point checks.
- **Measured at 200:** 199 with a fractional optimum and 199 with a cut, 622 cuts, 0 refusals, 231 682 point checks.
- **Red:** `weakenedCut` returning `atLeast: lower + 1e-3` failed it with 80 issues, all `worst <= 1e-7`.
- **Time:** about 2.6 s in the parallel run, 1.3 s alone. The 200-instance run took 13.3 s.

**CUT-07.4, `aFractionalOptimumIsCutOff`.**
- **What it does:** whenever the optimum is fractional, at least one returned cut has `violation(at: x) > 0`. "Fractional" is my choice: more than 1e-6 from an integer on any column. Each failing instance would be reported with its fractional columns, cut violations and refusals. The test also requires that at least one instance is fractional.
- **Measured at 40:** 40 fractional, 40 cut off, 0 not cut off, 128 cuts, 0 refusals.
- **Measured at 200:** 199 fractional, 199 cut off, 0 not cut off, 622 cuts, 0 refusals.
- **Red:** turning every success into a `.cleaned` refusal failed it with 40 issues (`cuts 0`, 128 `.cleaned` refusals).
- **Time:** about 2.6 s in the parallel run, 2.1 s for the pair of tests. The 200-instance run took 13.0 s.

**CUT-07.5, `theGomorySeparatorIsDeterministic`.**
- **What it does:** it calls the separator twice on each of the first 50 instances. It compares cut count, refusals, columns, coefficients and `lower` bit for bit, and also the file's existing `separationSame`, which adds `efficacy` and `family`.
- **Measured:** 50 instances, 50 with a cut, 160 cuts. Cuts > 0 is asserted.
- **Red:** adding a static counter to `lower` failed it with 210 issues.
- **Time:** about 3.1 to 4.4 s.

**Final checks.**
- `swift build --build-tests -Xswiftc -warnings-as-errors` completes; `build.log` is in the last kit.
- The `CutTests` filter gives 192 tests, all passing, in 18.8 s. That is 189 plus my three.
- The three new tests together take 4.4 s in the filtered run.
- `CutReviewFindingTests --no-parallel` is unchanged: 54 tests, all failing on purpose, 79 issues.
- `lint.sh` shows only its two known `UnscaledResolveTests.swift` lines (1632 and 1633).
- The temporary changes in `GomoryCuts.swift` and `GomorySeparation.swift` are restored; `diff` against my copies in `scratchpad/orig/` shows no difference. The temporary 200-count edit in the test file is restored too.

**Findings the brief does not cover.**
- **No refusals, no misses:** in these instances the separator never refused a row and never failed to cut off a fractional optimum. The refusal paths are not exercised by these tests. They are covered only by the earlier, constructed tests.
- **Fractional optimum on 199 of 200:** nearly every instance has one, so the instances are not diverse in that respect. The one integral instance has no candidates.
- **Fraction filter not exercised:** no instance had a fractional part outside the separator's 0.01 to 0.99 candidate range, so that interaction with 07.4 was never tested. I did not look for such instances.
- **Not run:** a release build (`-c release`). The 200-instance figures come from a debug build with the count raised temporarily.

**Not done:** nothing in the brief is left undone. Total work took well under the 30-minute limit.
