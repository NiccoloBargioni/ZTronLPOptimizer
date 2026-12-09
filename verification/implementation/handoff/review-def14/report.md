# DEF-14 closing review (read-only, frozen copy)

*Saved by the session from the reviewer's final message (one Opus 5.5 · medium agent; a
sub-agent cannot write its report file). The review read a frozen copy of `refs/steps/DEF-14.7`;
its scanner, mutants and probe script are in `reviewer-work/` beside this file. They name
scratchpad paths that no longer need to exist. Cost: 235,512 tokens, 54 tool calls, 9.8
minutes. The session reproduced A1, B1 and F1 on the checkout before recording the review.*

Everything below was run on the copies, using scratch trees under the review's `work/` folder
(`TMPDIR` was pointed there too). Swift was not built or run anywhere. Anything marked
"expected, not run" is reasoning only.

**Bottom line:**
- Holds:
  - The table is right on today's tree.
  - The C2 refactor changes nothing.
  - All 67 forwarded values are bit-identical.
  - The HANDBOOK's numbers match the records.
- Real defects:
  - **A1:** the `Tolerances` exclusion can swallow the rest of a file.
  - **F1:** the B&B scale is only partial, yet the record says `toleranceScaleApplied: true`.
  - **B1:** "the allowlist only shrinks" is not enforced.
- Test gap: all five new D14 selftest cases survive every mutant built.

---

## A. The D14 literal scan — holds on today's tree; does not hold in general

**On today's tree it is right.** An independent scanner (`reviewer-work/py/scan.py`) understands
nested comments, raw and multi-line strings, and recurses into interpolation. It finds the
allowlist's 48 pairs and 84 literals exactly, plus 9 more in `Strategy.swift` lines 10–29, all
inside `struct Tolerances`. Write mode on a copy of `Sources` reproduces
`tolerance-allowlist.txt` byte for byte. None of the hazards below occur in today's `Sources`.

**Caught correctly:** `1E-9`, `1.5e-9`, `1_0e-9`, `1_e-9`, `1e-0_9`, and a literal right after
`(`, `-`, `*`, `[`, `,` or `..<`.

**Not matched (correct):** identifiers like `x1e-9`, hex `0x1e-9` and `0x1p-968`, `///` doc
lines, one-line `/* */` comments, multi-line strings, strings with escaped quotes.

Defects, each shown on a scratch tree (`reviewer-work/t.sh`):

| # | Where | What | Smallest input | Severity |
|---|---|---|---|---|
| A1 | `lint.sh:114-117` | If the `Tolerances` line opens and closes its braces on one line, `opened` never becomes 1, so the exclusion never ends. It runs through every later line until the next multi-line braced block closes, and to end of file if there is none. | `extension Tolerances: CustomStringConvertible {}` then `func f() -> Double { 1e-9 }`, `let g = 2e-9`, `struct S {⏎ let h = 3e-9⏎}`, `let k = 4e-9`: only `4e-9` is reported | defect |
| A2 | `lint.sh:107` (`[^A-Za-z0-9_.]`) | A literal right after the closed-range operator `...` is missed. | `let r = 0.0...1e-9` → exit 0 (`..<1e-9` is caught) | defect (small) |
| A3 | `lint.sh:86` (string gsub) | Interpolated expressions are removed with the string, so a literal there is missed. | `let s = "\(1e-9)"` → exit 0 | defect (small) |
| A4 | `lint.sh:70-83` | Block comments are scanned before strings. A `/*` inside a string opens a comment that swallows lines until the next `*/`. Inherited from C2, and hits C2 the same way. | `let s = "/*"` then `let a = 1e-9` → exit 0 | defect (inherited) |
| A5 | `lint.sh:86` | Raw strings are read as escaped strings. False hit: `let s = #"a "1e-9" b"#` is rejected. Miss: `let p = #"\"#; let a = 1e-9; let q = "x"` → exit 0. | as given | defect (small) |
| A6 | `lint.sh:70-83` | Nested block comments end at the first `*/`. | `let a = 0 /* x /* y */ 1e-9 */` is rejected | false hit |
| A7 | `lint.sh:107` | Non-ASCII identifier characters count as a boundary. | `let π1e = 1.0; let a = π1e-9` is rejected | false hit (contrived) |

- **Exclusion scope:** a nested `struct Tolerances` is correctly not excluded. A brace on the
  next line, or `};` on the closing line, behaves as designed. A `struct Tolerances` or
  `extension Tolerances` at file scope in any file or target is excluded (e.g.
  `Simplex.swift:894`). That is by design, but it is a wider door than "the `Tolerances` type".
