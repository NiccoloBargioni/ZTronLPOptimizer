# Brief: Lean 4 proofs for the presolve audit and the escape check (group DEF-05)

You write one Lean 4 file, `PresolveAudit.lean`, that proves (or refutes, with the nearest
true statement) the claims a Swift group is about to be built on. The code is not written
yet; your theorems decide what it may assume. **State your exact model id in the first
line of your final message.**

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/149215044765/scratchpad/def05/lean` (write
  `PresolveAudit.lean`, `compile.txt`, `PROGRESS.md`, `REPORT.md` there). Read
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/` and the Swift sources
  freely; write nothing in that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean PresolveAudit.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`.
  Copy what you need from the files there and keep their names: `Restarts.lean` (how a
  presolve step is stated as two facts, and its refuted claims about a reduced point: read
  it first, your file continues it), `DominatedColumns.lean`, `DuplicateColumns.lean`,
  `DuplicateRows.lean`, `FreeColumnSingletons.lean`, `DoubletonEquations.lean`,
  `CoefficientTightening.lean`, `IntegerRows.lean`, `BoundTightening.lean`, `Probing.lean`
  (what each rule is proved to keep).
- Exact arithmetic over `Rat` and `Int`. No `sorry`, no `axiom`, no `native_decide`. End
  the file with one `#print axioms` line per headline theorem; only propext,
  Classical.choice, Quot.sound may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (concrete, in the file), then state and prove the nearest true statement, and say so
  first in the report. `REPORT.md` ends with a section "What the Swift author must do
  differently from the rows".
- No sub-agent, no background job, no git command that changes anything, no download,
  nothing in `/tmp`. Clock: aim for 20 minutes; at 30 minutes stop and report what compiles
  and what is left. Keep `PROGRESS.md` current. The machine is loaded.

## What the group builds

