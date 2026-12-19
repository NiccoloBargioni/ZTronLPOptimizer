# Review of CUT-05.9 (`GomoryCuts.Bounds`, `bounds(of:lower:upper:)`)

Opus 5.5 · high, as the row names; read-only, on frozen copies of `refs/steps/CUT-05.9` against
the step's start snapshot, with `RowActivity.swift`; 125,228 tokens, 14 tool calls, 5.4 minutes.
Saved by the orchestrating session on 2026-12-12 from the reviewer's final message (a sub-agent
cannot write its report file). The reviewer's harnesses (`fuzz.py`, `fuzz2.py`, `b/main.swift`)
are in `models/`.

**Verdict.** No defect: no case gives a logical bound tighter than the truth. One real test gap
(finding 1) and one procedural note (finding 2).

## Findings

**1. medium · test gap: no test passes `lower` without `upper`, or `upper` without `lower`.**
- Every call in the two tests passes both or neither.
- Surviving mutant: `let (l, u) = (lower == nil || upper == nil) ? (lp.xl, lp.xu) : (lower!, upper!)`, a natural "both or neither" rewrite: it silently ignores a pair given on one side. All 73 tests still pass, because no call reaches the mixed case. This mutant only weakens the result, provided the problem's own bounds hold globally.
- The reverse mutant, `upper ?? (lower != nil ? lp.xl : lp.xu)`, is contrived but also survives. It would hand out an upper bound that is tighter than the truth, which is invalid.
- A test that proves it: on `x + y ≤ 4` with `lp.xl = [0, 0]`, `lp.xu = [1, 1]`: `bounds(of: lp, lower: [-1, 0])` gives `lower == [-1, 0, -1]` and `upper == [1, 1, 2]`; `bounds(of: lp, upper: [1, 3])` gives `lower == [0, 0, 0]` and `upper == [1, 3, 4]`.

**2. low · procedural: the frozen test file is not the text that ran red.**
- `red-full.log` line 158 shows the failing expectation as `below.lower[2] == 0.7999999999999999`, with a different comment. The frozen `CutTests.swift` has `asMinimum` (lines 3590–3591), and every later line has moved by one.
- `green.log` cannot show which text it ran. The renamed expectation has not been shown red.
- What would prove it: rerun the stub (red) and the code (green) on the frozen file.

## Answers A–G

- **A. Checked, holds.** `RowActivity.swift` and `bounds(of:)` compiled verbatim with stub types and compared against exact `Fraction` minima and maxima in 66,000 random rows (mixed signs, magnitudes from 1e-20 to 1e15, huge and tiny terms alternating with up to 400 terms, products at ±1e15, subnormal factors and 2⁻⁹⁶⁸/2⁻⁹⁶⁹, infinite bounds): 0 violations, and no finite bound was ever missed. Probes: a NaN coefficient, ∞·0, `[-∞,-∞]`, `[+∞,+∞]`, 2¹⁰²³·2¹⁰²³ (overflow counted), `0x1p-1074`² (outward), a crossed pair, rl/ru NaN, rl = +∞ with ru = −∞: each comes out outward or vacuous. The arithmetic was read as well: every step in `add` is an exact two-sum, the allowance is rounded up, `nextDown`/`nextUp` stay safe at powers of two, a product below 2⁻⁹⁶⁸ adds one 2⁻¹⁰⁷⁴, an explicit zero coefficient is skipped. No inherited defect.
- **B. Holds.** The structural pairs come back bit for bit, a signalling NaN payload, −NaN and −0.0 included, in all four given/default combinations. The precondition is checked. The caller's array is not mutated.
- **C. Sound for CUT-05.10 and CUT-05.11.** A NaN side as no side is the weaker reading. A crossed pair implies no point exists, and CUT-05.11 refuses it. A logical's pair is never NaN and never finite where the truth is unbounded. Caveat for CUT-07.2, not a defect: the `nil` defaults are "the problem's own" bounds only if the `lp` passed in is the root problem; a node problem built with `applying(_:)` would silently give node bounds. The doc's "Assumes" sentence covers this.
- **D.** Every "Done when" claim is asserted as the row words it; none weakly or vacuously.
- **E.** Only finding 1 survives. Killed: `maxActivityAbove` → `maxActivity` and `minActivityBelow` → `minActivity`; the two activity bounds swapped, max/min swapped, one side ignored; rows in the wrong order, the wrong count; the activity taken over `lp.xl`/`lp.xu`; the NaN rule dropped; any always-one-ulp-further rounding.
- **F.** No false sentence. Minor incompleteness: the "counted" list leaves out a coefficient that is ±∞ or NaN, and "above 1e15" refers to the rounded product. Both harmless.
- **G.** O(nnz + n + m); no allocation per row; nothing quadratic.

## Not checked (the reviewer's list)

`swift build` and `swift test` were not run; `RowActivity.update` and the `withoutEntry` paths with a nonzero coefficient (the step does not use them); the scaling semantics of `CompiledLP`; points that are feasible only within a tolerance (a property of every LP-based cut, not of this step).

## What the session did with the findings (2026-12-12)

- 1: closed by `boundsGivenOnOneSideAreUsedWithTheProblemsOwnOnTheOther` (`CutTests+ReviewGaps.swift`), the only test that fails on each of the two mutants (`handoff/redgreen-cut05/cut05.9-review-mutants.tsv`).
- 2: the stub was run again on the test file as applied; the run is `handoff/redgreen-cut05/cut05.9-red-frozen.log`, and the green run of the applied file is `cut05.9-checkout-green.log` (the session's, in the checkout).
