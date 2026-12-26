# Brief: Lean 4 proofs for group PRB-02 (the clique table of a MILP presolve)

Repository (read only): `/Users/admin/Documents/ZTronLPOptimizer`. You write only in
`/private/tmp/claude-501/s/642156962994/scratchpad/prb02/lean/`: the file
`CliqueTable.lean`, `compile.txt` (the compiler's whole output and its exit code),
`REPORT.md`, and `PROGRESS.md` (update it after every statement that compiles, so a stop
loses nothing).

## The toolchain, and the rules

- Compile ONLY with `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean CliqueTable.lean`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`
  of the repository. Copy the preamble you need (sums, `LP`, `act`, `InBox`, `Feasible`,
  `IntegralOn`, `MFeasible`, …) from `verification/lean/BoundRulesAsBounds.lean` (lines 1 to
  about 500) or `verification/lean/MILPReduction.lean`, and keep their names. Where a
  statement is about values only (C2, C3, C4), state it over a valuation `y : Fin n → Rat`
  or over a list of rationals, without the LP: the simpler form is the better one.
- Exact arithmetic over `Rat`. No `sorry`, no `axiom`, no `native_decide`. End the file with
  one `#print axioms` line per headline theorem; only propext, Classical.choice, Quot.sound
  may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (concrete, in the file), then state and prove the nearest true statement, and say so
  first in the report.
- No sub-agent, no background job, no git command that changes anything, no download.
- Clock: aim for 15 minutes; at 25 minutes stop and report what compiles and what is left.

## What the group builds, and what has to be true

Specification v0.2 §7.9 and rows PRB-02.1 to 02.6 (read them in `SPECIFICATION-v0.2.md`:
search for "##### PRB-02" and "### 7.9"). A literal is a binary column or its complement:
`lval y (x, false) = y x`, `lval y (x, true) = 1 − y x`. The table holds cliques, sets of
literals of which at most one is 1 at every mixed-integer feasible point: one per row that,
after complementing, reads `Σ literals ≤ 1`, plus edges found by probing (cliques of two),
merged greedily into larger ones "when every pair is adjacent". `adjacent(a, b)`: true when
a and b share a clique or b is the complement of a; false when a = b.

A set (list without repetition) of literals C is a **clique at y** when
`Σ_{ℓ ∈ C} lval y ℓ ≤ 1`; it is valid for a problem when it is a clique at every
mixed-integer feasible point. Two literals are **exclusive at y** when
`lval y a + lval y b ≤ 1`.

## Statements

**C1. A row is a clique** (row PRB-02.3). A row whose entries are +1 on a set Pos of
columns, −1 on a set Neg, 0 elsewhere; every column of Pos ∪ Neg has bounds 0 and 1.
 (a) ≤ side: `ru + |Neg| = 1` and `Σ_Pos y − Σ_Neg y ≤ ru` ⇒
     `Σ_Pos y_j + Σ_Neg (1 − y_j) ≤ 1`: the literals (j, false) for j in Pos and (j, true)
     for j in Neg are a clique at y; and any two distinct of them are exclusive at y (uses
     only that every literal's value is ≥ 0, which the bounds give; integrality not needed);
 (b) ≥ side: `|Pos| − rl = 1` and `Σ_Pos y − Σ_Neg y ≥ rl` ⇒
     `Σ_Pos (1 − y_j) + Σ_Neg y_j ≤ 1`: the literals (j, true) for j in Pos and (j, false)
     for j in Neg;
 (c) the row's examples, as instances: `x + y + z ≤ 1` gives {x, y, z}; `x − y ≤ 0` gives
     {x, ȳ}; `x + y ≥ 1` gives {x̄, ȳ}; `x + y + z = 1` gives {x, y, z} from its ≤ side and
     nothing from its ≥ side (3 − 1 ≠ 1); `x + y ≤ 2` gives none (2 + 0 ≠ 1) and is indeed no
     clique (the point x = y = 1);
 (d) where it stops: the same test on a row with a coefficient that is not ±1
     (`2x + y ≤ 1`: say what holds), and on a row with a column whose bounds are not 0 and 1
     (a continuous column in [−1, 1] among the −1 entries: a counterexample to exclusivity).

**C2. Pairwise exclusive literals of 0/1 value are a clique** (the merge of row PRB-02.4).
For a list of rationals `v` whose members are each 0 or 1: if every two members at different
positions have sum ≤ 1, the sum of the list is ≤ 1. Hence: a list of literals without
repetition, on columns where y is 0 or 1, pairwise exclusive at y, is a clique at y.
 (a) the counterexample without integrality: values 1/2, 1/2, 1/2 are pairwise exclusive,
     sum 3/2 (this is why a clique cut can cut off a point of the relaxation);
 (b) the counterexample with a repeated literal: the list [x, x] with y x = 1 (a clique must
     hold each literal once: the table has to store a clique without repetition);
 (c) a literal and its complement are exclusive at every y (`lval y (x, false) + lval y (x, true) = 1`),
     and a clique at y that holds both x and x̄ has every other literal at 0 when values are
     0 or 1.

**C3. A literal is not adjacent to itself.** `lval y a + lval y a ≤ 1` fails where
`lval y a = 1`: `adjacent(a, a)` must be false for adjacency to mean exclusivity.

**C4. Removing a contained clique loses no adjacency.** For lists of cliques (lists of
lists of literals): with "a and b share a clique of T" as `∃ C ∈ T, a ∈ C ∧ b ∈ C`, if
`C ⊆ D`, `D ∈ T`, then sharing a clique of T and sharing a clique of T without C are the
same for every pair. And growing a clique C by a literal ℓ exclusive (at y) to every member,
ℓ ∉ C, gives a clique at y when the values are 0 or 1 (the step of the greedy merge; follows
from C2).

**C5. The table in reduced column indices** (row PRB-02.5). An inequality over literals of
kept columns that holds at every mixed-integer feasible point of the original problem holds
at every mixed-integer feasible point of the reduced problem, when every such reduced point
z has an expansion E z that is mixed-integer feasible for the original and agrees with z on
the kept columns (state it with an injection `keep : Fin n' → Fin n` of reduced into
original columns and the hypothesis `∀ z, MFeasible Q I' z → MFeasible P I (E z) ∧ ∀ k, E z (keep k) = z k`;
that the presolve's expansion has this property for its rules is
`verification/lean/MILPReduction.lean`, cite it). And where it stops: an edge with a literal
on a removed column says nothing about the reduced problem by itself (the code drops it;
give the one-line reason, or a small example where the removed column was fixed at 1 and
the edge then fixes its partner at 0: dropping the edge loses that conclusion but nothing
false is claimed).

## The report (`REPORT.md`, and the same text as your final message, at most 60 lines)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved; the last 15 lines of
`compile.txt`; the line count; the clock.
