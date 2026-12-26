# Brief: Lean 4 proofs for the presolve rule M3, integer rows (group PRE-23)

You write one Lean 4 file, `IntegerRows.lean`, that proves (or refutes, with the nearest
true statement) the claims a Swift group is about to be built on. The code is not written
yet; your theorems decide what it may assume.

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/642156962994/scratchpad/pre23/lean` (write `IntegerRows.lean`, `compile.txt`, `PROGRESS.md`,
  `REPORT.md` there). Read `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/`
  freely; write nothing in that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean IntegerRows.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`
  of the repository. Copy what you need from the files there and keep their names
  (`BoundRulesAsBounds.lean` and `MILPReduction.lean` are the presolve lane's last two
  files: rows as sums over `List.range` with `Rat`, boxes, integer columns, activity
  bounds; `IndicatorRows.lean` has the big-M row with a binary and the row's activity
  bounds over a box; `MIRRounding.lean` and `UpwardRounding.lean` have floors and ceilings
  of `Rat`; the files show which tactics work without Mathlib).
- Exact arithmetic over `Rat` and `Int`. No `sorry`, no `axiom`, no `native_decide`. End
  the file with one `#print axioms` line per headline theorem; only propext,
  Classical.choice, Quot.sound may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (concrete, in the file), then state and prove the nearest true statement, and say so
  first in the report.
- No sub-agent, no background job, no git command that changes anything, no download,
  nothing in `/tmp`.
- Clock: aim for 15 minutes; at 25 minutes stop and report what compiles and what is left.
  Keep `PROGRESS.md` current (what compiles so far), so a stop loses nothing.

## What the group builds

Design §7.3 of `SPECIFICATION-v0.2.md`, paragraph "**M3 — Integer rows.**", and the rows
under "##### PRE-23". A row `rl ≤ Σ a_j·x_j ≤ ru` whose active columns are all integer
(columns already fixed are taken out and the bounds shifted by their contribution). If a
scale s (a power of ten up to 10⁶) makes every `s·a_j` an integer, and G is the greatest
common divisor of those integers, then g = G/s is the row's divisor in its own units and
the bounds are rounded inward: `ru ← g·⌊ru/g + t⌋`, `rl ← g·⌈rl/g − t⌉` with t = 10⁻⁹ (the
design's formula is the same with t = 0). If the rounded bounds cross, the model is
`.infeasible`.

## Statements

- **R1, the activity is a multiple of g.** If `a_j = g·k_j` with integers k_j and g > 0,
  then at every integer point x the activity `Σ a_j·x_j` is g times an integer. (With
  G = gcd of the integers `s·a_j`: each `s·a_j` is G times an integer; state it with the
  gcd of a list of `Int` from the core library if it comes cheaply, else for the
  factorization `a_j = g·k_j`.)
- **R2, the rounding keeps exactly the integer points (t = 0).** For a = g·n with n an
  integer and g > 0: `a ≤ ru` exactly when `a ≤ g·⌊ru/g⌋`, and `rl ≤ a` exactly when
  `g·⌈rl/g⌉ ≤ a`. So the rounded row holds at an integer point exactly when the row as
  given does: no integer point is lost and none is gained. And the rounded bounds are
  inside the given ones (`g·⌊ru/g⌋ ≤ ru`, `rl ≤ g·⌈rl/g⌉`).
- **R3, the largest divisor is the gcd.** Rounding with any common divisor is valid (R2
  needs only `a_j = g·k_j`); with the gcd it is the tightest of them: if d divides every
  k_j then rounding with g·d is at least as tight as with g (show `g·d·⌊ru/(g·d)⌋ ≤
  g·⌊ru/g⌋` for an integer d ≥ 1), and the bound `g·⌊ru/g⌋` with the gcd is attained by
  some integer combination when the columns are free (Bézout: only if it comes cheaply;
  otherwise say it is not proved).
- **R4, infeasibility.** If `g·⌈rl/g⌉ > g·⌊ru/g⌋` no integer point satisfies the row.
  The row's example: `2x + 4y = 7` (g = 2: ⌈3.5⌉ = 4 > 3 = ⌊3.5⌋). And with the tolerance:
  if `⌈rl/g − t⌉ > ⌊ru/g + t⌋` for some t ≥ 0, still no integer point satisfies the row
  (the claim is sound with any t ≥ 0).
- **R5, the tolerance t (the code's 10⁻⁹).** (a) For t ≥ 0, `⌊ru/g + t⌋ ≥ ⌊ru/g⌋`: the
  code's bound is never tighter than the exact rounding, so no integer point of the row
  is lost. (b) It can be LOOSER than the bound as given: if `ru/g` lies within t below an
  integer k, the new bound is g·k > ru: the row then admits integer points of activity
  g·k, outside the given row by `g·k − ru ≤ g·t`. Give the example by computation
  (g = 10⁶, ru = 10⁶·(3 − 5·10⁻¹⁰) = 2999999.9995: the bound becomes 3000000, outward by
  5·10⁻⁴), and prove the bound `g·⌊ru/g + t⌋ ≤ ru + g·t`. (So a writer that only ever
  tightens must take `min(ru, …)`: state that with the minimum the row is never loosened
  and R2's "no integer point is lost" still holds.) (c) Why t is there: in exact
  arithmetic 3/10 ÷ 1/10 = 3 and the floor is 3 (prove it over `Rat`); in doubles the
  quotient is below 3. This is a remark for the report, not a theorem.
- **R6, the scale.** If `s·a_j` is an integer for every j (s > 0) and G is a common
  divisor of them, then g = G/s satisfies R1. The examples of the rows by computation:
  `2x + 4y`: s = 1, G = 2; `0.5x + 1.5y`: s = 10, G = 5, g = 1/2; `2x + 3y`: G = 1;
  `x/3 + y`: no power of ten up to 10⁶ makes 1/3 integral (prove for the seven powers).
  And `2x + 4y ≤ 7` becomes `≤ 6`.
- **R7, where the claims stop.** (a) *A coefficient that is integral only within the
  tolerance:* the row `2x + (4 + 10⁻¹⁰)·y ≤ 7` passes a test "integral to 10⁻⁹" at s = 1
  with G = 2 and would be rounded to `≤ 6`; give an integer point (y large) that
  satisfies the row as given and violates the rounded one: R2 needs coefficients that
  are EXACTLY g times an integer, or bounded columns and a margin (state the bound: with
  `|a_j − g·k_j| ≤ ε` and `|x_j| ≤ X` the activity is within `n·ε·X` of a multiple of g;
  prove it if cheap). (b) *A continuous column in the row:* `2x + 4y + z ≤ 7` with z
  continuous: the rounding to 6 cuts off (x, y, z) = (1, 1, 1). (c) *A column that is
  integer only by its type but fixed at a fractional value* (the shifted bounds): the
  shift is by the fixed column's contribution, and R2 applies to the shifted bounds, not
  to the given ones: give the example `2x + 4y + w ≤ 7.5` with w fixed at 0.5: shifted
  bound 7, rounded 6, unshifted 6.5. (d) *g ≤ 0 or a zero row:* with every a_j = 0 there
  is no divisor (G = 0): the rule must not divide by it.

## The report (`REPORT.md`, and the same text as your final message, at most 50 lines)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved; the last 12 lines of
`compile.txt`; the line count; the clock.
