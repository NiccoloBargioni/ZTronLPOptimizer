# Review of PRP-01.6 and of the fix pass of PRP-01.5 (Opus 5.5 · high)

Line numbers are those of `new/Propagation.swift` in this folder (the tree as it was at the
end of PRP-01.6). The reviewer's probes are in `probe/Sources/Probe/` (`main.swift`,
`fuzz.swift`, `m12c.swift`), a variant propagator in
`probe/Sources/ZTronLPCore/Model/PropagationV.swift`, the mutant script in
`probe-scripts/mutants.py`.

## Findings

1. **High. `.infeasible` depends on the order of the rows.** `impliedBounds` and `offered`
   (lines 307–328, 627–653) derive bounds from exact row satisfaction; the fixed-column rule
   and the M-3 path (lines 486–512) accept points that miss a row by up to τ, but only if
   the other bound is already in place.
   ```
   continuous, A first: infeasible(row: 1) upper [2.99995]   A: 1e-3·x ≤ 3e-3 − 5e-8,  B: x ≥ 3,  x in [0, 10]
   continuous, B first: consistent [3, 3]
   integer,   A first: infeasible(row: 1) upper [2.0]        A: 0.01·x ≤ 0.029999985, x integer in [0, 10]
   integer,   B first: consistent [3, 3]
   ```
   The doc sentence "it cuts off nothing" (lines 483–484) holds only in exact arithmetic.

2. **High. Rows whose sides differ by τ to 2τ are reported infeasible.** `sidesContradict`,
   line 751, tests `rl − ru > τ`. `0.50000015 ≤ x ≤ 0.5` gives `infeasible(row: 0)`, yet
   x = 0.500000075 misses each side by 7.5e-8. Lines 740–742 and 766–767 state a fact the
   code does not have. The boundary is untested: the mutant `rl - ru > 2 * tolerance`
   survives.

3. **Medium. The tolerances of the verdict disagree with the rest of the package.**
   Continuous crossings (lines 223–229, 680) use τ·max(1, |l|); presolve
   (`PresolveWorkspace.swift:360`, midpoint) and `CompiledLP.boundsCross` use τ·(1 + |l|).
   The row test (line 853) uses an absolute τ.

4. **Medium. Which bound the clamp keeps decides the verdict.** The initializer keeps the
   lower bound (line 226); `setBounds` takes the lower side first (lines 936–964). Bounds
   [0.3 + 5e-8, 0.3] with the row `1000·x ≤ 300`:
   ```
   init:                              infeasible(row: 0)  fixed at 0.30000005
   setBounds(l, u) in one call:       infeasible(row: 0)
   setBounds(upper 0.3) then lower:   consistent          fixed at 0.3
   ```

5. **Medium. Tests that do not decide** (mutants that survive):
   - line 751: `rl - ru > tolerance` → `> 2 * tolerance`;
   - line 853: `> lp.ru[row] + tolerance` → `+ 2 * tolerance` (the row test's boundary is
     never tested);
   - line 647: `lowerSide ? taken > implied` → `lowerSide ? taken != implied`. Lines 526–527
     promise that outward rounding does not queue the row, but only the upper side is
     tested (test lines 1171–1177). `x ≥ 3.0000001` on an integer column in [0, 10] leaves
     the queue empty; under the mutant it is `[0]`.
   Equivalent survivors: `rowCoefficient: nil` → `1` in the initializer, `offeredLower >
   oldLower` → `>=`, and dropping `bound.isFinite` in `givenToAnIntegerColumn`.

6. **Low. M12c is equivalent only while the integrality tolerance is below 1.** An
   integrality tolerance of 0.5 or more makes the initializer and `setBounds` loosen given
   bounds (at 1.5, [0.2, 3.2] starts as [−1, 4]). Treat such a tolerance as invalid in
   `roundedInward`.

7. **Low. The fragile comparison is confirmed.** On the problem with a NaN bound,
   `propagator.lower == lp.xl` is true only through Swift's array-identity shortcut; a copy
   compares false. Compare element by element with `bitPattern`.

8. **Low. Doc sentences the code does not deliver.**
   - line 20, "Nothing is tested when it is made": the initializer scans the rows;
   - line 181, "From then on the working bounds of an integer column are integers": not
     with an invalid tolerance;
   - line 500, "far inside τ·abs(other) from 1e7 on": at 1e7 they are equal;
   - lines 695–696, `settled` is "the one place where a crossing is judged": `offered`
     calls `crossesByRounding` directly (line 639);
   - line 699, `bound` is "finite": the initializer passes ±∞ and NaN;
   - lines 902–903, the crossed column is reported "with its first row, or with nil": a
     contradicting row or an earlier `crossingRow` takes precedence.

## The author's three questions

- The deciding cases added for PRP-01.4 decide what they claim.
- No instance in 1,000,000 random ones where the integer clamp hides an infeasibility.
  The relative measure is still wrong in principle for integer columns.
- No sequence of calls found in which the difference between `setBounds`/`init` and
  `tighten` gives a wrong answer.

## Checked and found correct

`setBounds`/`fix`: intersection, lower side first, rows queued in column order, work counted
once, NaN ignored, ±∞ restrict nothing; a column in no row; a no-op call leaves queue and
work untouched; `fix` on an integer column at a non-integer value gives a crossed column;
the fix pass of H-1, M-1 and M-2.
