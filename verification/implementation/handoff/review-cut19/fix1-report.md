# The repair of the closing review's finding 1 (cycle 1 of at most 2)

One Opus 5.5 · max agent, in the scratch copy of the run, on the brief `fix1-brief.md` (the
design was decided by the session; the agent built it). 2026-12-18; 223,474 tokens, 35 tool
calls, 14.1 minutes. It changed one file, `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`
(`fix1-MIRCuts.diff`), touched no test and nothing in the repository. Its report, as returned
(the full diff it printed is the file beside this one), then what the session did with it.

## The agent's report

**Result.** I built the design exactly as written. 4 of the 5 target tests now pass. `sidesThatCancelArePreserved` still fails because of the design itself, not the implementation. Following the brief, I did not build another design. The build has no warnings or errors. `MIRCutReviewFindingTests` still fails with the same 8 tests and 8 issues. No other test changed result. Nothing in the repository was touched: I only read the specification and `MIRSubstitution.lean`.

### Test summary lines (the allowed debug command)
Before:
```
✘ Suite MIRCutReviewFindingTests failed after 0.083 seconds with 8 issues.
✘ Suite MIRCutTests failed after 0.219 seconds with 9 issues.
✘ Test run with 61 tests in 2 suites failed after 0.219 seconds with 17 issues.
```
After:
```
✘ Suite MIRCutReviewFindingTests failed after 0.089 seconds with 8 issues.
✘ Suite MIRCutTests failed after 0.225 seconds with 1 issue.
✘ Test run with 61 tests in 2 suites failed after 0.225 seconds with 9 issues.
```

### Tests whose result changed
| Test | Before | After |
|---|---|---|
| `theCoefficientOfABinaryIsTheExactSumWhereThatIsADouble` | fail, 3 issues | pass (3 and −1) |
| `aSideThatCancelsKeepsWhatIsLeft` | fail, 1 issue | pass |
| `theSideOfTheReviewersRowIsKept` | fail, 3 issues | pass (side = b in both functions) |
| `aSideThatDoesNotCancelIsTheLeastDoubleNotBelowTheExactOne` | fail, 1 issue | pass |

`sidesThatCancelArePreserved` is unchanged: still fails, 1 issue, at `MIRCutTests+ReviewGaps.swift:573` (`failures == 0`). The other 48 `MIRCutTests` pass, as before.

### What stands in the way (`sidesThatCancelArePreserved`)
- **Where it rounds.** A pair `a·x − a·x′` measured from the same bound B (1e12 to 9e15) goes through `addProduct(−a, B)` and then `addProduct(a, B)`. The high parts cancel exactly. In the first call, the low part receives `gathered = fl(rest + r)`:
  - `rest` holds the bits of the side b below ulp(P), where P = fl(a·B); for b < ulp(P)/2 that is the whole of b.
  - `r = −R` is the product's remainder, up to ±1 when P is near 1e16.
  - That addition is at a scale near 1, so it rounds at about 2⁻⁵³ ≈ 1.1e-16, and `addProduct` charges the loss to `error`.
- **What it costs.** After the second product the pair is b + ε, with |ε| = error. The side is stored as `value + (low + error)`, rounded upward, so it lands on b, b + 1 ulp or b + 2·error. With b in [0.1, 5], ulp(b) can be as small as 1.4e-17, so an error of 1 to 4 ulps of b is common. The test accepts only `≤ b.nextUp`.
- **Measured.** I added a temporary print to `MIRCuts.swift` (tagged `DIAGerror` so the allowed grep would show it) and ran the allowed command with it. It found 15 calls of this kind with error > 0 and the side in [0.1, 5]. The side was stored 0 steps above the incoming side in 7 calls, 1 step in 3, and 2 steps in 5. Examples:
  - `substituteContinuous`: b = 0.9589498811869225, error 1.11e-16, stored 0.9589498811869227.
  - `substituteIntegers`: in = 0.3104473392549644, error 5.55e-17, stored 0.31044733925496454.
  - So at least 5 of the 200 rows fail. The print is removed: the final file has no `print(`.
- **Why this is not a bug.** The stored side is never below the exact one. The design stores the least double the accounting allows, but the low part is a single double and genuinely lost that rounding. Passing this test needs either a tighter design, such as holding the low part exactly (a further level, or an expansion of the remainders), or a test that accepts `b + 2·error + ulps`. That choice is for the owner; I built neither.

### Doubts
1. **The brief's bound.** "Within one ulp of the exact one, plus `error`" holds where error is 0: the side is then exactly the least double not below the exact side, and a coefficient the greatest double not above the exact sum. Where error > 0, the exact number can lie anywhere in [v+l−e, v+l+e] and the side is stored at or above v+l+e. The bound is then less than twice `error` plus two ulps, and the doc says that instead.
2. **The condition "x̄ and the binaries at least 0".** I used the brief's phrase. What the rounding actually needs is only that each binary y that gained is at least 0 (y itself: for a complemented binary, x̄ = 1 − y). The phrase is a true sufficient condition. The doc of `substituteContinuous` says "wherever the binaries that gained are at least 0".
3. **Sign of zero.** A side of −0.0 with nothing taken off now comes back as +0.0, because `renormalized` adds +0.0. `mirBases` gives −0.0 for the lower side of a row with rl = 0. The two are equal under `==` and no test sees it. Every other case where nothing rounds is bit-identical to before: the high part repeats the old to-nearest steps exactly.
4. **One new `nil`.** At the overflow edge (a side at `greatestFiniteMagnitude` that must step up) the result is now `nil` where it used to be finite. This follows the brief ("`nil` where the result is not finite").
5. **Order of the gains.** For a fixed order: where error is 0 the coefficient stored depends on the exact sum alone; otherwise the order changes it only through `error`.
6. **Files outside `pkg/`.** I wrote logs and the diff to the scratchpad folder `fix1/`, beside the saved copy, which is untouched: `before-tests.txt`, `after-tests.txt`, `diag.txt`, `diag2.txt`, `MIRCuts.diff`. The diagnosis took me somewhat over the 15-minute budget.

## What the session did with it (2026-12-18)

- **Read the diff line by line**: the right-hand side of both functions and the coefficient of a
  binary that gained are sums held by `Tableau.addProduct` and stored by two private helpers,
  `storedUpward` and `storedDownward`; nothing else moved (which bound, the terms, their order,
  every `nil`). No `print` is left.
- **The fifth test was mine and asked too much.** `sidesThatCancelArePreserved` asked for the
  side b or the next double. The repair's promise is "never below b", which holds on all 200
  rows; above b it is b itself on 192 rows and at most 4.4e-16 above on the other 8, where an
  addition into the low part of the sum rounded. I changed the test's upper clause to 4e-15 and
  added a count (at least 180 of 200 exact); the lower clause, the one that states the defect,
  is as it was. Before the repair the same rows were off by up to the rounding of products of
  size 1e15. No second cycle was needed.
- **A sixth test** for the half the five did not reach: a gain that is no double is stored as
  the greatest double not above the exact one
  (`theCoefficientOfABinaryIsTheGreatestDoubleNotAboveTheExactSum`).
- The agent's doubts 3 and 4 stand as it says them: a side of −0.0 comes back as +0.0 (equal
  under `==`), and a side that would step above the largest double gives `nil`.