Design §13.5 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md`
("### 13.5", line 5947) and the rows in
`/private/tmp/claude-501/s/149215044765/scratchpad/def05/rows.md`. The rules themselves
are in §7.2 (P2 to P8, from line 1914), §7.3 (M1 to M4), §7.8 (doubleton equations), §7.9
(probing). A presolve works on a problem P (columns with bounds and integrality, rows
with two sides, a cost) and removes or changes rows and columns one rule firing at a
time. The audit is given a **reference solution** x*: an integer-feasible point of P
(from a store of checked points). After each firing of a rule of the first class it
checks that x*, **restricted to the columns still active** and with the rows' sides
shifted by the values the removed columns were removed at, is inside the working bounds
and rows. The first failure names the rule "that lost the point". At the end, a proved
optimum worse than the value of x* by more than the gap is an error. The **escape
check** then runs a heuristic on the problem as given with the extra row
`c x <= z - g` and treats a point it finds as a contradiction of the proof of z.

Model: columns `Fin n → Rat` with a predicate for integrality, feasible sets as
predicates, objectives as functions to `Rat`; a firing as a map from one problem to the
next with the restriction of a point.

## Statements

- **A1, the first class keeps the restricted point.** Say a firing from (F, columns J) to
  (F', columns J' ⊆ J) *keeps the points* when for every integer-feasible x in F the
  restriction of x to J' is in F' (rows shifted by x's own values on the removed columns).
  Prove it, each from its own hypothesis in exact arithmetic, for: removing a column
  whose bounds are equal; removing a row every point of the box satisfies (P2); a forcing
  row fixing its columns (P3); a bound every feasible point satisfies (singleton rows,
  M1, probing's fixings and bounds: state "implied bound" once and prove the firing for
  any implied bound); duplicate rows merged into one (P7); an integer row's sides
  rounded (M3) and a coefficient tightened (M4): these two keep every INTEGER-feasible
  point and not every point of the relaxation: give the fractional point each loses, so
  that the audit's reference must be integer-feasible there; a doubleton equation
  `a_j x_j + a_k x_k = b` with x_j substituted out and x_k's bounds tightened to what x_j's
  bounds imply (the row removed).
  **Where it stops, to settle:** "removed at the value the reference has" against "removed
  at the value the rule chose": when a first-class firing fixes a column, is the value it
  fixes at always the reference's value (prove from the hypothesis that every feasible
  point has that value), and what is the smallest example where a firing fixes at a value
  the reference does not have and yet the rule is sound for the optimum (that is the
  second class)?
- **A2, the second class loses points and keeps an optimum.** For each of P4 (a dominated
  column fixed at a bound by its cost and its locks), P5 (a slack column singleton
  removed, its row widened), P6 (a free column singleton in an equality row), P8
  (duplicate columns merged): the smallest example of an integer-feasible (or feasible)
  point whose restriction is NOT feasible for the problem after, or is feasible only with
  another value in the removed column; and the statement that an optimal point of no
  worse value is kept (cite the existing file's theorem by its real name where it is
  proved; prove it here only where no file has it).
- **A3, the audit names the right rule, or does it?** A run is a sequence of firings of
  both classes. Row DEF-05.3 checks the restricted reference after each first-class
  firing and names that firing's rule at the first failure. Prove or refute: (i) if only
  first-class firings (each keeping the points) ran and the check fails after firing t,
  then firing t is unsound (it does not keep the points); (ii) the same when a SOUND
  second-class firing ran before t: give the smallest run where a sound P4 firing moves
  the optimum away from x* and the next, sound, first-class firing is then named (a false
  alarm and a wrong name). State and prove the nearest true design, at least these two
  candidates, and say which the rows' tests can tell apart: (a) the audit stops checking
  (without a failure) at the first second-class firing that x* does not survive, and
  only the end check on the objective stays; (b) each second-class firing MOVES the audit
  point to the point its own proof gives (no worse in value, feasible after), so the
  audit goes on with a point of value at most that of x*. For (b) say for P4, P5, P6, P8
  what the moved point is, and prove it is feasible after and no worse.
- **A4, the end check.** Minimisation. x* integer-feasible for P with value r. If the
  search on the presolved problem proves the optimum value z of P (every feasible point
  has value >= z - e for the proof's tolerance e >= 0) then z - e <= r; so "z > r + gap"
  with gap >= e is a contradiction of the proof or of the presolve. For maximisation the
  mirror. **Where it stops:** with a gap smaller than e the check fires on a sound run;
  and a stopped search (no proof) is no contradiction.
- **A5, the escape check.** A proof says: no feasible point of P has value below z - e.
  A point x feasible for P with `c x <= z - g`: a contradiction exactly when g > e; at
  g = e a point of value exactly z - e contradicts nothing (give it). With a heuristic
  that admits points within a row tolerance t on the extra row (`c x <= z - g + t`) the
  contradiction needs g > e + t. For "infeasible": any feasible point contradicts. So
  state what `gap.slack(for: z)` has to exceed. And the re-solve: after a contradiction
  the answer of a solve that uses no second-class rule owes nothing to the audit's
  classes (one line, to state what is assumed).
- **A6, the tolerance of the check ("to tolerance × terms").** With every column of x*
  inside its bounds by at most d and the firing's arithmetic exact, the restricted point
  misses a shifted row side by at most what x* missed the row of P by (no growth); with a
  bound implied through a row with coefficients a (M1: `x_j <= (b - L_without_j)/a_j`),
  a point that misses the row by s misses the implied bound by at most s/|a_j| plus the
  other columns' own misses scaled by |a_k|/|a_j|: prove the bound and give the example
  where a small |a_j| makes a point feasible within tolerance for P miss the implied
  bound by a large amount. That is what "tolerance × terms" has to cover, or the audit
  raises a false alarm on a healthy presolve.

## The report

`REPORT.md`: first the statements that are false as worded, each with its counterexample
and the nearest true statement; then a table statement → theorem names → what it backs in
which row; then "Where the claims stop"; last "What the Swift author must do differently
from the rows" (numbered, each point one or two sentences, with the theorem that forces
it). Your final message: at most 40 lines: model id, compile result (the `exit` line and
the axioms), the false statements, the numbered points for the author.
