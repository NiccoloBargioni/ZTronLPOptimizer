# Addendum to the brief of the DEF-01 repair pass (15:35 UTC): finding I, critical, on a real instance

Found today in the owner's own records, checked by the session with HiGHS, and yours
because it is in the code your repair D reads again (§4.2: what the simplex returns
after a claim it could not certify). **It comes first**, before A to H, as its own kit
`REP-unbounded`.

## What is known (all of it measured; nothing of it diagnosed yet)

- The instance: MIPLIB 2017 `supportcase35`, its LP relaxation (6,334 rows, 12,941
  columns, a minimization; best known integer point −448327.524278849, so the
  relaxation's optimum cannot be above that). The file, extracted:
  `/private/tmp/claude-501/s/509051758066/scratchpad/sc35/supportcase35.mps` (read
  only; copy it into your scratch folder if you need it beside a probe).
- **HiGHS 1.16.1: the relaxation is UNBOUNDED**, three ways (logs beside the file:
  `highs-relaxation.log` with presolve, primal simplex, 6,351 iterations;
  `highs-relaxation-nopresolve-dual.log` without presolve, dual simplex, 5,400
  iterations, 0.21 s; `highs-relaxation-ipm.log`). Each ends at the objective −76800,
  the vertex where the ray is found.
- **This package's default `Simplex(.dual)` answers `.optimal` −76799.99999999997**,
  bound the same, the point within 3.4e-14 of every row, no event in the record of
  defenses, 6 warnings (today, release, 67 s on a loaded machine:
  `/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/.corpora/miplib2017/panel/sc35.jsonl`).
- Its history in the owner's records (`R/.corpora/miplib2017/…`):
  2026-11-28 `sweep/results-current.jsonl`: `Simplex(.dual)` **"unbounded"** (right);
  `Simplex(.primal)` and `InteriorPoint()` "optimal −76800" (wrong already then).
  2026-12-05 `panel/stb01-close.jsonl`: `Simplex(.dual)`
  `numericalFailure("an unbounded ray could not be verified")` (honest).
  **2026-12-06 `panel/stb02.3.jsonl`: `Simplex(.dual)` "optimal −76800"**, and so in
  every record since (12-09, 12-18, today). So the wrong answer of the dual simplex
  entered with group STB-02 (the second solve and the answer that is kept, §4.2), on
  top of STB-01's ray check; the primal simplex and the interior point had it before.
- Nobody saw it because the verdict script ticks a relaxation's optimum beyond a known
  `=best=` point "✓ bound" (another agent repairs that rule).
- The owner's decision of 2026-12-06 on §4.2 belongs here: "limit it, but document this
  choice as potentially problematic" (the bound on the kept answer; §13.17 lists it as
  an open question with tests both ways: grep "kept answer" there and in
  `R/verification/implementation/NOTES.md`).

## What to do

1. **Reproduce and find the path.** In PKG, a probe (debug is slow on this size: one
   run under the lock at a time, allow ten minutes; say the seconds): the default
   `Simplex(.dual)`, the same with `presolve: false`, `Simplex(.primal)`. For each: the
   status, and the way to it: what the engine claimed first (unbounded with which ray;
   by how much the ray misses the check that refuses it, against that check's limit),
   what the second solve of §4.2 did, and which line returns `.optimal`. One paragraph,
   with the numbers.
2. **A failing test before any repair**: (a) the instance itself, as a corpus test that
   is skipped where the file is not there (the package's corpus tests show how), named
   for what must hold: an unbounded linear program is not answered `.optimal`; (b) a
   small model that goes the same way without the corpus, if one can be made (a scripted
   engine or the fault hook may stand in for "a ray that is not verified"): the claim
   "this cannot be tested small" gets its attempt too.
3. **Repair, under the owner's two rules.** A wrong answer must not leave as right: an
   answer that follows an unbounded claim the engine could not certify is `.optimal`
   only if its optimality is itself certified on the problem as given (the measure of
   your own group: primal and dual feasibility and complementarity of the returned
   point, duals and reduced costs; on an unbounded program that certificate cannot
   exist, so say by how much it fails here). A defense must not refuse a healthy case:
   HiGHS certifies this program unbounded, so the better end is `.unbounded` with a ray
   that passes: if the ray misses its check by what rounding explains (measure it; the
   check's limit against the size of the terms), the check is weakened by that measured
   error, with a test that a ray which is wrong by more is still refused; if it cannot
   be certified, the honest answer is the failure of 2026-12-05, not an optimum.
   Mathematics that is not a standard theorem (what a ray check may allow) goes to Lean
   first, as your rules say: look in `R/verification/lean/RayCheck.lean` before you
   state anything new.
4. **The other two engines:** `Simplex(.primal)` had the wrong optimum on 2026-11-28
   and ran into the time limit today; say what it answers in your probe and whether
   your repair covers it (the same driver) or not. `InteriorPoint()` is not yours: one
   line on what it answers, and a bare failing test if it is wrong.
5. What must not move: every solve that today ends `.optimal` with a certificate that
   holds stays bit for bit; `DualLoopTests`, `NetlibSimplexTests`,
   `ScalingOptimalityTests`; the tests of STB-01 and STB-02 (grep their suites: say
   which of them pin the behaviour you change, leave those unedited and write the twin
   with the true expectation beside each).
