# Brief: Lean 4 proofs for restarts of the branch-and-bound search (group TRE-04)

You write one Lean 4 file, `Restarts.lean`, that proves (or refutes, with the nearest true
statement) the claims a Swift group is about to be built on. The code is not written yet;
your theorems decide what it may assume. **State your exact model id in the first line of
your final message.**

## The toolchain, and the rules

- Work only in `/private/tmp/claude-501/s/149215044765/scratchpad/tre04/lean` (write
  `Restarts.lean`, `compile.txt`, `PROGRESS.md`, `REPORT.md` there). Read
  `/Users/admin/Documents/ZTronLPOptimizer/verification/lean/` and the Swift sources freely;
  write nothing in that repository.
- Compile ONLY with
  `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean Restarts.lean > compile.txt 2>&1; echo "exit $?" >> compile.txt`.
  Never call `lean`, `lake` or `elan` by their launcher names (they download). No Mathlib,
  no `import` at all: the file is self-contained, like every file in `verification/lean/`.
  Copy what you need from the files there and keep their names: `NodePropagation.lean`
  (a box **valid for F**, **valid below c**, N1 and N2: read these first, your file
  continues them), `NodeBound.lean`, `DualProofs.lean`, `DoubletonEquations.lean` (how a
  presolve step is stated: the two problems have the same points, values and optimum).
- Exact arithmetic over `Rat` and `Int`. No `sorry`, no `axiom`, no `native_decide`. End
  the file with one `#print axioms` line per headline theorem; only propext,
  Classical.choice, Quot.sound may appear.
- **A statement below that is false as worded is not bent to pass.** Prove a counterexample
  (concrete, in the file), then state and prove the nearest true statement, and say so
  first in the report. `REPORT.md` ends with a section "What the Swift author must do
  differently from the rows".
- No sub-agent, no background job, no git command that changes anything, no download,
  nothing in `/tmp`. Clock: aim for 15 minutes; at 25 minutes stop and report what compiles
  and what is left. Keep `PROGRESS.md` current. The machine is loaded.

## What the group builds

Design §8.11 of `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` ("### 8.11")
and the rows in `/private/tmp/claude-501/s/149215044765/scratchpad/tre04/rows.md`. The
search minimises f over the integer-feasible points F of a problem P. It keeps global
bounds G (TRE-01): a box that is valid for F, or, once reduced-cost fixing with a cutoff c
has written into it, valid below c only (c the value of the incumbent x*). A **restart**
takes the search problem with the box G, cut rows removed, presolves it again (a presolve
maps a problem P to a smaller P' with `expandPrimal : points of P' → points of P` and
`reducePrimal : points of P → points of P'`), and searches the new problem from its root;
the chain of presolves is kept so that a point found later is expanded back to the
problem as given. Model points of any types α, β, γ, feasible sets as predicates,
objectives as functions to `Rat`.

## Statements

- **R1, a restart keeps the optimum.** G valid below c, x* in F with `f x* = c`. Then every
  point of F with value below c is in `F ∧ G`; if `F ∧ G` has no point of value below c, x*
  is optimal for F; if y minimises f over `F ∧ G` and `f y < c`, y is optimal for F.
  **Where it stops:** `F ∧ G` alone can be empty, or its minimum can be above c, while F
  has the optimum x*: the restarted search must carry (x*, c); give the example.
- **R2, a presolve as a pair of facts, and the chain.** Say a presolve step from (F, f) to
  (F', f') with `e : β → α` is *sound* when (a) e maps F' into F and `f (e y) = f' y`, and
  (b) for every x in F there is y in F' with `f' y ≤ f x`. Prove: the optimum value is the
  same, an optimal y expands to an optimal `e y`, infeasibility goes both ways; **two sound
  steps compose** (`e1 ∘ e2`, the chain expands in reverse order), and so do n. With a
  cutoff: the same with (b) only for x of value below c ("sound below c"), composed with
  R1: a chain P0 → P1 → P2 where P1 is the presolve of `P0 ∧ G1` (G1 valid below c1) and P2
  that of `P1 ∧ G2` (G2 valid below c2 ≤ c1 **in P1's own space**): every point of P0 with
  value below c2 is matched by one of P2 that is no worse, and every point of P2 expands to
  a point of P0 with the same value.
- **R3, "the incumbent through `reducePrimal`" (row TRE-04.4) and "a feasible original
  point, reduced then expanded" (row TRE-04.2's test).** Prove or refute, with the smallest
  example: (i) for a sound step, `e (r x) = x` for every x in F; (ii) `r x` is in F' for
  every x in F; (iii) the same for the incumbent x* when the restarted problem is
  `F ∧ G` with G valid below c only (x* has value c: is it in G?). Think of a step that
  fixes a dominated column at a bound, removes a column by a dual argument, or
  substitutes a column out: which kinds of step make (i) and (ii) true (state the
  property: "r is a section: e ∘ r = id on F, and r maps F into F'") and which do not.
  Then the nearest true statement the search can rest on: the incumbent is kept in the
  ORIGINAL space with its value c as the cutoff of the new search; the new search needs
  no point of its own to be right (R1), and a point it finds below c is expanded through
  the chain (R2 (a)).
- **R4, cut rows removed.** Cut rows are valid on F (every integer-feasible point satisfies
  them). Removing them leaves F unchanged; a bound derived with their help that is valid
  for (or below c on) the points satisfying rows and cuts is valid for (below c on) F.
  **Where it stops:** a bound derived from a cut that is valid only below a cutoff, or only
  in a subtree (a local cut), is not valid for F: example.
- **R5, the fixed share (row TRE-04.1).** Integer columns free at the start: n0 > 0; of
  them k are fixed now: share k / n0, in [0, 1], and it does not fall when bounds only
  tighten. The row's numbers: 10 integer columns, 2 fixed at the start, 4 more fixed
  later: 4 / 8 = 0.5; no free column: 0.
- **R6, what is emptied (row TRE-04.4).** A row `p·x ≥ ρ` valid for F says nothing about F'
  in another column space unless it is carried through e: give an example of a sound
  step where the old row, read with the new columns, cuts an optimal point of F' (so the
  dual-proof pool is emptied, as the row says). Pseudocosts are heuristics: no statement.
- **R7, the restart in the tree (row TRE-04.5).** The tree closes with open nodes: prove
  that dropping every open node and searching `F ∧ G` from a new root with (x*, c) loses
  nothing (it is R1: say so, as a corollary with the open nodes as arbitrary boxes
  inside G).
