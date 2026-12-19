# Lean: the exact statements behind the detection of duplicate rows (group PRE-13, rule P7)

A presolve rule of a linear-programming solver looks for rows of the constraint matrix that
are multiples of one another: rows `a` and `b` with `b = λ·a`, λ ≠ 0. Group PRE-13 builds
the detection only: it normalizes a row (its entries divided by the first one), hashes the
normalized values rounded to a grid, and tests two rows of one bucket for a constant ratio
within a relative tolerance. Before any of it is built, the claims it rests on are stated
over the rationals, with no rounding and no tolerance unless a statement names one, and
proved or refuted in Lean.

## Where and how

- Work only in `/private/tmp/claude-501/s/917492272677/scratchpad/lean-dup`. Write one
  file, `DuplicateRows.lean`. No network, no downloads, no sub-agents.
- Lean 4.36 core only: `/opt/homebrew/bin/lean DuplicateRows.lean`. **There is no Mathlib**
  and none may be fetched: no `import Mathlib`, in fact no `import` at all.
  `model-ImpliedFreeColumns.lean` in the folder is a file of this project that compiles
  with core only (rationals as `Rat`, vectors as `Fin n → Rat`, a recursive sum, `grind`,
  `omega`, `Rat` lemmas of core): take its style and its helpers.
- No `sorry`, no `axiom`, no `native_decide`. End the file with `#print axioms` for every
  theorem; only `propext`, `Classical.choice` and `Quot.sound` may appear.
- **Prove or refute.** Where a statement below is false as written, do not weaken it
  silently: prove its negation (a counterexample as a theorem), then state and prove the
  nearest true statement, and say in your report which is which. Where core Lean lacks
  what a statement needs, say exactly what is missing and prove the nearest form you can.

## The statements

Rows are `a b c : Fin n → Rat`; `f : Fin n` is the position of the first entry; a point
is `x : Fin n → Rat`; `dot a x` is the sum of `a j * x j`.

1. **Normalization does not see the scale.** For λ ≠ 0 and `a f ≠ 0`:
   `(λ * a j) / (λ * a f) = a j / a f` for every j.
2. **Equal normalized values give the ratio.** If `a f ≠ 0`, `b f ≠ 0` and
   `b j / b f = a j / a f` for every j, then `b j = (b f / a f) * a j` for every j.
3. **The ratio is the quotient of the first entries, and it is unique.** If
   `b j = λ * a j` for every j and `a f ≠ 0`, then `λ = b f / a f`; hence two ratios of the
   same pair are equal.
4. **The pattern.** If `b j = λ * a j` for every j with λ ≠ 0, then `b j = 0 ↔ a j = 0`.
5. **Exact proportionality is an equivalence.** Reflexive (λ = 1); symmetric (from
   `b = λ·a`, λ ≠ 0, follows `a = (1/λ)·b`); transitive (`b = λ·a`, `c = μ·b` give
   `c = (μ*λ)·a`), and the ratios stay nonzero.
6. **What the rule reads off a duplicate.** If `b j = λ * a j` for every j, then
   `dot b x = λ * dot a x` for every x.
7. **What the tolerance means.** If `|b j − λ * a j| ≤ ε * |b j|` for every j (ε ≥ 0), then
   `|dot b x − λ * dot a x| ≤ ε * (sum of |b j| * |x j|)`.
8. **The tolerant relation is not transitive.** Define
   `tolProp ε a b := ∃ λ, λ ≠ 0 ∧ ∀ j, |b j − λ * a j| ≤ ε * |b j|`. With n = 2 and
   ε = 1/10^10 exhibit rows A, B, C with `tolProp ε A B`, `tolProp ε B C` and
   `¬ tolProp ε A C`. (A candidate in exact arithmetic: A = (1, 1), B = (1, 1 + 9/10^11),
   C = (1, 1 + 18/10^11) holds for the ratio fixed as the quotient of the first entries; with
   λ free under the ∃ it may not, since a λ between the two can serve both entries. Decide
   which definition the counterexample needs, state it, and prove it. If with the free λ no
   counterexample of this shape exists, find one or prove transitivity fails some other
   way; say what you found.)
9. **No rounding keeps close values together.** Call `r : Rat → Rat` a rounding to the
   grid of step h > 0 when for every x, `r x` is an integer multiple of h and
   `|r x − x| ≤ h / 2`. Then for every δ > 0 there are x and y with `|x − y| < δ` and
   `r x ≠ r y`. (So two rows whose normalized values differ by one rounding of the last
   place can get different rounded values, whatever the grid. If the casts from the
   integers make this heavy in core Lean, prove it for h = 1 with `r x` equal to the cast of
   an integer, and say so.)

## What to hand back

Your final message is the report: for each of the nine statements, the name of the theorem
(or theorems), whether it is proved as written, refuted, or proved in a nearer form (and
which); the last lines of the compile (it must exit 0 with no warning about `sorry`); the
axioms printed. Say what you could not do. Aim for 10 minutes.
