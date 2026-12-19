# Lean proof of the rounding-cost rule (Opus 5.5 at high effort, 2026-12-12)

The agent's final message in short, saved by the session. The file is
`verification/lean/FreeColumnSingletonCost.lean` (249 lines); the session compiled it in the
repository: exit 0, ten lines, each "depends on axioms: [propext, Classical.choice,
Quot.sound]" (`lean-FreeColumnSingletonCost-compile.txt`). 76,637 tokens, 8 tool uses, 1.9
minutes. Exact arithmetic before it: `exact-cost.py` (200,000 double cases, 66,672 with an
exact cost of 0, 0 failures of the five claims).

All eight claims proved as stated; nothing left unproved. Over `Rat`, standalone, no
imports; `|x|` is `absr x := if 0 ≤ x then x else -x`.

Shorthand: `hq`: `|q − cj/a| ≤ u·|q|`; `hc`: `|cost − (ck − q·w)| ≤ u·|cost|`; (R): `rnd`
monotone and odd, `cost = rnd (ck − q·w)`, `Td = rnd (u·|q·w|)`.

1. `accounted_rounding` (`hq`, `hc`): `|cost − (ck − cj/a·w)| ≤ u·|q·w| + u·|cost|`.
2. `exact_zero_is_caught` (R, `hq`): `ck − cj/a·w = 0 → |cost| ≤ Td`.
3. `exact_zero_is_caught_by_bounds` (`hq`, `hc`): `ck − cj/a·w = 0 → |cost|·(1−u) ≤ u·|q·w|`.
4. `kept_cost_has_the_exact_sign` (R, `hq`): `(Td < cost → 0 < ck − cj/a·w) ∧ (cost < −Td → ck − cj/a·w < 0)`.
5. `written_zero_is_near_zero` (`0 ≤ u`, `hq`, `hc`, `Td ≤ (1+u)·(u·|q·w|)`): `|cost| ≤ Td → |ck − cj/a·w| ≤ ((1+u)·(1+u)+1)·(u·|q·w|)`.
6. `objective_moves_within_the_rounding` (as 5, any x): `|0·x − (ck − cj/a·w)·x| ≤ ((1+u)·(1+u)+1)·(u·|q·w|)·|x|`.
7. `floor_is_never_stricter`; `floor_written_zero_is_near_zero` (bound of 5 plus `(1+u)·F`); `floor_catches_rounded_data` (`ck = chat + delta`, `|delta| ≤ D`, `chat − cj/a·w = 0`): `|cost|·(1−u) ≤ D + u·|q·w|`.
8. `the_review_example`: u = 2⁻⁵³, cj = 1, a = 3, w = 3, ck = 1, q = 1/3 − 1/(3·2⁵⁴), cost = 2⁻⁵⁴, Td = 2⁻⁵³: the exact cost is 0, `ck − q·w = cost`, `|q − cj/a| ≤ u·|q|`, `|cost| ≤ Td`.

Changes of form only: `a ≠ 0` is in no theorem (no proof uses it; in `Rat` a division by 0
is 0); `u < 1` is in none; `0 ≤ F` is kept in `floor_written_zero_is_near_zero` although
the proof does not use it.

## Second round (2026-12-13): an absolute bound on the quotient's rounding

Asked for after the author of the repair found that hypothesis `hq` (a relative bound) is
false for a subnormal quotient, and built an absolute threshold for that branch. Exact
arithmetic first: `subnormal-quotient.py` (the author's: 100,000 exact zeros with a
subnormal quotient, 0 not caught by the absolute threshold, 5,400 not caught by the
relative one) and `exact-cost-as-built.py` (the session's: 227,144 double cases over the
three branches of the threshold as built, 107,150 exact zeros, 65,988 with a subnormal
quotient, 57 with a product that overflows; 0 failures of "an exact zero is written as 0"
and of "a kept cost has the exact sign"). Then the same agent (Opus 5.5 at high effort,
85,545 tokens in all for this round, 3 tool uses, under 1 minute) added section 9. The
session compiled the file in the repository: exit 0, 17 lines, each with the three standard
axioms (`lean-FreeColumnSingletonCost-compile.txt`); no `sorry`, `axiom`, `native_decide`
or `import` in the file.

With `hqa`: `|q − cj/a| ≤ e` for any rational `e`:

- `accounted_rounding_abs` (`hqa`, `hc`): `|cost − exact| ≤ e·|w| + u·|cost|`.
- `exact_zero_is_caught_abs` (R, `hqa`, `Td = rnd (e·|w|)`): `exact = 0 → |cost| ≤ Td`.
- `kept_cost_has_the_exact_sign_abs` (same): `(Td < cost → 0 < exact) ∧ (cost < −Td → exact < 0)`.
- `written_zero_is_near_zero_abs` (`0 ≤ u`, `hqa`, `hc`, `Td ≤ (1+u)·(e·|w|)`): `|cost| ≤ Td → |exact| ≤ ((1+u)·(1+u)+1)·(e·|w|)`.
- `relative_is_an_instance`: `(u·|q|)·|w| = u·|q·w|`; `exact_zero_is_caught_from_abs` is theorem 2 derived from the absolute form at `e = u·|q|`.
- `the_subnormal_example`: `cj = 3/2^1074`, `a = 2`, `w = 2^1000`, `ck = 3/2^75`, `q = 1/2^1073`, `cost = −1/2^75`, `e = 1/2^1075`, `u = 1/2^53`: the exact cost is 0, `ck − q·w = cost`, `|q − cj/a| ≤ e`, `|cost| = e·|w|`, and both relative forms fail.

All as requested; nothing left unproved.