- **`STRIP_CODE` refactor and C2:** holds.
  - The new lint passes every C2/C3/C6 case of both the old and the new `lint-selftest.sh`.
    The only failure is the specification case: 35/16 and 34/12, against 35/17 and 34/13
    expected.
  - Old and new `file_scope_vars` were extracted and run on 400 random token soups (quotes,
    `"""`, `/*`, `*/`, `//`, `#"`, braces, `var`). 0 differ; the real tree is identical
    (0 hits).
  - Splitting one awk action into two is equivalent: `next` still skips both, and the shell
    expansion keeps every backslash. No input was found where the two scans differ.

## B. The allowlist check — counts and the note hold; "only shrinks" does not

- **Works:**
  - A count over its allowance fails and lists the lines; under it, or a pair gone, gives a
    note and exit 0.
  - With no allowlist, every literal fails.
  - A path with a space works.
  - CRLF in the allowlist is tolerated.
  - A rename fails under the new name and notes the old one; a deletion gives the note.
  - A line with spaces instead of tabs, or a count that is not a number, fails safe (the pair
    counts as not allowed).
- **B1 (defect, against the row's Note and `lint.sh:237-240`):** nothing enforces "only
  shrinks."
  - `--write-tolerance-allowlist` writes whatever the code has now, including new literals,
    and the check then passes. Shown: add `let g = 1e-9`, the check fails, rerun write mode,
    it passes.
  - No comparison against the committed file exists, so the rule rests only on review of
    `git diff`.
- **B2 (defect, small; `lint.sh:245`):** a duplicate allowlist line overrides the earlier one
  (last wins). Appending `Sources/X/V.swift⟶1e-9⟶99` lets 4 literals through with only a note.
- **B3 (defect, contrived):** a path with a tab shifts the fields.
  - The table key becomes (directory part, file part), and the literal itself drops out of the
    key.
  - After write mode, any literal value in that file is allowed up to the count (e.g. `1e-9`
    swapped for `1e-3` passes). The failure message is garbled:
    `raw tolerance literal Y/V.swift in Sources/X`.
- **B4 (wording):** `lint.sh <root> --write-tolerance-allowlist` silently ignores the flag and
  runs the full lint. Only argument 1 is examined (`lint.sh:29`).
- **Test gap:** the selftest's trees have no allowlist, so the whole over/under comparison
  (`lint.sh:241-264`) has no automated case. It was only rehearsed by hand (DEF-14.2).

## C. `lint-selftest.sh:129-133` — the cases pass, but every one survives a plausible mutant (test gap)

Mutants in `reviewer-work/mut/`; the five D14 cases plus probes were run. **All six mutants
pass all five cases:**

| Mutant | Survives the five cases | Killed by a probe |
|---|---|---|
| M1: the `Tolerances` exclusion never ends | yes | a literal after the closing brace |
| M2: `Tolerances` excluded at any depth | yes | a nested `struct Tolerances` |
| M3: any line containing `//` is skipped | yes | `let a = 1e-9 // why` |
| M4: allowlist counts ignored (presence only) | yes | an allowlist granting 1 with 2 in the code |
| M5: every `*Constants.swift` is excluded | yes | `SimplexConstants.swift` |
| M6: every `static let` line is excluded | yes | `struct S { static let a = 1e-9 }` |

Which case fails to kill which mutant:
- "Constants.swift accepted" does not kill M5 or M6.
- "comment line accepted" does not kill a lint that skips any line holding `//` (M3).
- "Tolerances accepted" does not kill M1 or M2; nothing follows the type in that case.
- "string and trailing comment accepted" does not kill M3.
- The single rejection is an inline function, so it kills none of them.

## D. The seven `Constants.swift` files — values hold; coverage and some `Protects:` lines do not

**Values hold.** All 67 forwarding declarations were parsed against the 67 constants: every
value is textually identical (literal or expression), so bit-identical. Every type is unchanged:
- The explicitly typed ones keep their annotation (`unverifiedRayPivotFactor`,
  `shiftLimitFactor`, `phase1FreeBox`, `residualRefinementFall` are `Double`).
- Inferred ones stay as they were (`supportFloor` Int, `roundingFloorUnits` 4.0 Double, and so
  on).
- Computed `static var X: T { … }` now return the `let`; same value.

**Left out (defect against the file headers' "every number the target's code has given a
name"):**
- `Cuts/Cut.swift:184` `Cut.exactProductFloor` (2⁻⁹¹⁸). Not private, not listed under "Out";
  the row's "Cut's four" silently skips it.
- `IO/MPSFormat.swift:18` `let conventionalInfinity = 1e20` (Core, at file scope).
- `Sparse.swift:12` `public let sparseMultiplyThreshold = 100_000` (Numerics, at file scope).
- `CPModel.swift:117` `private static let scaleCandidates` (an array of numbers; arguable).

**`Protects:` lines.** These are inferences, not stated by the code:
- `NumericsConstants.reducedCostCandidates` (`Numerics/Constants.swift:44`): "from a candidate
  list too short." The number is a cap (`SimplexEngine+Primal.swift:225`); arguably the claim
  is backwards.
- `batchedActivityMaxBatch` (`:56`), "memory and time between checks." Memory is capped
  separately by `scratchByteLimit` (`BatchedActivityKernel.swift:220`).
- `batchedActivityPoints` (`:48`): no measurement is cited, unlike the scan thresholds.
- `OptimizerConstants.denseColumnRows` (`Optimizer/Constants.swift:18`), "fill in the normal
  equations": standard reasoning, not in the code.
- `SimplexConstants.denseBasisLimit` (`:113`), the cubic/quadratic cost.
- `CoreConstants.indexThreshold` (`:95`).
- `SimplexConstants.refinedTolerance`.

These claim more than the code, or less (wording):
- `CPSATConstants.boundSnap` (`CPSAT/Constants.swift:33`), "a hundredth of
  `Tolerances.primalFeasibility`": true of the default only, and false under `scaled(by:)`.
- `BranchAndBoundConstants.hopelessRowError` (`:85`) claims to protect the separators. The code
  says stopping there "changes no outcome"; the guard also keeps NaN out, which the line omits.
- `SimplexConstants.artificialBound` says what any box does ("give every column two bounds"),
  not why 1e6.
- `NumericsConstants.sparseDensity` describes only `IndexedVector`, but the constant also drives
  a density decision at `SimplexEngine.swift:653`.

**Checked and true:** `coefficientNoiseCeiling` (forgiven while |scaled| < 2³¹),
`exactProductFloor`/`exactRemainderFloor`, `phaseOneBudgetFactor`, `longCleanUpIterations`,
`minimizeDepth`, `stallCeiling`, `interiorPointRows` (which honestly says it protects nothing
measured).

## E. `scaled(by:)` and its test — the test can fail; one mutant survives; the order guarantee is not universal

- **The test catches** the stub that returns `self` (red record) and any field wrongly scaled or
  left alone.
- **Surviving mutant (test gap):** `result.dualFeasibility = primalFeasibility * factor`, or the
  reverse, passes. The defaults are equal (1e-7 both) and the test only uses the defaults.
- **The precondition is untested:** removing it, or allowing 0 or negative factors, survives.
- **"harris stays below primalFeasibility"** is not guaranteed for every positive finite factor:
  - Rounding is monotone, so in general only ≤ is guaranteed.
  - For the defaults, overflow is impossible (1e-7 × DBL_MAX is finite), but underflow breaks
    it.
  - The largest failing factor is **2.470328e-317**, where both products are 0.0; any smaller
    factor fails too, e.g. `5e-324`.
  - The precondition (`> 0 && isFinite`) and run-panel's check (`0 < s < inf`) both accept such
    factors.
- **Wording:** the doc's "the three keep their order" (`Strategy.swift`, the `scaled(by:)` doc)
  holds only above that factor. The test checks only 0.1 and 10.

## F. The runner — the names map right, but the B&B scale is partial (defect)

- **Name mapping holds:**
  - `primal`, `dual`, `ipm`, `bb`, `bbdual` get the scale and record
    `toleranceScaleApplied: true`.
  - `auto`, `cpsat`, `cpsat-nolp` record `false`.
  - Each scaled `case` equals the unscaled one apart from `tolerances:`. `BranchAndBound()` is
    `BranchAndBound(engine: Simplex(.primal))` with the same defaults
    (`BranchAndBound.swift:463-475`).
- **F1 (defect):** `BranchAndBound.swift:220` uses `let tolerances = Tolerances.default`.
  - This drives the bound presolve and `TreeSearch`'s `feasibility:` (line 319), i.e.
    `IncumbentRule.admits` and the batched rounding check (`TreeSearch.swift:261, 426, 481`).
  - So for `bb`/`bbdual` only the node LPs are scaled. The search's own feasibility test stays
    at 1e-7, yet the record says `toleranceScaleApplied: true`, and the HANDBOOK and DEF-14.6
    say the two B&B strategies are "built with the scaled tolerances."
  - At scale 10 the node LP accepts points at 1e-6 that the incumbent test then judges at 1e-7.
    That is a plausible cause of the `neos-3421095-cinca` `bbdual` root `numericalFailure`
    ("integral point violates the problem as given") (expected, not run).
- **Minor:** the `"unknown strategy"` record is emitted without `withScale` (`main.swift:139`).

## G. `run-panel.py` and `compare.py --same-answers` — hold, with edge cases

Fixtures in a scratch copy:
- Exit codes: 1 on a difference, 2 on a missing run.
- A record on one side only: `—` vs status, marked DIFFERENT.
- `objective: null` and a missing objective count as none; none vs none is the same.
- An `error` on both sides is "same", even when the errors differ (killed vs crash).
- **Parenthesis rule (wording):** the status is cut at the first `(`, so
  `feasible(stoppedBy: .timeLimit)` equals `feasible(stoppedBy: .searchExhausted)`, and
  `numericalFailure("x")` equals `numericalFailure("y")`. The stop reason is invisible. This is
  as documented, but looser than "a status differs."
- **NaN / ∞:** NaN vs NaN and ∞ vs ∞ are reported DIFFERENT (`compare.py:79`; the NaN
  arithmetic makes the test False). The runner cannot normally write these, so this is low.
- **The 1e-6 rule (wording):** the code is `abs(a−b) <= 1e-6·max(1,|a|,|b|)`, exactly as the
  docstring and the HANDBOOK say. It is not plain "1e-6 relative" as the row states:
  - the floor makes it absolute below |1| (0 vs 9e-7 counts as the same);
  - "relative to the larger" is the looser choice.
  - The row's Built text names this as a choice.
- **Notes:** error records written by `run-panel.py` itself (timeout, start or extract failure)
  carry no `toleranceScaleApplied`, so `--same-answers` cannot mark them.
- **`--tolerance-scale`:** `nan`, `inf`, `0` and `1e-400` (which becomes 0.0) exit 2. Subnormal
  values such as `1e-320` pass (see E). Without the option, the variable is stripped from the
  environment (`run-panel.py` `run_one`). `--only-class` validates against the panel's classes
  and intersects with `--only`.

## H. The sensitivity run and the HANDBOOK section — the numbers hold; two explanations do not follow from the records

- **Numbers that match the records:**
  - `runs/tol-*.jsonl` are identical to the `redgreen-def14` copies.
  - 6 of 24 differ (dual 4, bbdual 2); `auto` is the same on all 8.
  - The run times (5:27 → 5.5 min, 5:13 → 5.2 min).
  - `control20` dual at 0.1: optimal −3.26605e16 in 10.3 s, `violationRows` 0.1958 against the
    verdict's 1e-5 (✗), reference optimum 4.06206e14. At 10: noSolution, rows 2.10e8.
  - `cinca` dual: 0.447 s optimal 36590350; at 10, bound 22699550, rows 96848.
  - `cinca` bbdual at 10: numericalFailure in 0.28 s with the quoted message.
  - `supportcase35` and `ab67` figures.
- **H1 (claim not shown):** "the tighter tolerances make the same solve slower, and it ends on
  the other side of the limit." The records show more pivots, not the same pivots done slower:
  - `supportcase35` dual: 11,300 iterations at 0.1 without finishing, against 5,829 in total to
    optimal at 10; the per-iteration rate is *higher* at 0.1 (377/s vs 280/s).
  - `ab67` dual: 3,301 at 0.1 without finishing, against 2,330 in total at 10.
  - These are path differences (sensitivity of the pivot path). The claim "nothing false is
    claimed" does hold.
- **H2 (inference presented as a kind):**
  - The three "sensitivity" rows are not shown to be caused by the scale, since there is no
    default-tolerance run. The HANDBOOK admits this at the end, but the table's Kind column
    states it as fact.
  - The `control20` ✗ is an engine correctness finding whatever its cause.
  - The `cinca` bbdual failure may come from F1 (node LP at 1e-6, incumbent test at 1e-7)
    rather than from the engines' sensitivity. The HANDBOOK does not mention that B&B's own
    feasibility tolerance was not scaled.
- **H3 (wording):** "run with the engines' feasibility tolerances … at 0.1 and at 10 times" is
  not true of `bbdual`'s search-level tolerance (F1).

## Open (design, one line each)
- `Tolerances` is exempt wherever a file-scope `struct`/`extension Tolerances` appears, in any
  target. Any module can grow an exempt `extension Tolerances { static let … }`.
- An allowlist that "only shrinks" needs a reference (e.g. the committed version) to compare
  against; as specified, the lint alone cannot enforce it.

---

*Counted by the session for the journal (26 findings, 0 fixed): A1–A7 (7); B1–B4 (4); B's
untested comparison (1); C, the selftest cases' surviving mutants (1); D, constants left out (1);
D, `Protects:` lines (1); E, the surviving mutant and the untested precondition (1); E, the order
at underflow (1); F1 (1); F, the unknown-strategy record (1); G, the parenthesis rule, NaN, the
1e-6 wording, the error records without `toleranceScaleApplied` (4); H1–H3 (3).*
