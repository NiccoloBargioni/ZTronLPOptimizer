## {{S+0}}. Package index and files touched

### {{S+0}}.1 Every package, in execution order

PI-02.4 is listed in its section and is executed last (section 4).

{{PACKAGE_INDEX}}

### {{S+0}}.2 Every file touched

{{ALL_FILES}}

## {{S+1}}. Traceability: every finding to its packages

All 110 findings of [VERIFICATION-FINDINGS.md](VERIFICATION-FINDINGS.md). "Verification" is the
label that file gives the finding.

{{TRACEABILITY}}

A2-07 (issue SX-05) is the one finding a skeptic refuted. Its section adds the test the finding
asked for and changes no source.

## {{S+2}}. What this plan does not cover

### {{S+2}}.1 Not validated

Section 2 gives the whole account. In short: no package was compiled, no test was run, no
script was executed, and no figure was measured. The six sections of the interrupted run (CM-01,
BB-12, BB-14, RT-04, RT-05, RT-06) were built in a clone by that run, whose final output was
lost; they were not rebuilt. The release corpus suites, the Thread Sanitizer job and the
benchmarks were not run in either run.

### {{S+2}}.2 Seen while designing, and not designed

Defects or doubts that the agents met outside their issue. None has a finding, a test or a
package here. They are candidates for the next verification pass.

**Core model and files**

- `MPSFormat.read` retries a failed free-format parse in fixed columns for any `invalidModel`.
- A free-MPS row named `MARKER`; a range whose `hi − lo` overflows is written as `inf`.
- `Presolve.normalizeBounds` fixes a column with `xl = +inf` at `+inf`; `Presolve.run` never
  compares `rl` with `ru` (SX-01 answers crossed bounds before presolve runs).
- CM-02 has no randomized family test and no mutation proof.

**Simplex**

- The existing stall progress test is never true in either method (`inf − inf` gives NaN;
  `SimplexEngine+Primal.swift:800-803`, `SimplexEngine+Dual.swift:414`); with perturbation
  `.off` a stalled run still goes to the iteration cap.
- The singularity tests of both factorizations refuse well-conditioned but badly scaled bases.
- The `refactorize()` calls in `SimplexEngine+Crossover.swift` were not examined.
- A2-03's false-`.infeasible` seeds have no test (their generator is in no test target).
- A stopped simplex's `.noSolution` still carries its infeasible vertex in `primal`.
- From 20,000 columns, pricing splits into `min(threads, 8)` blocks; that results do not depend
  on the thread count was not checked.

**Interior point**

- A3-02's residue: 3 of 30 models at condition 1e9 end `.noSolution(iterationLimit)`.
- The crossover's `.optimal` vertex is not checked on the unscaled problem
  (`Simplex.unscaledViolation` is internal to the simplex module).
- With `.lite`, an iteration-limit exit returns `.noSolution` without asking the simplex, and
  two warnings describe the wrong cause (a magnitude limit at iteration 0; the `n == 0` exit).
- With no columns and `b ≠ 0` the worker answers `.infeasibleOrUnbounded` for a model that is
  plainly infeasible; that exit tests `b` on the scaled form only.
- B3-02's planted 20 × 30 family and the huge-bounds family are in no test.

**Branch and bound**

- **Node LPs are solved scaled and their verdicts are not checked on the problem as given**: a
  wrong `.infeasible` or `.cutoff` or a wrong bound can still prune, and the pure-LP shortcut
  returns the root unchecked. This is the largest gap left open.
- A node whose LP is `.unbounded` is dropped with a warning and hands over no bound
  (`TreeSearch.swift:157`); the search can still end `.optimal`.
- After SX-02 a node's `.numericalFailure` is treated as a limit, retried twice, and the search
  closes with a message about an iteration limit, which misdescribes the cause.
- `offerIncumbent`'s improvement threshold `1e-9·max(1, |objective|)` exceeds one objective step
  near 1e9 steps; `Gap.relative > 1` is not rejected.
- Big-M models with M ≥ 1e7 and pseudocosts for fractions near 5e-7 are untested.
- `BranchAndBound`'s own `Presolve.run(.boundsOnly)` and `Simplex.makeEngine`'s scaling are not
  polled for a stop.

**CP-SAT**

- `CPSAT.violation` is relative (1e-6) and cannot see small violations at large magnitude; no
  final check of the returned point is designed.
- `reportedObjective` can be an ulp off for large decimal costs.
- `lbEntry` / `ubEntry` hold `Int32` trail indices (a trap beyond 2³¹ entries); level-0 trail
  entries are never reclaimed.
- Crossing or parallel rows are not detected at load; the empty-row checks are absolute; bounds
  crossed by less than SX-01's tolerance are `.infeasible` in CP-SAT and accepted by the LP
  engines.
- The gap in the `.boundImproved` event still divides by `max(1, |incumbent|)`.

**Runtime**

- Still not interruptible: Accelerate's sparse Cholesky, `DenseLU` on the LDLᵀ fallback and in
  the conditioning analyzer (about 0.4 s at 4,000 rows), the building of `StandardForm` or of a
  `SimplexEngine`, and some O(m²) dense passes.
- Metal screen: a coefficient below 1e-38 underflows to 0 in fp32, outside the shader's error
  bound when the tolerance is 0; the raw `activities` and `rowViolations` outputs are unchanged
  under fast-math.

**Documentation and tests**

- The README API rows for `WorkGate`, `Presolve`, `Scaler` and `DenseCholesky` do not list the
  members RT-01 adds. HANDBOOK was not edited by RT-01 or by the first simplex batch.
- `ConstructedOptimaCorpusTests` runs a smaller suite in debug (documented, unchanged).
{{PI2_NOT_DESIGNED}}

### {{S+2}}.3 Outside the scope of the request

- The 105 skeptic checks that the interrupted verification still owes. 81 of the 110 findings
  are `pending`: their defect rests on the finder's reproduction and, here, on the reading of
  the source in each section's "Root cause".
- New features of [SPECIFICATION-v0.2.md](SPECIFICATION-v0.2.md) and performance work.
- The execution of this plan.
