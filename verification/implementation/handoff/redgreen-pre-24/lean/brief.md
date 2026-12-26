# Brief: Lean 4 proofs for the presolve rule M4, coefficient tightening (group PRE-24)

You write one Lean 4 file, `CoefficientTightening.lean`, that proves (or refutes, with the
nearest true statement) the claims a Swift group is about to be built on. The code is not
written yet; your theorems decide what it may assume.

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/642156962994/scratchpad/pre24/lean` (write `CoefficientTightening.lean`, `compile.txt`, `PROGRESS.md`,
  `REPORT.md` there). Read `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/`
  freely; write nothing in that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean CoefficientTightening.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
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

Design §7.3 of `SPECIFICATION-v0.2.md`, paragraph "**M4 — Coefficient tightening.**", and
the rows under "##### PRE-24". For a row with one finite side written `Σ a_j·x_j ≤ b`
over a box l ≤ x ≤ u, U the row's largest activity over the box, and a binary column z
(integer, bounds 0 and 1) with coefficient a > 0: if `U − a < b`, then with
`δ = b − (U − a)` the coefficient and the right-hand side are both lowered by δ:
`a ← a − δ`, `b ← b − δ`. Write the row as `rest(x) + a·z ≤ b`, where `rest` is the sum
over the other columns and R = U − a is its largest value over the box.

## Statements

- **T1, the same integer points.** For every point of the box with z = 0 or z = 1 (the
  other columns integer or continuous, anything in their bounds):
  `rest + a·z ≤ b` exactly when `rest + (a − δ)·z ≤ b − δ`. (At z = 1 the two are the
  same inequality; at z = 0 both hold: `rest ≤ R = b − δ < b`.) State it from the
  hypothesis `rest ≤ R` (the box) so that it does not depend on how R is computed.
- **T2, the relaxation does not get weaker.** For 0 ≤ z ≤ 1 (fractional allowed) and
  δ ≥ 0: the tightened row implies the row as given (`rest + a·z ≤ b − δ·(1 − z) ≤ b`).
  And it is strictly tighter somewhere: give the point of the example cut off by the
  new row and not by the old one.
- **T3, the example of the rows.** `x + 100·z ≤ 100` with x in [0, 10]: U = 110, R = 10,
  δ = 90, the row becomes `x + 10·z ≤ 10`. And `nil` when `U − a ≥ b` (give one).
- **T4, the mirrored cases.** (a) *A binary with a negative coefficient* a < 0, through
  its complement z̄ = 1 − z: the row is `rest + |a|·z̄ ≤ b + |a|`; state the condition and
  δ in the row's own terms (with R the largest value of `rest`: `R < b + |a|`,
  `δ = b + |a| − R`) and prove that the result, written back in z, is `a ← a + δ` with b
  unchanged, with the same two properties T1 and T2. The rows' example: `x ≤ 100·y`
  (`x − 100·y ≤ 0`), x in [0, 10], y binary, becomes `x ≤ 10·y`. (b) *A `≥` row through
  its negation:* `Σ a_j·x_j ≥ b` is `Σ (−a_j)·x_j ≤ −b`; state the rule in the row's own
  terms with the smallest activity L and prove T1 and T2 for it; the example
  `100·y − x ≥ 0` gives `10·y − x ≥ 0`.
- **T5, several binaries in one row: the order does not matter.** After tightening z,
  both U and b have dropped by δ_z, so for another binary w with coefficient c > 0 the
  condition `U − c < b` and the value `δ_w = b − U + c` are what they were. Prove it for
  two binaries (both orders give the same final row).
- **T6, what the new coefficient is.** `a − δ = U − b`. So the new coefficient is
  positive exactly when U > b, zero when U = b and negative when U < b: in the last two
  cases the row as given is redundant over the box (prove: U ≤ b makes it hold
  everywhere), and the tightened row is too. (A writer that keeps the pattern then
  stores a zero or a sign change: say so in the report.)
- **T7, where the claims stop.** (a) *z continuous in [0, 1]:* T1 fails: on the example,
  (x, z) = (10, 1/2) satisfies the row as given (60 ≤ 100) and not the tightened one
  (15 ≤ 10). (b) *z integer with bounds 0 and 2:* give the point lost. (c) *A row with
  two finite sides:* lowering a and b on `1 ≤ rest + a·z ≤ b` changes the lower side
  too: give a point of the range row lost or gained (rows with two finite sides return
  `nil` in PRE-24.1: this is why). (d) *R too small:* if the R used is below the true
  largest value of `rest` (an activity bound computed with a column's bound that is not
  its real bound), T1 fails at z = 0: give the example. (e) *U infinite:* nothing can be
  said; the rule needs a finite R. (f) *Rounding:* if δ is computed too large by ε > 0
  (doubles), the tightened row at z = 0 reads `rest ≤ R − ε` and cuts off the box points
  with `rest > R − ε`: state the exact amount (one line), so the code knows which way to
  err.

## The report (`REPORT.md`, and the same text as your final message, at most 50 lines)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved; the last 12 lines of
`compile.txt`; the line count; the clock.
