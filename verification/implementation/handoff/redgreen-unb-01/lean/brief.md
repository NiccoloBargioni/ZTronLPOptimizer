# Brief: Lean 4 proofs for group UNB-01 (unbounded integer problems are decided)

Repository (read only): `/Users/admin/Documents/ZTronLPOptimizer`. You write only in
`/private/tmp/claude-501/s/642156962994/scratchpad/unb01/lean/`: the file
`UnboundedInteger.lean`, `compile.txt` (the compiler's whole output and its exit code),
`REPORT.md`, and `PROGRESS.md` (update it after every statement that compiles, so a stop
loses nothing).

## The toolchain, and the rules

- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean UnboundedInteger.lean`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`
  of the repository. **Copy what you need from `verification/lean/RayCheck.lean`** (`sumN`,
  `dot`, `Within`, `Recedes`, `along`, `scale`, `RowHolds`, `RowRecedes`, `Feasible`,
  `keeps_bounds`, `row_keeps`, `dot_along`, `exists_step`, `unbounded_of_ray_rows`, …) and
  keep its names; restate, do not prove again, what it already proves (copy the proof where
  your file needs the theorem).
- Exact arithmetic over `Rat`. No `sorry`, no `axiom`, no `native_decide`. End the file with
  one `#print axioms` line per headline theorem; only propext, Classical.choice, Quot.sound
  may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (concrete, in the file), then state and prove the nearest true statement, and say so
  first in the report.
- No sub-agent, no background job, no git command that changes anything, no download,
  nothing in `/tmp`.
- Clock: aim for 15 minutes; at 25 minutes stop and report what compiles and what is left.

## What the group builds, and what has to be true

Specification v0.2 §9.5 and rows UNB-01.1 to UNB-01.5 (read them in
`SPECIFICATION-v0.2.md`: search for "##### UNB-01" and "### 9.5"). Branch and bound today
answers `infeasibleOrUnbounded` as soon as its root relaxation is unbounded. The group:
when the root relaxation is unbounded and its ray passes the ray check on the problem, the
search goes on with the objective set to zero and stops at its first incumbent; with a
point the answer is `unbounded` (the point and the ray are the proof), with `infeasible`
the answer is `infeasible`, at a limit the old answer stays. The design's sentence: "For a
problem with rational data, an unbounded relaxation and one feasible integer point make
the integer problem unbounded."

A mixed-integer problem here: n columns with optional lower and upper bounds, m rows with
optional lower and upper sides, a cost c (minimized), and a set I of integer columns. A
point is mixed-integer feasible when it is `Feasible` (RayCheck.lean's sense) and x_j is
an integer for j in I. "Unbounded" for the integer problem: for every M there is a
mixed-integer feasible point with cost below M.

## Statements

**U1. A feasible integer point and an exact ray whose integer entries are integers.** If
x is mixed-integer feasible, r is an exact ray (`Recedes` on the bounds, `RowRecedes` on
every row, `dot c r < 0`) and r_j is an integer for every j in I, then for every natural k
the point x + k·r is mixed-integer feasible, and for every M there is a k with
cost(x + k·r) < M. So the integer problem is unbounded.

**U2. A rational ray is enough.** For any ray r over `Rat` there is a natural q > 0 with
q·r_j an integer for every column j (a common denominator: prove it for functions on
`Fin n`), and q·r is again an exact ray with `dot c (q·r) < 0`. So U1's conclusion holds
for every exact ray over `Rat`, whatever its entries on the integer columns: **a
mixed-integer feasible point and an exact rational ray of the relaxation make the integer
problem unbounded.** (This is the design's sentence with the ray in hand; state the final
theorem with x and r only.)

**U3. The feasibility search looks at the right set.** The mixed-integer feasible points
of the problem with cost c and of the same problem with cost 0 are the same set (so a
point the zero-cost search returns is a feasible point of the problem, and "no point" for
the zero-cost problem is "no point" for the problem). And when there is no mixed-integer
feasible point, the integer problem is not unbounded in the sense above (no point at all),
whatever the relaxation does: the answer `infeasible` is the true one.

**U4. The two models of the group's Note**, as concrete theorems: x, y binary, z ≥ 0
integer and in no row, minimize −z. (a) With the row `x + y = 1`: the point (1, 0, 0) is
mixed-integer feasible, (0, 0, 1) is an exact ray with cost −1, the integer problem is
unbounded. (b) With the row `2x + 2y = 1`: (0, 0, 1) is still an exact ray and the
relaxation has the feasible point (1/2, 0, 0) (so the relaxation is unbounded), and there
is no mixed-integer feasible point.

**U5. Where the claims stop** (each concrete, each a theorem):
(a) *a direction that is a ray only within a tolerance:* columns x ≥ 0 integer and
y in [0, 1], the row `x − 1000000·y ≤ 0`, minimize −x: the direction (1, 1/1000000)
satisfies the row exactly and misses y's upper bound by 1/1000000 (it would pass a test
that allows 1/1000000 on a column), the point (0, 0) is mixed-integer feasible, and the
integer problem is bounded: every feasible point has cost ≥ −1000000. So a ray accepted
within a tolerance proves nothing; the answer `unbounded` is as good as the ray check.
(b) *the ray must be a ray of the problem the point is feasible for:* a ray of a problem
with one row dropped, together with a feasible point of the full problem, where the full
problem is bounded (two columns are enough).
(c) *the point must be integer:* U4 (b) is the example: a relaxation point and a ray, and
the integer problem is not unbounded (it is infeasible).
(d) *U1 without the integer entries:* a ray with r_j = 1/2 on an integer column: x + 1·r
is not mixed-integer feasible (so the step has to be q·r, as U2 says), concrete.

## The report (`REPORT.md`, and the same text as your final message, at most 50 lines)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved (say plainly: the
design's sentence speaks of "rational data" and of an unbounded relaxation without a ray
in hand, which is Meyer's theorem; this file proves the form with an exact ray in hand,
which is what the code has, and says nothing about irrational data, which `Rat` cannot
state); the last 12 lines of `compile.txt`; the line count; the clock.
