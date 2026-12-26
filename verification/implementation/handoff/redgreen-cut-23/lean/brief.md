# Brief: Lean 4 proofs for group CUT-23 (clique cuts from the clique table)

Repository (read only): `/Users/admin/Documents/ZTronLPOptimizer`. You write only in
`/private/tmp/claude-501/s/642156962994/scratchpad/cut23/lean/`: the file `CliqueCuts.lean`,
`compile.txt` (the compiler's whole output and its exit code), `REPORT.md`, and
`PROGRESS.md` (update it after every statement that compiles, so a stop loses nothing).

## The toolchain, and the rules

- Compile ONLY with `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean CliqueCuts.lean`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`
  of the repository. **Copy what you need from `verification/lean/CliqueTable.lean`** (the
  group before: literals, `lval`, cliques at a point, `Exclusive`, `Adjacent`, `Valid`,
  `sum_le_one_of_pairwise`, `clique_of_pairwise_exclusive`, `merged_valid`, …) and keep its
  names; restate, do not prove again, what it already proves (copy the proof where your
  file needs the theorem).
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

Specification v0.2 §6.11 and rows CUT-23.1 to 23.6 (read them in `SPECIFICATION-v0.2.md`:
search for "##### CUT-23" and "### 6.11"). From the clique table and a fractional point x
of the relaxation: the literals of value above 0.05, by decreasing value; each is a seed;
`growClique` starts with the seed, walks the ordered literals and adds each literal that is
adjacent (in the table) to every member and is not the complement of one; the cut of a
clique gives plain literals +1, complemented ones −1, and reads
`≤ 1 − (number complemented)`; it is kept when violated at x by more than 1e-6.

## Statements

**K1. The cut's form** (row CUT-23.3). For a list of literals C over a valuation y, with
Plain the columns of its plain literals and Compl those of its complemented ones:
`Σ_{ℓ ∈ C} lval y ℓ ≤ 1  ↔  Σ_Plain y − Σ_Compl y ≤ 1 − |Compl|`.
(An identity: `Σ lval = Σ_Plain y − Σ_Compl y + |Compl|`.) The row's three examples as
instances: {x, ȳ} is `x − y ≤ 0`; {x, y, z} is `x + y + z ≤ 1`; {x̄, ȳ} is `−x − y ≤ −1`.

**K2. The greedy clique gives a valid cut** (rows 23.2, 23.4). If the table is valid for
the problem (each of its cliques is a clique at every mixed-integer feasible point), the
columns of the literals are binary (integer, bounds 0 and 1), and D is a list of literals
without repetition in which every two distinct members are adjacent in the table, then the
cut of D (K1's right-hand form) holds at every mixed-integer feasible point. State the
greedy step too: D grown from a seed by adding a literal adjacent to every member, not in D
and not the complement of a member, keeps "no repetition" and "pairwise adjacent" (so the
invariant holds by induction over the walk, whatever the order of the walk).
Say in the report whether "not the complement of one" is needed for validity (adjacency of
a literal and its complement is true by definition in the table; a clique holding both x
and x̄ is still a clique at 0/1 points and forces the others to 0: is its cut valid? Prove
which; the code leaves such cliques out).

**K3. The cut can cut off a point of the relaxation, and only such points** (row 23.4's
example). K5 given as ten rows `x_i + x_j ≤ 1` over five binaries: every pair is adjacent,
the cut is `Σ x ≤ 1`; the point x = (1/2, …, 1/2) satisfies all ten rows and violates the
cut by 3/2; no 0/1 point that satisfies the rows violates it; the maximum of Σx over 0/1
points satisfying the rows is 1 (at most one is 1) and it is attained.

**K4. A clique contained in a row clique adds nothing** (row 23.4's skip). If C ⊆ R as
sets of literals (C without repetition) and `Σ_{ℓ ∈ R} lval y ℓ ≤ 1` holds at a point y of
the box where every literal of R has a value ≥ 0, then `Σ_{ℓ ∈ C} lval y ℓ ≤ 1` holds at y:
a point of the relaxation that satisfies the row cannot violate the cut of C. (So skipping
loses no violated cut.) Where it stops: if a literal of R can be negative at y (a column
outside its bounds), give the two-literal counterexample.

**K5. Where the claims stop** (concrete, each a theorem): a table edge that is not valid
(one wrong edge) gives a cut that cuts off a feasible 0/1 point; a literal on a column that
is not binary (a continuous column in [0, 1] at 1/2, pairwise exclusive with two others at
1/2) gives a cut violated by a feasible point.

## The report (`REPORT.md`, and the same text as your final message, at most 50 lines)

First what was refuted and the true statement proved instead; then every headline theorem
by name with its statement in one or two lines; what is not proved; the last 12 lines of
`compile.txt`; the line count; the clock.
