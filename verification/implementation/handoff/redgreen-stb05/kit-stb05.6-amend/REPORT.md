*The author's correction to STB-05.6, saved by the orchestrating session from its message.*

---

This is not the STB-05.7 report. It is a correction to STB-05.6 that you need before its review goes further. I have your STB-05.7 instruction and start on it when you answer.

**What went wrong, and it is my mistake.** After your message about the STB-05.5 review I amended `kits/STB-05.6/` in place, at 04:32, while you were applying it. Your `tests` step took the first version of the tests; your `final` step took the amended `edit.py`. So "applied exactly as your kit had it" is true of neither version.

**What the checkout holds** (compared byte for byte at 04:32:37):
- The code and the tests are the first kit's, as in my STB-05.6 report.
- Two comments are in the amended wording: the doc of `runDualFromAnyStart` and the header of `SimplexEngine+Dual.swift`. Both now say what the code does in the two cases (a hook limit with iterations left; a spent cap), which is your point from review finding 3.
- Not in the checkout: the assertion you asked for, that a start ending at a spent cap returns the consistent state phase 1 left.

**What to apply:** `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-05.6-amend/`, a test-only kit on top of the checkout as it is.
- It replaces `aSpentCapDoesNotFallBack` by the amended test. The added lines assert that every row's activity equals its logical's value to 1e-9, and that d equals the reduced costs of a fresh factorization to 1e-9.
- `python3 -I edit.py /Users/admin/Documents/ZTronLPOptimizer check` says `check: ok` (run at 04:40, after another fix cycle changed other files).
- `stub` and `final` change nothing.

**Its rehearsal** (scratch copy synced 04:33:55):

| Run | Result |
|---|---|
| `swift test --filter DualPhaseOneTests`, STB-05.6's wiring taken out again | red: the amended test has 6 issues, among them a residual of 3,978,112 on the first family LP (the stale x_B of review finding 1) |
| the same on the source as the checkout has it | green, 29 of 29 |
| `swift test --filter ZTronLPSimplexTests` | 310 tests, 111 issues (89 known); no line differs from the baseline |
| `swift build --build-tests -Xswiftc -warnings-as-errors` | `Build complete!`, no warning |

The other three targets were not rerun: the amendment changes one test of the simplex target.

**The STB-05.5 test this step replaced, old and new assertion:**
- Old (`theIterationLimitKeepsTheBigBoxes`): `capped == .iterationLimit && first == 1 && total == 8 && counted == 1`.
- New (`aSpentCapDoesNotFallBack`): `capped == .iterationLimit && total == 8 && counted == 1`, and `installs == 0 && warnings.isEmpty`; with the amendment also `residual <= 1e-9 && drift <= 1e-9`.

**The other points of your message:**
- I did not make the repair of finding 1, and no anchor of mine is on `removeArtificialBounds`' body or on the fallback's cost restoration.
- A limit reached inside the ±1e6 boxes is left to the fix cycle, as you said.

**Do not re-apply `kits/STB-05.6/`.** As it stands it is the amended kit: replayed on the tree before the step it gives the checkout plus this amendment. Its `red.txt`, `green.txt` and `target.txt` are the first version's rehearsal; the code is the same in both versions.

From here on I put any change to a delivered kit into a new folder.
