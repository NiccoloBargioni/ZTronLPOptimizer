# Lean: the comparison of two normalized values where a quotient is below the normal range

You write one Lean 4 file, `DuplicateRowsQuotientError.lean`, in this folder
(`/private/tmp/claude-501/s/917492272677/scratchpad/lean-dup2`), and prove or refute the
statements below over the rationals. **Core Lean only** (`/opt/homebrew/bin/lean`, version
4.36): no Mathlib, no `import`, no download, no network. The file must compile with
`/opt/homebrew/bin/lean DuplicateRowsQuotientError.lean` (exit 0, no warning about
`sorry`), must contain no `sorry`, no `axiom`, no `native_decide`, and must end with
`#print axioms` for every main theorem; only `propext`, `Classical.choice`, `Quot.sound`
may appear. `model-DuplicateRows.lean` beside this brief is an earlier file of the same
project, compiled clean with this Lean: use it for the tactics and lemmas that work in
core (`Rat.abs`, `grind`, the helper lemmas on absolute values), and copy what you need
(the new file imports nothing).

**Prove or refute.** If a statement as written is false, say so, prove its negation or
give the counterexample as a theorem, and then state and prove the nearest true statement,
saying exactly what you changed. **Do not weaken a statement silently**: a hypothesis
added, a constant changed or a conclusion narrowed must be named in your report.

## What it is about

A presolve rule of a linear-programming solver decides whether two rows of a matrix are
multiples of one another. For an entry j it has the two exact quotients

    p = a_j / a_1,    q = b_j / b_1

and computes them in IEEE doubles: `pc`, `qc`. It then tests, with ε = 1e-10,

    as built:    |pc − qc| ≤ al
    repaired:    |pc − qc| + 2·h ≤ al      (where pc or qc is below the normal range)

where `al` is the double nearest to ε·min(|pc|, |qc|) and h = 2⁻¹⁰⁷⁴ is the smallest
positive double. Below the normal range a double is a whole number of h, so each of pc,
qc, al is within h/2 of the real number it stands for. That absolute error is not small
beside ε times the value, and the test as built accepts rows that are far out of ratio
(exact arithmetic: `exact-subnormal-quotients.out.txt`, parts 1 and 2). The repaired test
charges the error to the tolerance. The statements say that this is enough, what it means
for the entries of the rows, and what it costs.

Write |x| as `Rat.abs x` (or your own definition, stated). ε, h and every other letter are
rationals. `min` is avoided: "al is within h/2 of ε·min(|pc|, |qc|)" is used only through
its two consequences `al ≤ ε·|pc| + h/2` and `al ≤ ε·|qc| + h/2`.

## The statements

**1. The repaired test is sound.** For all p, q, pc, qc, al, ε, h with

- 0 ≤ ε ≤ 1, 0 ≤ h,
- |pc − p| ≤ h/2 and |qc − q| ≤ h/2,
- al ≤ ε·|pc| + h/2 and al ≤ ε·|qc| + h/2,
- |pc − qc| + 2·h ≤ al:

then |p − q| ≤ ε·|p| and |p − q| ≤ ε·|q|.

**2. The test as built is not sound.** There are p, q, pc, qc, al, ε, h with 0 < ε ≤ 1,
0 < h, the same three error bounds as in 1 (and al ≥ 0), |pc − qc| ≤ al, and
|p − q| > ε·|q| (also > ε·|p|). The candidate, in units of h (so h = 1), with
ε = 1/10^10: p = 2, q = 12/5, pc = qc = 2, al = 0. It is the reviewer's pair
(1e308, 1e-15), (1e308, 1.2e-15) in exact numbers: 1e-323 is about 2.02 h and 1.2e-323
about 2.43 h; both round to 2 h. State it as a theorem about these numbers.

**3. What the conclusion of 1 means for the entries.** For a_1 ≠ 0, b_1 ≠ 0 and any a_j,
b_j, with p = a_j/a_1, q = b_j/b_1 and λ = b_1/a_1:

- if |p − q| ≤ ε·|q| then |b_j − λ·a_j| ≤ ε·|b_j|;
- if |p − q| ≤ ε·|p| then |a_j − (a_1/b_1)·b_j| ≤ ε·|a_j|.

(The first is the hypothesis of `dot_tolerance` in the model file with row b removed, the
second with row a removed.)

**4. With the rounding of the ratio that is returned.** If |b_j − λ·a_j| ≤ ε·|b_j|,
0 ≤ ε, and the returned ratio is λc = λ·(1 + θ) with |θ| ≤ t, then
|b_j − λc·a_j| ≤ (ε + t·(1 + ε))·|b_j|.

**5. A quotient far above the other is refused (the mixed case).** The error bound h/2 of
statement 1 holds for a double below 2M, where M is the smallest normal double; a larger
one has a larger error, and the test must then refuse by size alone. For all pc, qc, al,
ε, h, M with 0 ≤ ε ≤ 1, 0 ≤ h, 0 < M, |pc| < M, |qc| ≥ 2·M and al ≤ ε·|pc| + h/2:
not (|pc − qc| + 2·h ≤ al).

**6. The cost.** For an exact multiple whose two quotients round alike (pc = qc), with
0 < h and al within h/2 of ε·|pc| (that is, ε·|pc| − h/2 ≤ al ≤ ε·|pc| + h/2):

- if ε·|pc| < 3·h/2 then the repaired test refuses: not (|pc − pc| + 2·h ≤ al);
- if ε·|pc| ≥ 5·h/2 then it accepts: |pc − pc| + 2·h ≤ al.

(In doubles the bound is |pc| = 1.5·10^10 h, about 7.4e-314: part 6 of the output.)

## What to hand back

Your final message is the report: for each statement, proved as written or what you
changed and why; the name of each theorem; the last lines of the compile output with the
axioms; anything you could not do. The file itself stays in this folder as
`DuplicateRowsQuotientError.lean`.
